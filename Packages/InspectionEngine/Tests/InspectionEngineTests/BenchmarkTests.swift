import Foundation
import Testing
@testable import InspectionEngine

/// Opt-in timing of the engine on an existing `tiffsep` output folder:
/// `LASTRE_BENCH_DIR=/path/to/folder swift test -c release --filter Benchmark`
@Suite("Benchmark", .enabled(if: ProcessInfo.processInfo.environment["LASTRE_BENCH_DIR"] != nil))
struct BenchmarkTests {
    @Test func loadAnalyseAndComposite() throws {
        let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["LASTRE_BENCH_DIR"]!)
        let clock = ContinuousClock()
        var set: PlateSet!
        let load = try clock.measure {
            set = try PlateLoader.loadPlateSet(directory: dir, baseName: "page", dpi: 300, pageIndex: 0)
        }
        let analyse = clock.measure { _ = OverprintAnalyzer.analyze(set) }
        let tile = clock.measure {
            _ = Compositor.render(set, rect: PixelRect(x: 2000, y: 2000, width: 512, height: 512), stride: 1,
                                  options: CompositeOptions(hiddenInks: ["Fustella"], tacLimit: 300))
        }
        let overview = clock.measure {
            _ = Compositor.render(set, rect: PixelRect(x: 0, y: 0, width: set.width, height: set.height), stride: 16)
        }
        print("BENCH \(set.width)x\(set.height) plates=\(set.plates.count) load=\(load) analyse=\(analyse) tile512=\(tile) overview/16=\(overview)")
    }
}
