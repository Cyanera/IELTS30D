import XCTest
#if canImport(IELTSCore)
@testable import IELTSCore
#else
@testable import IELTS30D
#endif

final class BackupAndCoachTests: XCTestCase {
    var e: Engine!
    override func setUpWithError() throws { e = try TestSupport.engine() }

    func sampleProgress() -> AppProgress {
        var p = AppProgress()
        e.start("d01-t1", now: TestSupport.t0, &p)
        var a = Attempt(taskID: "d01-t1", day: 1, skill: .L, date: TestSupport.t0, source: "LP2")
        a.score = 0; a.total = 10; a.guessedQuestions = [2, 5]
        e.saveAttempt(a, &p)
        _ = e.addNote(text: "ملاحظة خاصة", taskID: "d01-t1", now: TestSupport.t0, &p)
        var d = TaskDraft(); d.answers = ["Tuesday", "", "25"]; d.guessed = [false, false, true]; d.scratch = "سري"; p.drafts["d01-t1"] = d
        return p
    }

    func testExportInspectRoundTrip() throws {
        let p = sampleProgress()
        let data = try Backup.export(p, now: TestSupport.t0)
        let (q, preview) = try Backup.inspect(data, catalog: e.catalog)
        XCTAssertEqual(preview.attempts, 1)
        XCTAssertEqual(preview.notes, 1)
        XCTAssertEqual(q.attempts.first?.score, 0)
        XCTAssertEqual(q.drafts["d01-t1"]?.answers.first, "Tuesday")
    }

    func testImportRejectsBadFiles() throws {
        XCTAssertThrowsError(try Backup.inspect(Data("hello".utf8), catalog: e.catalog))
        XCTAssertThrowsError(try Backup.inspect(Data("{\"a\":1}".utf8), catalog: e.catalog)) { XCTAssertEqual($0 as? BackupError, .notBackup) }
        var p = sampleProgress(); p.planID = "other"
        let d = try Backup.export(p)
        XCTAssertThrowsError(try Backup.inspect(d, catalog: e.catalog)) { XCTAssertEqual($0 as? BackupError, .wrongPlan("other")) }
        var q = sampleProgress(); q.tasks["zzz"] = TaskRecord()
        XCTAssertThrowsError(try Backup.inspect(try Backup.export(q), catalog: e.catalog))
        let newer = "{\"format\":\"ielts30-backup\",\"version\":99}"
        XCTAssertThrowsError(try Backup.inspect(Data(newer.utf8), catalog: e.catalog)) { XCTAssertEqual($0 as? BackupError, .newerVersion(99)) }
    }

    func testCorruptProgressIsQuarantinedNotSilentlyReset() throws {
        let dir = TestSupport.tempDir()
        let store = ProgressFileStore(directory: dir)
        try store.save(sampleProgress())          // يُنشئ Progress.json
        try store.save(sampleProgress())          // يُنشئ previous
        try Data("{ not json".utf8).write(to: store.fileURL)
        let r = ProgressFileStore(directory: dir).load()
        if case .recovered(let p, let q) = r {
            XCTAssertEqual(p.attempts.count, 1)
            XCTAssertTrue(FileManager.default.fileExists(atPath: q.path))
        } else { XCTFail("كان يجب استرجاع النسخة السابقة") }
        // بلا نسخة سابقة
        let dir2 = TestSupport.tempDir()
        try Data("{ bad".utf8).write(to: ProgressFileStore(directory: dir2).fileURL)
        if case .corrupt(let q) = ProgressFileStore(directory: dir2).load() {
            XCTAssertTrue(FileManager.default.fileExists(atPath: q.path))
        } else { XCTFail("كان يجب الإبلاغ عن فساد الملف") }
    }

    func testSnapshotBeforeReplace() throws {
        let store = ProgressFileStore(directory: TestSupport.tempDir())
        let url = try store.snapshotBeforeReplace(sampleProgress(), now: TestSupport.t0)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testFreshInstallHasNoFakeData() {
        let r = ProgressFileStore(directory: TestSupport.tempDir()).load()
        guard case .fresh(let p) = r else { return XCTFail() }
        XCTAssertTrue(p.attempts.isEmpty && p.errors.isEmpty && p.notes.isEmpty && p.timeLogs.isEmpty)
        XCTAssertNil(p.settings.examDate)
    }

    func testOlderBackupMissingKeysDecodes() throws {
        let json = "{\"format\":\"ielts30-backup\",\"version\":1,\"exportedAt\":\"2026-01-01T00:00:00Z\",\"planID\":\"ahad-ielts-30\",\"progress\":{\"schemaVersion\":1}}"
        let (p, _) = try Backup.inspect(Data(json.utf8), catalog: e.catalog)
        XCTAssertTrue(p.attempts.isEmpty)
    }

    // MARK: نص المدرّب

    func testCoachTextCarriesRealPositionAndNoPrivateNoteByDefault() {
        var p = sampleProgress()
        e.start("d01-t1", now: TestSupport.t0, &p)
        let c = Coach(engine: e)
        let text = c.whatToDo(day: 1, taskID: nil, p, options: CoachOptions(minutesAvailable: 30))
        XCTAssertTrue(text.contains("الجلسة 1/30"))
        XCTAssertTrue(text.contains("التقاط بيانات الحجز"))
        XCTAssertTrue(text.contains("https://www.bestmytest.com/ielts/ielts-listening/1"))
        XCTAssertTrue(text.contains("فحص التخمينات"))                // المهمة التالية
        XCTAssertTrue(text.contains("30 دقيقة"))
        XCTAssertTrue(text.contains("L5 R6 W6 S6"))
        XCTAssertFalse(text.contains("سري"))
        XCTAssertFalse(text.contains("ملاحظة خاصة"))
        let withNote = c.whatToDo(day: 1, taskID: nil, p, options: CoachOptions(minutesAvailable: 30, includeNote: true))
        XCTAssertTrue(withNote.contains("سري"))
    }

    func testGradeTextHasGuessMarksAndSentence() {
        let p = sampleProgress()
        let t = Coach(engine: e).gradeAttempt(taskID: "d01-t1", p, options: CoachOptions(), now: TestSupport.t0)
        XCTAssertTrue(t.contains("3. 25 ؟"))
        XCTAssertTrue(t.contains("تخمين: 2، 5"))
        XCTAssertTrue(t.hasSuffix(Coach.gradeSentence))
        XCTAssertFalse(t.contains("سري"))
    }
}
