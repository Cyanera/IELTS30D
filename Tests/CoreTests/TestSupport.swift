import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

enum TestSupport {
    static var planURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Plan.json")
    }
    static func catalog() throws -> PlanCatalog { try PlanCatalog.decode(Data(contentsOf: planURL)) }
    static func engine() throws -> Engine {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Riyadh")!
        return Engine(catalog: try catalog(), calendar: cal)
    }
    static let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    static func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }
    static func tempDir() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("ielts30-test-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}
