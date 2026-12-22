import Testing
import Foundation
@testable import DetectorKit
@testable import BeaconKit
@testable import LocalizationKit

@Suite("DetectorKit and LocalizationKit Tests")
struct DetectorKitTests {

    @Test("MatchedFilterBank Generates Peaks for Signal")
    func testMatchedFilterBank() {
        let payload = PayloadV1(id: 0x7F2, people: 2, injured: 0, lifeAge: 3, battery: 2, mode: 0)
        let signal = FrameEncoder.encode(payload: payload, spec: .v1)

        let bank = MatchedFilterBank(spec: .v1)
        let power = bank.correlatePower(input: signal)

        #expect(!power.isEmpty)
        let maxPower = power.max() ?? 0
        #expect(maxPower > 10.0) // Eşlenik filtre kazancı ile tepe gücü belirgin
    }

    @Test("CSSDecoder End-to-End Frame Decoding")
    func testCSSDecoderEndToEnd() {
        let payload = PayloadV1(id: 0x5A1, people: 3, injured: 1, lifeAge: 2, battery: 3, mode: 0)
        let signal = FrameEncoder.encode(payload: payload, spec: .v1)

        let decoder = CSSDecoder(spec: .v1)
        let (ok, decodedPayload, shifts) = decoder.decodeSymbols(from: signal, frameStart: 0)

        #expect(ok)
        #expect(shifts == payload.shifts)
        #expect(decodedPayload == payload)
    }

    @Test("BeaconTracker Two-Frame Verification Rule")
    func testBeaconTrackerTwoFrameRule() {
        let tracker = BeaconTracker()
        let payload = PayloadV1(id: 0x3BC, people: 1, injured: 0, lifeAge: 0, battery: 2, mode: 0)

        // 1. Çerçeve: doğrulanmamış
        let start = Date()
        let b1 = tracker.registerFrame(payload: payload, snr: 12.5, at: start)
        #expect(b1.frameCount == 1)
        #expect(!b1.isVerifiedTwoFrames)
        #expect(tracker.verifiedBeacons.isEmpty)
        #expect(tracker.allBeacons.count == 1)

        let repeatFrame = tracker.registerFrame(payload: payload, snr: 18, at: start.addingTimeInterval(8.59))
        #expect(repeatFrame.frameCount == 1)
        #expect(repeatFrame.lastSeen == start)
        #expect(tracker.verifiedBeacons.isEmpty)

        // 2. Çerçeve: doğrulanmış
        let b2 = tracker.registerFrame(payload: payload, snr: 14.0, at: start.addingTimeInterval(10))
        #expect(b2.frameCount == 2)
        #expect(b2.isVerifiedTwoFrames)
        #expect(tracker.verifiedBeacons.count == 1)
        #expect(tracker.verifiedBeacons.first?.id == 0x3BC)
        tracker.expire(at: start.addingTimeInterval(220))
        #expect(tracker.verifiedBeacons.count == 1)
        tracker.expire(at: start.addingTimeInterval(221))
        #expect(tracker.allBeacons.isEmpty)
        tracker.registerFrame(payload: payload, snr: 12, at: start)
        let fresh = tracker.registerFrame(payload: payload, snr: 12, at: start.addingTimeInterval(211))
        #expect(!fresh.isVerifiedTwoFrames)
    }

    @Test("A-B-A is not consecutive, a following A at the minimum interval verifies")
    func consecutiveIDs() {
        let tracker = BeaconTracker()
        let start = Date()
        let a = PayloadV1(id: 1)
        tracker.registerFrame(payload: a, snr: 12, at: start)
        tracker.registerFrame(payload: PayloadV1(id: 2), snr: 15, at: start.addingTimeInterval(5))
        let last = tracker.registerFrame(payload: a, snr: 10, at: start.addingTimeInterval(10))
        #expect(!last.isVerifiedTwoFrames)
        #expect(last.frameCount == 1)
        let verified = tracker.registerFrame(payload: a, snr: 11, at: last.lastSeen.addingTimeInterval(8.6))
        #expect(verified.isVerifiedTwoFrames)
        #expect(tracker.verifiedBeacons.map(\.id) == [1])
    }

    @Test("Reserved IDs, invalid shifts and frame offsets are rejected")
    func invalidFrameInputs() {
        for digit in [0, 15] {
            let reserved = RS16.encode([digit, digit, digit, 0, 0, 0]).map(GrayCode.decode)
            #expect(!FrameDecoder.decode(shifts: reserved).ok)
        }
        for value in [-1, 16, Int.max] {
            var shifts = PayloadV1(id: 1).shifts
            shifts[0] = value
            #expect(!FrameDecoder.decode(shifts: shifts).ok)
        }
        let decoder = CSSDecoder()
        let frame = FrameEncoder.encode(payload: PayloadV1(id: 1), spec: .v1)
        for offset in [-1, 1, Int.max] {
            #expect(!decoder.decodeSymbols(from: frame, frameStart: offset).ok)
        }
    }

    @Test("Python PCM survives arbitrary offset and block boundaries")
    func fragmentedPCM() throws {
        struct Index: Decodable {
            struct Vector: Decodable {
                let f32: String
                let data24_hex: String
            }
            let vectors: [Vector]
        }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../research/signal/vectors/v1").standardizedFileURL
        let index = try JSONDecoder().decode(Index.self, from: Data(contentsOf: folder.appendingPathComponent("index.json")))
        try #require(index.vectors.count == 55)
        for (n, vector) in index.vectors.enumerated() {
            let frame = try Data(contentsOf: folder.appendingPathComponent(vector.f32)).withUnsafeBytes {
                Array($0.bindMemory(to: Float.self))
            }
            var receiver = PCMReceiver()
            let block = [512, 1_024, 2_048, 4_800][n % 4]
            let stream = [Float](repeating: 0, count: (n * 997) % 8_192) + frame + [Float](repeating: 0, count: 4_096)
            var decoded: [Int] = []
            for i in stride(from: 0, to: stream.count, by: block) {
                let results = receiver.append(Array(stream[i..<min(i + block, stream.count)]))
                decoded += results.map(\.payload.packed24)
                #expect(results.allSatisfy { $0.snr.isFinite })
            }
            let expected = try #require(Int(vector.data24_hex.dropFirst(2), radix: 16))
            #expect(decoded == [expected], "Wrong PCM decode: \(vector.f32)")
        }
    }

    @Test("Silence, deterministic noise and discontinuous PCM produce no frames")
    func negativePCM() {
        var receiver = PCMReceiver()
        let silence = [Float](repeating: 0, count: 72_000)
        #expect(receiver.append(silence).isEmpty)
        var seed: UInt32 = 42
        let noise = silence.map { _ -> Float in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Float(seed) / Float(UInt32.max) - 0.5
        }
        #expect(receiver.append(noise).isEmpty)
        let frame = FrameEncoder.encode(payload: PayloadV1(id: 2), spec: .v1)
        #expect(receiver.append(Array(frame.prefix(32_000))).isEmpty)
        #expect(receiver.append([.nan]).isEmpty)
        #expect(receiver.append(Array(frame.dropFirst(32_000)) + silence).isEmpty)
    }

    @Test("SNRFieldMapper IDW Heatmap and Peak Detection")
    func testSNRFieldMapper() {
        let mapper = SNRFieldMapper(cellSize: 0.5)

        // 3 okuma ekle, en güçlüsü (2.0, 3.0) noktasında
        mapper.addReading(position: Point3D(x: 0, y: 0, z: 0), snrDb: 6.0)
        mapper.addReading(position: Point3D(x: 2.0, y: 3.0, z: 0), snrDb: 24.0)
        mapper.addReading(position: Point3D(x: 4.0, y: 0, z: 0), snrDb: 4.0)

        let heatmap = mapper.generateHeatmap()
        #expect(heatmap.count > 10)

        let peak = mapper.estimatedPeak()
        #expect(peak != nil)
        #expect(abs(peak!.x - 2.0) <= 0.5)
        #expect(abs(peak!.y - 3.0) <= 0.5)
    }
}
