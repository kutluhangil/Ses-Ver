import SwiftUI
import DesignSystem
import DeviceServices

@main
struct SesVerApp: App {
    @ObservedObject private var audio = AudioSessionCtl.shared
    @State private var selectedTab = 0

    var body: some Scene {
        WindowGroup {
            TabView(selection: $selectedTab) {
                Group {
                    if audio.isRunning {
                        ActiveBeaconView()
                    } else {
                        PreparationView()
                    }
                }
                .tabItem {
                    Label(NSLocalizedString("mode.victim", comment: ""), systemImage: "antenna.radiowaves.left.and.right")
                }
                .tag(0)

                RescuerListenView()
                    .tabItem {
                        Label(NSLocalizedString("mode.rescuer", comment: ""), systemImage: "waveform.badge.magnifyingglass")
                    }
                    .tag(1)
            }
            .preferredColorScheme(.dark)
            .tint(selectedTab == 0 ? DesignSystem.Colors.Victim.signal : DesignSystem.Colors.Rescuer.signal)
        }
    }
}
