import Foundation

public struct InkValue: Sendable, Hashable, Identifiable {
    public let ink: Ink
    /// Coverage in percent (0...100).
    public let percent: Double
    public var id: String { ink.name }
}

public struct DensitometerReading: Sendable, Hashable {
    public let x: Int
    public let y: Int
    public let values: [InkValue]
    /// Total area coverage: sum of every ink, in percent (can exceed 100).
    public let totalAreaCoverage: Double

    public func percent(of inkName: String) -> Double? {
        values.first { $0.ink.name == inkName }?.percent
    }
}

/// Reads ink percentages at a full-resolution pixel. Always uses level 0 (no averaging).
public enum Densitometer {
    public static func read(_ set: PlateSet, x: Int, y: Int) -> DensitometerReading? {
        guard x >= 0, y >= 0, x < set.width, y < set.height else { return nil }
        var values: [InkValue] = []
        var total = 0.0
        for plate in set.plates {
            let percent = Double(plate.full[x, y]) / 255 * 100
            values.append(InkValue(ink: plate.ink, percent: percent))
            total += percent
        }
        return DensitometerReading(x: x, y: y, values: values, totalAreaCoverage: total)
    }

    /// Rounds a percentage the way it is shown in the UI (whole numbers).
    public static func display(_ percent: Double) -> String {
        "\(Int(percent.rounded()))%"
    }
}
