import Foundation
import Accelerate
import BeaconKit

public struct TrackedBeacon: Sendable, Identifiable {
    public let id: Int
    public let firstSeen: Date
    public let lastSeen: Date
    public let lastSNR: Float
    public let payload: PayloadV1
    public let frameCount: Int
    public let isVerifiedTwoFrames: Bool

    public init(
        id: Int,
        firstSeen: Date,
        lastSeen: Date,
        lastSNR: Float,
        payload: PayloadV1,
        frameCount: Int,
        isVerifiedTwoFrames: Bool
    ) {
        self.id = id
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.lastSNR = lastSNR
        self.payload = payload
        self.frameCount = frameCount
        self.isVerifiedTwoFrames = isVerifiedTwoFrames
    }
}

/// Çoklu işaret takipçisi ve iki çerçeve doğrulama yöneticisi (BLUEPRINT §3.4.1).
public final class BeaconTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var tracked: [Int: TrackedBeacon] = [:]

    private var previousID: Int?

    // En uzun canlı aralık 90 × 2 × 1,15 = 207 sn.
    private static let expiry: TimeInterval = 210

    public init() {}

    public func expire(at date: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        tracked = tracked.filter { date.timeIntervalSince($0.value.lastSeen) <= Self.expiry }
    }

    /// Yeni çözülen bir çerçeveyi kaydeder ve iki çerçeve kuralını denetler.
    @discardableResult
    public func registerFrame(payload: PayloadV1, snr: Float, at date: Date = Date()) -> TrackedBeacon {
        lock.lock()
        defer { lock.unlock() }

        let existing = tracked[payload.id]
        if let existing, date < existing.lastSeen.addingTimeInterval(8.6) { return existing }
        let recent = existing.flatMap { date.timeIntervalSince($0.lastSeen) <= Self.expiry ? $0 : nil }
        let verified = recent != nil && (previousID == payload.id || recent?.isVerifiedTwoFrames == true)
        let result = TrackedBeacon(
            id: payload.id,
            firstSeen: verified ? recent?.firstSeen ?? date : date,
            lastSeen: date,
            lastSNR: snr,
            payload: payload,
            frameCount: verified ? (recent?.frameCount ?? 0) + 1 : 1,
            isVerifiedTwoFrames: verified
        )
        previousID = payload.id
        tracked[payload.id] = result
        return result
    }

    public var allBeacons: [TrackedBeacon] {
        lock.lock()
        defer { lock.unlock() }
        return Array(tracked.values).sorted(by: { $0.lastSeen > $1.lastSeen })
    }

    public var verifiedBeacons: [TrackedBeacon] {
        lock.lock()
        defer { lock.unlock() }
        return tracked.values.filter { $0.isVerifiedTwoFrames }.sorted(by: { $0.lastSNR > $1.lastSNR })
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        tracked.removeAll()
        previousID = nil
    }
}

public enum FrameDecoder: Sendable {
    /// 10 sembollük CSS çıktısını ve RS(10,6) GF(16) kodunu çözer.
    public static func decode(shifts: [Int], tMax: Int = 1) -> (ok: Bool, payload: PayloadV1?) {
        guard shifts.count == RS16.n, shifts.allSatisfy({ (0..<16).contains($0) }), (0...1).contains(tMax) else { return (false, nil) }
        let nibbles = shifts.map { GrayCode.encode($0) }
        let (ok, corrected, _) = RS16.decode(nibbles, tMax: tMax)
        guard ok else { return (false, nil) }
        let id = (corrected[0] << 8) | (corrected[1] << 4) | corrected[2]
        guard (1..<0xFFF).contains(id) else { return (false, nil) }
        let payload = PayloadV1.fromNibbles(corrected)
        return (true, payload)
    }
}
