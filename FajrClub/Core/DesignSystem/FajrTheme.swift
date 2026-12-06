import SwiftUI
import UIKit

public enum FajrTheme {
    // Core Dark-Dawn Palette (aligned with fajrclub-web)
    public static let obsidian = Color(red: 0.035, green: 0.047, blue: 0.071)        // #090C12
    public static let surface = Color(red: 0.067, green: 0.086, blue: 0.125)         // #111620
    public static let surfaceElevated = Color(red: 0.094, green: 0.122, blue: 0.176) // #181F2D
    public static let border = Color.white.opacity(0.085)
    public static let borderStrong = Color.white.opacity(0.16)

    public static let horizonGold = Color(red: 0.898, green: 0.663, blue: 0.322)     // #E5A952
    public static let horizonGoldSoft = Color(red: 0.961, green: 0.804, blue: 0.525) // #F5CD86
    public static let emerald = Color(red: 0.204, green: 0.827, blue: 0.600)         // #34D399
    public static let coralWarning = Color(red: 0.965, green: 0.447, blue: 0.447)    // #F67272

    public static let textPrimary = Color(red: 0.957, green: 0.965, blue: 0.980)     // #F4F6FA
    public static let textSecondary = Color(red: 0.616, green: 0.663, blue: 0.745)   // #9DA9BE
    public static let textMuted = Color(red: 0.435, green: 0.486, blue: 0.576)       // #6F7C93

    public static var dawnBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.031, green: 0.043, blue: 0.067),
                obsidian,
                Color(red: 0.055, green: 0.063, blue: 0.094)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var heroDawnGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.125, green: 0.145, blue: 0.212),
                Color(red: 0.082, green: 0.098, blue: 0.145),
                Color(red: 0.067, green: 0.075, blue: 0.106)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var goldGradient: LinearGradient {
        LinearGradient(
            colors: [horizonGoldSoft, horizonGold],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var emeraldGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.36, green: 0.91, blue: 0.70), emerald],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

public struct FajrDawnCanvas: View {
    public init() {}

    public var body: some View {
        ZStack(alignment: .top) {
            FajrTheme.dawnBackgroundGradient
            RadialGradient(
                colors: [
                    FajrTheme.horizonGold.opacity(0.14),
                    FajrTheme.emerald.opacity(0.04),
                    Color.clear
                ],
                center: .top,
                startRadius: 12,
                endRadius: 360
            )
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
    }
}

public struct FajrCardModifier: ViewModifier {
    var elevated: Bool = false
    var accentBorder: Color? = nil

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(elevated ? FajrTheme.surfaceElevated : FajrTheme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(accentBorder ?? FajrTheme.border, lineWidth: 1)
            )
    }
}

public extension View {
    func fajrCard(elevated: Bool = false, accentBorder: Color? = nil) -> some View {
        modifier(FajrCardModifier(elevated: elevated, accentBorder: accentBorder))
    }
}

public struct FajrPrimaryButtonStyle: ButtonStyle {
    var fill: LinearGradient = FajrTheme.goldGradient
    var foreground: Color = FajrTheme.obsidian

    public init(fill: LinearGradient = FajrTheme.goldGradient, foreground: Color = FajrTheme.obsidian) {
        self.fill = fill
        self.foreground = foreground
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .padding(.horizontal, 18)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(fill)
            )
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

public struct FajrSecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded, weight: .semibold))
            .foregroundStyle(FajrTheme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(FajrTheme.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(FajrTheme.borderStrong, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

public struct FajrStatusPill: View {
    public let title: String
    public let systemImage: String
    public let tint: Color

    public init(_ title: String, systemImage: String, tint: Color = FajrTheme.horizonGold) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.caption.weight(.semibold))
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(tint.opacity(0.32), lineWidth: 0.8)
        )
    }
}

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
