import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class ReviewTests: XCTestCase {
    var e: Engine!
    override func setUpWithError() throws { e = try TestSupport.engine() }

    func err(_ task: String, _ skill: Skill, _ q: String, _ r: ErrorReason, guessed: Bool = false) -> ErrorEntry {
        var x = ErrorEntry(taskID: task, day: 1, skill: skill, date: TestSupport.t0)
        x.questionNumber = q; x.reason = r; x.guessedCorrect = guessed
        return x
    }

    func testRepeatedReasonInTwoDifferentQuestionsSuggestsDrill() {
        var p = AppProgress()
        e.saveError(err("d01-t1", .L, "3", .numbersNames), &p)
        XCTAssertNil(e.drillSuggestion(p))
        e.saveError(err("d01-t1", .L, "3", .numbersNames), &p)      // إعادة حفظ نفس الخطأ
        XCTAssertEqual(p.errors.count, 1)
        XCTAssertNil(e.drillSuggestion(p))
        e.saveError(err("d01-t1", .L, "7", .numbersNames), &p)
        let s = e.drillSuggestion(p)
        XCTAssertEqual(s?.reason, .numbersNames)
        XCTAssertEqual(s?.count, 2)
        XCTAssertEqual(s?.targetDay, 1)                              // أقرب جلسة تدريب عادية
    }

    func testDifferentSkillsDoNotCombine() {
        var p = AppProgress()
        e.saveError(err("d01-t1", .L, "3", .spelling), &p)
        e.saveError(err("d01-t4", .R, "4", .spelling), &p)
        XCTAssertNil(e.drillSuggestion(p))
    }

    func testPriorityMostFrequentThenListening() {
        var p = AppProgress()
        for q in ["1", "2"] { e.saveError(err("d01-t4", .R, q, .paraphrase), &p) }
        for q in ["1", "2"] { e.saveError(err("d01-t1", .L, q, .spelling), &p) }
        XCTAssertEqual(e.drillSuggestion(p)?.skill, .L)             // تعادل → الاستماع
        e.saveError(err("d01-t4", .R, "3", .paraphrase), &p)
        XCTAssertEqual(e.drillSuggestion(p)?.reason, .paraphrase)   // الأكثر تكرارًا
    }

    func testGuessedCorrectAnswersAreNotErrorsButKeepScore() {
        var p = AppProgress()
        e.saveError(err("d01-t1", .L, "1", .noEvidence, guessed: true), &p)
        e.saveError(err("d01-t1", .L, "2", .noEvidence, guessed: true), &p)
        XCTAssertNil(e.drillSuggestion(p))
        XCTAssertEqual(p.errors.count, 2)
        XCTAssertTrue(e.topReasons(p).isEmpty)
    }

    func testTreatedSchedulesRetestAfterTwoSessionsAndBacklogPast30() {
        var p = AppProgress()
        e.saveError(err("d03-t1", .L, "1", .distractor), &p)
        e.saveError(err("d03-t1", .L, "2", .distractor), &p)
        e.markTreated(skill: .L, reason: .distractor, day: 4, now: TestSupport.t0, &p)
        XCTAssertEqual(p.errors.map { $0.retestDay }, [6, 6])
        XCTAssertNil(e.drillSuggestion(p))                          // بعد المعالجة لا يعاد اقتراحه
        XCTAssertTrue(e.dueRetests(day: 5, p).isEmpty)
        XCTAssertTrue(e.dueRetests(day: 6, p).isEmpty)              // يوم قياس: لا نقطع الاختبار
        XCTAssertEqual(e.dueRetests(day: 8, p).count, 2)
        var q = AppProgress()
        e.saveError(err("d29-t1", .L, "1", .spelling), &q)
        e.saveError(err("d29-t1", .L, "2", .spelling), &q)
        e.markTreated(skill: .L, reason: .spelling, day: 29, now: TestSupport.t0, &q)
        XCTAssertTrue(q.errors.allSatisfy { $0.status == .backlog })
    }

    func testPhraseReviewPlusOneAndPlusThree() {
        var p = AppProgress()
        let ph = Phrase(text: "get the hang of", meaning: "يعتاد", example: "I got the hang of it.", day: 3, taskID: "d03-t1", date: TestSupport.t0)
        XCTAssertTrue(e.addPhrase(ph, &p))
        XCTAssertTrue(e.duePhrases(day: 3, p).isEmpty)
        XCTAssertEqual(e.duePhrases(day: 4, p).first?.step, 1)
        e.confirmPhrase(ph.id, step: 1, &p)
        XCTAssertTrue(e.duePhrases(day: 5, p).isEmpty)
        XCTAssertEqual(e.phraseDueDay(ph, step: 3), 8)              // 3+3=6 يوم قياس، 7 قياس، فـ 8
        XCTAssertTrue(e.duePhrases(day: 7, p).isEmpty)
        XCTAssertEqual(e.duePhrases(day: 8, p).first?.step, 3)
        XCTAssertEqual(e.duePhrases(day: 12, p).first?.step, 3)     // تبقى ظاهرة حتى التأكيد
        e.confirmPhrase(ph.id, step: 3, &p)
        XCTAssertTrue(e.duePhrases(day: 12, p).isEmpty)
    }

    func testPhraseDueOnTestDayMovesAfter() {
        var p = AppProgress()
        let ph = Phrase(text: "x", meaning: "", example: "", day: 5, date: TestSupport.t0)
        e.addPhrase(ph, &p)
        XCTAssertEqual(e.phraseDueDay(ph, step: 1), 8)              // 6 و7 اختبار
        XCTAssertTrue(e.duePhrases(day: 6, p).isEmpty)
        XCTAssertEqual(e.duePhrases(day: 8, p).count, 1)
    }

    func testMaxThreePhrasesPerDay() {
        var p = AppProgress()
        for i in 0..<4 {
            let ok = e.addPhrase(Phrase(text: "p\(i)", meaning: "", example: "", day: 2, date: TestSupport.t0), &p)
            XCTAssertEqual(ok, i < 3)
        }
        XCTAssertEqual(p.phrases.count, 3)
    }

    func testTopTwoReasonsForHeader() {
        var p = AppProgress()
        for (i, r) in [ErrorReason.spelling, .spelling, .spelling, .grammar, .grammar, .vocabulary].enumerated() {
            e.saveError(err("d01-t1", .L, "\(i + 1)", r), &p)
        }
        XCTAssertEqual(e.topReasons(p).map { $0.reason }, [.spelling, .grammar])
    }
}
