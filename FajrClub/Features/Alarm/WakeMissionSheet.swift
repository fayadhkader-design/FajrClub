import SwiftUI

public struct MathChallengeProblem: Hashable, Sendable {
    public let lhs: Int
    public let rhs: Int
    public let answer: Int

    public init(lhs: Int, rhs: Int) {
        self.lhs = lhs
        self.rhs = rhs
        self.answer = lhs + rhs
    }

    public var prompt: String {
        "\(lhs) + \(rhs) = ?"
    }

    public static func generateSet(count: Int = 3) -> [MathChallengeProblem] {
        (0..<count).map { _ in
            MathChallengeProblem(
                lhs: Int.random(in: 12...48),
                rhs: Int.random(in: 7...39)
            )
        }
    }
}

public struct DhikrStep: Identifiable, Sendable {
    public let id: Int
    public let arabic: String
    public let transliteration: String
    public let translation: String

    public static let morningSteps: [DhikrStep] = [
        DhikrStep(
            id: 0,
            arabic: "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ",
            transliteration: "Al-hamdu lillahil-ladhi ahyana ba'da ma amatana wa ilayhin-nushur.",
            translation: "All praise is for Allah who gave us life after having taken it from us, and unto Him is the resurrection."
        ),
        DhikrStep(
            id: 1,
            arabic: "لَا إِلَٰهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ",
            transliteration: "La ilaha illallahu wahdahu la sharika lah.",
            translation: "There is none worthy of worship except Allah alone, without partner."
        ),
        DhikrStep(
            id: 2,
            arabic: "سُبْحَانَ اللَّهِ وَالْحَمْدُ لِلَّهِ وَاللَّهُ أَكْبَرُ",
            transliteration: "SubhanAllah, Alhamdulillah, Allahu Akbar.",
            translation: "Glory be to Allah, praise be to Allah, and Allah is the Greatest."
        )
    ]
}

/// Interactive full-screen Wake Mission sheet triggered from AlarmKit's custom Lock Screen
/// AppIntent or the 5-second test mode. Completing the mission cancels the 30s re-ring failsafe
/// and logs today's Fajr check-in.
public struct WakeMissionSheet: View {
    public let mission: WakeMissionType
    public let registeredBarcode: String?
    public let onCompleted: () -> Void
    public let onEmergencyDismiss: () -> Void

    @State private var dhikrStepIndex = 0
    @State private var wuduChecks: [Bool] = [false, false, false, false]
    @State private var mathProblems = MathChallengeProblem.generateSet()
    @State private var mathIndex = 0
    @State private var mathAnswerInput = ""
    @State private var mathError = false

    private let wuduSteps = [
        "Feet on the floor — step away from bed",
        "Turn on bedroom or hallway light",
        "Wash hands, face & arms for Wudu",
        "Ready to stand for Fajr Salah"
    ]

    public init(
        mission: WakeMissionType,
        registeredBarcode: String? = nil,
        onCompleted: @escaping () -> Void,
        onEmergencyDismiss: @escaping () -> Void
    ) {
        self.mission = mission
        self.registeredBarcode = registeredBarcode
        self.onCompleted = onCompleted
        self.onEmergencyDismiss = onEmergencyDismiss
    }

    public var body: some View {
        ZStack {
            FajrDawnCanvas()

            VStack(spacing: 22) {
                HStack {
                    FajrStatusPill("Fajr Wake Mission", systemImage: mission.sfSymbol, tint: FajrTheme.horizonGold)
                    Spacer()
                    Text("30s Failsafe Active")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(FajrTheme.emerald)
                }

                Spacer(minLength: 4)

                switch mission {
                case .tapAwake:
                    tapAwakeBody
                case .morningDhikr:
                    morningDhikrBody
                case .wuduCheckIn:
                    wuduCheckInBody
                case .barcodeScan:
                    barcodeScanBody
                case .quickMath:
                    quickMathBody
                }

                Spacer()

                Button("Emergency Cancel (Disarm Failsafe)") {
                    onEmergencyDismiss()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(FajrTheme.textMuted)
                .padding(.bottom, 8)
            }
            .padding(22)
        }
    }

    private var tapAwakeBody: some View {
        VStack(spacing: 20) {
            Image(systemName: "sun.horizon.fill")
                .font(.system(size: 64))
                .foregroundStyle(FajrTheme.goldGradient)

            Text("Assalamu Alaikum — Time for Fajr")
                .font(.system(size: 28, weight: .bold, design: .rounded))
                .foregroundStyle(FajrTheme.textPrimary)
                .multilineTextAlignment(.center)

            Text("Take one deep breath, sit up, and confirm you are awake to disarm the 30-second re-ring failsafe and log your Fajr streak.")
                .font(.subheadline)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                HapticEngine.success()
                onCompleted()
            } label: {
                Label("I'm Awake for Fajr", systemImage: "checkmark.seal.fill")
            }
            .buttonStyle(FajrPrimaryButtonStyle())
            .padding(.top, 8)
        }
        .padding(22)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.4))
    }

    private var morningDhikrBody: some View {
        let step = DhikrStep.morningSteps[dhikrStepIndex]
        return VStack(spacing: 18) {
            Text("Remembrance \(dhikrStepIndex + 1) of \(DhikrStep.morningSteps.count)")
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)

            Text(step.arabic)
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(FajrTheme.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.vertical, 6)

            Text(step.transliteration)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(FajrTheme.horizonGoldSoft)
                .multilineTextAlignment(.center)

            Text(step.translation)
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)
                .multilineTextAlignment(.center)

            Button {
                HapticEngine.medium()
                if dhikrStepIndex + 1 < DhikrStep.morningSteps.count {
                    withAnimation { dhikrStepIndex += 1 }
                } else {
                    onCompleted()
                }
            } label: {
                Text(dhikrStepIndex + 1 < DhikrStep.morningSteps.count ? "Recited — Next Dhikr" : "Complete Mission & Log Fajr")
            }
            .buttonStyle(FajrPrimaryButtonStyle())
            .padding(.top, 6)
        }
        .padding(22)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.45))
    }

    private var wuduCheckInBody: some View {
        let allChecked = wuduChecks.allSatisfy { $0 }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Out-of-Bed Wudu Check-In")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(FajrTheme.textPrimary)

            Text("Tap each physical step as you complete it to cancel the 30-second re-ring failsafe.")
                .font(.caption)
                .foregroundStyle(FajrTheme.textSecondary)

            ForEach(wuduSteps.indices, id: \.self) { index in
                Button {
                    HapticEngine.selection()
                    wuduChecks[index].toggle()
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: wuduChecks[index] ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(wuduChecks[index] ? FajrTheme.emerald : FajrTheme.textMuted)
                        Text(wuduSteps[index])
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FajrTheme.textPrimary)
                        Spacer()
                    }
                    .padding(13)
                    .fajrCard(elevated: wuduChecks[index], accentBorder: wuduChecks[index] ? FajrTheme.emerald.opacity(0.55) : nil)
                }
                .buttonStyle(.plain)
            }

            Button {
                HapticEngine.success()
                onCompleted()
            } label: {
                Text("Confirm Wudu & Disarm Failsafe")
            }
            .buttonStyle(FajrPrimaryButtonStyle(fill: FajrTheme.emeraldGradient, foreground: FajrTheme.obsidian))
            .disabled(!allChecked)
            .opacity(allChecked ? 1 : 0.45)
            .padding(.top, 4)
        }
        .padding(20)
        .fajrCard(elevated: true)
    }

    private var barcodeScanBody: some View {
        VStack(spacing: 14) {
            BarcodeScannerView(
                title: "Scan Your Bathroom Barcode",
                subtitle: registeredBarcode != nil
                    ? "Walk to the sink and scan your registered toothpaste or soap barcode to disarm the failsafe."
                    : "Scan any bathroom toothpaste, soap, or bottle barcode to prove you are out of bed.",
                expectedCode: registeredBarcode
            ) { _ in
                onCompleted()
            }
        }
        .padding(18)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.45))
    }

    private var quickMathBody: some View {
        let problem = mathProblems[mathIndex]
        return VStack(spacing: 18) {
            Text("Quick Math \(mathIndex + 1) of \(mathProblems.count)")
                .font(.caption.weight(.bold))
                .foregroundStyle(FajrTheme.horizonGold)

            Text(problem.prompt)
                .font(.system(size: 40, weight: .bold, design: .monospaced))
                .foregroundStyle(FajrTheme.textPrimary)

            TextField("Answer", text: $mathAnswerInput)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .padding(14)
                .background(FajrTheme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(mathError ? FajrTheme.coralWarning : FajrTheme.horizonGold.opacity(0.6), lineWidth: 1.5)
                )
                .foregroundStyle(FajrTheme.textPrimary)

            if mathError {
                Text("Not quite — double check and try again.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(FajrTheme.coralWarning)
            }

            Button {
                verifyMathAnswer(expected: problem.answer)
            } label: {
                Text(mathIndex + 1 < mathProblems.count ? "Verify Answer" : "Finish & Disarm Failsafe")
            }
            .buttonStyle(FajrPrimaryButtonStyle())
        }
        .padding(22)
        .fajrCard(elevated: true, accentBorder: FajrTheme.horizonGold.opacity(0.45))
    }

    private func verifyMathAnswer(expected: Int) {
        let parsed = Int(mathAnswerInput.trimmingCharacters(in: .whitespacesAndNewlines))
        guard parsed == expected else {
            mathError = true
            HapticEngine.warning()
            return
        }
        mathError = false
        mathAnswerInput = ""
        HapticEngine.medium()
        if mathIndex + 1 < mathProblems.count {
            withAnimation { mathIndex += 1 }
        } else {
            onCompleted()
        }
    }
}
