import Foundation

struct VocabStats: Equatable {
    var total: Int = VocabCatalog.totalWords
    var studied = 0
    var mastered = 0
    var needsReview = 0
    var favorites = 0
    var dueToday = 0
    /// نسبة المتقنة من المدروسة (٠–١٠٠).
    var masteryPercent = 0
    /// متوسط نتائج المحاولات الأولى كنسبة مئوية؛ nil إن لم يُجرَ اختبار.
    var averageQuizPercent: Int?
    var quizzesTaken = 0
}

/// منطق المفردات: تقييم المعرفة، الاختبار اليومي، والتكرار المتباعد (1 ثم 3 ثم 7 ثم 14 يومًا).
struct VocabEngine {
    let vocab: VocabCatalog
    let engine: Engine
    var calendar: Calendar { engine.calendar }

    static let intervals = [1, 3, 7, 14]
    static func taskID(day: Int) -> String { String(format: "vocab-d%02d", day) }

    init(vocab: VocabCatalog, engine: Engine) { self.vocab = vocab; self.engine = engine }

    // MARK: التواريخ (أيام تقويمية)

    func dayString(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    func dayString(_ d: Date, plusDays n: Int) -> String {
        dayString(calendar.date(byAdding: .day, value: n, to: calendar.startOfDay(for: d)) ?? d)
    }

    // MARK: قراءة

    func state(_ id: String, _ p: AppProgress) -> VocabWordState { p.vocab.words[id] ?? VocabWordState() }

    func ratedCount(day: Int, _ p: AppProgress) -> Int {
        guard let d = vocab.day(day) else { return 0 }
        return d.words.filter { state($0.id, p).knowledge != nil }.count
    }
    func isStudied(day: Int, _ p: AppProgress) -> Bool { ratedCount(day: day, p) == VocabCatalog.wordsPerDay }
    func firstAttempt(day: Int, _ p: AppProgress) -> VocabQuizAttempt? { p.vocab.attempts.first { $0.day == day && $0.isFirst } }
    func attempts(day: Int, _ p: AppProgress) -> [VocabQuizAttempt] { p.vocab.attempts.filter { $0.day == day }.sorted { $0.date < $1.date } }
    func isCompleted(day: Int, _ p: AppProgress) -> Bool { p.vocab.days[String(day)]?.completedAt != nil }

    func dueWords(now: Date, _ p: AppProgress) -> [VocabWord] {
        let today = dayString(now)
        return p.vocab.words
            .filter { $0.value.inReview && !$0.value.mastered && ($0.value.dueDate ?? "") <= today }
            .sorted { ($0.value.dueDate ?? "", $0.key) < ($1.value.dueDate ?? "", $1.key) }
            .compactMap { vocab.word($0.key) }
    }

    func reviewQueue(_ p: AppProgress) -> [VocabWord] {
        p.vocab.words.filter { $0.value.inReview && !$0.value.mastered }
            .sorted { ($0.value.dueDate ?? "", $0.key) < ($1.value.dueDate ?? "", $1.key) }
            .compactMap { vocab.word($0.key) }
    }

    func favorites(_ p: AppProgress) -> [VocabWord] {
        p.vocab.words.filter { $0.value.favorite }.keys.sorted().compactMap { vocab.word($0) }
    }

    // MARK: الكتابة

    func openDay(_ day: Int, now: Date, _ p: inout AppProgress) {
        var r = p.vocab.days[String(day)] ?? VocabDayRecord()
        if r.startedAt == nil { r.startedAt = now; p.vocab.days[String(day)] = r }
    }

    func rate(_ id: String, _ k: VocabKnowledge, now: Date, _ p: inout AppProgress) {
        guard let w = vocab.word(id) else { return }
        openDay(w.day, now: now, &p)
        var s = state(id, p)
        s.knowledge = k
        s.studied = true
        switch k {
        case .know:
            // تراجعت قبل أول مراجعة ولم تخطئ فيها: تخرج من المراجعة
            if s.inReview && s.stage == 0 && s.wrongCount == 0 { s.inReview = false; s.dueDate = nil }
        case .review, .new:
            if !s.inReview {
                s.inReview = true; s.stage = 0; s.mastered = false
                s.dueDate = dayString(now, plusDays: Self.intervals[0])
            }
        }
        p.vocab.words[id] = s
    }

    func toggleFavorite(_ id: String, _ p: inout AppProgress) {
        var s = state(id, p); s.favorite.toggle(); p.vocab.words[id] = s
    }

    func setSentence(_ id: String, _ text: String, _ p: inout AppProgress) {
        var s = state(id, p); s.sentence = text; p.vocab.words[id] = s
    }

    /// يحفظ محاولة الاختبار. المحاولة الأولى وحدها تُدخل الأخطاء في المراجعة وسجل الأخطاء.
    @discardableResult
    func submitQuiz(day: Int, answers: [String: String], now: Date, _ p: inout AppProgress) -> VocabQuizAttempt? {
        guard let d = vocab.day(day) else { return nil }
        let first = firstAttempt(day: day, p) == nil
        var score = 0
        var wrong: [String] = []
        for q in d.quiz {
            let chosen = answers[q.id]
            if chosen == q.wordID {
                score += 1
                if first {
                    var s = state(q.wordID, p)
                    s.studied = true
                    if s.knowledge == .know && !s.inReview { s.mastered = true }
                    p.vocab.words[q.wordID] = s
                }
            } else {
                wrong.append(q.wordID)
                if first { flagWrong(q, chosen: chosen, day: day, now: now, &p) }
            }
        }
        let attempt = VocabQuizAttempt(day: day, date: now, score: score, total: d.quiz.count, isFirst: first,
                                       answers: answers, wrongWordIDs: wrong)
        p.vocab.attempts.append(attempt)
        if first {
            var r = p.vocab.days[String(day)] ?? VocabDayRecord()
            if r.startedAt == nil { r.startedAt = now }
            r.completedAt = now
            r.creditedMinutes = VocabCatalog.minutesPerDay
            p.vocab.days[String(day)] = r
        }
        return attempt
    }

    private func flagWrong(_ q: VocabQuestion, chosen: String?, day: Int, now: Date, _ p: inout AppProgress) {
        var s = state(q.wordID, p)
        s.studied = true
        s.inReview = true; s.stage = 0; s.mastered = false
        s.wrongCount += 1
        s.dueDate = dayString(now, plusDays: Self.intervals[0])
        p.vocab.words[q.wordID] = s

        guard let w = vocab.word(q.wordID) else { return }
        func text(_ id: String?) -> String {
            guard let id, let x = vocab.word(id) else { return "بلا إجابة" }
            return q.kind == .meaning ? x.ar : x.en
        }
        var e = ErrorEntry(taskID: Self.taskID(day: day), day: day, skill: .LR, date: now)
        e.questionNumber = w.id
        e.questionType = q.kind == .meaning ? "مفردات · معنى «\(w.en)»" : "مفردات · إكمال فراغ «\(w.en)»"
        e.firstAnswer = text(chosen)
        e.correctAnswer = text(q.wordID)
        e.reason = .vocabulary
        e.evidence = w.example
        e.plan = "تُراجَع بالتكرار المتباعد: بعد يوم ثم 3 ثم 7 ثم 14 يومًا."
        e.vocabWordID = w.id
        _ = engine.saveError(e, &p)
    }

    /// نتيجة مراجعة كلمة: هل تذكّرتها؟
    func answerReview(_ id: String, remembered: Bool, now: Date, _ p: inout AppProgress) {
        var s = state(id, p)
        guard s.inReview else { return }
        s.lastReviewed = now
        if remembered {
            s.stage += 1
            if s.stage >= Self.intervals.count {
                s.mastered = true; s.inReview = false; s.dueDate = nil
                resolveErrors(of: id, &p)
            } else {
                s.dueDate = dayString(now, plusDays: Self.intervals[s.stage])
            }
        } else {
            s.stage = 0; s.wrongCount += 1
            s.dueDate = dayString(now, plusDays: Self.intervals[0])
        }
        p.vocab.words[id] = s
    }

    private func resolveErrors(of wordID: String, _ p: inout AppProgress) {
        for i in p.errors.indices where p.errors[i].vocabWordID == wordID { p.errors[i].status = .resolved }
    }

    // MARK: الإحصائيات

    func stats(now: Date, _ p: AppProgress) -> VocabStats {
        var st = VocabStats()
        let ws = p.vocab.words.values
        st.studied = ws.filter { $0.studied }.count
        st.mastered = ws.filter { $0.mastered }.count
        st.needsReview = ws.filter { $0.inReview && !$0.mastered }.count
        st.favorites = ws.filter { $0.favorite }.count
        st.dueToday = dueWords(now: now, p).count
        st.masteryPercent = st.studied == 0 ? 0 : Int((Double(st.mastered) * 100 / Double(st.studied)).rounded())
        let firsts = p.vocab.attempts.filter { $0.isFirst && $0.total > 0 }
        st.quizzesTaken = firsts.count
        if !firsts.isEmpty {
            let mean = firsts.map { Double($0.score) / Double($0.total) }.reduce(0, +) / Double(firsts.count)
            st.averageQuizPercent = Int((mean * 100).rounded())
        }
        return st
    }
}
