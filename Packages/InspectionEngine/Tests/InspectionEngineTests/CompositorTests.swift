import Testing
@testable import InspectionEngine

/// Synthetic plate sets: a 4×1 strip where every column has a known ink mix.
private func makeSet(_ coverage: [String: [UInt8]], width: Int, height: Int = 1,
                     spots: [String: CMYK] = [:]) -> PlateSet {
    let order = Ink.processNames + spots.keys.sorted()
    let plates = order.compactMap { name -> Plate? in
        guard let pixels = coverage[name] else { return nil }
        let ink: Ink = Ink.processNames.contains(name) ? .process(name) : .spot(name, alternate: spots[name])
        return Plate(ink: ink, width: width, height: height, coverage: pixels)
    }
    return PlateSet(width: width, height: height, dpi: 72, pageIndex: 0, plates: plates)
}

@Suite("Plate composition")
struct CompositorTests {
    @Test func emptyPlatesGivePaperWhite() {
        let set = makeSet(["Cyan": [0, 0]], width: 2)
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 2, height: 1))
        #expect(out.pixel(x: 0, y: 0) == (255, 255, 255))
    }

    @Test func fullCyanMatchesProcessColour() {
        let set = makeSet(["Cyan": [255]], width: 1)
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 1, height: 1))
        let c = InkColorModel.cyan
        #expect(out.pixel(x: 0, y: 0) == (UInt8(c.r * 255 + 0.5), UInt8(c.g * 255 + 0.5), UInt8(c.b * 255 + 0.5)))
    }

    @Test func hidingAPlateRemovesItsInk() {
        let set = makeSet(["Cyan": [255], "Magenta": [255]], width: 1)
        let both = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 1, height: 1))
        let magentaOnly = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 1, height: 1),
                                            options: CompositeOptions(hiddenInks: ["Cyan"]))
        let onlyMagentaSet = makeSet(["Magenta": [255]], width: 1)
        let reference = Compositor.render(onlyMagentaSet, rect: PixelRect(x: 0, y: 0, width: 1, height: 1))
        #expect(both.pixel(x: 0, y: 0) != magentaOnly.pixel(x: 0, y: 0))
        #expect(magentaOnly.pixel(x: 0, y: 0) == reference.pixel(x: 0, y: 0))
    }

    @Test func spotUsesAlternateColour() {
        let red = CMYK(c: 0, m: 1, y: 1, k: 0)
        let set = makeSet(["Fustella": [255]], width: 1, spots: ["Fustella": red])
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 1, height: 1))
        let expected = InkColorModel.rgb(for: red)
        let px = out.pixel(x: 0, y: 0)
        #expect(px.r == UInt8(expected.r * 255 + 0.5))
        #expect(px.g == UInt8(expected.g * 255 + 0.5))
        #expect(px.b == UInt8(expected.b * 255 + 0.5))
        #expect(px.r > 200 && px.g < 30)   // reads as red
    }

    @Test func halfTintIsBetweenPaperAndFullInk() {
        let set = makeSet(["Black": [0, 128, 255]], width: 3)
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 3, height: 1))
        #expect(out.pixel(x: 0, y: 0).r > out.pixel(x: 1, y: 0).r)
        #expect(out.pixel(x: 1, y: 0).r > out.pixel(x: 2, y: 0).r)
    }

    @Test func strideOneIsPixelExact() {
        let pixels: [UInt8] = (0..<64).map { UInt8($0 * 4) }
        let set = makeSet(["Black": pixels], width: 8, height: 8)
        let full = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 8, height: 8))
        #expect(full.width == 8 && full.height == 8)
        let sub = Compositor.render(set, rect: PixelRect(x: 3, y: 5, width: 2, height: 2))
        #expect(sub.pixel(x: 0, y: 0) == full.pixel(x: 3, y: 5))
        #expect(sub.pixel(x: 1, y: 1) == full.pixel(x: 4, y: 6))
    }

    @Test func zoomedOutKeepsThinLinesVisible() {
        // 1-pixel black line in a 1024×1024 plate, displayed at 1/8 scale.
        let size = 1024
        var pixels = [UInt8](repeating: 0, count: size * size)
        for y in 0..<size { pixels[y * size + 101] = 255 }
        let set = makeSet(["Black": pixels], width: size, height: size)
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: size, height: size), stride: 8)
        #expect(out.width == 128)
        // Column 101/8 = 12 averages the line: darker than paper, lighter than full black.
        let lineValue = out.pixel(x: 12, y: 40).r
        #expect(lineValue < 255)
        #expect(out.pixel(x: 40, y: 40).r == 255)
    }

    @Test func highlightsAreasAboveTACLimit() {
        // Column 0: 400 % (C+M+Y+K = 100 % each). Column 1: 200 %.
        let set = makeSet(["Cyan": [255, 255], "Magenta": [255, 255], "Yellow": [255, 0], "Black": [255, 0]], width: 2)
        let options = CompositeOptions(tacLimit: 300)
        let out = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 2, height: 1), options: options)
        let plain = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 2, height: 1))
        #expect(out.pixel(x: 0, y: 0) != plain.pixel(x: 0, y: 0))
        #expect(out.pixel(x: 1, y: 0) == plain.pixel(x: 1, y: 0))
    }

    @Test func makesCGImage() {
        let set = makeSet(["Cyan": [255, 0, 0, 255]], width: 2, height: 2)
        let buffer = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: 2, height: 2))
        let image = Compositor.makeImage(buffer)
        #expect(image?.width == 2)
        #expect(image?.height == 2)
    }
}

@Suite("Densitometer")
struct DensitometerTests {
    @Test func readsPercentagesAndTAC() {
        let set = makeSet(["Cyan": [255, 0], "Magenta": [128, 0], "Yellow": [0, 0], "Black": [51, 255],
                           "Fustella": [255, 0]],
                          width: 2, spots: ["Fustella": CMYK(c: 0, m: 1, y: 1, k: 0)])
        let reading = try! #require(Densitometer.read(set, x: 0, y: 0))
        #expect(reading.percent(of: "Cyan") == 100)
        #expect(abs(reading.percent(of: "Magenta")! - 50.2) < 0.1)
        #expect(reading.percent(of: "Yellow") == 0)
        #expect(reading.percent(of: "Black") == 20)
        #expect(reading.percent(of: "Fustella") == 100)
        #expect(abs(reading.totalAreaCoverage - 270.2) < 0.1)
        #expect(Densitometer.display(reading.percent(of: "Magenta")!) == "50%")

        let other = try! #require(Densitometer.read(set, x: 1, y: 0))
        #expect(other.totalAreaCoverage == 100)
    }

    @Test func outsideThePageReturnsNil() {
        let set = makeSet(["Cyan": [0]], width: 1)
        #expect(Densitometer.read(set, x: 1, y: 0) == nil)
        #expect(Densitometer.read(set, x: 0, y: -1) == nil)
    }
}

@Suite("Plate pyramid")
struct PlateTests {
    @Test func buildsHalvingLevels() {
        let plate = Plate(ink: .process("Black"), width: 1000, height: 600,
                          coverage: [UInt8](repeating: 255, count: 600_000), minimumLevelSize: 256)
        #expect(plate.levels.map(\.width) == [1000, 500, 250])
        #expect(plate.levels.map(\.height) == [600, 300, 150])
        #expect(plate.levels.last!.pixels.allSatisfy { $0 == 255 })
        #expect(plate.level(forStride: 1).scale == 1)
        #expect(plate.level(forStride: 3).scale == 2)
        #expect(plate.level(forStride: 64).scale == 4)
        #expect(plate.coveredFraction == 1)
    }
}
