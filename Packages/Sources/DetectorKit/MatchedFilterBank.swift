import Foundation
import Accelerate
import BeaconKit

/// vDSP destekli eşlenik filtre bankası (docs/contracts/signal-v1.md §7).
public final class MatchedFilterBank: Sendable {
    public let spec: SignalSpec
    private let inPhase: [Float]
    private let quadrature: [Float]

    public init(spec: SignalSpec = .v1) {
        self.spec = spec
        // vDSP_conv pozitif şablon adımıyla korelasyon yapar.
        inPhase = FrameEncoder.generateUpChirp(spec: spec, gain: 1)
        quadrature = FrameEncoder.generateUpChirp(spec: spec, gain: 1, phase: .pi / 2)
    }

    public func correlatePower(input: [Float]) -> [Float] {
        guard input.count >= spec.nPre else { return [] }
        let count = input.count - spec.nPre + 1
        var i = [Float](repeating: 0, count: count)
        var q = [Float](repeating: 0, count: count)
        vDSP_conv(input, 1, inPhase, 1, &i, 1, vDSP_Length(count), vDSP_Length(spec.nPre))
        vDSP_conv(input, 1, quadrature, 1, &q, 1, vDSP_Length(count), vDSP_Length(spec.nPre))
        return vDSP.add(vDSP.square(i), vDSP.square(q))
    }
}
