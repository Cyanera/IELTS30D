import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class ScoringTests: XCTestCase {
    func testBandRoundingHalfUp() {
        XCTAssertEqual(Band.overall(6, 6, 6, 7), 6.5)       // 6.25
        XCTAssertEqual(Band.overall(7, 7, 7, 6), 7.0)       // 6.75
        XCTAssertEqual(Band.overall(5, 6, 6, 6), 6.0)       // 5.75 → 6.0
        XCTAssertEqual(Band.overall(6.5, 6.5, 6, 6), 6.5)   // 6.25
        XCTAssertEqual(Band.overall(6, 6, 6, 6), 6.0)
        XCTAssertEqual(Band.overall(5.5, 5.5, 5.5, 6.0), 5.5) // 5.625 → 5.5
        XCTAssertNil(Band.overall(6.3, 6, 6, 6))
        XCTAssertNil(Band.overall(9.5, 6, 6, 6))
        XCTAssertNil(Band.overall(-1, 6, 6, 6))
    }

    func testArabicAndEnglishNumbers() {
        XCTAssertEqual(NumberParsing.int("٧"), 7)
        XCTAssertEqual(NumberParsing.int(" 12 "), 12)
        XCTAssertEqual(NumberParsing.int("۱۰"), 10)
        XCTAssertEqual(NumberParsing.double("٦٫٥"), 6.5)
        XCTAssertEqual(NumberParsing.double("6,5"), 6.5)
        XCTAssertEqual(NumberParsing.double("٦.٢٥"), 6.25)
        XCTAssertNil(NumberParsing.int(""))
        XCTAssertNil(NumberParsing.int("abc"))
        XCTAssertEqual(NumberParsing.questionNumbers("3، 7 و٨ 10-12"), [3, 7, 8, 10, 11, 12])
        XCTAssertEqual(NumberParsing.questionNumbers("٣,٣"), [3])
    }

    func testPastedAnswerLines() {
        let lines = NumberParsing.answerLines("1. Tuesday\n٢) 25 pounds\n\n  three  ")
        XCTAssertEqual(lines, ["Tuesday", "25 pounds", "three"])
    }

    func testListeningTotalNeedsFourParts() {
        XCTAssertEqual(Scoring.listeningTotal([9, 8, 5, 7]), 29)
        XCTAssertNil(Scoring.listeningTotal([9, 8, nil, 7]))
        XCTAssertNil(Scoring.listeningTotal([9, 8, 11, 7]))
        XCTAssertEqual(Scoring.listeningTotal([0, 0, 0, 0]), 0)
    }

    func testZeroScoreIsNotEmptyAndSurvivesRoundTrip() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        var a = Attempt(taskID: "d01-t1", day: 1, skill: .L, date: TestSupport.t0, source: "Listening Practice 2")
        a.score = 0; a.total = 10
        XCTAssertTrue(e.saveAttempt(a, &p))
        let data = try Codecs.encoder().encode(p)
        let back = try Codecs.decoder().decode(AppProgress.self, from: data)
        XCTAssertEqual(back.attempts.first?.score, 0)
        XCTAssertNotNil(back.attempts.first?.score)
        var empty = Attempt(taskID: "d01-t1", day: 1, skill: .L, date: TestSupport.t0, source: "x")
        empty.total = 10
        XCTAssertTrue(e.saveAttempt(empty, &p))
        XCTAssertNil(p.attempts.last?.score)
    }

    func testRejectsScoreAboveTotal() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        var a = Attempt(taskID: "d01-t1", day: 1, skill: .L, date: TestSupport.t0, source: "x")
        a.score = 11; a.total = 10
        XCTAssertFalse(e.saveAttempt(a, &p))
        XCTAssertTrue(p.attempts.isEmpty)
    }

    func testFullListeningFromFourPartsAndIncomplete() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        var a = Attempt(taskID: "d02-t1", day: 2, skill: .L, date: TestSupport.t0, source: "IDP")
        a.partScores = [9, 8, 5, 7]; a.total = 40
        XCTAssertTrue(e.saveAttempt(a, &p))
        XCTAssertEqual(p.attempts[0].score, 29)
        XCTAssertTrue(p.attempts[0].isFullMeasurement)
        var b = Attempt(taskID: "d02-t1", day: 2, skill: .L, date: TestSupport.t0, source: "IDP2")
        b.partScores = [9, 8, nil, 7]; b.total = 40
        XCTAssertTrue(e.saveAttempt(b, &p))
        XCTAssertNil(p.attempts[1].score)
        XCTAssertFalse(p.attempts[1].isFullMeasurement)
    }

    func testRetakeAndInterruptedExcludedFromMeasurements() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        for (i, k) in [AttemptKind.firstNew, .retake, .interrupted, .review].enumerated() {
            var a = Attempt(taskID: "d06-t1", day: 6, skill: .L, date: TestSupport.at(Double(i)), source: "s\(i)", kind: k)
            a.score = 20 + i; a.total = 40
            XCTAssertTrue(e.saveAttempt(a, &p))
        }
        let m = Scoring.fullMeasurements(p.attempts, skill: .L)
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m.first?.score, 20)
    }

    func testLRCorrectionUpdatesSameModelAttempt() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        var l = Attempt(taskID: "d06-t1", day: 6, skill: .L, date: TestSupport.t0, source: e.modelName(1))
        l.bookTest = 1; l.score = 20; l.total = 40
        XCTAssertTrue(e.saveAttempt(l, &p))
        var l2 = Attempt(taskID: "d06-t3", day: 6, skill: .L, date: TestSupport.at(60), source: e.modelName(1))
        l2.bookTest = 1; l2.score = 22; l2.total = 40
        XCTAssertTrue(e.saveAttempt(l2, &p))
        XCTAssertEqual(p.attempts.filter { $0.skill == .L && $0.bookTest == 1 }.count, 1)
        XCTAssertEqual(e.modelAttempt(bookTest: 1, skill: .L, p)?.score, 22)
    }

    func testOverallPerModelOnlyWhenFourBands() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        p.modelBands["1"] = ModelBands(L: 6, R: 6, W: 6, S: nil)
        XCTAssertNil(e.overallForModel(1, p))
        p.modelBands["1"]?.S = 7
        XCTAssertEqual(e.overallForModel(1, p), 6.5)
    }

    func testWritingKindsAndWordCount() {
        XCTAssertEqual(WritingKind.of(taskID: "d05-t3").minimumWords, 250)
        XCTAssertEqual(WritingKind.of(taskID: "d09-t3").minimumWords, 150)
        XCTAssertNil(WritingKind.of(taskID: "d01-t5").minimumWords)
        XCTAssertNil(WritingKind.of(taskID: "d07-t2").minimumWords)
        XCTAssertEqual(NumberParsing.wordCount("Hello, world — this is  a test.\nNew line"), 8)
    }

    func testArabicFormat() {
        XCTAssertEqual(ArabicFormat.digitsAr(30), "٣٠")
        XCTAssertEqual(ArabicFormat.minutes(10), "١٠ دقائق")
        XCTAssertEqual(ArabicFormat.minutes(25), "٢٥ دقيقة")
        XCTAssertEqual(ArabicFormat.clock(3725), "1:02:05")
    }
}
