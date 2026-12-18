import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class VocabTests: XCTestCase {
    static var vocabURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Vocabulary.json")
    }
    static var officialURL: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("tools/vocab_src/official_words.txt")
    }
    func catalog() throws -> VocabCatalog { try VocabCatalog.decode(Data(contentsOf: Self.vocabURL)) }
    func vengine() throws -> VocabEngine { VocabEngine(vocab: try catalog(), engine: try TestSupport.engine()) }

    // MARK: المحتوى

    func testThirtyListsOfTenCompleteWords() throws {
        let c = try catalog()
        XCTAssertEqual(c.days.count, 30)
        XCTAssertEqual(c.allWords.count, 300)
        XCTAssertEqual(Set(c.allWords.map { $0.id }).count, 300)
        XCTAssertEqual(Set(c.allWords.map { $0.en }).count, 300)
        for d in c.days {
            XCTAssertEqual(d.words.count, 10, "day \(d.day)")
            XCTAssertEqual(d.quiz.count, 10, "quiz \(d.day)")
            for w in d.words {
                XCTAssertFalse(w.ar.isEmpty); XCTAssertFalse(w.pos.isEmpty); XCTAssertFalse(w.example.isEmpty)
                XCTAssertFalse(w.exampleAr.isEmpty); XCTAssertGreaterThanOrEqual(w.collocations.count, 3, w.id)
                XCTAssertNotEqual(w.clozeSentence, w.example, "الكلمة غير موجودة في مثالها: \(w.id)")
                XCTAssertTrue(w.clozeSentence.contains("_____"))
            }
        }
    }

    func testWordsMatchTheOfficialListExactly() throws {
        let c = try catalog()
        let text = try String(contentsOf: Self.officialURL, encoding: .utf8)
        var checked = 0
        for line in text.split(separator: "\n") where !line.isEmpty {
            let parts = line.split(separator: ":", maxSplits: 1)
            let day = Int(parts[0])!
            let expected = parts[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            XCTAssertEqual(c.day(day)!.words.map { $0.en }, expected, "day \(day)")
            checked += 1
        }
        XCTAssertEqual(checked, 30)
    }

    func testQuizQuestionsAreWellFormed() throws {
        let c = try catalog()
        var kinds = Set<VocabQuestionKind>()
        for d in c.days {
            XCTAssertEqual(Set(d.quiz.map { $0.wordID }).count, 10)
            for q in d.quiz {
                kinds.insert(q.kind)
                XCTAssertEqual(Set(q.options).count, 4)
                XCTAssertTrue(q.options.contains(q.wordID))
                var rng = SystemRandomNumberGenerator()
                let item = c.item(for: q, using: &rng)
                XCTAssertEqual(item.options.count, 4)
                XCTAssertEqual(Set(item.options.map { $0.text }).count, 4, "خيارات متطابقة النص \(q.id)")
                XCTAssertEqual(item.options.filter { $0.wordID == q.wordID }.count, 1)
            }
        }
        XCTAssertEqual(kinds, [.meaning, .cloze])
    }

    func testOptionOrderIsShuffledAcrossAttempts() throws {
        let c = try catalog()
        let q = c.day(1)!.quiz[0]
        var orders = Set<[String]>()
        for _ in 0..<40 {
            var rng = SystemRandomNumberGenerator()
            orders.insert(c.item(for: q, using: &rng).options.map { $0.wordID })
        }
        XCTAssertGreaterThan(orders.count, 1)
    }

    func testExplanationNamesTheWrongChoice() throws {
        let c = try catalog()
        let q = c.day(2)!.quiz[0]
        let wrong = q.options.first { $0 != q.wordID }!
        let text = c.explanation(for: q, chosen: wrong)
        XCTAssertTrue(text.contains(c.word(q.wordID)!.en))
        XCTAssertTrue(text.contains(c.word(wrong)!.en))
    }

    func testBlankUsesWholeWordsOnly() {
        XCTAssertEqual(VocabText.blank("The access is accessible.", "access"), "The _____ is accessible.")
        XCTAssertEqual(VocabText.blank("Rely on it. We rely on you.", "rely on"), "_____ it. We _____ you.")
    }

    // MARK: لا مساس بالخطة

    func testPlanTotalsUnchanged() throws {
        let plan = try TestSupport.catalog()
        XCTAssertEqual(plan.allTasks.count, 114)
        XCTAssertEqual(plan.allTasks.reduce(0) { $0 + $1.minutes }, 3540)
    }

    // MARK: الاحتفاظ بالتقدم القديم

    func testOldProgressWithoutVocabStillDecodes() throws {
        let e = try TestSupport.engine()
        var p = AppProgress()
        e.start("d01-t1", now: TestSupport.t0, &p)
        e.complete("d01-t1", now: TestSupport.at(5), &p)
        let data = try Codecs.encoder().encode(p)
        var obj = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        XCTAssertNotNil(obj["vocab"]); obj.removeValue(forKey: "vocab")
        let old = try JSONSerialization.data(withJSONObject: obj)
        let back = try Codecs.decoder().decode(AppProgress.self, from: old)
        XCTAssertEqual(back.tasks["d01-t1"]?.status, .done)
        XCTAssertTrue(back.vocab.words.isEmpty)
    }

    func testBackupRoundTripKeepsVocab() throws {
        let v = try vengine()
        var p = AppProgress()
        v.rate("v01-01", .review, now: TestSupport.t0, &p)
        v.setSentence("v01-01", "The curriculum is too heavy.", &p)
        v.toggleFavorite("v01-02", &p)
        let data = try Backup.export(p, now: TestSupport.t0)
        let (back, preview) = try Backup.inspect(data, catalog: try TestSupport.catalog())
        XCTAssertEqual(back.vocab, p.vocab)
        XCTAssertEqual(preview.vocabWordsStudied, 1)
    }

    // MARK: التقييم والتكرار المتباعد

    func testReviewAndNewWordsEnterSRSTomorrow() throws {
        let v = try vengine(); var p = AppProgress()
        v.rate("v01-01", .review, now: TestSupport.t0, &p)
        v.rate("v01-02", .new, now: TestSupport.t0, &p)
        v.rate("v01-03", .know, now: TestSupport.t0, &p)
        XCTAssertEqual(v.dueWords(now: TestSupport.t0, p).count, 0)
        let tomorrow = TestSupport.t0.addingTimeInterval(86_400)
        XCTAssertEqual(Set(v.dueWords(now: tomorrow, p).map { $0.id }), ["v01-01", "v01-02"])
        XCTAssertFalse(v.state("v01-03", p).inReview)
        XCTAssertEqual(v.ratedCount(day: 1, p), 3)
    }

    func testSpacedIntervalsAre1_3_7_14ThenMastered() throws {
        let v = try vengine(); var p = AppProgress()
        var now = TestSupport.t0
        v.rate("v02-01", .review, now: now, &p)
        let expected = [3, 7, 14]
        var due = v.state("v02-01", p).dueDate
        XCTAssertEqual(due, v.dayString(now, plusDays: 1))
        for (i, gap) in [1, 3, 7, 14].enumerated() {
            now = now.addingTimeInterval(Double(gap) * 86_400)
            XCTAssertEqual(v.dueWords(now: now, p).map { $0.id }, ["v02-01"], "step \(i)")
            v.answerReview("v02-01", remembered: true, now: now, &p)
            due = v.state("v02-01", p).dueDate
            if i < 3 { XCTAssertEqual(due, v.dayString(now, plusDays: expected[i])) }
        }
        let s = v.state("v02-01", p)
        XCTAssertTrue(s.mastered); XCTAssertFalse(s.inReview)
        XCTAssertTrue(v.dueWords(now: now.addingTimeInterval(86_400 * 40), p).isEmpty)
    }

    func testForgettingResetsToTomorrow() throws {
        let v = try vengine(); var p = AppProgress()
        var now = TestSupport.t0
        v.rate("v03-01", .review, now: now, &p)
        now = now.addingTimeInterval(86_400)
        v.answerReview("v03-01", remembered: true, now: now, &p)
        now = now.addingTimeInterval(3 * 86_400)
        v.answerReview("v03-01", remembered: false, now: now, &p)
        let s = v.state("v03-01", p)
        XCTAssertEqual(s.stage, 0); XCTAssertEqual(s.dueDate, v.dayString(now, plusDays: 1)); XCTAssertEqual(s.wrongCount, 1)
    }

    func testReviewDoesNotTouchTodaysTenWords() throws {
        let v = try vengine(); var p = AppProgress()
        v.rate("v01-01", .review, now: TestSupport.t0, &p)
        let later = TestSupport.t0.addingTimeInterval(86_400)
        XCTAssertEqual(v.ratedCount(day: 5, p), 0)
        XCTAssertEqual(v.dueWords(now: later, p).map { $0.day }, [1])
    }

    // MARK: الاختبار

    private func answers(_ c: VocabCatalog, day: Int, wrong: Set<Int> = []) -> [String: String] {
        var a: [String: String] = [:]
        for (i, q) in c.day(day)!.quiz.enumerated() {
            a[q.id] = wrong.contains(i) ? q.options.first { $0 != q.wordID }! : q.wordID
        }
        return a
    }

    func testFirstAttemptSavedWrongWordsGoToReviewAndErrorLog() throws {
        let v = try vengine(); var p = AppProgress()
        let c = v.vocab
        for w in c.day(4)!.words { v.rate(w.id, .know, now: TestSupport.t0, &p) }
        XCTAssertTrue(v.isStudied(day: 4, p))
        let a = v.submitQuiz(day: 4, answers: answers(c, day: 4, wrong: [1, 5]), now: TestSupport.t0, &p)!
        XCTAssertEqual(a.score, 8); XCTAssertTrue(a.isFirst)
        XCTAssertEqual(Set(a.wrongWordIDs), [c.day(4)!.quiz[1].wordID, c.day(4)!.quiz[5].wordID])
        for id in a.wrongWordIDs {
            XCTAssertTrue(v.state(id, p).inReview)
            XCTAssertNotNil(p.errors.first { $0.vocabWordID == id && $0.reason == .vocabulary })
        }
        XCTAssertEqual(p.errors.count, 2)
        XCTAssertEqual(p.vocab.days["4"]?.creditedMinutes, 15)
        XCTAssertTrue(v.isCompleted(day: 4, p))
        XCTAssertEqual(v.stats(now: TestSupport.t0, p).mastered, 8)   // المعروفة والصحيحة = متقنة
    }

    func testRetakeKeepsFirstScoreAndAddsNoDuplicates() throws {
        let v = try vengine(); var p = AppProgress()
        let c = v.vocab
        _ = v.submitQuiz(day: 6, answers: answers(c, day: 6, wrong: [0, 1, 2]), now: TestSupport.t0, &p)
        let errorsAfterFirst = p.errors.count
        let retake = v.submitQuiz(day: 6, answers: answers(c, day: 6), now: TestSupport.at(60), &p)!
        XCTAssertFalse(retake.isFirst); XCTAssertEqual(retake.score, 10)
        XCTAssertEqual(v.firstAttempt(day: 6, p)?.score, 7)
        XCTAssertEqual(p.errors.count, errorsAfterFirst)
        XCTAssertEqual(v.attempts(day: 6, p).count, 2)
        XCTAssertEqual(v.stats(now: TestSupport.t0, p).averageQuizPercent, 70)
    }

    func testMasteringAWordResolvesItsErrorEntry() throws {
        let v = try vengine(); var p = AppProgress()
        let c = v.vocab
        _ = v.submitQuiz(day: 7, answers: answers(c, day: 7, wrong: [0]), now: TestSupport.t0, &p)
        let id = c.day(7)!.quiz[0].wordID
        var now = TestSupport.t0
        for gap in [1, 3, 7, 14] { now = now.addingTimeInterval(Double(gap) * 86_400); v.answerReview(id, remembered: true, now: now, &p) }
        XCTAssertEqual(p.errors.first { $0.vocabWordID == id }?.status, .resolved)
    }

    func testVocabErrorsDoNotPolluteDrillSuggestions() throws {
        let v = try vengine(); var p = AppProgress()
        for d in 1...3 { _ = v.submitQuiz(day: d, answers: answers(v.vocab, day: d, wrong: [0, 1, 2, 3]), now: TestSupport.t0, &p) }
        XCTAssertGreaterThan(p.errors.count, 5)
        XCTAssertNil(v.engine.drillSuggestion(p))
    }

    // MARK: الإحصائيات

    func testStats() throws {
        let v = try vengine(); var p = AppProgress()
        XCTAssertEqual(v.stats(now: TestSupport.t0, p), VocabStats())
        for w in v.vocab.day(1)!.words { v.rate(w.id, .know, now: TestSupport.t0, &p) }
        v.rate("v02-01", .review, now: TestSupport.t0, &p)
        v.toggleFavorite("v02-01", &p)
        let s = v.stats(now: TestSupport.t0, p)
        XCTAssertEqual(s.studied, 11); XCTAssertEqual(s.needsReview, 1); XCTAssertEqual(s.favorites, 1)
        XCTAssertEqual(s.total, 300); XCTAssertNil(s.averageQuizPercent)
    }

    // MARK: «صحّح جملي»

    func testCoachRequestHasAllTenWordsAndSentences() throws {
        let c = try catalog()
        let words = c.day(1)!.words
        let text = Coach.vocabCorrectionRequest(day: 1, theme: "التعليم", words: words, sentences: ["v01-01": "My school curriculum is old."])
        for w in words { XCTAssertTrue(text.contains(w.en)) }
        XCTAssertTrue(text.contains("My school curriculum is old."))
        XCTAssertTrue(text.contains("لم أكتب جملة"))
        XCTAssertTrue(text.contains("القواعد")); XCTAssertTrue(text.contains("collocations"))
    }

    func testPersonalPhrasesStayIndependent() throws {
        let v = try vengine(); var p = AppProgress()
        let before = p.phrases
        v.rate("v01-01", .review, now: TestSupport.t0, &p)
        _ = v.submitQuiz(day: 1, answers: answers(v.vocab, day: 1, wrong: [0]), now: TestSupport.t0, &p)
        XCTAssertEqual(p.phrases, before)
    }
}
