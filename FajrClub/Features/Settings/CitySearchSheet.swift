import MapKit
import Observation
import SwiftUI

struct CityCompletionItem: Hashable, Sendable, Identifiable {
    let title: String
    let subtitle: String
    var id: String { "\(title)|\(subtitle)" }
}

/// Live on-device Apple MapKit city search completer so users anywhere in the world
/// can select their prayer city manually without enabling GPS.
@MainActor
@Observable
final class CitySearchCompleterModel: NSObject {
    public private(set) var results: [CityCompletionItem] = []
    public private(set) var isResolving: Bool = false
    public private(set) var errorMessage: String?

    public var query: String = "" {
        didSet {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                results = []
            } else {
                completer.queryFragment = trimmed
            }
        }
    }

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
    }

    func resolve(_ item: CityCompletionItem) async -> PrayerLocation? {
        isResolving = true
        errorMessage = nil
        defer { isResolving = false }

        let request = MKLocalSearch.Request()
        let fullQuery = [item.title, item.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
        request.naturalLanguageQuery = fullQuery
        request.resultTypes = .address

        let search = MKLocalSearch(request: request)
        do {
            let response = try await search.start()
            guard let mapItem = response.mapItems.first else {
                errorMessage = "Could not resolve coordinates for \(item.title)."
                return nil
            }
            let coord = mapItem.location.coordinate
            return PrayerLocation(
                latitude: coord.latitude,
                longitude: coord.longitude,
                cityName: fullQuery.isEmpty ? item.title : fullQuery,
                isFallback: false
            )
        } catch {
            errorMessage = "Search failed: \(error.localizedDescription)"
            return nil
        }
    }
}

extension CitySearchCompleterModel: MKLocalSearchCompleterDelegate {
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let updated = completer.results.map {
            CityCompletionItem(title: $0.title, subtitle: $0.subtitle)
        }
        Task { @MainActor [weak self] in
            self?.results = updated
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.errorMessage = message
        }
    }
}

public struct CitySearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = CitySearchCompleterModel()

    public let onSelectLocation: (PrayerLocation?) -> Void

    public init(onSelectLocation: @escaping (PrayerLocation?) -> Void) {
        self.onSelectLocation = onSelectLocation
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                FajrDawnCanvas()

                List {
                    Section {
                        Button {
                            HapticEngine.light()
                            onSelectLocation(nil)
                            dismiss()
                        } label: {
                            Label("Use Live On-Device GPS", systemImage: "location.viewfinder")
                                .foregroundStyle(FajrTheme.emerald)
                        }
                        .listRowBackground(FajrTheme.surface)
                    } footer: {
                        Text("GPS and manual city coordinates compute prayer times & Qibla strictly on-device.")
                    }

                    if model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Section("Popular Cities") {
                            ForEach(PrayerLocation.presetCities) { city in
                                Button {
                                    HapticEngine.selection()
                                    onSelectLocation(city)
                                    dismiss()
                                } label: {
                                    Text(city.cityName)
                                        .foregroundStyle(FajrTheme.textPrimary)
                                }
                                .listRowBackground(FajrTheme.surface)
                            }
                        }
                    } else {
                        Section("Search Results") {
                            if model.results.isEmpty {
                                Text("Keep typing a city or town name…")
                                    .font(.caption)
                                    .foregroundStyle(FajrTheme.textSecondary)
                                    .listRowBackground(FajrTheme.surface)
                            } else {
                                ForEach(model.results) { result in
                                    Button {
                                        Task {
                                            if let resolved = await model.resolve(result) {
                                                HapticEngine.success()
                                                onSelectLocation(resolved)
                                                dismiss()
                                            }
                                        }
                                    } label: {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(result.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(FajrTheme.textPrimary)
                                            if !result.subtitle.isEmpty {
                                                Text(result.subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(FajrTheme.textSecondary)
                                            }
                                        }
                                    }
                                    .listRowBackground(FajrTheme.surface)
                                }
                            }
                        }
                    }

                    if let err = model.errorMessage {
                        Section {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(FajrTheme.coralWarning)
                                .listRowBackground(FajrTheme.surface)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .searchable(text: $model.query, prompt: "Search any city worldwide")
                .overlay {
                    if model.isResolving {
                        ProgressView("Resolving coordinates…")
                            .padding(20)
                            .background(FajrTheme.surfaceElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .navigationTitle("Choose Prayer City")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
