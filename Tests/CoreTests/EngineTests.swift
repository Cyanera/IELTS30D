import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class EngineTests: XCTestCase {
    var e: Engine!
    override func setUpWithError() throws { e = try TestSupport.engine() }

    func testFirstOpenShowsSession1AndFirstTaskWithoutDate() {
        let p = AppProgress()
        XCTAssertEqual(e.currentSessionDay(p), 1)
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t1")
        XCTAssertNil(p.startedAt)
        XCTAssertTrue(p.attempts.isEmpty && p.errors.isEmpty)
        XCTAssertEqual(e.remainingMinutes(day: 1, p), 120)
    }

    func testStartSetsDateOnlyOnPress() {
        var p = AppProgress()
        e.start("d01-t1", now: TestSupport.t0, &p)
        XCTAssertEqual(p.startedAt, TestSupport.t0)
        XCTAssertEqual(p.sessionStarted["1"], TestSupport.t0)
        XCTAssertEqual(e.record("d01-t1", p).status, .inProgress)
    }

    func testResumeOrderInProgressThenFirstIncompleteThenDeferred() {
        var p = AppProgress()
        e.start("d01-t1", now: TestSupport.at(0), &p)
        e.complete("d01-t1", now: TestSupport.at(10), &p)
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t2")
        e.start("d01-t4", now: TestSupport.at(20), &p)           // جارية
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t4")
        e.deferTask("d01-t4", now: TestSupport.at(21), &p)
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t2")     // المؤجل يُتخطى
        for id in ["d01-t2", "d01-t3", "d01-t5", "d01-t6"] { e.complete(id, now: TestSupport.at(30), &p) }
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t4")     // المؤجل يظهر في الختام
        XCTAssertFalse(e.canFinishSession(day: 1, p))
    }

    func testCompletingAllDoesNotAutoAdvance() {
        var p = AppProgress()
        for t in e.tasks(day: 1, p) { e.complete(t.id, now: TestSupport.t0, &p) }
        XCTAssertTrue(e.canFinishSession(day: 1, p))
        XCTAssertEqual(e.currentSessionDay(p), 1)
        e.finishSession(day: 1, now: TestSupport.at(5), &p)
        XCTAssertEqual(e.currentSessionDay(p), 2)
    }

    func testViewingOtherSessionDoesNotChangeResume() {
        var p = AppProgress()
        e.start("d01-t1", now: TestSupport.t0, &p)
        // قراءة جلسة 5 لا تغيّر شيئًا في الحالة
        _ = e.tasks(day: 5, p); _ = e.resumeTask(day: 5, p)
        XCTAssertEqual(e.currentSessionDay(p), 1)
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t1")
    }

    func testUndoCompleteKeepsNotesAttemptsAndDraft() {
        var p = AppProgress()
        var d = TaskDraft(); d.scratch = "ملاحظتي"; p.drafts["d01-t2"] = d
        var a = Attempt(taskID: "d01-t1", day: 1, skill: .L, date: TestSupport.t0, source: "LP2")
        a.score = 0; a.total = 10
        e.saveAttempt(a, &p)
        _ = e.addNote(text: "n", taskID: "d01-t1", now: TestSupport.t0, &p)
        e.complete("d01-t1", now: TestSupport.at(10), &p)
        e.undoComplete("d01-t1", now: TestSupport.at(11), &p)
        XCTAssertEqual(e.record("d01-t1", p).status, .inProgress)
        XCTAssertEqual(p.attempts.count, 1)
        XCTAssertEqual(p.notes.count, 1)
        XCTAssertEqual(p.drafts["d01-t2"]?.scratch, "ملاحظتي")
        XCTAssertEqual(e.remaining(e.catalog.task("d01-t1")!, p), 10)
    }

    func testMiniModeDay1DoesNotCloseDay() {
        var p = AppProgress()
        let plan = e.miniPlan(day: 1, p)
        XCTAssertEqual(plan.segments.map { $0.minutes }, [10, 15, 5])
        e.applyMini(day: 1, now: TestSupport.t0, &p)
        XCTAssertEqual(e.record("d01-t1", p).status, .done)
        XCTAssertEqual(e.record("d01-t2", p).creditedMinutes, 20)
        XCTAssertEqual(e.remaining(e.catalog.task("d01-t2")!, p), 5)
        XCTAssertNil(p.sessionClosed["1"])
        XCTAssertEqual(e.currentSessionDay(p), 1)
        XCTAssertEqual(e.remainingMinutes(day: 1, p), 5 + 25 + 25 + 25 + 10)
        XCTAssertEqual(e.resumeTask(day: 1, p)?.id, "d01-t2")
        // الغد لم يتضاعف
        XCTAssertEqual(e.remainingMinutes(day: 2, p), 120)
        XCTAssertEqual(e.record("d02-t1", p).status, .notStarted)
    }

    func testMiniModeOtherDaysUse15_10_5() {
        var p = AppProgress()
        for d in 1...3 { for t in e.tasks(day: d, p) { e.complete(t.id, now: TestSupport.t0, &p); } ; e.finishSession(day: d, now: TestSupport.t0, &p) }
        XCTAssertEqual(e.currentSessionDay(p), 4)
        let plan = e.miniPlan(day: 4, p)
        XCTAssertEqual(plan.taskID, "d04-t1")
        XCTAssertEqual(plan.segments.map { $0.minutes }, [15, 10, 5])
        e.applyMini(day: 4, now: TestSupport.t0, &p)
        XCTAssertEqual(e.remaining(e.catalog.task("d04-t1")!, p), 30)
        XCTAssertNil(p.sessionClosed["4"])
    }

    func testMiniModeNeverSplitsOrStartsMeasurement() {
        var p = AppProgress()
        for d in 1...5 { for t in e.tasks(day: d, p) { e.complete(t.id, now: TestSupport.t0, &p) }; e.finishSession(day: d, now: TestSupport.t0, &p) }
        XCTAssertEqual(e.currentSessionDay(p), 6)
        let plan = e.miniPlan(day: 6, p)
        XCTAssertNil(plan.taskID)
        e.applyMini(day: 6, now: TestSupport.t0, &p)
        XCTAssertEqual(e.record("d06-t1", p).status, .notStarted)
        XCTAssertEqual(e.record("d06-t1", p).creditedMinutes, 0)
    }

    func testMiniContinuesWithNonListeningWhenListeningDone() {
        var p = AppProgress()
        e.complete("d02-t1", now: TestSupport.t0, &p)   // تشخيص
        // d01 غير منتهية؛ نختبر على يوم 8: أنجز الاستماع ثم القراءة تُكمل
        for d in 1...7 { for t in e.tasks(day: d, p) { e.complete(t.id, now: TestSupport.t0, &p) }; e.finishSession(day: d, now: TestSupport.t0, &p) }
        e.complete("d08-t1", now: TestSupport.t0, &p)
        let plan = e.miniPlan(day: 8, p)
        XCTAssertEqual(plan.taskID, "d08-t2")
        XCTAssertEqual(plan.creditMinutes, 25)
    }

    func testActualTimeSeparateFromPlannedRemaining() {
        var p = AppProgress()
        e.startTimer("d01-t1", now: TestSupport.at(0), &p)
        e.pauseTimer(now: TestSupport.at(7), &p)
        XCTAssertEqual(e.remainingMinutes(day: 1, p), 120)         // لا يُخصم الوقت الفعلي
        XCTAssertEqual(e.actualSeconds(taskID: "d01-t1", p, now: TestSupport.at(100)), 7 * 60, accuracy: 0.5)
        e.complete("d01-t1", now: TestSupport.at(8), &p)
        XCTAssertEqual(e.remainingMinutes(day: 1, p), 110)
        XCTAssertEqual(e.actualSeconds(day: 1, p, now: TestSupport.at(100)), 7 * 60, accuracy: 0.5)
        XCTAssertNil(p.activeTimer)
    }

    func testTimerStateSurvivesRestartAndSingleActive() throws {
        var p = AppProgress()
        e.startTimer("d01-t1", now: TestSupport.at(0), &p)
        let dir = TestSupport.tempDir()
        let store = ProgressFileStore(directory: dir)
        var d = TaskDraft(); d.scratch = "مسودة قبل فتح الرابط"; p.drafts["d01-t1"] = d
        _ = e.addNote(text: "ملاحظة", taskID: "d01-t1", now: TestSupport.at(1), &p)
        try store.save(p)
        // إعادة تشغيل: تحميل جديد
        guard case .loaded(let q) = ProgressFileStore(directory: dir).load() else { return XCTFail("لم تُحمَّل") }
        XCTAssertEqual(q.activeTimer?.taskID, "d01-t1")
        XCTAssertTrue(q.activeTimer?.isRunning ?? false)
        XCTAssertEqual(q.activeTimer?.elapsed(at: TestSupport.at(12)) ?? 0, 12 * 60, accuracy: 1)
        XCTAssertEqual(q.drafts["d01-t1"]?.scratch, "مسودة قبل فتح الرابط")
        XCTAssertEqual(q.notes.first?.text, "ملاحظة")
        XCTAssertEqual(q.notes.first?.skill, .L)
        XCTAssertEqual(q.notes.first?.day, 1)
        // مؤقت واحد فقط: بدء مؤقت آخر يسجّل الأول
        var r = q
        e.startTimer("d01-t2", now: TestSupport.at(20), &r)
        XCTAssertEqual(r.activeTimer?.taskID, "d01-t2")
        XCTAssertEqual(r.timeLogs.count, 1)
        XCTAssertEqual(r.timeLogs[0].seconds, 20 * 60, accuracy: 1)
        XCTAssertEqual(e.record("d01-t1", r).status, .inProgress)   // لم تُنجَز بانتهاء المؤقت
    }

    func testTimerPauseResumeResetAndManualEdit() {
        var p = AppProgress()
        e.startTimer("d01-t1", now: TestSupport.at(0), &p)
        e.pauseTimer(now: TestSupport.at(5), &p)
        XCTAssertFalse(p.activeTimer!.isRunning)
        e.resumeTimer(now: TestSupport.at(10), &p)
        XCTAssertEqual(p.activeTimer!.elapsed(at: TestSupport.at(13)), 8 * 60, accuracy: 0.5)
        e.resetTimer(&p)
        XCTAssertEqual(p.activeTimer!.elapsed(at: TestSupport.at(30)), 0, accuracy: 0.1)
        e.setActualMinutes(taskID: "d01-t1", minutes: 9, now: TestSupport.at(30), &p)
        XCTAssertEqual(e.actualSeconds(taskID: "d01-t1", p, now: TestSupport.at(30)), 9 * 60, accuracy: 1)
        e.setActualMinutes(taskID: "d01-t1", minutes: 4, now: TestSupport.at(31), &p)
        XCTAssertEqual(e.actualSeconds(taskID: "d01-t1", p, now: TestSupport.at(31)), 4 * 60, accuracy: 1)
    }

    func testSwap27And28KeepsAllTasksAndTotals() {
        var p = AppProgress()
        let base27 = e.effectiveTaskIDs(day: 27, settings: p.settings)
        XCTAssertEqual(e.plannedMinutes(day: 27, p), 120)
        XCTAssertTrue(e.setFinal155(true, &p))
        let d27 = e.tasks(day: 27, p).map { $0.id }, d28 = e.tasks(day: 28, p).map { $0.id }
        XCTAssertEqual(d27, ["d27-t1", "d27-t2", "d28-t2"])
        XCTAssertEqual(d28, ["d27-t3", "d28-t1", "d28-t3"])
        XCTAssertEqual(e.tasks(day: 27, p).map { $0.minutes }, [35, 60, 60])
        XCTAssertEqual(e.tasks(day: 28, p).map { $0.minutes }, [25, 45, 15])
        XCTAssertEqual(e.plannedMinutes(day: 27, p), 155)
        XCTAssertEqual(e.plannedMinutes(day: 28, p), 85)
        XCTAssertEqual(Set(d27 + d28), Set(base27 + e.effectiveTaskIDs(day: 28, settings: AppSettings())))
        XCTAssertEqual(e.plannedMinutes(day: 27, p) + e.plannedMinutes(day: 28, p), 240)
        XCTAssertTrue(e.setFinal155(false, &p))
        XCTAssertEqual(e.plannedMinutes(day: 27, p), 120)
    }

    func testSwapLockedAfterSession27Starts() {
        var p = AppProgress()
        e.start("d27-t1", now: TestSupport.t0, &p)
        XCTAssertFalse(e.setFinal155(true, &p))
        XCTAssertFalse(p.settings.final155)
        XCTAssertFalse(AppSettings().final155)          // غير مفعّل افتراضيًا
    }

    func testSwapKeepsResultsAttachedToSameTaskIDs() {
        var p = AppProgress()
        e.setFinal155(true, &p)
        var a = Attempt(taskID: "d28-t2", day: 28, skill: .W, date: TestSupport.t0, source: "m4")
        a.wordCount = 260
        e.saveAttempt(a, &p)
        XCTAssertEqual(e.sessionDay(ofTask: "d28-t2", p), 27)
        XCTAssertEqual(e.attempts(forTask: "d28-t2", p).count, 1)
    }

    func testExamEveAndShortClose() {
        var p = AppProgress()
        let now = TestSupport.t0
        p.settings.examDate = e.calendar.date(byAdding: .day, value: 1, to: now)
        XCTAssertTrue(e.isExamTomorrow(p, now: now))
        p.settings.examDate = e.calendar.date(byAdding: .day, value: 3, to: now)
        XCTAssertFalse(e.isExamTomorrow(p, now: now))
        e.shortClose(day: 30, now: now, &p)
        XCTAssertEqual(e.record("d30-t1", p).status, .notStarted)   // لا إنجاز مختلق
        XCTAssertTrue(p.shortCloseDays.contains(30))
    }

    func testQuickPracticeHiddenUntilMeasurementDone() {
        var p = AppProgress()
        XCTAssertFalse(e.quickPracticeVisible(day: 2, p))
        e.complete("d02-t2", now: TestSupport.t0, &p)
        XCTAssertFalse(e.quickPracticeVisible(day: 2, p))           // التشخيص لم ينتهِ
        e.complete("d02-t1", now: TestSupport.t0, &p)
        XCTAssertTrue(e.quickPracticeVisible(day: 2, p))
        var q = AppProgress()
        XCTAssertFalse(e.quickPracticeVisible(day: 1, q))
        e.complete("d01-t1", now: TestSupport.t0, &q)
        XCTAssertTrue(e.quickPracticeVisible(day: 1, q))
    }
}
