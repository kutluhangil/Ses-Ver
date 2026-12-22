import SwiftUI
import DesignSystem
import DeviceServices

public struct TestSignalView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var countdown = 5
    @State private var hasPlayed = false
    @State private var attempt = 0

    public init() {}

    public var body: some View {
        ZStack {
            DesignSystem.Colors.Victim.bg.ignoresSafeArea()

            VStack(spacing: DesignSystem.Spacing.xl) {
                Spacer()

                if !hasPlayed {
                    VStack(spacing: DesignSystem.Spacing.m) {
                        Image(systemName: "speaker.wave.3.fill")
                            .font(.system(size: 64))
                            .foregroundStyle(DesignSystem.Colors.Victim.signal)
                        Text("test.title")
                            .font(.title2.bold())
                            .foregroundStyle(DesignSystem.Colors.Victim.text)
                        Text(String(format: NSLocalizedString("test.countdown", comment: ""), countdown))
                            .font(.largeTitle.bold().monospacedDigit())
                            .foregroundStyle(DesignSystem.Colors.Victim.signal)
                    }
                } else {
                    VStack(spacing: DesignSystem.Spacing.l) {
                        Text("test.question")
                            .font(.title.bold())
                            .foregroundStyle(DesignSystem.Colors.Victim.text)

                        VictimPrimaryButton("test.yes", icon: "checkmark.circle.fill") {
                            dismiss()
                        }

                        Button {
                            attempt += 1
                        } label: {
                            Text("test.no")
                                .font(.body.weight(.medium))
                                .foregroundStyle(DesignSystem.Colors.Victim.textSecondary)
                        }
                    }
                }

                Spacer()
            }
            .padding(DesignSystem.Spacing.screenInset)
        }
        .task(id: attempt) {
            countdown = 5
            hasPlayed = false
            do {
                try AudioSessionCtl.shared.startTest()
                while countdown > 0 {
                    try await Task.sleep(for: .seconds(1))
                    countdown -= 1
                }
                hasPlayed = true
            } catch is CancellationError {
                return
            } catch {
                dismiss()
            }
        }
        .onDisappear {
            AudioSessionCtl.shared.stopTest()
        }
    }
}
