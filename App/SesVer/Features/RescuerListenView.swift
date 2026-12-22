import SwiftUI
import DesignSystem

public struct RescuerListenView: View {
    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                DesignSystem.Colors.Rescuer.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignSystem.Spacing.xs) {
                        Text("listen.title")
                            .font(.largeTitle.bold())
                            .foregroundStyle(DesignSystem.Colors.Rescuer.text)
                        Text("listen.unavailable")
                            .foregroundStyle(DesignSystem.Colors.Rescuer.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(DesignSystem.Spacing.screenInset)
                }
            }
        }
    }
}
