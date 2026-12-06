import SwiftUI
import UIKit

public enum FajrTheme {
    private static func dynamicColor(
        light: (CGFloat, CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(
            uiColor: UIColor { traits in
                if traits.userInterfaceStyle == .dark {
                    return UIColor(red: dark.0, green: dark.1, blue: dark.2, alpha: dark.3)
                }
                return UIColor(red: light.0, green: light.1, blue: light.2, alpha: light.3)
            }
        )
    }

    // MARK: - Adaptive Warm Dawn Palette (Light & Dark Native)

    /// Primary screen canvas: warm alabaster in daylight, true warm obsidian at night.
    public static let canvas = dynamicColor(
        light: (0.965, 0.957, 0.937, 1.0), // #F6F4EF
        dark: (0.043, 0.043, 0.051, 1.0)   // #0B0B0D
    )

    /// Grouped row & section surface.
    public static let surface = dynamicColor(
        light: (1.000, 1.000, 1.000, 1.0), // #FFFFFF
        dark: (0.086, 0.086, 0.098, 1.0)   // #161619
    )

    /// Subtle control fill (segmented options, inputs, secondary buttons).
    public static let surfaceElevated = dynamicColor(
        light: (0.933, 0.922, 0.894, 1.0), // #EEEBE4
        dark: (0.129, 0.129, 0.145, 1.0)   // #212125
    )

    /// Crisp 0.5pt hairline divider.
    public static let separator = dynamicColor(
        light: (0.090, 0.086, 0.078, 0.09),
        dark: (0.961, 0.949, 0.922, 0.10)
    )

    /// Subtle structural stroke used sparingly for focus/selection states.
    public static let border = dynamicColor(
        light: (0.090, 0.086, 0.078, 0.08),
        dark: (0.961, 0.949, 0.922, 0.09)
    )

    public static let borderStrong = dynamicColor(
        light: (0.090, 0.086, 0.078, 0.15),
        dark: (0.961, 0.949, 0.922, 0.16)
    )

    /// Signature Fajr Copper: warm first-light horizon accent.
    public static let accent = dynamicColor(
        light: (0.729, 0.435, 0.173, 1.0), // #BA6F2C
        dark: (0.875, 0.627, 0.369, 1.0)   // #DFA05E
    )

    public static let accentSoft = dynamicColor(
        light: (0.820, 0.553, 0.302, 1.0), // #D18D4D
        dark: (0.922, 0.753, 0.541, 1.0)   // #EBC08A
    )

    /// Foreground ink on solid accent fills.
    public static let onAccent = dynamicColor(
        light: (1.000, 1.000, 1.000, 1.0), // #FFFFFF
        dark: (0.078, 0.071, 0.063, 1.0)   // #141210
    )

    /// Quiet Olive-Sage for prayed / completed states.
    public static let sage = dynamicColor(
        light: (0.184, 0.447, 0.322, 1.0), // #2F7252
        dark: (0.345, 0.659, 0.510, 1.0)   // #58A882
    )

    /// Tranquil Slate for Focus Shield & calm protection states.
    public static let shieldSlate = dynamicColor(
        light: (0.282, 0.388, 0.510, 1.0), // #486382
        dark: (0.537, 0.651, 0.780, 1.0)   // #89A6C7
    )

    /// Muted Terracotta for destructive actions & alerts.
    public static let destructive = dynamicColor(
        light: (0.749, 0.251, 0.251, 1.0), // #BF4040
        dark: (0.878, 0.420, 0.420, 1.0)   // #E06B6B
    )

    /// High-contrast warm ink hierarchy (all >= WCAG AA 4.5:1).
    public static let textPrimary = dynamicColor(
        light: (0.090, 0.086, 0.078, 1.0), // #171614
        dark: (0.961, 0.949, 0.922, 1.0)   // #F5F2EB
    )

    public static let textSecondary = dynamicColor(
        light: (0.373, 0.357, 0.329, 1.0), // #5F5B54
        dark: (0.647, 0.631, 0.604, 1.0)   // #A5A19A
    )

    public static let textTertiary = dynamicColor(
        light: (0.459, 0.439, 0.408, 1.0), // #757068
        dark: (0.522, 0.506, 0.482, 1.0)   // #85817B
    )

    // MARK: - 4:30 AM Circadian Bedside OLED Tokens (Wake Mission Only)

    public static let bedsideCanvas = Color(red: 0.0, green: 0.0, blue: 0.0)
    public static let bedsideSurface = Color(red: 0.075, green: 0.075, blue: 0.082)
    public static let bedsideCopper = Color(red: 0.847, green: 0.541, blue: 0.294) // #D88A4B
    public static let bedsideText = Color(red: 0.929, green: 0.910, blue: 0.875)   // #EDE8DF
    public static let bedsideSecondary = Color(red: 0.608, green: 0.584, blue: 0.549)

    // MARK: - Transitional Compatibility Aliases

    public static let obsidian = canvas
    public static let horizonGold = accent
    public static let horizonGoldSoft = accentSoft
    public static let emerald = sage
    public static let coralWarning = destructive
    public static let textMuted = textTertiary

    public static var goldGradient: LinearGradient {
        LinearGradient(colors: [accent, accent], startPoint: .top, endPoint: .bottom)
    }

    public static var emeraldGradient: LinearGradient {
        LinearGradient(colors: [sage, sage], startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Semantic Typography Roles

public enum FajrType {
    /// Landmark display voice using native Apple New York serif (Dynamic Type enabled).
    public static let heroPrayer = Font.system(.largeTitle, design: .serif, weight: .semibold)
    public static let editorialTitle = Font.system(.title2, design: .serif, weight: .semibold)
    public static let editorialLarge = Font.system(.largeTitle, design: .serif, weight: .medium)

    /// Poised tabular numerals in SF Pro (never full monospace).
    public static let heroTime = Font.system(.largeTitle, design: .default, weight: .light).monospacedDigit()
    public static let countdown = Font.title3.weight(.medium).monospacedDigit()
    public static let timeValue = Font.body.weight(.medium).monospacedDigit()
    public static let metricValue = Font.title3.weight(.semibold).monospacedDigit()

    /// True monospace reserved strictly for 4–6 character invite/unlock codes.
    public static let code = Font.system(.body, design: .monospaced, weight: .medium)
}

// MARK: - Calm Native Canvas & Grouped Surfaces

public struct FajrDawnCanvas: View {
    public init() {}

    public var body: some View {
        FajrTheme.canvas
            .ignoresSafeArea()
    }
}

public struct FajrGroupModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = 16
    var highlightBorder: Color? = nil

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(FajrTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        highlightBorder ?? (colorScheme == .dark ? FajrTheme.separator : Color.clear),
                        lineWidth: highlightBorder != nil ? 1.25 : 0.5
                    )
            )
            .shadow(
                color: colorScheme == .light ? Color.black.opacity(0.035) : .clear,
                radius: 8,
                x: 0,
                y: 2
            )
    }
}

public extension View {
    func fajrGroup(cornerRadius: CGFloat = 16, highlightBorder: Color? = nil) -> some View {
        modifier(FajrGroupModifier(cornerRadius: cornerRadius, highlightBorder: highlightBorder))
    }

    func fajrCard(elevated: Bool = false, accentBorder: Color? = nil) -> some View {
        modifier(FajrGroupModifier(cornerRadius: 16, highlightBorder: accentBorder))
    }
}

public struct FajrHairline: View {
    var leadingInset: CGFloat = 0

    public init(leadingInset: CGFloat = 0) {
        self.leadingInset = leadingInset
    }

    public var body: some View {
        Rectangle()
            .fill(FajrTheme.separator)
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
    }
}

public struct FajrSectionTitle: View {
    public let title: String
    public let trailing: String?

    public init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(FajrTheme.textSecondary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(FajrTheme.textTertiary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.top, 6)
    }
}

public struct FajrQuietBadge: View {
    public let text: String
    public let tint: Color

    public init(_ text: String, tint: Color = FajrTheme.accent) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(tint.opacity(0.12))
            )
    }
}

// MARK: - Buttons & Status

public struct FajrPrimaryButtonStyle: ButtonStyle {
    var tint: Color = FajrTheme.accent
    var foreground: Color = FajrTheme.onAccent

    public init(tint: Color = FajrTheme.accent, foreground: Color = FajrTheme.onAccent) {
        self.tint = tint
        self.foreground = foreground
    }

    public init(fill: LinearGradient, foreground: Color = FajrTheme.onAccent) {
        self.tint = FajrTheme.accent
        self.foreground = foreground
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tint)
            )
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

public struct FajrSecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(FajrTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(FajrTheme.surfaceElevated)
            )
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

public struct FajrStatusPill: View {
    public let title: String
    public let systemImage: String
    public let tint: Color

    public init(_ title: String, systemImage: String, tint: Color = FajrTheme.accent) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption.weight(.medium))
            Text(title)
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.11))
        )
    }
}

// MARK: - Signature FajrClub Architectural Vector Marks

/// Restraint-first astronomical solar horizon curve grounded in the user's real
/// Fajr, Sunrise, Maghrib, and Isha timestamps. Zero decorative glow or clutter.
public struct DawnHorizonArc: View {
    public let now: Date
    public let schedule: PrayerSchedule

    public init(now: Date, schedule: PrayerSchedule) {
        self.now = now
        self.schedule = schedule
    }

    /// Maps the current moment along a smooth 24-hour astronomical cycle centered on solar noon.
    /// `progress` runs 0...1 from midnight to midnight; `altitude` crosses 0 at Sunrise and Maghrib.
    private var solarCoordinates: (progress: CGFloat, isDaylight: Bool, isDawnWindow: Bool) {
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: schedule.date)
        let secondsInDay: TimeInterval = 86_400
        let elapsed = now.timeIntervalSince(startOfDay)
        let clamped = min(max(elapsed / secondsInDay, 0), 1)
        let isDaylight = now >= schedule.sunrise && now <= schedule.maghrib
        let isDawnWindow = now >= schedule.fajr && now < schedule.sunrise
        return (CGFloat(clamped), isDaylight, isDawnWindow)
    }

    private func normalizedX(for date: Date) -> CGFloat {
        let startOfDay = Calendar.current.startOfDay(for: schedule.date)
        let fraction = date.timeIntervalSince(startOfDay) / 86_400
        return CGFloat(min(max(fraction, 0.03), 0.97))
    }

    public var body: some View {
        let coords = solarCoordinates
        let sunriseX = normalizedX(for: schedule.sunrise)
        let maghribX = normalizedX(for: schedule.maghrib)
        let fajrX = normalizedX(for: schedule.fajr)

        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let horizonY = h * 0.62
            let amplitude = h * 0.42

            let yForX: (CGFloat) -> CGFloat = { xNorm in
                // Smooth cosine curve crossing horizonY at sunriseX and maghribX
                let dayMid = (sunriseX + maghribX) * 0.5
                let halfDay = max(0.12, (maghribX - sunriseX) * 0.5)
                let phase = (xNorm - dayMid) / halfDay * (.pi * 0.5)
                let clampedPhase = max(-.pi, min(.pi, phase))
                return horizonY - cos(clampedPhase) * amplitude
            }

            let sunX = coords.progress * w
            let sunY = yForX(coords.progress)

            ZStack {
                // Full solar trajectory (muted)
                Path { path in
                    let steps = 64
                    for i in 0...steps {
                        let t = CGFloat(i) / CGFloat(steps)
                        let pt = CGPoint(x: t * w, y: yForX(t))
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                }
                .stroke(
                    FajrTheme.separator.opacity(1.6),
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
                )

                // Elapsed portion of today's solar arc
                Path { path in
                    let steps = max(2, Int(coords.progress * 64))
                    for i in 0...steps {
                        let t = min(coords.progress, CGFloat(i) / 64.0)
                        let pt = CGPoint(x: t * w, y: yForX(t))
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                }
                .stroke(
                    FajrTheme.accent.opacity(0.65),
                    style: StrokeStyle(lineWidth: 1.75, lineCap: .round)
                )

                // True horizon hairline
                Path { path in
                    path.move(to: CGPoint(x: 0, y: horizonY))
                    path.addLine(to: CGPoint(x: w, y: horizonY))
                }
                .stroke(FajrTheme.separator, style: StrokeStyle(lineWidth: 0.75, dash: [3, 3]))

                // Fajr twilight tick mark below the horizon
                Circle()
                    .fill(FajrTheme.accent.opacity(0.75))
                    .frame(width: 4, height: 4)
                    .position(x: fajrX * w, y: yForX(fajrX))

                // Sunrise crossing tick on the horizon
                Circle()
                    .fill(FajrTheme.textTertiary)
                    .frame(width: 4, height: 4)
                    .position(x: sunriseX * w, y: horizonY)

                // Maghrib crossing tick on the horizon
                Circle()
                    .fill(FajrTheme.textTertiary)
                    .frame(width: 4, height: 4)
                    .position(x: maghribX * w, y: horizonY)

                // Live Sun / Pre-dawn marker
                ZStack {
                    if coords.isDawnWindow {
                        Circle()
                            .stroke(FajrTheme.accent.opacity(0.45), lineWidth: 1)
                            .frame(width: 15, height: 15)
                    }
                    Circle()
                        .fill(coords.isDaylight || coords.isDawnWindow ? FajrTheme.accent : FajrTheme.textPrimary)
                        .frame(width: 8, height: 8)
                }
                .position(x: sunX, y: sunY)
            }
        }
        .frame(height: 54)
        .accessibilityHidden(true)
    }
}

/// Custom minimal geometric Kaaba mark (replaces generic courthouse/bank SF Symbol).
public struct KaabaGlyph: View {
    public var size: CGFloat
    public var accentColor: Color

    public init(size: CGFloat = 20, accentColor: Color = FajrTheme.accent) {
        self.size = size
        self.accentColor = accentColor
    }

    public var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .fill(Color(red: 0.12, green: 0.11, blue: 0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                        .stroke(accentColor, lineWidth: max(1.1, size * 0.075))
                )

            // Kiswah gold band across upper third
            Rectangle()
                .fill(accentColor)
                .frame(height: max(1.8, size * 0.13))
                .padding(.horizontal, max(1.0, size * 0.075))
                .padding(.top, size * 0.24)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Haptics & Date Formatting

@MainActor
public enum HapticEngine {
    public static func light() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    public static func medium() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    public static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    public static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

public enum FajrDateFormatting {
    public static func timeString(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    public static func countdownString(from now: Date, to target: Date) -> String {
        let remaining = max(0, Int(target.timeIntervalSince(now)))
        let hours = remaining / 3600
        let minutes = (remaining % 3600) / 60
        let seconds = remaining % 60
        if hours > 0 {
            return String(format: "%dh %02dm %02ds", hours, minutes, seconds)
        }
        return String(format: "%02dm %02ds", minutes, seconds)
    }
}
