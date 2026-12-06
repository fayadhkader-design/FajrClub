import CoreLocation
import Foundation
import MapKit
import Observation

/// Strictly on-device App Group cache of the user's most recent GPS-resolved PrayerLocation
/// so BGAppRefreshTask preserves GPS users' exact Fajr times without uploading coordinates.
public enum SharedLastGPSLocationStore {
    private static let key = "fajrclub.location.lastOnDeviceGPS.v1"

    public static func save(_ location: PrayerLocation) {
        if let data = try? JSONEncoder().encode(location) {
            AppConstants.sharedDefaults.set(data, forKey: key)
        }
    }

    public static func load() -> PrayerLocation? {
        guard let data = AppConstants.sharedDefaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(PrayerLocation.self, from: data)
    }
}

/// 100% on-device CoreLocation + CLHeading magnetometer service.
/// Coordinates are held strictly on-device for local prayer & Qibla math and never uploaded.
@MainActor
@Observable
public final class LocationQiblaService: NSObject {
    public private(set) var activeLocation: PrayerLocation = .chapelHill
    public private(set) var authorizationStatus: CLAuthorizationStatus = .notDetermined
    public private(set) var headingDegrees: Double = 0
    public private(set) var isHeadingAvailable: Bool = CLLocationManager.headingAvailable()
    public private(set) var isUsingLiveGPS: Bool = false
    public private(set) var isLocating: Bool = false
    public private(set) var statusNote: String = "Chapel Hill, NC (On-device fallback)"

    public var manualLocationOverride: PrayerLocation? {
        didSet {
            if let manualLocationOverride {
                activeLocation = manualLocationOverride
                isUsingLiveGPS = false
                statusNote = "\(manualLocationOverride.cityName) (Manual city)"
            } else if let lastGPSLocation {
                activeLocation = lastGPSLocation
                isUsingLiveGPS = true
                statusNote = "\(lastGPSLocation.cityName) (GPS on-device)"
            } else {
                activeLocation = .chapelHill
                isUsingLiveGPS = false
                statusNote = "Chapel Hill, NC (On-device fallback)"
            }
            onLocationChanged?(activeLocation)
        }
    }

    public var onLocationChanged: ((PrayerLocation) -> Void)?

    public var qiblaBearingDegrees: Double {
        PrayerEngine.qiblaBearing(
            latitude: activeLocation.latitude,
            longitude: activeLocation.longitude
        )
    }

    public var distanceToKaabaKm: Double {
        PrayerEngine.distanceToKaabaKm(
            latitude: activeLocation.latitude,
            longitude: activeLocation.longitude
        )
    }

    public var distanceToKaabaMiles: Double {
        distanceToKaabaKm * 0.621371
    }

    /// Relative angle from device pointing direction to Qibla in `[-180, 180]`.
    public var relativeAngleToQibla: Double {
        var delta = (qiblaBearingDegrees - headingDegrees).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        return delta
    }

    public var isAlignedWithQibla: Bool {
        abs(relativeAngleToQibla) <= 3.0
    }

    private let manager = CLLocationManager()
    private var lastGPSLocation: PrayerLocation?
    private var wasAlignedPreviously = false

    public override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.headingFilter = 1
        authorizationStatus = manager.authorizationStatus
        if let cachedGPS = SharedLastGPSLocationStore.load() {
            lastGPSLocation = cachedGPS
            activeLocation = cachedGPS
            isUsingLiveGPS = true
            statusNote = "\(cachedGPS.cityName) (GPS on-device)"
        }
    }

    public func requestLocationPermissionAndFix() {
        authorizationStatus = manager.authorizationStatus
        switch authorizationStatus {
        case .notDetermined:
            isLocating = true
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isLocating = true
            manager.requestLocation()
        case .denied, .restricted:
            isLocating = false
            applyFallbackIfNeeded(reason: "Location off — using Chapel Hill, NC")
        @unknown default:
            isLocating = false
        }
    }

    public func startCompassUpdates() {
        isHeadingAvailable = CLLocationManager.headingAvailable()
        guard isHeadingAvailable else { return }
        manager.startUpdatingHeading()
    }

    public func stopCompassUpdates() {
        manager.stopUpdatingHeading()
    }

    /// Allows interactive heading simulation on iOS Simulator where magnetometer hardware is absent.
    public func setSimulatedHeading(_ degrees: Double) {
        let normalized = degrees.truncatingRemainder(dividingBy: 360)
        headingDegrees = normalized < 0 ? normalized + 360 : normalized
        triggerAlignmentHapticIfNeeded()
    }

    private func triggerAlignmentHapticIfNeeded() {
        let aligned = isAlignedWithQibla
        if aligned && !wasAlignedPreviously {
            HapticEngine.success()
        }
        wasAlignedPreviously = aligned
    }

    private func applyFallbackIfNeeded(reason: String) {
        if manualLocationOverride == nil && lastGPSLocation == nil {
            activeLocation = .chapelHill
            isUsingLiveGPS = false
            statusNote = reason
            onLocationChanged?(activeLocation)
        }
    }

    private func resolveCityName(for location: CLLocation) async -> String {
        if let request = MKReverseGeocodingRequest(location: location) {
            if let mapItems = try? await request.mapItems, let first = mapItems.first {
                if let cityWithContext = first.addressRepresentations?.cityWithContext, !cityWithContext.isEmpty {
                    return cityWithContext
                }
                if let city = first.addressRepresentations?.cityName, !city.isEmpty {
                    return city
                }
                if let name = first.name, !name.isEmpty {
                    return name
                }
            }
        }
        return String(format: "%.2f°N, %.2f°E", location.coordinate.latitude, location.coordinate.longitude)
    }
}

extension LocationQiblaService: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            switch status {
            case .authorizedWhenInUse, .authorizedAlways:
                self.isLocating = true
                self.manager.requestLocation()
            case .denied, .restricted:
                self.isLocating = false
                self.applyFallbackIfNeeded(reason: "Location off — using Chapel Hill, NC")
            default:
                break
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isLocating = false
            let city = await self.resolveCityName(for: latest)
            let resolved = PrayerLocation(
                latitude: latest.coordinate.latitude,
                longitude: latest.coordinate.longitude,
                cityName: city,
                isFallback: false
            )
            self.lastGPSLocation = resolved
            SharedLastGPSLocationStore.save(resolved)
            if self.manualLocationOverride == nil {
                self.activeLocation = resolved
                self.isUsingLiveGPS = true
                self.statusNote = "\(city) (GPS on-device)"
                self.onLocationChanged?(resolved)
            }
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isLocating = false
            self.applyFallbackIfNeeded(reason: "Chapel Hill, NC (On-device fallback)")
        }
    }

    nonisolated public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let heading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.headingDegrees = heading
            self.triggerAlignmentHapticIfNeeded()
        }
    }
}
