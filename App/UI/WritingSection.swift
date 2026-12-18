import SwiftUI

struct WritingSection: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask

    private var kind: WritingKind { WritingKind.of(taskID: task.id) }

    var body: some View {
        VStack(spacing: 16) {
            if kind == .both {
                WritingPartEditor(task: task, index: 0, title: "المهمة ١ · التقرير", minimum: 150, plannedMinutes: 20, writingTask: 1)
                WritingPartEditor(task: task, index: 1, title: "المهمة ٢ · المقال", minimum: 250, plannedMinutes: 40, writingTask: 2)
            } else {
                WritingPartEditor(task: task, index: 0, title: partTitle, minimum: kind.minimumWords,
                                  plannedMinutes: kind == .report ? 20 : (kind == .essay ? 40 : task.minutes),
                                  writingTask: kind == .report ? 1 : (kind == .essay ? 2 : nil))
            }
            Text("أحصل على التقييم خارج التطبيق: انسخي نصك للمدرّب من زر «انسخي للمدرّب»، ثم أدخلي الدرجة أو ملاحظاتك هنا يدويًا. لا يوجد تصحيح آلي.")
                .font(.app(.footnote)).foregroundStyle(.secondary).padding(.horizontal, 4)
        }
    }

    private var partTitle: String {
        switch kind {
        case .report: return "التقرير"
        case .essay: return "المقال"
        default: return "نصي"
        }
    }
}

struct WritingPartEditor: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask
    let index: Int
    let title: String
    let minimum: Int?
    let plannedMinutes: Int
    let writingTask: Int?

    enum ViewMode: String, CaseIterable { case original = "الأصل", improved = "المحسّنة", both = "جنبًا إلى جنب" }
    @State private var mode: ViewMode = .original
    @State private var message: String?
    @State private var showCriteria = false

    private func part<T>(_ kp: WritableKeyPath<WritingPartDraft, T>) -> Binding<T> {
        Binding(
            get: {
                let d = store.draft(task.id)
                return d.parts[index][keyPath: kp]
            },
            set: { v in
                store.mutate { p, e, now in
                    var d = p.drafts[task.id] ?? TaskDraft()
                    while d.parts.count < 2 { d.parts.append(WritingPartDraft()) }
                    d.parts[index][keyPath: kp] = v
                    p.drafts[task.id] = d
                    if e.record(task.id, p).status == .inProgress { e.touch(task.id, now: now, &p) }
                }
            })
    }

    var body: some View {
        let d = store.draft(task.id).parts[index]
        let words = NumberParsing.wordCount(d.text)
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.app(.headline, bold: true))
                Spacer()
                Text("\(ar(words)) كلمة").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            if let min = minimum, words > 0, words < min {
                Label("أقل من الحد الأدنى (\(ar(min)) كلمة). هذا تنبيه فقط ولا يمنع الحفظ.", systemImage: "exclamationmark.circle")
                    .font(.app(.footnote)).foregroundStyle(.orange)
            } else if minimum != nil {
                Text(rtl("الحد الأدنى \(ar(minimum ?? 0)) كلمة في \(ar(plannedMinutes)) دقيقة")).font(.app(.footnote)).foregroundStyle(.secondary)
            }
            Picker("العرض", selection: $mode) {
                ForEach(ViewMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            editors
            labeled("تعليق المدرّب (الصقيه هنا)") {
                TextField("تعليق", text: part(\.coachComment), axis: .vertical).lineLimit(2...8).fieldBackground()
            }
            DisclosureGroup("ملاحظاتي على معايير الكتابة الأربعة", isExpanded: $showCriteria) {
                VStack(spacing: 10) {
                    criteriaField("الاستجابة للمطلوب", \.criteria.taskResponse)
                    criteriaField("الترابط والتماسك", \.criteria.coherence)
                    criteriaField("المفردات", \.criteria.vocabulary)
                    criteriaField("القواعد", \.criteria.grammar)
                }.padding(.top, 8)
            }
            labeled("إعادة كتابة أضعف فقرة (في أول وقت كتابة تدريبي متاح)") {
                TextField("الفقرة المعاد كتابتها", text: part(\.weakRewrite), axis: .vertical).lineLimit(2...8).fieldBackground().englishField()
            }
            HStack(spacing: 12) {
                labeled("الوقت الفعلي (دقائق)") { TextField("لم يُسجّل", text: part(\.minutes)).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
                labeled("الدرجة من التقييم الخارجي") { TextField("مثل 6.5", text: part(\.bandText)).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
            }
            if let m = message { Text(m).font(.app(.footnote)).foregroundStyle(.orange) }
            Button("احفظي \(title)") { save() }.buttonStyle(SoftButtonStyle())
            savedInfo
        }
        .card()
    }

    @ViewBuilder
    private var editors: some View {
        switch mode {
        case .original: editor("النص الأصلي", part(\.text), min: 180)
        case .improved: editor("النسخة المحسّنة", part(\.improved), min: 180)
        case .both:
            HStack(alignment: .top, spacing: 8) {
                editor("الأصل", part(\.text), min: 220)
                editor("المحسّنة", part(\.improved), min: 220)
            }
        }
    }

    private func editor(_ title: String, _ text: Binding<String>, min: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            TextEditor(text: text)
                .scrollContentBackground(.hidden)
                .frame(minHeight: min)
                .padding(8)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .englishField()
        }
    }

    private func criteriaField(_ title: String, _ kp: WritableKeyPath<WritingPartDraft, String>) -> some View {
        labeled(title) { TextField("ملاحظتي", text: part(kp), axis: .vertical).lineLimit(1...4).fieldBackground() }
    }

    private func labeled<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            content()
        }
    }

    private var savedInfo: some View {
        let saved = store.engine.attempts(forTask: task.id, store.progress).first { $0.writingTask == writingTask && $0.skill == .W }
        return Group {
            if let s = saved {
                Label("آخر حفظ: \(dateText(s.date, time: true)) · \(ar(s.wordCount ?? 0)) كلمة", systemImage: "checkmark.circle").font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
    }

    private func save() {
        message = nil
        let d = store.draft(task.id).parts[index]
        if d.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { message = "اكتبي النص أولًا."; return }
        var band: Double?
        if !d.bandText.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let b = NumberParsing.double(d.bandText), Band.isValid(b) else { message = "الدرجة بين ٠ و٩ بأنصاف الدرجات."; return }
            band = b
        }
        let existing = store.progress.attempts.first { $0.taskID == task.id && $0.skill == .W && $0.writingTask == writingTask }
        var a = existing ?? Attempt(taskID: task.id, day: store.engine.sessionDay(ofTask: task.id, store.progress), skill: .W, date: Date(), source: task.title)
        a.date = Date()
        a.bookTest = store.engine.bookTest(forTask: task.id)
        if let n = a.bookTest { a.source = store.engine.modelName(n) + " · " + title } else { a.source = task.title }
        a.writingTask = writingTask
        a.writingOriginal = d.text
        a.writingImproved = d.improved
        a.coachComment = d.coachComment
        a.wordCount = NumberParsing.wordCount(d.text)
        a.criteria = d.criteria.isEmpty ? nil : d.criteria
        a.weakParagraphRewrite = d.weakRewrite
        a.bandManual = band
        a.evidence = d.evidence
        a.partial = minimum == nil
        if let m = NumberParsing.double(d.minutes), m >= 0 { a.actualSeconds = m * 60 }
        var ok = false
        store.mutate { p, e, now in
            ok = e.saveAttempt(a, &p)
            if ok { e.touch(task.id, now: now, &p) }
        }
        store.toast = ok ? "حُفظ النص" : nil
        if !ok { message = "تعذّر الحفظ." }
    }
}
