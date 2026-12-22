import BeaconKit

/// 48 kHz mono PCM. Yalnız seri DSP işçisinde çağrılır. Kesintide yeni bir alıcı oluşturulur.
public struct PCMReceiver: Sendable {
    private let filter = MatchedFilterBank()
    private let detector = CFARDetector()
    private let decoder = CSSDecoder()
    private var pending: [Float] = []
    private var power: [Float] = []

    public init() {}

    public mutating func append(_ samples: [Float]) -> [(payload: PayloadV1, snr: Float)] {
        guard !samples.isEmpty else { return [] }
        guard samples.allSatisfy(\.isFinite) else {
            pending.removeAll()
            power.removeAll()
            return []
        }
        let spec = filter.spec
        pending.append(contentsOf: samples)
        let starts = pending.count - spec.frameLen + 1
        guard starts > 0 else { return [] }

        // Üçüncü tepenin sağındaki CFAR penceresi için yeterli güç örneğini tut.
        let searchEnd = starts + detector.guardSamples
        let required = searchEnd + spec.upStarts.2 + detector.guardSamples + detector.windowSamples / 2
        power += filter.correlatePower(input: Array(pending[power.count..<(required + spec.nPre - 1)]))
        let candidates = detector.detect(power: power, startLimit: searchEnd)
        var decoded: [(payload: PayloadV1, snr: Float)] = []
        var consumed = starts
        var nextStart = 0
        for candidate in candidates where candidate.sampleIndex >= nextStart && candidate.sampleIndex < starts {
            let result = decoder.decodeSymbols(from: pending, frameStart: candidate.sampleIndex)
            guard let payload = result.payload else { continue }
            decoded.append((payload, candidate.snrEstimateDb))
            nextStart = candidate.sampleIndex + spec.frameLen
            consumed = max(consumed, nextStart)
        }
        pending.removeFirst(consumed)
        power.removeFirst(min(consumed, power.count))
        return decoded
    }
}
