import Testing
@testable import InspectionEngine

@Suite("Ghostscript output parsing")
struct ParserTests {
    @Test func parsesSeparationColorLines() {
        let output = """
        Page 1
        %%SeparationColor: "PANTONE 185 C" 100% ink = 0 29811 24897 0 CMYK
        %%SeparationColor: "Vernice" 100% ink = 6552 0 0 0 CMYK
        %%SeparationColor: "Vernice" 100% ink = 6552 0 0 0 CMYK
        garbage line
        """
        let colors = GhostscriptOutputParser.separationColors(in: output)
        #expect(colors.map(\.name) == ["PANTONE 185 C", "Vernice"])
        let pantone = colors[0].cmyk
        #expect(pantone.c == 0)
        #expect(abs(pantone.m - 0.91) < 0.001)
        #expect(abs(pantone.y - 0.76) < 0.001)
        #expect(pantone.k == 0)
        #expect(abs(colors[1].cmyk.c - 0.2) < 0.001)
    }

    @Test func parsesNamesWithQuotesAndSymbols() {
        let colors = GhostscriptOutputParser.separationColors(in: #"%%SeparationColor: "Spot/A:1 *?" 100% ink = 0 32760 0 0 CMYK"#)
        #expect(colors.first?.name == "Spot/A:1 *?")
        #expect(colors.first?.cmyk == CMYK(c: 0, m: 1, y: 0, k: 0))
    }

    @Test func decodesSeparationFileNames() {
        #expect(GhostscriptOutputParser.separationName(fromFileName: "page(Cyan).tif", baseName: "page") == "Cyan")
        #expect(GhostscriptOutputParser.separationName(fromFileName: "page(PANTONE 185 C).tif", baseName: "page") == "PANTONE 185 C")
        #expect(GhostscriptOutputParser.separationName(fromFileName: "page(Spot%2FA%3A1 *?).tif", baseName: "page") == "Spot/A:1 *?")
        #expect(GhostscriptOutputParser.separationName(fromFileName: "page.tif", baseName: "page") == nil)
        #expect(GhostscriptOutputParser.separationName(fromFileName: "gs-output.txt", baseName: "page") == nil)
    }

    @Test func ordersProcessInksFirstAndFlagsMissingAlternates() {
        let colors = [GhostscriptOutputParser.SeparationColor(name: "Fustella", cmyk: CMYK(c: 0, m: 1, y: 1, k: 0))]
        let inks = GhostscriptOutputParser.inks(
            separationFiles: ["Fustella", "Black", "Mystery", "Cyan", "Yellow", "Magenta"],
            colors: colors)
        #expect(inks.map(\.name) == ["Cyan", "Magenta", "Yellow", "Black", "Fustella", "Mystery"])
        #expect(inks[4].kind == .spot)
        #expect(inks[4].alternate == CMYK(c: 0, m: 1, y: 1, k: 0))
        #expect(!inks[4].usesFallbackColor)
        #expect(inks[5].usesFallbackColor)
        #expect(inks[5].displayColor == InkColorModel.fallbackSpotColor)
    }

    @Test func buildsTiffsepArguments() {
        let request = RenderRequest(pdfURL: URL(fileURLWithPath: "/tmp/a b.pdf"), pageIndex: 2, dpi: 300)
        let args = GhostscriptArguments.tiffsep(for: request, outputDirectory: URL(fileURLWithPath: "/tmp/out"))
        #expect(args.contains("-sDEVICE=tiffsep"))
        #expect(args.contains("-r300"))
        #expect(args.contains("-dFirstPage=3"))
        #expect(args.contains("-dLastPage=3"))
        #expect(args.contains("-dOverprint=/simulate"))
        #expect(args.contains("-dPrintSpotCMYK"))
        #expect(args.last == "/tmp/a b.pdf")
    }

    @Test func prefersCustomGhostscriptPath() {
        let paths = GhostscriptLocator.candidates(customPath: "/custom/gs")
        #expect(paths == ["/custom/gs", "/opt/homebrew/bin/gs", "/usr/local/bin/gs"])
        #expect(GhostscriptLocator.candidates(customPath: "  ") == GhostscriptLocator.defaultPaths)
    }
}

import Foundation
