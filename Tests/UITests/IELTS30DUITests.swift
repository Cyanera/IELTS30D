import XCTest

/// اختبارات واجهة أساسية. تُشغَّل من Xcode (⌘U). كل تشغيل يبدأ ببيانات فارغة عبر -uitest-fresh.
final class IELTS30DUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-uitest-fresh"]
        app.launch()
    }

    private func has(_ text: String, in query: XCUIElementQuery) -> Bool {
        query.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 5)
    }

    func testFirstOpenShowsSessionOneAndFirstTaskWithListeningPractice2() {
        XCTAssertTrue(has("الجلسة ١ من ٣٠", in: app.staticTexts))
        XCTAssertTrue(has("التقاط بيانات الحجز", in: app.staticTexts))
        XCTAssertTrue(has("Listening Practice 2", in: app.staticTexts))
        XCTAssertTrue(app.buttons["ابدئي"].exists)
    }

    func testHalfHourModeDoesNotCloseDayOne() {
        app.buttons["معي ٣٠ دقيقة"].tap()
        app.buttons["سجّلي الدقائق"].tap()
        XCTAssertTrue(has("الجلسة ١ من ٣٠", in: app.staticTexts))
        XCTAssertTrue(has("فحص التخمينات", in: app.staticTexts))
        XCTAssertFalse(app.buttons["أنهي الجلسة ١"].exists)
    }

    func testCoachTextCarriesRealPositionAndNoPrivateNote() {
        app.buttons["ابدئي"].tap()
        app.buttons["ملاحظة سريعة"].tap()
        let editor = app.textViews.firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        editor.typeText("secretnote")
        app.buttons["تم"].tap()
        app.buttons["انسخي للمدرّب"].tap()
        let preview = app.textViews.firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let value = (preview.value as? String) ?? ""
        XCTAssertTrue(value.contains("الجلسة 1/30"))
        XCTAssertTrue(value.contains("التقاط بيانات الحجز"))
        XCTAssertFalse(value.contains("secretnote"))
    }
}
