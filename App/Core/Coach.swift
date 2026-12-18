import Foundation

struct CoachOptions {
    var minutesAvailable: Int?
    var includeNote: Bool = false
    var includeDraft: Bool = false
    var includeRecordingMention: Bool = false
}

/// يبني نصوص «انسخي للمدرّب» من البيانات الحقيقية فقط.
struct Coach {
    let engine: Engine
    var catalog: PlanCatalog { engine.catalog }

    static let gradeSentence = "صحّح محاولتي. إذا احتجت نص السؤال أو المفتاح أو التسجيل فاطلبه بدل تخمين النتيجة. حدّد أهم سبب لضياع الدرجة، واشرحه بمثال من إجابتي، وأعطني سؤالًا جديدًا واحدًا يختبره من غير كشف الحل. قيّم الكتابة وفق معاييرها الأربعة واقترح فقرة أعيد كتابتها. للمحادثة قيّم فقط ما تسمح به المادة المتاحة. اختم بسطر مختصر ألصقه في التطبيق يتضمن النتيجة، السبب، التصحيح، والخطوة التالية."

    static let missing = "لم تُسجّل"

    func measurementText(_ p: AppProgress) -> String {
        var parts: [String] = []
        for sk in [Skill.L, .R] {
            if let a = engine.latestFullMeasurement(p, skill: sk), let s = a.score {
                parts.append("\(sk.rawValue) \(s)/40 (\(a.source))")
            }
        }
        return parts.isEmpty ? Coach.missing : parts.joined(separator: "، ")
    }

    func taskProgressText(_ task: PlanTask, _ p: AppProgress) -> String {
        let r = engine.record(task.id, p)
        switch r.status {
        case .done: return "مكتملة"
        case .deferred: return "مؤجلة"
        case .notStarted: return "لم تبدأ"
        case .inProgress:
            let done = min(task.minutes, r.creditedMinutes)
            return done > 0 ? "أُنجز \(done) من \(task.minutes) دقيقة" : "جارية"
        }
    }

    func linksText(_ task: PlanTask) -> String {
        task.links.map { "\($0.label): \($0.url)" }.joined(separator: "\n")
    }

    func attemptLine(_ a: Attempt) -> String {
        var s = "\(a.source) · \(a.skill.arabicName) · \(a.kind.arabicName)"
        if let sc = a.score, let t = a.total { s += " · \(sc)/\(t)" }
        if !a.guessedQuestions.isEmpty { s += " · تخمين: \(NumberParsing.numbersText(a.guessedQuestions))" }
        return s
    }

    /// «إيش أسوي اليوم؟»
    func whatToDo(day: Int, taskID: String?, _ p: AppProgress, options: CoachOptions) -> String {
        let ts = engine.tasks(day: day, p)
        let doneTitles = ts.filter { engine.record($0.id, p).status == .done }.map { $0.title }
        let current = taskID.flatMap { catalog.task($0) } ?? engine.resumeTask(day: day, p)
        var lines: [String] = []
        let minutesText = options.minutesAvailable.map { "\($0) دقيقة" } ?? "\(engine.remainingMinutes(day: day, p)) دقيقة (المتبقي المخطّط)"
        let stopped: String
        if let c = current {
            stopped = "«\(c.title)» (\(c.skill.arabicName)، \(c.minutes) دقيقة). \(taskProgressText(c, p)). التعليمات: \(c.instruction)"
        } else { stopped = "لا مهمة ناقصة" }
        lines.append("أنا عهد. IELTS Academic محوسب، هدفي 6.5. نتيجتي السابقة L5 R6 W6 S6. نمشي على خطة 30 جلسة، بالشرح العربي والتطبيق الإنجليزي، دون فيديوهات. الجلسة \(day)/30، أنجزت [\(doneTitles.isEmpty ? "لا شيء بعد" : doneTitles.joined(separator: "، "))]، توقفت عند [\(stopped)]، معي [\(minutesText)].")
        let reason = engine.topReasons(p, limit: 1).first.map { $0.reason.arabicName } ?? Coach.missing
        var due = Coach.missing
        if let d = engine.duePhrases(day: day, p).first { due = "عبارة «\(d.phrase.text)»" }
        else if let r = engine.dueRetests(day: day, p).first { due = "إعادة اختبار سؤال \(r.questionNumber.isEmpty ? "سابق" : r.questionNumber)" }
        let next = current.flatMap { engine.nextTask(after: $0.id, p) }?.title ?? "لا توجد"
        lines.append("آخر قياس [\(measurementText(p))]، الخطأ المتكرر [\(reason)]، المراجعة المستحقة [\(due)]، وبعد هذه المهمة [\(next)].")
        if let c = current {
            if !c.links.isEmpty { lines.append("روابط المهمة:\n\(linksText(c))") }
            if options.includeNote || options.includeDraft, let d = p.drafts[c.id] {
                if options.includeNote, !d.scratch.isEmpty { lines.append("ملاحظتي: \(d.scratch)") }
                if options.includeDraft, !d.writingText.isEmpty { lines.append("مسودتي:\n\(d.writingText)") }
            }
        }
        let recent = engine.lastTwoAttempts(p)
        if !recent.isEmpty { lines.append("آخر محاولات:\n" + recent.map { "• " + attemptLine($0) }.joined(separator: "\n")) }
        if options.includeRecordingMention { lines.append("لدي تسجيل صوتي محلي سأرفقه بنفسي إن لزم.") }
        lines.append("أعطني الآن خطوة واحدة محددة بوقتها ورابطها أو سؤالها. انتظر محاولتي قبل الحل. إذا كانت الجلسة ناقصة نكملها أولًا.")
        return lines.joined(separator: "\n\n")
    }

    /// «صحّح محاولتي»
    func gradeAttempt(taskID: String, _ p: AppProgress, options: CoachOptions, now: Date) -> String {
        guard let t = catalog.task(taskID) else { return "" }
        var lines: [String] = []
        let day = engine.sessionDay(ofTask: taskID, p)
        lines.append("الجلسة \(day)/30 · المهمة: «\(t.title)» · المهارة: \(t.skill.arabicName) · النوع: \(t.mode.arabicName).")
        lines.append("المصدر والسؤال المتاح: \(t.instruction)")
        if !t.links.isEmpty { lines.append("الروابط:\n\(linksText(t))") }
        let secs = engine.actualSeconds(taskID: taskID, p, now: now)
        lines.append("الوقت الفعلي: \(secs >= 60 ? "\(Int((secs / 60).rounded())) دقيقة" : Coach.missing)")
        if let a = engine.attempts(forTask: taskID, p).last {
            lines.append("المحاولة: " + attemptLine(a))
            if !a.skipped.isEmpty { lines.append("أسئلة متروكة: \(NumberParsing.numbersText(a.skipped))") }
            if !a.evidence.isEmpty { lines.append("الدليل الذي اخترته: \(a.evidence)") }
        }
        if let d = p.drafts[taskID] {
            let slots = d.answers.enumerated().filter { !$0.element.isEmpty }
            if !slots.isEmpty {
                lines.append("إجاباتي:\n" + slots.map { i, ans in
                    "\(i + 1). \(ans)\(i < d.guessed.count && d.guessed[i] ? " ؟" : "")"
                }.joined(separator: "\n"))
            } else if !d.pastedAnswers.isEmpty { lines.append("إجاباتي:\n\(d.pastedAnswers)") }
            if t.skill == .W, !d.writingText.isEmpty { lines.append("نصي (\(NumberParsing.wordCount(d.writingText)) كلمة):\n\(d.writingText)") }
            if t.skill == .S {
                let words = d.prepWords.filter { !$0.isEmpty }
                if !words.isEmpty { lines.append("كلماتي التحضيرية: \(words.joined(separator: "، "))") }
                if !d.transcript.isEmpty { lines.append("نص إجابتي:\n\(d.transcript)") }
            }
            if options.includeNote, !d.scratch.isEmpty { lines.append("ملاحظتي: \(d.scratch)") }
        }
        if t.skill == .W { lines.append("سأرفق الرسم أو الجدول بنفسي عند الحاجة.") }
        if t.skill == .S || options.includeRecordingMention { lines.append("سأرفق التسجيل بنفسي إن كان لدي تسجيل.") }
        lines.append(Coach.gradeSentence)
        return lines.joined(separator: "\n\n")
    }

    /// طلب مثال مكتوب عند تعذّر شرح (درس).
    func writtenExampleRequest(taskID: String, _ p: AppProgress) -> String {
        guard let t = catalog.task(taskID) else { return "" }
        let day = engine.sessionDay(ofTask: taskID, p)
        return "أنا عهد. IELTS Academic محوسب، هدفي 6.5. الجلسة \(day)/30. تعذّر عليّ فتح الشرح الخاص بمهمة «\(t.title)» (\(t.skill.arabicName)). اكتب لي مثالًا قصيرًا مكتوبًا يشرح الفكرة نفسها بالعربي مع جملة إنجليزية، ثم سؤالًا واحدًا أجيب عنه قبل أن تكشف الحل. التعليمات الأصلية: \(t.instruction)"
    }

    /// ملخص الجلسة للمدرّب.
    func sessionSummary(day: Int, _ p: AppProgress, now: Date) -> String {
        let ts = engine.tasks(day: day, p)
        let rows = ts.map { t in "• \(t.title) (\(t.skill.rawValue)، \(t.minutes) د): \(taskProgressText(t, p))" }
        let actual = engine.actualSeconds(day: day, p, now: now)
        var s = "أنا عهد. IELTS Academic محوسب، هدفي 6.5. نتيجتي السابقة L5 R6 W6 S6. ملخص الجلسة \(day)/30 «\(catalog.day(day).title)»:\n" + rows.joined(separator: "\n")
        s += "\nالوقت الفعلي: \(actual >= 60 ? "\(Int((actual / 60).rounded())) دقيقة" : Coach.missing)."
        s += "\nآخر قياس: \(measurementText(p))."
        if let r = engine.topReasons(p, limit: 1).first { s += "\nأكثر سبب تكرارًا: \(r.reason.arabicName)." }
        s += "\nاقترح عليّ خطوة واحدة محددة للجلسة القادمة."
        return s
    }
}

// MARK: - «صحّح جملي مع ChatGPT» (المفردات)

extension Coach {
    /// رسالة جاهزة تضم الكلمات العشر وجمل المستخدمة. لا تتضمن أي ملاحظات خاصة أخرى.
    static func vocabCorrectionRequest(day: Int, theme: String, words: [VocabWord], sentences: [String: String]) -> String {
        var lines: [String] = []
        lines.append("أنا عهد، أستعد لاختبار IELTS Academic وهدفي Band 6.5–7. هذه مفردات اليوم (الجلسة \(day) — \(theme)) والجمل التي كتبتُها بنفسي بها.")
        lines.append("صحّح كل جملة بهذا الترتيب: 1) القواعد 2) صحة استخدام الكلمة وما يصاحبها من collocations 3) المفردات الأدق إن وُجدت 4) صياغة أطبع وأفضل بمستوى 6.5–7. اشرح الخطأ باختصار بالعربية وأبقِ الأمثلة بالإنجليزية. للكلمات التي لم أكتب لها جملة أعطني مثالًا نموذجيًا واحدًا. لا تغيّر معنى جملتي إلا عند الضرورة.")
        var n = 0
        for w in words {
            n += 1
            let s = (sentences[w.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(n). \(w.en) (\(w.ar))\n   جملتي: \(s.isEmpty ? "— لم أكتب جملة" : s)")
        }
        lines.append("في النهاية لخّص أكثر خطأين تكرّرا في جملي، وأعطني تمرينًا قصيرًا واحدًا عليهما.")
        return lines.joined(separator: "\n\n")
    }
}
