import SwiftUI
import DesignSystem
import BeaconKit
import DeviceServices

public struct ActiveBeaconView: View {
    @State private var lastTouchDate: Date?
    @ObservedObject private var audio = AudioSessionCtl.shared

    public init() {}

    private var lastTouch: String {
        guard let lastTouchDate else { return String(localized: "beacon.here.body") }
        return String(format: NSLocalizedString("beacon.here.last", comment: ""), lastTouchDate.formatted(date: .omitted, time: .standard))
    }

    private var statusTitle: LocalizedStringKey {
        if audio.isInterrupted { return "audio.interrupted" }
        return audio.speakerReady ? "beacon.title" : "audio.checkSpeaker"
    }

    public var body: some View {
        ZStack {
            DesignSystem.Colors.Victim.bg.ignoresSafeArea()

            VStack(spacing: DesignSystem.Spacing.xl) {
                // Üst durum çipleri
                HStack {
                    let volPct = Int(audio.currentVolume * 100)
                    StatusChip(
                        icon: "speaker.wave.3.fill",
                        text: String(format: NSLocalizedString("beacon.chip.volume", comment: ""), volPct),
                        isWarning: audio.currentVolume < 0.8
                    )
                    Spacer()
                    if let percent = audio.batteryPercent {
                        StatusChip(icon: "battery.\((percent / 25) * 25)", text: String(format: NSLocalizedString("beacon.chip.battery", comment: ""), percent))
                    }
                }
                .padding(.top, DesignSystem.Spacing.m)

                // Ana başlık ve sayaç
                VStack(spacing: DesignSystem.Spacing.xs) {
                    Text(statusTitle)
                        .font(.largeTitle.bold())
                        .foregroundStyle(DesignSystem.Colors.Victim.signal)
                    if !audio.isInterrupted && audio.speakerReady {
                        Text(String(format: NSLocalizedString("beacon.next", comment: ""), audio.nextFrameSeconds))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(DesignSystem.Colors.Victim.textSecondary)
                    }
                }

                // "Buradayım" butonu
                HereButton(lastTouchDescription: lastTouch) {
                    lastTouchDate = Date()
                    audio.registerTouch()
                }

                // Kişi sayısı ve yaralı seçimi
                VStack(spacing: DesignSystem.Spacing.m) {
                    HStack {
                        Text("beacon.people.title")
                            .font(.headline)
                            .foregroundStyle(DesignSystem.Colors.Victim.text)
                        Spacer()
                        Picker("beacon.people.title", selection: Binding(
                            get: { audio.activePayload?.people ?? 0 },
                            set: { audio.update(people: $0, injured: audio.activePayload?.injured == 1) }
                        )) {
                            Text("beacon.people.unknown").tag(0)
                            ForEach(1...7, id: \.self) { n in
                                Text(n == 7 ? "7+" : "\(n)").tag(n)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(minHeight: DesignSystem.HitTarget.victimMin)
                    }

                    Toggle(isOn: Binding(
                        get: { audio.activePayload?.injured == 1 },
                        set: { audio.update(people: audio.activePayload?.people ?? 0, injured: $0) }
                    )) {
                        Text("beacon.injured")
                            .font(.headline)
                            .foregroundStyle(DesignSystem.Colors.Victim.text)
                    }
                    .tint(DesignSystem.Colors.Victim.stop)
                }
                .padding(DesignSystem.Spacing.l)
                .background(DesignSystem.Colors.Victim.surface)
                .clipShape(RoundedRectangle(cornerRadius: DesignSystem.Radius.card))

                Spacer()

                // Durdurma ve acil arama düğmeleri
                VStack(spacing: DesignSystem.Spacing.m) {
                    HoldToStopButton {
                        audio.stop()
                    }

                    Link(destination: URL(string: "tel://112")!) {
                        HStack {
                            Image(systemName: "phone.fill")
                            Text("beacon.call112")
                        }
                        .font(.footnote)
                        .foregroundStyle(DesignSystem.Colors.Victim.textSecondary)
                    }
                }
            }
            .padding(.horizontal, DesignSystem.Spacing.screenInset)
            .padding(.bottom, DesignSystem.Spacing.l)
        }
    }
}
