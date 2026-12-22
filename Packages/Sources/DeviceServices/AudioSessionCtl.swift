#if os(iOS)
import AVFoundation
import UIKit
#else
import Foundation
import AVFAudio
#endif
import BeaconKit

/// Tamponlar ana aktörde hazırlanır. Gerçek zamanlı çıkış AVAudioPlayerNode'a aittir.
@MainActor
public final class AudioSessionCtl: ObservableObject {
    public static let shared = AudioSessionCtl()

    @Published public private(set) var isRunning = false
    @Published public private(set) var speakerReady = false
    @Published public private(set) var isInterrupted = false
    @Published public private(set) var didFail = false
    @Published public private(set) var framesPlayed = 0
    @Published public private(set) var nextFrameSeconds = 0
    @Published public private(set) var mutedSeconds = 0
    @Published public private(set) var batteryPercent: Int?
    @Published public private(set) var activePayload: PayloadV1?
    #if os(iOS)
    @Published public private(set) var currentVolume = AVAudioSession.sharedInstance().outputVolume
    private var volumeObserver: NSKeyValueObservation?
    #else
    @Published public private(set) var currentVolume: Float = 1
    #endif

    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?
    private var playback: Task<Void, Never>?
    private var schedule = ScheduleEngine()
    private var lifeSign = LifeSignStore()
    private var spec = SignalSpec.v1
    private var nextFrame = ContinuousClock.now
    private var mutedUntil: ContinuousClock.Instant?

    private init() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        volumeObserver = session.observe(\.outputVolume) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.refreshOutput() }
        }
        NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: session, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshOutput() }
        }

        NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: session, queue: .main
        ) { [weak self] notif in
            guard let info = notif.userInfo,
                  let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let options = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let resume = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            Task { @MainActor [weak self] in
                self?.handleInterruption(type: type, shouldResume: resume)
            }
        }
        #endif
    }

    nonisolated static func canPlayOnSpeaker(volume: Float, onlyBuiltInSpeaker: Bool) -> Bool {
        onlyBuiltInSpeaker && volume > 0 && volume <= 1
    }

    #if os(iOS)
    private func refreshOutput() {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        currentVolume = session.outputVolume
        speakerReady = Self.canPlayOnSpeaker(
            volume: currentVolume,
            onlyBuiltInSpeaker: outputs.count == 1 && outputs.first?.portType == .builtInSpeaker
        )
        if !speakerReady { player?.stop() }
    }

    private func handleInterruption(type: AVAudioSession.InterruptionType, shouldResume: Bool) {
        guard let engine else { return }
        if type == .began {
            guard isRunning else { return stopTest() }
            isInterrupted = true
            player?.stop()
            engine.pause()
        } else if isInterrupted {
            guard shouldResume else { return fail() }
            do {
                try AVAudioSession.sharedInstance().setActive(true)
                try engine.start()
                refreshOutput()
                isInterrupted = false
            } catch {
                fail()
            }
        }
    }
    #endif

    private func prepare() throws {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        #endif
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: spec.sampleRate, channels: 1) else {
            throw PlaybackError.unavailable
        }
        self.engine = engine
        self.player = player
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        try engine.start()
        didFail = false
    }

    public func start(payload: PayloadV1, spec: SignalSpec = .v1) throws {
        guard !isRunning else { return }
        stopTest()
        self.spec = spec
        do {
            try prepare()
            #if os(iOS)
            UIDevice.current.isBatteryMonitoringEnabled = true
            #endif
            schedule = ScheduleEngine()
            lifeSign = LifeSignStore()
            framesPlayed = 0
            activePayload = payload
            try emit()
            isRunning = true
            playback = Task {
                while !Task.isCancelled {
                    let deadline = min(ContinuousClock.now.advanced(by: .seconds(1)), nextFrame)
                    do {
                        if isInterrupted || mutedSeconds > 0 {
                            try await Task.sleep(for: .seconds(1))
                        } else {
                            try await Task.sleep(until: deadline, clock: .continuous)
                        }
                        try Task.checkCancellation()
                        guard !isInterrupted else { continue }
                        guard engine?.isRunning == true else { throw PlaybackError.unavailable }
                        mutedSeconds = mutedUntil.map(secondsUntil) ?? 0
                        guard mutedSeconds == 0 else { continue }
                        nextFrameSeconds = secondsUntil(nextFrame)
                        if nextFrameSeconds == 0 { try emit() }
                    } catch is CancellationError {
                        return
                    } catch {
                        fail()
                        return
                    }
                }
            }
        } catch {
            fail()
            throw error
        }
    }

    private func secondsUntil(_ instant: ContinuousClock.Instant) -> Int {
        let remaining = ContinuousClock.now.duration(to: instant).components
        return max(0, Int(remaining.seconds) + (remaining.attoseconds > 0 ? 1 : 0))
    }

    private func emit() throws {
        guard let current = activePayload else { throw PlaybackError.unavailable }
        #if os(iOS)
        let level = UIDevice.current.batteryLevel
        batteryPercent = (0...1).contains(level) ? Int((level * 100).rounded()) : nil
        #endif
        // v1'de bilinmeyen pil kodu yok. Ölçüm yoksa düşük pil aralığını kullan.
        let percent = batteryPercent ?? 0
        let payload = PayloadV1(
            id: current.id, people: current.people, injured: current.injured,
            lifeAge: lifeSign.currentLifeAge(), battery: min(3, percent / 25), mode: current.mode
        )
        try play(FrameEncoder.encode(payload: payload, spec: spec))
        nextFrame = .now.advanced(by: .seconds(schedule.nextInterval(batteryPercent: Double(percent))))
        nextFrameSeconds = secondsUntil(nextFrame)
        activePayload = payload
        if speakerReady { framesPlayed += 1 }
        BLEAdvertiser.shared.start(payload: payload)
    }

    private func play(_ samples: [Float]) throws {
        #if os(iOS)
        refreshOutput()
        guard speakerReady else {
            // Denemeyi reddet. Canlı oturumda BLE ve sonraki çerçevenin zamanlaması sürer.
            if activePayload == nil { throw PlaybackError.unavailable }
            return
        }
        #endif
        guard let player, engine?.isRunning == true,
              let buffer = AVAudioPCMBuffer(pcmFormat: player.outputFormat(forBus: 0), frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { throw PlaybackError.unavailable }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: source.count) }
        }
        player.scheduleBuffer(buffer)
        if !player.isPlaying { player.play() }
    }

    public func update(people: Int, injured: Bool) {
        guard let current = activePayload else { return }
        activePayload = PayloadV1(
            id: current.id, people: min(7, max(0, people)), injured: injured ? 1 : 0,
            lifeAge: current.lifeAge, battery: current.battery, mode: current.mode
        )
    }

    public func registerTouch() {
        guard isRunning else { return }
        lifeSign.registerTouch()
    }

    public func muteForFiveMinutes() {
        guard isRunning else { return }
        mutedUntil = .now.advanced(by: .seconds(300))
        mutedSeconds = 300
        player?.stop()
    }

    public func unmute() {
        mutedUntil = nil
        mutedSeconds = 0
    }

    public func startTest() throws {
        guard !isRunning else { throw PlaybackError.busy }
        stopTest()
        spec = .v1
        do {
            try prepare()
            // Tek düşen chirp canlı bir işaret olarak çözülemez.
            try play(FrameEncoder.generateDownChirp(spec: spec, gain: spec.amplitude * 0.25))
            playback = Task {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                if !Task.isCancelled { stopTest() }
            }
        } catch {
            fail()
            throw error
        }
    }

    public func stopTest() {
        if !isRunning && engine != nil { stop() }
    }

    private func fail() {
        didFail = true
        stop()
    }

    public func stop() {
        playback?.cancel()
        playback = nil
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        if activePayload != nil {
            BLEAdvertiser.shared.stop()
            #if os(iOS)
            UIDevice.current.isBatteryMonitoringEnabled = false
            #endif
        }
        activePayload = nil
        batteryPercent = nil
        nextFrameSeconds = 0
        unmute()
        isInterrupted = false
        isRunning = false
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private enum PlaybackError: Error { case unavailable, busy }
}
