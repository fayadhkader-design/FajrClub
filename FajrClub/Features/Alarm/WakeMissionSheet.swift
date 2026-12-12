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

/// Circadian OLED full-screen 4:30 AM Wake Mission. Pitch-black canvas with warm copper ink
/// so pre-dawn wake-ups never blind dilated eyes.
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
        "Step out of bed",
        "Turn on a light",
        "Make wudu",
        "Ready for Fajr"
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
            FajrTheme.bedsideCanvas.ignoresSafeArea()

            VStack(spacing: 24) {
                HStack {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(FajrDateFormatting.timeString(context.date))
                            .font(.subheadline.weight(.medium).monospacedDigit())
                            .foregroundStyle(FajrTheme.bedsideSecondary)
                    }
                    Spacer()
                    Text(mission.displayName)
                        .font(.footnote)
                        .foregroundStyle(FajrTheme.bedsideSecondary)
                }

                Spacer(minLength: 8)

                switch mission {
                case .none, .tapAwake:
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

                Button("Dismiss Alarm") {
                    onEmergencyDismiss()
                }
                .font(.footnote)
                .foregroundStyle(FajrTheme.bedsideSecondary.opacity(0.8))
                .padding(.bottom, 8)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Simple Check-In

    private var tapAwakeBody: some View {
        VStack(spacing: 24) {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                Text(FajrDateFormatting.timeString(context.date))
                    .font(.system(size: 56, weight: .light).monospacedDigit())
                    .foregroundStyle(FajrTheme.bedsideCopper)
            }

            VStack(spacing: 8) {
                Text("Assalamu Alaikum")
                    .font(FajrType.editorialLarge)
                    .foregroundStyle(FajrTheme.bedsideText)

                Text("Time for Fajr. Confirm you are up to disarm the re-ring timer and log today's prayer.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.bedsideSecondary)
                    .multilineTextAlignment(.center)
            }

            Button {
                HapticEngine.success()
                onCompleted()
            } label: {
                Text("I'm Awake")
            }
            .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.bedsideCopper, foreground: FajrTheme.bedsideCanvas))
            .padding(.top, 12)
        }
    }

    // MARK: - Morning Dhikr

    private var morningDhikrBody: some View {
        let step = DhikrStep.morningSteps[dhikrStepIndex]
        return VStack(spacing: 22) {
            Text("\(dhikrStepIndex + 1) of \(DhikrStep.morningSteps.count)")
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(FajrTheme.bedsideCopper)

            Text(step.arabic)
                .font(.system(size: 27, weight: .medium))
                .lineSpacing(10)
                .foregroundStyle(FajrTheme.bedsideText)
                .multilineTextAlignment(.center)
                .padding(.vertical, 6)

            Text(step.transliteration)
                .font(.subheadline)
                .foregroundStyle(FajrTheme.bedsideCopper.opacity(0.9))
                .multilineTextAlignment(.center)

            Text(step.translation)
                .font(.footnote)
                .foregroundStyle(FajrTheme.bedsideSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            Button {
                HapticEngine.medium()
                if dhikrStepIndex + 1 < DhikrStep.morningSteps.count {
                    withAnimation(.easeOut(duration: 0.2)) { dhikrStepIndex += 1 }
                } else {
                    onCompleted()
                }
            } label: {
                Text(dhikrStepIndex + 1 < DhikrStep.morningSteps.count ? "Next" : "Complete & Log Fajr")
            }
            .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.bedsideCopper, foreground: FajrTheme.bedsideCanvas))
            .padding(.top, 8)
        }
    }

    // MARK: - Wudu Checklist

    private var wuduCheckInBody: some View {
        let allChecked = wuduChecks.allSatisfy { $0 }
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Morning Check-In")
                    .font(FajrType.editorialTitle)
                    .foregroundStyle(FajrTheme.bedsideText)

                Text("Check each step as you get ready for Fajr.")
                    .font(.subheadline)
                    .foregroundStyle(FajrTheme.bedsideSecondary)
            }

            VStack(spacing: 0) {
                ForEach(wuduSteps.indices, id: \.self) { index in
                    Button {
                        HapticEngine.selection()
                        wuduChecks[index].toggle()
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: wuduChecks[index] ? "checkmark.circle.fill" : "circle")
                                .font(.title3.weight(.light))
                                .foregroundStyle(wuduChecks[index] ? FajrTheme.sage : FajrTheme.bedsideSecondary)
                            Text(wuduSteps[index])
                                .font(.body)
                                .foregroundStyle(wuduChecks[index] ? FajrTheme.bedsideSecondary : FajrTheme.bedsideText)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 15)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < wuduSteps.count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.09))
                            .frame(height: 0.5)
                            .padding(.leading, 50)
                    }
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(FajrTheme.bedsideSurface)
            )

            Button {
                HapticEngine.success()
                onCompleted()
            } label: {
                Text("Confirm & Log Fajr")
            }
            .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.sage, foreground: FajrTheme.bedsideCanvas))
            .disabled(!allChecked)
            .opacity(allChecked ? 1 : 0.4)
            .padding(.top, 4)
        }
    }

    // MARK: - Barcode Scan

    private var barcodeScanBody: some View {
        BarcodeScannerView(
            title: "Scan Bathroom Barcode",
            subtitle: registeredBarcode != nil
                ? "Walk to the sink and scan your registered item."
                : "Scan any item by the sink to turn off the alarm.",
            expectedCode: registeredBarcode
        ) { _ in
            onCompleted()
        }
    }

    // MARK: - Quick Math

    private var quickMathBody: some View {
        let problem = mathProblems[mathIndex]
        return VStack(spacing: 22) {
            Text("\(mathIndex + 1) of \(mathProblems.count)")
                .font(.footnote.weight(.medium).monospacedDigit())
                .foregroundStyle(FajrTheme.bedsideCopper)

            Text(problem.prompt)
                .font(.system(size: 46, weight: .light).monospacedDigit())
                .foregroundStyle(FajrTheme.bedsideText)

            TextField("Answer", text: $mathAnswerInput)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .font(.title.weight(.medium).monospacedDigit())
                .padding(.vertical, 14)
                .padding(.horizontal, 20)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(FajrTheme.bedsideSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(mathError ? FajrTheme.destructive : Color.white.opacity(0.14), lineWidth: 1)
                )
                .foregroundStyle(FajrTheme.bedsideText)

            if mathError {
                Text("Try again.")
                    .font(.footnote)
                    .foregroundStyle(FajrTheme.destructive)
            }

            Button {
                verifyMathAnswer(expected: problem.answer)
            } label: {
                Text(mathIndex + 1 < mathProblems.count ? "Check" : "Complete")
            }
            .buttonStyle(FajrPrimaryButtonStyle(tint: FajrTheme.bedsideCopper, foreground: FajrTheme.bedsideCanvas))
        }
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
            withAnimation(.easeOut(duration: 0.2)) { mathIndex += 1 }
        } else {
            onCompleted()
        }
    }
}
