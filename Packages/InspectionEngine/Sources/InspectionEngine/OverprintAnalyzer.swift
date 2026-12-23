import Foundation

/// How a spot ink interacts with the process inks below it.
public enum OverprintVerdict: String, Sendable, Hashable, Codable {
    /// Process inks are removed under the spot object (a white hole if the spot is hidden).
    case knockout
    /// Process inks continue under the spot object.
    case overprint
    /// Both behaviours were found on the page.
    case mixed
    /// Not enough evidence (e.g. the spot sits on blank paper).
    case undetermined
}

public struct SpotOverprintAnalysis: Sendable, Hashable, Identifiable {
    public let inkName: String
    public let verdict: OverprintVerdict
    /// Edge samples where process ink stops under the spot.
    public let knockoutSamples: Int
    /// Edge samples where process ink continues under the spot.
    public let overprintSamples: Int

    public var id: String { inkName }
}

/// Heuristic overprint/knockout detection from the plates.
///
/// For every spot pixel (≥ 50 %) that has a pixel without spot ink `probeDistance` pixels away,
/// the process coverage (C+M+Y+K) on both sides is compared. Only places where the outside
/// carries at least `minimumOutsideCoverage` of process ink count as evidence:
/// - inside ≈ 0 → knockout evidence;
/// - inside ≥ half of outside → overprint evidence.
/// A verdict needs `minimumSamples` pieces of evidence, `dominance` of which must agree.
public enum OverprintAnalyzer {
    public struct Parameters: Sendable {
        public var probeDistance = 2
        public var spotThreshold: UInt8 = 128
        public var minimumOutsideCoverage = 26      // ≈ 10 % (0…255 per ink, summed)
        public var maximumKnockoutInside = 5        // ≈ 2 %
        public var minimumSamples = 20
        public var dominance = 0.85
        public init() {}
    }

    public static func analyze(_ set: PlateSet, parameters: Parameters = Parameters()) -> [SpotOverprintAnalysis] {
        let process = set.plates.filter { $0.ink.kind == .process && !$0.isEmpty }
        let spots = set.plates.filter { $0.ink.kind == .spot && !$0.isEmpty }
        guard !spots.isEmpty else { return [] }

        let w = set.width, h = set.height
        // Process coverage sum per pixel (0 … 1020).
        var processSum = [UInt16](repeating: 0, count: w * h)
        processSum.withUnsafeMutableBufferPointer { sum in
            for plate in process {
                plate.full.pixels.withUnsafeBufferPointer { src in
                    for i in 0..<(w * h) { sum[i] &+= UInt16(src[i]) }
                }
            }
        }

        let d = parameters.probeDistance
        let offsets = [(d, 0), (-d, 0), (0, d), (0, -d)]
        return spots.map { spot in
            var knockout = 0
            var overprint = 0
            spot.full.pixels.withUnsafeBufferPointer { s in
                processSum.withUnsafeBufferPointer { sum in
                    for y in 0..<h {
                        let row = y * w
                        for x in 0..<w where s[row + x] >= parameters.spotThreshold {
                            for (dx, dy) in offsets {
                                let qx = x + dx, qy = y + dy
                                guard qx >= 0, qy >= 0, qx < w, qy < h else { continue }
                                let q = qy * w + qx
                                guard s[q] == 0 else { continue }
                                let outside = Int(sum[q])
                                guard outside >= parameters.minimumOutsideCoverage else { continue }
                                let inside = Int(sum[row + x])
                                if inside <= parameters.maximumKnockoutInside {
                                    knockout += 1
                                } else if inside * 2 >= outside {
                                    overprint += 1
                                }
                                break
                            }
                        }
                    }
                }
            }
            return SpotOverprintAnalysis(inkName: spot.ink.name,
                                         verdict: verdict(knockout: knockout, overprint: overprint, parameters: parameters),
                                         knockoutSamples: knockout, overprintSamples: overprint)
        }
    }

    static func verdict(knockout: Int, overprint: Int, parameters: Parameters) -> OverprintVerdict {
        let total = knockout + overprint
        guard total >= parameters.minimumSamples else { return .undetermined }
        if Double(knockout) / Double(total) >= parameters.dominance { return .knockout }
        if Double(overprint) / Double(total) >= parameters.dominance { return .overprint }
        return .mixed
    }
}
