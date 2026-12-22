import Foundation
import Accelerate
import BeaconKit

public struct DetectionCandidate: Sendable {
    public let sampleIndex: Int
    public let metricC: Float
    public let peakValues: [Float]
    public let snrEstimateDb: Float
}

/// Uyarlamalı gürültü tabanı (CFAR) ve 3 tepe birleştirme detektörü (BLUEPRINT §3.4.1).
public final class CFARDetector: Sendable {
    public let spec: SignalSpec
    public let etaC: Float
    public let guardSamples: Int
    public let windowSamples: Int

    public init(spec: SignalSpec = .v1, etaC: Float = 32.0, guardSamples: Int = 64, windowSamples: Int = 512) {
        self.spec = spec
        self.etaC = etaC
        self.guardSamples = guardSamples
        self.windowSamples = windowSamples
    }

    /// Normalize güç eğrisinden 3 tepe birleştirilmiş tepe adaylarını döner.
    public func detect(power: [Float], startLimit: Int = .max) -> [DetectionCandidate] {
        let spacing = spec.nPre + spec.nGap
        let count = min(startLimit, power.count - 2 * spacing)
        guard count > 0, windowSamples >= 2, windowSamples <= power.count, (0..<power.count).contains(guardSamples) else { return [] }

        // Gürültü tabanına kendi tepesini katma. Kenarlarda yalnız mevcut örnekleri say.
        var sums = [Double](repeating: 0, count: power.count + 1)
        for i in power.indices {
            sums[i + 1] = sums[i] + Double(power[i])
        }
        func normalized(_ index: Int) -> Float {
            let left = max(0, index - guardSamples)
            let right = min(power.count, index + guardSamples + 1)
            let start = max(0, left - windowSamples / 2)
            let end = min(power.count, right + windowSamples / 2)
            let length = left - start + end - right
            guard length > 0 else { return 0 }
            let sum = (sums[left] - sums[start]) + (sums[end] - sums[right])
            return power[index] / Float(max(1e-12, sum / Double(length)))
        }

        var candidates: [DetectionCandidate] = []
        for i in 0..<count {
            let p1 = normalized(i)
            guard p1 >= 2 else { continue }
            let p2 = normalized(i + spacing)
            let p3 = normalized(i + 2 * spacing)
            let score = p1 + p2 + p3
            guard p2 >= 2, p3 >= 2, score.isFinite, score >= etaC else { continue }
            // İlk eşik geçişi yerine aynı lobun en büyük değerini kullan.
            if let last = candidates.last, i - last.sampleIndex < spacing / 2 {
                guard score > last.metricC else { continue }
                candidates.removeLast()
            }
            candidates.append(DetectionCandidate(
                sampleIndex: i, metricC: score, peakValues: [p1, p2, p3],
                snrEstimateDb: 10 * log10(score / 3)
            ))
        }
        return candidates
    }
}
