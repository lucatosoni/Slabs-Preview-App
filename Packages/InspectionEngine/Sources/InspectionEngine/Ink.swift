import Foundation

/// CMYK components in 0...1.
public struct CMYK: Sendable, Hashable, Codable {
    public var c, m, y, k: Double

    public init(c: Double, m: Double, y: Double, k: Double) {
        self.c = c; self.m = m; self.y = y; self.k = k
    }

    public var components: [Double] { [c, m, y, k] }
}

/// sRGB components in 0...1.
public struct RGB: Sendable, Hashable, Codable {
    public var r, g, b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = r; self.g = g; self.b = b
    }
}

public enum InkKind: Sendable, Hashable, Codable {
    case process
    case spot
}

/// One printing ink (one plate).
public struct Ink: Sendable, Hashable, Identifiable, Codable {
    public let name: String
    public let kind: InkKind
    /// Alternate CMYK of a spot ink at 100% tint, as resolved by Ghostscript from the PDF.
    public let alternate: CMYK?
    /// Colour used on screen for 100% of this ink.
    public let displayColor: RGB
    /// `true` when no alternate colour was found and a fallback colour is used.
    public let usesFallbackColor: Bool

    public var id: String { name }

    public init(name: String, kind: InkKind, alternate: CMYK?, displayColor: RGB, usesFallbackColor: Bool) {
        self.name = name
        self.kind = kind
        self.alternate = alternate
        self.displayColor = displayColor
        self.usesFallbackColor = usesFallbackColor
    }

    public static let processNames = ["Cyan", "Magenta", "Yellow", "Black"]

    /// Process ink with its conventional screen colour.
    public static func process(_ name: String) -> Ink {
        Ink(name: name, kind: .process, alternate: nil,
            displayColor: InkColorModel.processColor(named: name) ?? InkColorModel.fallbackSpotColor,
            usesFallbackColor: false)
    }

    /// Spot ink. Without an alternate colour a clearly visible fallback is used and flagged.
    public static func spot(_ name: String, alternate: CMYK?) -> Ink {
        if let alternate {
            return Ink(name: name, kind: .spot, alternate: alternate,
                       displayColor: InkColorModel.rgb(for: alternate), usesFallbackColor: false)
        }
        return Ink(name: name, kind: .spot, alternate: nil,
                   displayColor: InkColorModel.fallbackSpotColor, usesFallbackColor: true)
    }
}

/// Simple subtractive screen model: every ink multiplies the paper white by
/// `1 - t * (1 - inkColor)` per RGB channel, where `t` is the tint (0...1).
/// It is an approximation for on-screen inspection, not a colour-managed proof.
public enum InkColorModel {
    public static let cyan = RGB(r: 0.0, g: 0.682, b: 0.937)
    public static let magenta = RGB(r: 0.925, g: 0.0, b: 0.549)
    public static let yellow = RGB(r: 1.0, g: 0.949, b: 0.0)
    public static let black = RGB(r: 0.137, g: 0.122, b: 0.125)
    /// Bright green, unlikely to be mistaken for a real ink.
    public static let fallbackSpotColor = RGB(r: 0.1, g: 0.85, b: 0.25)

    public static func processColor(named name: String) -> RGB? {
        switch name {
        case "Cyan": cyan
        case "Magenta": magenta
        case "Yellow": yellow
        case "Black": black
        default: nil
        }
    }

    /// Multiplies one ink at tint `t` onto `base`.
    @inline(__always)
    public static func apply(_ ink: RGB, tint t: Double, to base: RGB) -> RGB {
        RGB(r: base.r * (1 - t * (1 - ink.r)),
            g: base.g * (1 - t * (1 - ink.g)),
            b: base.b * (1 - t * (1 - ink.b)))
    }

    /// Screen colour of a CMYK mix under the same model.
    public static func rgb(for cmyk: CMYK) -> RGB {
        var color = RGB(r: 1, g: 1, b: 1)
        color = apply(cyan, tint: cmyk.c, to: color)
        color = apply(magenta, tint: cmyk.m, to: color)
        color = apply(yellow, tint: cmyk.y, to: color)
        color = apply(black, tint: cmyk.k, to: color)
        return color
    }
}
