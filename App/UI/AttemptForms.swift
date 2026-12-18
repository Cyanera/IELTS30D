import SwiftUI

/// نموذج تسجيل محاولة استماع أو قراءة + حقول الإجابات المرقمة.
struct ListeningReadingSection: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask

    @State private var loaded = false
    @State private var source = ""
    @State private var kind: AttemptKind = .firstNew
    @State private var scoreText = ""
    @State private var totalText = ""
    @State private var parts: [String] = ["", "", "", ""]
    @State private var passageTimes: [String] = ["", "", ""]
    @State private var skippedText = ""
    @State private var guessedText = ""
    @State private var evidence = ""
    @State private var familiar = false
    @State private var editingID: UUID?
    @State private var message: String?
    @State private var confirmDelete = false

    private var slots: Int { AnswerSlots.count(taskID: task.id) }
    private var defaultTotal: Int? { DefaultTotals.total(for: task) }
    private var isFullListening: Bool { task.skill == .L && defaultTotal == 40 }
    private var isFullReading: Bool { task.skill == .R && defaultTotal == 40 }
    private var bookTest: Int? { store.engine.bookTest(forTask: task.id) }
    private var day: Int { store.engine.sessionDay(ofTask: task.id, store.progress) }

    var body: some View {
        VStack(spacing: 16) {
            if slots > 0 { answersCard }
            attemptCard
            savedAttempts
        }
        .onAppear(perform: loadDefaults)
    }

    // MARK: الإجابات المرقمة

    private var answersCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("إجاباتي").font(.app(.headline, bold: true))
            Text("اختيارية. اكتبي ما سمعتِه وضعي «خمّنت» بجانب ما خمّنتِه، دون حاجة لفتح الموقع داخل التطبيق.").font(.app(.footnote)).foregroundStyle(.secondary)
            ForEach(0..<slots, id: \.self) { i in
                HStack(spacing: 8) {
                    Text(ar(i + 1)).font(.app(.footnote, bold: true)).frame(width: 24).foregroundStyle(.secondary)
                    TextField("الإجابة", text: answerBinding(i)).fieldBackground().englishField()
                    Button { toggleGuess(i) } label: {
                        Label("خمّنت", systemImage: guessBinding(i) ? "questionmark.circle.fill" : "questionmark.circle")
                            .font(.app(.caption, bold: true))
                            .foregroundStyle(guessBinding(i) ? .orange : .secondary)
                            .frame(minWidth: 64, minHeight: 44)
                    }
                    .accessibilityLabel("خمّنت السؤال \(i + 1)")
                    .accessibilityValue(guessBinding(i) ? "مفعّل" : "غير مفعّل")
                }
            }
            Text("أو الصقي الأجوبة كسطور:").font(.app(.footnote)).foregroundStyle(.secondary).padding(.top, 4)
            TextField("سطر لكل إجابة", text: store.draftBinding(task.id, \.pastedAnswers), axis: .vertical)
                .lineLimit(3...8).fieldBackground().englishField()
            Button("وزّعي السطور على الحقول") { distributePasted() }.buttonStyle(SoftButtonStyle())
        }
        .card()
    }

    private func answerBinding(_ i: Int) -> Binding<String> {
        Binding(
            get: { let a = store.draft(task.id).answers; return i < a.count ? a[i] : "" },
            set: { v in
                store.mutate { p, _, _ in
                    var d = p.drafts[task.id] ?? TaskDraft()
                    while d.answers.count <= i { d.answers.append("") }
                    d.answers[i] = v
                    p.drafts[task.id] = d
                }
            })
    }

    private func guessBinding(_ i: Int) -> Bool {
        let g = store.draft(task.id).guessed
        return i < g.count ? g[i] : false
    }

    private func toggleGuess(_ i: Int) {
        store.mutate { p, _, _ in
            var d = p.drafts[task.id] ?? TaskDraft()
            while d.guessed.count <= i { d.guessed.append(false) }
            d.guessed[i].toggle()
            p.drafts[task.id] = d
        }
    }

    private func distributePasted() {
        let lines = NumberParsing.answerLines(store.draft(task.id).pastedAnswers)
        store.mutate { p, _, _ in
            var d = p.drafts[task.id] ?? TaskDraft()
            while d.answers.count < slots { d.answers.append("") }
            for (i, l) in lines.prefix(slots).enumerated() { d.answers[i] = l }
            p.drafts[task.id] = d
        }
    }

    // MARK: المحاولة

    private var attemptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editingID == nil ? "سجّلي المحاولة" : "تعديل محاولة").font(.app(.headline, bold: true))
            labeled("المصدر أو النموذج") { TextField("مثلًا Listening Practice 2", text: $source).fieldBackground().englishField() }
            Picker("النوع", selection: $kind) {
                ForEach(AttemptKind.allCases, id: \.self) { Text($0.arabicName).tag($0) }
            }.pickerStyle(.menu).frame(minHeight: 44)
            if kind == .interrupted {
                Text("التدريب المتقطّع يُحفظ لكن لا يدخل في قياساتك المتصلة.").font(.app(.footnote)).foregroundStyle(.secondary)
            }
            if isFullListening {
                Text("درجة كل جزء من ١٠").font(.app(.subheadline, bold: true))
                HStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { i in
                        VStack(spacing: 4) {
                            Text("جزء \(ar(i + 1))").font(.app(.caption2)).foregroundStyle(.secondary)
                            TextField("—", text: $parts[i]).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.center)
                                .fieldBackground().englishField()
                        }
                    }
                }
                let ints = parts.map { NumberParsing.int($0) }
                if let t = Scoring.listeningTotal(ints) {
                    Label("المجموع: \(t) / 40", systemImage: "sum").font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent)
                } else {
                    Text("المجموع: لم يُحسب (يلزم إدخال الأجزاء الأربعة)").font(.app(.footnote)).foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 12) {
                    labeled("الصحيح") { TextField("لم تُسجّل", text: $scoreText).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
                    labeled("من") { TextField("عدد الأسئلة", text: $totalText).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
                }
            }
            if isFullReading {
                Text("وقت كل قطعة (دقائق، اختياري)").font(.app(.subheadline, bold: true))
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        TextField("قطعة \(ar(i + 1))", text: $passageTimes[i]).keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.center).fieldBackground().englishField()
                    }
                }
            }
            labeled("أرقام الأسئلة المتروكة") { TextField("مثلًا 4، 9", text: $skippedText).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
            labeled("أرقام الأسئلة المخمّنة") { TextField("مثلًا 2، 5", text: $guessedText).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
            if bookTest != nil {
                Toggle("سبق لي حلّ هذا النموذج", isOn: $familiar).frame(minHeight: 44)
            }
            labeled("مقتطف الدليل (اختياري)") { TextField("الجملة الدالة نصًّا", text: $evidence, axis: .vertical).lineLimit(1...4).fieldBackground().englishField() }
            if let m = message { Text(m).font(.app(.footnote)).foregroundStyle(.orange) }
            HStack {
                Button(editingID == nil ? "احفظي المحاولة" : "احفظي التعديل") { save() }.buttonStyle(PrimaryButtonStyle())
            }
            if editingID != nil {
                HStack {
                    Button("إلغاء التعديل") { resetForm() }.buttonStyle(SoftButtonStyle())
                    Button("احذفي المحاولة", role: .destructive) { confirmDelete = true }.frame(minHeight: 44)
                }
            }
        }
        .card()
        .alert("حذف المحاولة؟", isPresented: $confirmDelete) {
            Button("احذفي", role: .destructive) {
                if let id = editingID { store.mutate { p, _, _ in p.attempts.removeAll { $0.id == id } } }
                resetForm()
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private func labeled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            content()
        }
    }

    private var savedAttempts: some View {
        let list = store.engine.attempts(forTask: task.id, store.progress)
        return Group {
            if !list.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("محاولات محفوظة").font(.app(.headline, bold: true))
                    ForEach(list) { a in
                        Button { load(a) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(rtl(a.source)).font(.app(.subheadline)).foregroundStyle(.primary)
                                    Text("\(a.kind.arabicName) · \(dateText(a.date))").font(.app(.caption)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(scoreLabel(a)).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.accent)
                                    .environment(\.layoutDirection, .leftToRight)
                            }.frame(minHeight: 44)
                        }.buttonStyle(.plain)
                    }
                }
                .card()
            }
        }
    }

    private func scoreLabel(_ a: Attempt) -> String {
        guard let s = a.score, let t = a.total else { return "لم تُسجّل" }
        return "\(s)/\(t)"
    }

    // MARK: التحميل والحفظ

    private func loadDefaults() {
        guard !loaded else { return }
        loaded = true
        resetForm()
    }

    private func resetForm() {
        editingID = nil
        message = nil
        let rec = store.record(task.id)
        if let n = bookTest { source = store.engine.modelName(n) }
        else if let u = rec.usedAlternate { source = u }
        else { source = LinkClassifier.primary(task).first?.link.label ?? task.title }
        if task.id == "d01-t1", rec.usedAlternate != nil { totalText = "8" }
        else { totalText = defaultTotal.map(String.init) ?? "" }
        kind = .firstNew
        scoreText = ""; parts = ["", "", "", ""]; passageTimes = ["", "", ""]
        skippedText = ""; guessedText = ""; evidence = ""; familiar = false
    }

    private func load(_ a: Attempt) {
        editingID = a.id
        source = a.source; kind = a.kind
        scoreText = a.score.map(String.init) ?? ""
        totalText = a.total.map(String.init) ?? ""
        if let ps = a.partScores { parts = ps.map { $0.map(String.init) ?? "" } } else { parts = ["", "", "", ""] }
        passageTimes = (a.passageMinutes ?? []).map { $0.map { String($0) } ?? "" }
        while passageTimes.count < 3 { passageTimes.append("") }
        skippedText = NumberParsing.numbersText(a.skipped)
        guessedText = NumberParsing.numbersText(a.guessedQuestions)
        evidence = a.evidence; familiar = a.familiar
        message = nil
    }

    private func save() {
        message = nil
        var a = Attempt(taskID: task.id, day: day, skill: task.skill, date: Date(),
                        source: source.trimmingCharacters(in: .whitespaces).isEmpty ? task.title : source.trimmingCharacters(in: .whitespaces),
                        kind: kind)
        if let id = editingID { a.id = id; if let old = store.progress.attempts.first(where: { $0.id == id }) { a.date = old.date } }
        a.bookTest = bookTest
        a.familiar = familiar
        a.evidence = evidence
        a.skipped = NumberParsing.questionNumbers(skippedText)
        var guessed = Set(NumberParsing.questionNumbers(guessedText))
        let flags = store.draft(task.id).guessed
        for (i, g) in flags.enumerated() where g && i < slots { guessed.insert(i + 1) }
        a.guessedQuestions = guessed.sorted()

        if isFullListening {
            let ints = parts.map { NumberParsing.int($0) }
            for (i, raw) in parts.enumerated() where !raw.trimmingCharacters(in: .whitespaces).isEmpty {
                guard let v = ints[i], v >= 0, v <= 10 else { message = "درجة كل جزء رقم صحيح من ٠ إلى ١٠."; return }
            }
            a.partScores = ints
            a.total = 40
            a.score = Scoring.listeningTotal(ints)
        } else {
            a.total = NumberParsing.int(totalText)
            if !scoreText.trimmingCharacters(in: .whitespaces).isEmpty {
                guard let s = NumberParsing.int(scoreText) else { message = "اكتبي الدرجة رقمًا صحيحًا."; return }
                guard let t = a.total, t > 0 else { message = "اكتبي عدد الأسئلة (المقام) مع الدرجة."; return }
                guard s >= 0, s <= t else { message = "الدرجة يجب أن تكون بين ٠ و\(ar(t))."; return }
                a.score = s
            }
        }
        if isFullReading {
            let times = passageTimes.map { NumberParsing.double($0) }
            if times.contains(where: { $0 != nil }) { a.passageMinutes = times }
        }
        var ok = false
        store.mutate { p, e, now in
            if kind == .interrupted { var d = p.drafts[task.id] ?? TaskDraft(); d.interrupted = true; p.drafts[task.id] = d }
            ok = e.saveAttempt(a, &p)
            if ok { e.touch(task.id, now: now, &p) }
        }
        if ok { store.toast = "حُفظت المحاولة"; resetForm() }
        else { message = "تعذّر الحفظ: تأكدي من الدرجة والمقام." }
    }
}
