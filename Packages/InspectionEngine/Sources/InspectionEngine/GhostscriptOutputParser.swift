import Foundation

/// Parses what Ghostscript's `tiffsep` device produces: the `%%SeparationColor` lines
/// printed with `-dPrintSpotCMYK` and the per-separation file names.
public enum GhostscriptOutputParser {
    /// Ghostscript's `frac_1`: the CMYK values are printed on a 0...32760 scale.
    public static let fracOne = 32760.0

    public struct SeparationColor: Sendable, Hashable {
        public let name: String
        public let cmyk: CMYK
    }

    /// Lines look like: `%%SeparationColor: "PANTONE 185 C" 100% ink = 0 29811 24897 0 CMYK`.
    /// Order of first appearance is preserved; duplicates are dropped.
    public static func separationColors(in output: String) -> [SeparationColor] {
        var result: [SeparationColor] = []
        var seen = Set<String>()
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("%%SeparationColor:"),
                  let firstQuote = line.firstIndex(of: "\""),
                  let lastQuote = line.lastIndex(of: "\""),
                  firstQuote < lastQuote else { continue }
            let name = String(line[line.index(after: firstQuote)..<lastQuote])
            let tail = line[line.index(after: lastQuote)...]
            guard let equals = tail.firstIndex(of: "=") else { continue }
            let numbers = tail[tail.index(after: equals)...]
                .split(separator: " ")
                .compactMap { Double($0) }
            guard numbers.count >= 4, tail.contains("CMYK") else { continue }
            let clamp = { (v: Double) in min(max(v / fracOne, 0), 1) }
            let cmyk = CMYK(c: clamp(numbers[0]), m: clamp(numbers[1]), y: clamp(numbers[2]), k: clamp(numbers[3]))
            if seen.insert(name).inserted {
                result.append(SeparationColor(name: name, cmyk: cmyk))
            }
        }
        return result
    }

    /// `page(Cyan).tif` → `Cyan`; `page(Spot%2FA).tif` → `Spot/A`. Returns nil for the
    /// composite file (`page.tif`) and for unrelated files.
    public static func separationName(fromFileName fileName: String, baseName: String) -> String? {
        let prefix = baseName + "("
        let suffix = ").tif"
        guard fileName.hasPrefix(prefix), fileName.hasSuffix(suffix),
              fileName.count > prefix.count + suffix.count else { return nil }
        let start = fileName.index(fileName.startIndex, offsetBy: prefix.count)
        let end = fileName.index(fileName.endIndex, offsetBy: -suffix.count)
        let encoded = String(fileName[start..<end])
        return encoded.removingPercentEncoding ?? encoded
    }

    /// Builds the ordered ink list: process inks first (C, M, Y, K), then spots in the
    /// order Ghostscript reported them, then any spot file Ghostscript did not describe.
    public static func inks(separationFiles names: [String], colors: [SeparationColor]) -> [Ink] {
        let available = Set(names)
        var inks: [Ink] = Ink.processNames.filter(available.contains).map(Ink.process)
        var placed = Set(inks.map(\.name))
        for color in colors where available.contains(color.name) && !placed.contains(color.name) {
            inks.append(.spot(color.name, alternate: color.cmyk))
            placed.insert(color.name)
        }
        for name in names.sorted() where !placed.contains(name) {
            inks.append(.spot(name, alternate: nil))
            placed.insert(name)
        }
        return inks
    }

    /// First line of Ghostscript's `--version`, e.g. `10.05.1`.
    public static func version(from output: String) -> String? {
        output.split(whereSeparator: \.isNewline).first.map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
