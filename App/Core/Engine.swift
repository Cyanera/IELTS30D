import Foundation

struct DrillSuggestion: Hashable {
    let skill: Skill
    let reason: ErrorReason
    let count: Int
    let targetDay: Int?
    var text: String { reason.drill }
}

struct DuePhrase: Identifiable {
    let phrase: Phrase
    let step: Int
    var id: UUID { phrase.id }
}

struct MiniSegment: Hashable { let label: String; let minutes: Int }

struct MiniPlan: Hashable {
    let day: Int
    let taskID: String?
    let segments: [MiniSegment]
    let creditMinutes: Int
    let message: String
    var canApply: Bool { taskID != nil && creditMinutes > 0 }
}

/// كل منطق التقدّم هنا: دوال تعدّل AppProgress ولا تعتمد على الواجهة.
struct Engine {
    let catalog: PlanCatalog
    var calendar: Calendar = .current

    // MARK: ترتيب المهام الفعلي (خيار 155 دقيقة)

    func effectiveTaskIDs(day: Int, settings: AppSettings) -> [String] {
        if settings.final155 {
            if day == 27 { return ["d27-t1", "d27-t2", "d28-t2"] }
            if day == 28 { return ["d27-t3", "d28-t1", "d28-t3"] }
        }
        return catalog.day(day).tasks.map { $0.id }
    }

    func tasks(day: Int, _ p: AppProgress) -> [PlanTask] {
        effectiveTaskIDs(day: day, settings: p.settings).compactMap { catalog.task($0) }
    }

    func plannedMinutes(day: Int, _ p: AppProgress) -> Int {
        tasks(day: day, p).reduce(0) { $0 + $1.minutes }
    }

    /// اليوم (الجلسة) الذي تقع فيه المهمة حاليًا.
    func sessionDay(ofTask id: String, _ p: AppProgress) -> Int {
        for d in 1...30 where effectiveTaskIDs(day: d, settings: p.settings).contains(id) { return d }
        return catalog.baseDayOfTask[id] ?? 1
    }

    func record(_ id: String, _ p: AppProgress) -> TaskRecord { p.tasks[id] ?? TaskRecord() }

    func remaining(_ task: PlanTask, _ p: AppProgress) -> Int {
        let r = record(task.id, p)
        if r.status == .done { return 0 }
        return max(0, task.minutes - min(r.creditedMinutes, task.minutes))
    }

    func remainingMinutes(day: Int, _ p: AppProgress) -> Int {
        tasks(day: day, p).reduce(0) { $0 + remaining($1, p) }
    }

    func doneCount(day: Int, _ p: AppProgress) -> Int {
        tasks(day: day, p).filter { record($0.id, p).status == .done }.count
    }

    func isClosed(day: Int, _ p: AppProgress) -> Bool { p.sessionClosed[DayKey.key(day)] != nil }

    var finalDay: Int { 30 }

    /// الجلسة الحالية: أول جلسة لم تُنهَ. nil بعد إنهاء الجلسة 30.
    func currentSessionDay(_ p: AppProgress) -> Int? {
        for d in 1...30 where !isClosed(day: d, p) { return d }
        return nil
    }

    func resumeTask(day: Int, _ p: AppProgress) -> PlanTask? {
        let ts = tasks(day: day, p)
        let inProg = ts.filter { record($0.id, p).status == .inProgress }
        if let latest = inProg.max(by: { (record($0.id, p).lastActiveAt ?? .distantPast) < (record($1.id, p).lastActiveAt ?? .distantPast) }) {
            return latest
        }
        if let n = ts.first(where: { record($0.id, p).status == .notStarted }) { return n }
        return ts.first { record($0.id, p).status == .deferred }
    }

    func deferredTasks(day: Int, _ p: AppProgress) -> [PlanTask] {
        tasks(day: day, p).filter { record($0.id, p).status == .deferred }
    }

    /// المهمة التالية بعد المهمة الحالية (بالترتيب، تتخطى المؤجل والمكتمل).
    func nextTask(after id: String, _ p: AppProgress) -> PlanTask? {
        let day = sessionDay(ofTask: id, p)
        let ts = tasks(day: day, p)
        guard let idx = ts.firstIndex(where: { $0.id == id }) else { return nil }
        return ts.dropFirst(idx + 1).first { let s = record($0.id, p).status; return s == .notStarted || s == .inProgress }
    }

    func canFinishSession(day: Int, _ p: AppProgress) -> Bool {
        tasks(day: day, p).allSatisfy { record($0.id, p).status == .done }
    }

    // MARK: تغيير حالة المهمة

    func start(_ taskID: String, now: Date, _ p: inout AppProgress) {
        guard catalog.task(taskID) != nil else { return }
        var r = record(taskID, p)
        if r.status == .notStarted || r.status == .deferred { r.status = .inProgress }
        if r.status == .done { return }
        if r.startedAt == nil { r.startedAt = now }
        r.lastActiveAt = now
        p.tasks[taskID] = r
        let day = sessionDay(ofTask: taskID, p)
        if p.sessionStarted[DayKey.key(day)] == nil { p.sessionStarted[DayKey.key(day)] = now }
        if p.startedAt == nil { p.startedAt = now }
        p.lastOpenedTaskID = taskID
    }

    func touch(_ taskID: String, now: Date, _ p: inout AppProgress) {
        var r = record(taskID, p)
        r.lastActiveAt = now
        p.tasks[taskID] = r
    }

    func complete(_ taskID: String, now: Date, _ p: inout AppProgress) {
        guard let t = catalog.task(taskID) else { return }
        if p.activeTimer?.taskID == taskID { stopAndLogTimer(now: now, &p) }
        var r = record(taskID, p)
        if r.status != .done { r.creditedBeforeDone = r.creditedMinutes }
        r.status = .done
        r.creditedMinutes = t.minutes
        if r.startedAt == nil { r.startedAt = now }
        r.completedAt = now
        r.lastActiveAt = now
        p.tasks[taskID] = r
        let day = sessionDay(ofTask: taskID, p)
        if p.sessionStarted[DayKey.key(day)] == nil { p.sessionStarted[DayKey.key(day)] = now }
        if p.startedAt == nil { p.startedAt = now }
    }

    /// التراجع عن الإكمال: لا يحذف الملاحظات ولا المحاولات ولا المسودة.
    func undoComplete(_ taskID: String, now: Date, _ p: inout AppProgress) {
        guard let t = catalog.task(taskID) else { return }
        var r = record(taskID, p)
        guard r.status == .done else { return }
        r.status = .inProgress
        r.creditedMinutes = min(r.creditedBeforeDone, max(0, t.minutes - 1))
        r.completedAt = nil
        r.lastActiveAt = now
        p.tasks[taskID] = r
        // الجلسة المغلقة تُفتح من جديد إن كانت هذه مهمتها
        let day = sessionDay(ofTask: taskID, p)
        p.sessionClosed[DayKey.key(day)] = nil
    }

    func deferTask(_ taskID: String, now: Date, _ p: inout AppProgress) {
        var r = record(taskID, p)
        guard r.status != .done else { return }
        if p.activeTimer?.taskID == taskID { stopAndLogTimer(now: now, &p) }
        r.status = .deferred
        r.lastActiveAt = now
        p.tasks[taskID] = r
    }

    func restoreDeferred(_ taskID: String, now: Date, _ p: inout AppProgress) {
        var r = record(taskID, p)
        guard r.status == .deferred else { return }
        r.status = r.startedAt == nil ? .notStarted : .inProgress
        r.lastActiveAt = now
        p.tasks[taskID] = r
    }

    func finishSession(day: Int, now: Date, _ p: inout AppProgress) {
        if p.activeTimer != nil, let t = p.activeTimer, sessionDay(ofTask: t.taskID, p) == day {
            stopAndLogTimer(now: now, &p)
        }
        if p.sessionStarted[DayKey.key(day)] == nil { p.sessionStarted[DayKey.key(day)] = now }
        p.sessionClosed[DayKey.key(day)] = now
    }

    func reopenSession(day: Int, _ p: inout AppProgress) { p.sessionClosed[DayKey.key(day)] = nil }

    /// ختام مختصر عشية الاختبار: لا يختلق إنجازًا للمهام المتروكة.
    func shortClose(day: Int, now: Date, _ p: inout AppProgress) {
        if !p.shortCloseDays.contains(day) { p.shortCloseDays.append(day) }
        finishSession(day: day, now: now, &p)
    }

    func isExamTomorrow(_ p: AppProgress, now: Date) -> Bool {
        guard let exam = p.settings.examDate else { return false }
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return false }
        return calendar.isDate(exam, inSameDayAs: tomorrow)
    }

    func daysSinceLastActivity(_ p: AppProgress, now: Date) -> Int? {
        guard let last = p.lastOpenedAt else { return nil }
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: last), to: calendar.startOfDay(for: now)).day
    }

    // MARK: خيار 155 دقيقة

    func canToggleFinal155(_ p: AppProgress) -> Bool {
        if p.sessionStarted[DayKey.key(27)] != nil || isClosed(day: 27, p) { return false }
        for id in ["d27-t1", "d27-t2", "d27-t3", "d28-t1", "d28-t2", "d28-t3"] where record(id, p).status != .notStarted { return false }
        if let t = p.activeTimer, ["d27-t1", "d27-t2", "d27-t3", "d28-t1", "d28-t2", "d28-t3"].contains(t.taskID) { return false }
        return true
    }

    @discardableResult
    func setFinal155(_ on: Bool, _ p: inout AppProgress) -> Bool {
        if p.settings.final155 == on { return true }
        guard canToggleFinal155(p) else { return false }
        p.settings.final155 = on
        return true
    }

    // MARK: المؤقت والوقت الفعلي

    func startTimer(_ taskID: String, now: Date, _ p: inout AppProgress) {
        guard catalog.task(taskID) != nil else { return }
        if let t = p.activeTimer {
            if t.taskID == taskID {
                if !t.isRunning { resumeTimer(now: now, &p) }
                start(taskID, now: now, &p)
                return
            }
            stopAndLogTimer(now: now, &p)
        }
        start(taskID, now: now, &p)
        p.activeTimer = ActiveTimer(taskID: taskID, accumulated: 0, runningSince: now)
    }

    func pauseTimer(now: Date, _ p: inout AppProgress) {
        guard var t = p.activeTimer, t.isRunning else { return }
        t.accumulated = t.elapsed(at: now)
        t.runningSince = nil
        p.activeTimer = t
    }

    func resumeTimer(now: Date, _ p: inout AppProgress) {
        guard var t = p.activeTimer, !t.isRunning else { return }
        t.runningSince = now
        p.activeTimer = t
    }

    /// يصفّر المؤقت النشط دون تسجيل (يُطلب عادةً بعد تأكيد).
    func resetTimer(_ p: inout AppProgress) {
        guard var t = p.activeTimer else { return }
        t.accumulated = 0
        t.runningSince = nil
        p.activeTimer = t
    }

    func discardTimer(_ p: inout AppProgress) { p.activeTimer = nil }

    func stopAndLogTimer(now: Date, _ p: inout AppProgress) {
        guard let t = p.activeTimer else { return }
        let secs = t.elapsed(at: now)
        if secs >= 1 {
            let interrupted = p.drafts[t.taskID]?.interrupted ?? false
            p.timeLogs.append(TimeLog(taskID: t.taskID, day: sessionDay(ofTask: t.taskID, p), seconds: secs, date: now, source: .timer, interrupted: interrupted))
        }
        p.activeTimer = nil
    }

    func actualSeconds(taskID: String, _ p: AppProgress, now: Date) -> Double {
        var s = p.timeLogs.filter { $0.taskID == taskID }.reduce(0) { $0 + $1.seconds }
        if let t = p.activeTimer, t.taskID == taskID { s += t.elapsed(at: now) }
        return max(0, s)
    }

    func actualSeconds(day: Int, _ p: AppProgress, now: Date) -> Double {
        tasks(day: day, p).reduce(0) { $0 + actualSeconds(taskID: $1.id, p, now: now) }
    }

    func totalActualSeconds(_ p: AppProgress, now: Date) -> Double {
        var s = p.timeLogs.reduce(0) { $0 + $1.seconds }
        if let t = p.activeTimer { s += t.elapsed(at: now) }
        return max(0, s)
    }

    /// تعديل الوقت الفعلي يدويًا: يضيف سجلًا بالفرق فيصبح المجموع كما أدخلتِه.
    func setActualMinutes(taskID: String, minutes: Double, now: Date, _ p: inout AppProgress) {
        let target = max(0, minutes) * 60
        let current = actualSeconds(taskID: taskID, p, now: now)
        let delta = target - current
        guard abs(delta) >= 1 else { return }
        // إن كان المؤقت نشطًا لهذه المهمة نثبّت وقته أولًا
        if p.activeTimer?.taskID == taskID {
            let wasRunning = p.activeTimer?.isRunning ?? false
            stopAndLogTimer(now: now, &p)
            let cur2 = actualSeconds(taskID: taskID, p, now: now)
            p.timeLogs.append(TimeLog(taskID: taskID, day: sessionDay(ofTask: taskID, p), seconds: target - cur2, date: now, source: .manual))
            if wasRunning { p.activeTimer = ActiveTimer(taskID: taskID, accumulated: 0, runningSince: now) }
            return
        }
        p.timeLogs.append(TimeLog(taskID: taskID, day: sessionDay(ofTask: taskID, p), seconds: delta, date: now, source: .manual))
    }

    // MARK: وضع «معي 30 دقيقة»

    func miniPlan(day: Int, _ p: AppProgress) -> MiniPlan {
        guard let task = resumeTask(day: day, p) else {
            return MiniPlan(day: day, taskID: nil, segments: [], creditMinutes: 0, message: "لا توجد مهمة ناقصة في هذه الجلسة.")
        }
        // اليوم الأول: 10 تمرين + 15 تصحيح + 5 إعادة أصعب موضع
        if day == 1, record("d01-t1", p).status != .done, record("d01-t2", p).status == .notStarted, record("d01-t2", p).creditedMinutes == 0 {
            return MiniPlan(day: 1, taskID: "d01-t1", segments: [
                MiniSegment(label: "التمرين (Listening Practice 2)", minutes: 10),
                MiniSegment(label: "التصحيح وفحص التخمينات", minutes: 15),
                MiniSegment(label: "إعادة أصعب موضع", minutes: 5),
            ], creditMinutes: 30, message: "تُسجَّل العشر دقائق مكتملة، و٢٠ من ٢٥ دقيقة من التصحيح، ويبقى ٥ منها.")
        }
        if task.mode.isMeasurement {
            return MiniPlan(day: day, taskID: nil, segments: [MiniSegment(label: "راجعي أخطاء سابقة", minutes: 30)], creditMinutes: 0,
                            message: "المهمة التالية قياس («\(task.title)»). لا تُقسَّم ولا تبدأ في وقت قصير. راجعي أخطاء سابقة، ويبقى القياس مؤجّلًا لوقت كامل.")
        }
        let rem = remaining(task, p)
        let credit = min(30, rem)
        var segs: [MiniSegment] = []
        if task.skill == .L || task.skill == .LR {
            let listen = min(15, credit)
            let analyze = min(10, credit - listen)
            let redo = credit - listen - analyze
            segs.append(MiniSegment(label: "استماع", minutes: listen))
            if analyze > 0 { segs.append(MiniSegment(label: "تحليل", minutes: analyze)) }
            if redo > 0 { segs.append(MiniSegment(label: "إعادة", minutes: redo)) }
        } else {
            segs.append(MiniSegment(label: "أكملي «\(task.title)»", minutes: credit))
        }
        return MiniPlan(day: day, taskID: task.id, segments: segs, creditMinutes: credit,
                        message: "يُحتسب \(ArabicFormat.minutes(credit)) من وقت «\(task.title)» المخطّط. الجلسة لا تُغلق وبقية المهام كما هي.")
    }

    @discardableResult
    func applyMini(day: Int, now: Date, _ p: inout AppProgress) -> MiniPlan {
        let plan = miniPlan(day: day, p)
        if plan.taskID == nil {
            p.miniSessions.append(MiniSession(day: day, date: now, taskID: nil, creditedMinutes: 0, note: "مراجعة أخطاء، والقياس مؤجّل"))
            if p.startedAt == nil { p.startedAt = now }
            return plan
        }
        guard let id = plan.taskID, let task = catalog.task(id) else { return plan }
        start(id, now: now, &p)
        if day == 1 && id == "d01-t1" {
            complete("d01-t1", now: now, &p)
            var r2 = record("d01-t2", p)
            r2.creditedMinutes = 20
            r2.status = .inProgress
            r2.startedAt = r2.startedAt ?? now
            r2.lastActiveAt = now
            p.tasks["d01-t2"] = r2
            p.miniSessions.append(MiniSession(day: 1, date: now, taskID: "d01-t1", creditedMinutes: 30, note: "10 تمرين + 20 من التصحيح"))
            return plan
        }
        var r = record(id, p)
        r.creditedMinutes = min(task.minutes, r.creditedMinutes + plan.creditMinutes)
        r.lastActiveAt = now
        r.status = .inProgress
        p.tasks[id] = r
        if r.creditedMinutes >= task.minutes { complete(id, now: now, &p) }
        p.miniSessions.append(MiniSession(day: day, date: now, taskID: id, creditedMinutes: plan.creditMinutes, note: "وضع ٣٠ دقيقة"))
        return plan
    }

    // MARK: المحاولات

    func bookTest(forTask id: String) -> Int? { catalog.baseDayOfTask[id].flatMap { catalog.day($0).bookTest } }

    func modelName(_ n: Int) -> String { "Barron’s · النموذج \(n)" }

    /// يحفظ محاولة بعد التحقق. نموذج الكتاب الأول الجديد يُحدَّث ولا يتكرر (استماع/قراءة مع تصحيح LR).
    @discardableResult
    func saveAttempt(_ attempt: Attempt, _ p: inout AppProgress) -> Bool {
        var a = attempt
        if let parts = a.partScores {
            guard parts.allSatisfy({ $0 == nil || ($0! >= 0 && $0! <= 10) }) else { return false }
            if let total = Scoring.listeningTotal(parts) { a.score = total; a.total = 40 }
            else if a.skill == .L, a.total == 40 { a.score = nil }
        }
        if let s = a.score {
            guard let t = a.total, t > 0, s >= 0, s <= t else { return false }
        }
        if let b = a.bandManual, !Band.isValid(b) { return false }
        if let idx = p.attempts.firstIndex(where: { $0.id == a.id }) { p.attempts[idx] = a; return true }
        if let bt = a.bookTest, a.kind == .firstNew, (a.skill == .L || a.skill == .R),
           let idx = p.attempts.firstIndex(where: { $0.bookTest == bt && $0.skill == a.skill && $0.kind == .firstNew }) {
            a.id = p.attempts[idx].id
            p.attempts[idx] = a
            return true
        }
        p.attempts.append(a)
        return true
    }

    func attempts(forTask id: String, _ p: AppProgress) -> [Attempt] {
        p.attempts.filter { $0.taskID == id }.sorted { $0.date < $1.date }
    }

    func modelAttempt(bookTest: Int, skill: Skill, _ p: AppProgress) -> Attempt? {
        p.attempts.first { $0.bookTest == bookTest && $0.skill == skill && $0.kind == .firstNew }
    }

    func lastTwoAttempts(_ p: AppProgress) -> [Attempt] {
        Array(p.attempts.sorted { $0.date > $1.date }.prefix(2))
    }

    func latestFullMeasurement(_ p: AppProgress, skill: Skill) -> Attempt? {
        Scoring.fullMeasurements(p.attempts, skill: skill).last
    }

    func overallForModel(_ n: Int, _ p: AppProgress) -> Double? {
        guard let m = p.modelBands[String(n)], let l = m.L, let r = m.R, let w = m.W, let s = m.S else { return nil }
        return Band.overall(l, r, w, s)
    }

    // MARK: الأخطاء

    @discardableResult
    func saveError(_ e: ErrorEntry, _ p: inout AppProgress) -> ErrorEntry {
        var entry = e
        if let idx = p.errors.firstIndex(where: { $0.id == entry.id }) {
            p.errors[idx] = entry
            return entry
        }
        if let key = entry.dedupeKey, let idx = p.errors.firstIndex(where: { $0.dedupeKey == key }) {
            let old = p.errors[idx]
            entry.id = old.id
            entry.status = old.status
            entry.treatedAtDay = old.treatedAtDay
            entry.retestDay = old.retestDay
            entry.treatedDate = old.treatedDate
            p.errors[idx] = entry
            return entry
        }
        p.errors.append(entry)
        return entry
    }

    func deleteError(_ id: UUID, _ p: inout AppProgress) { p.errors.removeAll { $0.id == id } }

    private func basicSkill(_ s: Skill) -> Skill { s }

    /// تدريب مقترح عند تكرار سبب في سؤالين مختلفين لنفس المهارة منذ آخر معالجة.
    func drillSuggestion(_ p: AppProgress) -> DrillSuggestion? {
        struct Key: Hashable { let skill: Skill; let reason: ErrorReason }
        var groups: [Key: Set<String>] = [:]
        for e in p.errors where e.status == .open && !e.guessedCorrect && e.vocabWordID == nil {
            let q = e.questionNumber.trimmingCharacters(in: .whitespaces)
            let qid = "\(e.taskID)#\(q.isEmpty ? e.id.uuidString : q)"
            groups[Key(skill: basicSkill(e.skill), reason: e.reason), default: []].insert(qid)
        }
        let candidates = groups.filter { $0.value.count >= 2 }
        guard !candidates.isEmpty else { return nil }
        func rank(_ s: Skill) -> Int { s == .L ? 0 : (s == .R ? 1 : (s == .W ? 2 : 3)) }
        let best = candidates.sorted { a, b in
            if a.value.count != b.value.count { return a.value.count > b.value.count }
            if rank(a.key.skill) != rank(b.key.skill) { return rank(a.key.skill) < rank(b.key.skill) }
            return a.key.reason.rawValue < b.key.reason.rawValue
        }.first!
        let current = currentSessionDay(p) ?? 30
        let target = (current...30).first { catalog.isRegularPracticeDay($0) }
        return DrillSuggestion(skill: best.key.skill, reason: best.key.reason, count: best.value.count, targetDay: target)
    }

    /// تأكيد أن التدريب تم: تُعالَج أخطاء السبب وتُجدول إعادة الاختبار بعد جلستين.
    func markTreated(skill: Skill, reason: ErrorReason, day: Int, now: Date, _ p: inout AppProgress) {
        for i in p.errors.indices where p.errors[i].status == .open && !p.errors[i].guessedCorrect && p.errors[i].vocabWordID == nil
            && basicSkill(p.errors[i].skill) == skill && p.errors[i].reason == reason {
            p.errors[i].treatedAtDay = day
            p.errors[i].treatedDate = now
            let retest = day + 2
            p.errors[i].retestDay = retest
            p.errors[i].status = retest > 30 ? .backlog : .treated
        }
    }

    func dueRetests(day: Int, _ p: AppProgress) -> [ErrorEntry] {
        guard catalog.isRegularPracticeDay(day) else { return [] }
        return p.errors.filter { $0.status == .treated && ($0.retestDay ?? 99) <= day }
    }

    func resolveError(_ id: UUID, _ p: inout AppProgress) {
        if let i = p.errors.firstIndex(where: { $0.id == id }) { p.errors[i].status = .resolved }
    }

    func reopenError(_ id: UUID, _ p: inout AppProgress) {
        if let i = p.errors.firstIndex(where: { $0.id == id }) { p.errors[i].status = .open; p.errors[i].retestDay = nil }
    }

    /// بعد الجلسة 30: كل ما لم يُحسم يبقى في قائمة المراجعة.
    func moveOverdueToBacklog(day: Int, _ p: inout AppProgress) {
        guard day > 30 || isClosed(day: 30, p) else { return }
        for i in p.errors.indices where p.errors[i].status == .treated { p.errors[i].status = .backlog }
    }

    func topReasons(_ p: AppProgress, limit: Int = 2) -> [(reason: ErrorReason, count: Int)] {
        var counts: [ErrorReason: Int] = [:]
        for e in p.errors where !e.guessedCorrect { counts[e.reason, default: 0] += 1 }
        return counts.sorted { a, b in a.value != b.value ? a.value > b.value : a.key.rawValue < b.key.rawValue }
            .prefix(limit).map { ($0.key, $0.value) }
    }

    // MARK: العبارات والمراجعة المتباعدة

    func canAddPhrase(day: Int, _ p: AppProgress) -> Bool { p.phrases.filter { $0.day == day }.count < 3 }

    @discardableResult
    func addPhrase(_ ph: Phrase, _ p: inout AppProgress) -> Bool {
        guard canAddPhrase(day: ph.day, p) else { return false }
        guard !ph.text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        p.phrases.append(ph)
        return true
    }

    /// موعد مراجعة +k جلسات؛ إن صادف يوم اختبار فبعده.
    func phraseDueDay(_ ph: Phrase, step: Int) -> Int {
        var d = ph.day + step
        while d <= 30 && catalog.isTestDay(d) { d += 1 }
        return d
    }

    func duePhrases(day: Int, _ p: AppProgress) -> [DuePhrase] {
        guard !catalog.isTestDay(day) else { return [] }
        var out: [DuePhrase] = []
        for ph in p.phrases {
            for step in [1, 3] where !ph.doneSteps.contains(step) {
                if phraseDueDay(ph, step: step) <= day { out.append(DuePhrase(phrase: ph, step: step)); break }
            }
        }
        return out.sorted { $0.phrase.date < $1.phrase.date }
    }

    func confirmPhrase(_ id: UUID, step: Int, _ p: inout AppProgress) {
        if let i = p.phrases.firstIndex(where: { $0.id == id }), !p.phrases[i].doneSteps.contains(step) {
            p.phrases[i].doneSteps.append(step)
        }
    }

    // MARK: الملاحظات

    func addNote(text: String, taskID: String?, now: Date, favorite: Bool = false, fromCoach: Bool = false, _ p: inout AppProgress) -> UUID {
        var n = Note(text: text, date: now, updated: now, taskID: taskID, day: nil, skill: nil, favorite: favorite, fromCoach: fromCoach)
        if let id = taskID, let t = catalog.task(id) {
            n.day = sessionDay(ofTask: id, p)
            n.skill = t.skill
        }
        p.notes.append(n)
        return n.id
    }

    // MARK: الاختبار القصير

    func quickPracticeVisible(day: Int, _ p: AppProgress) -> Bool {
        let ts = tasks(day: day, p)
        let anyDone = ts.contains { record($0.id, p).status == .done }
        guard anyDone else { return false }
        let measurements = ts.filter { $0.mode.isMeasurement }
        // في أيام الاختبار: بعد انتهاء القياس فقط
        return measurements.allSatisfy { record($0.id, p).status == .done }
    }

    // MARK: إحصاءات الرأس

    func completedSessionCount(_ p: AppProgress) -> Int { (1...30).filter { isClosed(day: $0, p) }.count }
}
