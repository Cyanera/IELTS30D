import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class PlanTests: XCTestCase {
    func testDecodesThirtyDaysAnd114UniqueTasks() throws {
        let c = try TestSupport.catalog()
        XCTAssertEqual(c.days.count, 30)
        let ids = c.allTasks.map { $0.id }
        XCTAssertEqual(ids.count, 114)
        XCTAssertEqual(Set(ids).count, 114)
    }

    func testDayDurationsAndTotal() throws {
        let c = try TestSupport.catalog()
        for d in c.days {
            XCTAssertEqual(d.tasks.reduce(0) { $0 + $1.minutes }, d.minutes, "day \(d.day)")
            XCTAssertEqual(d.minutes, d.day == 30 ? 60 : 120, "day \(d.day)")
        }
        XCTAssertEqual(c.days.reduce(0) { $0 + $1.minutes }, 3540)
    }

    func testGroupsAndBookTests() throws {
        let c = try TestSupport.catalog()
        XCTAssertEqual(c.plan.groups.count, 5)
        XCTAssertEqual(c.day(1).week, 1); XCTAssertEqual(c.day(8).week, 2); XCTAssertEqual(c.day(29).week, 5)
        let pairs = [(6, 1), (7, 1), (13, 2), (14, 2), (20, 3), (21, 3), (27, 4), (28, 4)]
        for (d, n) in pairs { XCTAssertEqual(c.day(d).bookTest, n) }
        XCTAssertEqual(c.days.compactMap { $0.bookTest }.count, 8)
    }

    func testFirstTaskOpensListeningPractice2Exactly() throws {
        let c = try TestSupport.catalog()
        let t = c.day(1).tasks[0]
        XCTAssertEqual(t.id, "d01-t1")
        XCTAssertEqual(t.links.first?.label, "Listening Practice 2")
        XCTAssertEqual(t.links.first?.url, "https://www.bestmytest.com/ielts/ielts-listening/1")
        XCTAssertEqual(t.minutes, 10)
        XCTAssertEqual(c.day(1).tasks[1].minutes, 25)
    }

    func testLinkClassification() throws {
        let c = try TestSupport.catalog()
        let t3 = c.task("d01-t3")!
        XCTAssertEqual(LinkClassifier.primary(t3).map { $0.link.label }, ["حجز الدورة الصيفية"])
        XCTAssertEqual(LinkClassifier.alternate(t3).map { $0.link.label }, ["حجز الفندق"])
        let d5 = c.task("d05-t1")!
        XCTAssertEqual(LinkClassifier.classify(d5).first?.role, .lesson)
    }

    func testPlanJSONIsBundledCopyOfSpecBlock() throws {
        let data = try Data(contentsOf: TestSupport.planURL)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        XCTAssertEqual(obj?["id"] as? String, "ahad-ielts-30")
        XCTAssertEqual((obj?["resources"] as? [Any])?.count, 10)
    }
}
