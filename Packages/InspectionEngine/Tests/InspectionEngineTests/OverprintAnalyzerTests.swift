import Testing
@testable import InspectionEngine

/// 40×40 page with 50 % cyan everywhere and a 10×10 spot square in the middle.
private func square(overprint: Bool, background: UInt8 = 128) -> PlateSet {
    let w = 40, h = 40
    var cyan = [UInt8](repeating: background, count: w * h)
    var spot = [UInt8](repeating: 0, count: w * h)
    for y in 15..<25 {
        for x in 15..<25 {
            spot[y * w + x] = 255
            if !overprint { cyan[y * w + x] = 0 }
        }
    }
    return PlateSet(width: w, height: h, dpi: 72, pageIndex: 0, plates: [
        Plate(ink: .process("Cyan"), width: w, height: h, coverage: cyan),
        Plate(ink: .spot("Fustella", alternate: CMYK(c: 0, m: 1, y: 1, k: 0)), width: w, height: h, coverage: spot),
    ])
}

@Suite("Overprint analysis")
struct OverprintAnalyzerTests {
    @Test func detectsKnockout() {
        let result = OverprintAnalyzer.analyze(square(overprint: false))
        #expect(result.count == 1)
        #expect(result[0].verdict == .knockout)
        #expect(result[0].knockoutSamples > 20)
    }

    @Test func detectsOverprint() {
        let result = OverprintAnalyzer.analyze(square(overprint: true))
        #expect(result[0].verdict == .overprint)
        #expect(result[0].overprintSamples > 20)
    }

    @Test func blankPaperIsUndetermined() {
        let result = OverprintAnalyzer.analyze(square(overprint: true, background: 0))
        #expect(result[0].verdict == .undetermined)
    }

    @Test func noSpotsNoAnalysis() {
        let set = PlateSet(width: 2, height: 2, dpi: 72, pageIndex: 0,
                           plates: [Plate(ink: .process("Cyan"), width: 2, height: 2, coverage: [1, 2, 3, 4])])
        #expect(OverprintAnalyzer.analyze(set).isEmpty)
    }

    @Test func hidingKnockedOutSpotLeavesWhiteHole() {
        let knockout = square(overprint: false)
        let overprint = square(overprint: true)
        let center = PixelRect(x: 20, y: 20, width: 1, height: 1)
        let hidden = CompositeOptions(hiddenInks: ["Fustella"])
        let hole = Compositor.render(knockout, rect: center, options: hidden).pixel(x: 0, y: 0)
        let artwork = Compositor.render(overprint, rect: center, options: hidden).pixel(x: 0, y: 0)
        #expect(hole == (255, 255, 255))
        #expect(artwork != (255, 255, 255))
    }
}
