import SwiftUI

// MARK: - الأخطاء

struct ErrorEditTarget: Identifiable {
    let id = UUID()
    let existing: ErrorEntry?
}

struct ErrorEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String
    let target: ErrorEditTarget

    @State private var question: String
    @State private var qType: String
    @State private var firstAnswer: String
    @State private var correct: String
    @State private var reason: ErrorReason
    @State private var guessedCorrect: Bool
    @State private var evidence: String
    @State private var plan: String
    @State private var skill: Skill
    @State private var showDetails: Bool
    @State private var confirmDelete = false

    init(taskID: String, target: ErrorEditTarget) {
        self.taskID = taskID
        self.target = target
        let e = target.existing
        _question = State(initialValue: e?.questionNumber ?? "")
        _qType = State(initialValue: e?.questionType ?? "")
        _firstAnswer = State(initialValue: e?.firstAnswer ?? "")
        _correct = State(initialValue: e?.correctAnswer ?? "")
        _reason = State(initialValue: e?.reason ?? .other)
        _guessedCorrect = State(initialValue: e?.guessedCorrect ?? false)
        _evidence = State(initialValue: e?.evidence ?? "")
        _plan = State(initialValue: e?.plan ?? "")
        _skill = State(initialValue: e?.skill ?? .L)
        _showDetails = State(initialValue: !((e?.evidence ?? "").isEmpty && (e?.plan ?? "").isEmpty && (e?.correctAnswer ?? "").isEmpty))
    }

    private var task: PlanTask? { store.catalog.task(taskID) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("السبب (يكفي لحفظ سريع)").font(.app(.headline, bold: true))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                        ForEach(ErrorReason.allCases, id: \.self) { r in
                            Button { reason = r } label: {
                                Text(r.arabicName).font(.app(.subheadline)).multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(reason == r ? Theme.fill : Theme.field, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(reason == r ? Color.white : Color.primary)
                            }
                            .accessibilityAddTraits(reason == r ? .isSelected : [])
                        }
                    }
                    if task?.skill == .LR {
                        Picker("المهارة", selection: $skill) {
                            Text("الاستماع").tag(Skill.L); Text("القراءة").tag(Skill.R)
                        }.pickerStyle(.segmented)
                    }
                    field("رقم السؤال") { TextField("مثلًا 7", text: $question).keyboardType(.numbersAndPunctuation).fieldBackground().englishField() }
                    Toggle("إجابتي صحيحة لكنها كانت تخمينًا", isOn: $guessedCorrect).frame(minHeight: 44)
                    DisclosureGroup("تفاصيل اختيارية", isExpanded: $showDetails) {
                        VStack(alignment: .leading, spacing: 12) {
                            field("نوع السؤال") { TextField("مثل Form completion", text: $qType).fieldBackground().englishField() }
                            field("إجابتي الأولى") { TextField("ما كتبتِه", text: $firstAnswer).fieldBackground().englishField() }
                            field("الصحيح") { TextField("الإجابة الصحيحة", text: $correct).fieldBackground().englishField() }
                            field("الدليل من النص أو التسجيل") { TextField("الجملة الدالة", text: $evidence, axis: .vertical).lineLimit(1...5).fieldBackground().englishField() }
                            field("ما سأفعله لاحقًا") { TextField("خطوة قصيرة", text: $plan, axis: .vertical).lineLimit(1...4).fieldBackground() }
                        }.padding(.top, 8)
                    }
                    Button("احفظي") { save() }.buttonStyle(PrimaryButtonStyle())
                    if target.existing != nil {
                        Button("احذفي الخطأ", role: .destructive) { confirmDelete = true }.frame(minHeight: 44)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(target.existing == nil ? "خطأ جديد" : "تعديل خطأ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .alert("حذف الخطأ؟", isPresented: $confirmDelete) {
                Button("احذفي", role: .destructive) {
                    if let id = target.existing?.id { store.mutate { p, e, _ in e.deleteError(id, &p) } }
                    dismiss()
                }
                Button("إلغاء", role: .cancel) {}
            }
            .onAppear {
                if target.existing == nil, let t = task { skill = t.skill == .LR ? .L : t.skill }
            }
        }
    }

    private func field<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) { Text(title).font(.app(.caption)).foregroundStyle(.secondary); content() }
    }

    private func save() {
        store.mutate { p, e, now in
            var entry = target.existing ?? ErrorEntry(taskID: taskID, day: e.sessionDay(ofTask: taskID, p), skill: skill, date: now)
            entry.skill = skill
            entry.questionNumber = NumberParsing.normalize(question)
            entry.questionType = qType
            entry.firstAnswer = firstAnswer
            entry.correctAnswer = correct
            entry.reason = reason
            entry.guessedCorrect = guessedCorrect
            entry.evidence = evidence
            entry.plan = plan
            _ = e.saveError(entry, &p)
            e.touch(taskID, now: now, &p)
        }
        store.toast = "حُفظ الخطأ"
        dismiss()
    }
}

// MARK: - العبارات

struct PhraseEditorSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String?
    @State private var text = ""
    @State private var meaning = ""
    @State private var example = ""
    @State private var message: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("عبارة مفيدة من أخطائك أو من النص، مع معناها وجملة من عندك.").font(.app(.subheadline)).foregroundStyle(.secondary)
                    TextField("العبارة بالإنجليزية", text: $text).fieldBackground().englishField()
                    TextField("المعنى بالعربية", text: $meaning).fieldBackground()
                    TextField("جملة من عندك", text: $example, axis: .vertical).lineLimit(1...4).fieldBackground().englishField()
                    if let m = message { Text(m).font(.app(.footnote)).foregroundStyle(.orange) }
                    Button("احفظي العبارة") { save() }.buttonStyle(PrimaryButtonStyle())
                    Text("ستظهر لك مراجعة بعد جلسة وبعد ثلاث جلسات، داخل وقت الجلسة.").font(.app(.caption)).foregroundStyle(.secondary)
                }.padding(16)
            }
            .background(Theme.background)
            .navigationTitle("عبارة جديدة").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }

    private func save() {
        var ok = false
        store.mutate { p, e, now in
            let day = taskID.map { e.sessionDay(ofTask: $0, p) } ?? (e.currentSessionDay(p) ?? 1)
            ok = e.addPhrase(Phrase(text: text.trimmingCharacters(in: .whitespacesAndNewlines), meaning: meaning, example: example, day: day, taskID: taskID, date: now), &p)
        }
        if ok { store.toast = "حُفظت العبارة"; dismiss() }
        else { message = "المسموح ثلاث عبارات في اليوم، أو أن النص فارغ." }
    }
}

// MARK: - الملاحظات

struct NoteEditorBody: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID?
    let taskID: String?
    @State private var currentID: UUID?
    @State private var text = ""
    @State private var favorite = false
    @State private var general = false
    @State private var loaded = false
    @State private var confirmDelete = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let id = taskID ?? existingTaskID, let t = store.catalog.task(id) {
                Label(general ? "ملاحظة عامة" : rtl("مرتبطة بـ «\(t.title)»"), systemImage: general ? "note.text" : "link").font(.app(.footnote)).foregroundStyle(.secondary)
            }
            TextEditor(text: $text)
                .focused($focused)
                .scrollContentBackground(.hidden)
                .padding(10)
                .frame(minHeight: 220)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Toggle("مفضّلة", isOn: $favorite).frame(minHeight: 44)
            if taskID != nil || existingTaskID != nil {
                Toggle("ملاحظة عامة (غير مرتبطة بمهمة)", isOn: $general).frame(minHeight: 44)
            }
            if currentID != nil {
                Button("احذفي الملاحظة", role: .destructive) { confirmDelete = true }.frame(minHeight: 44)
            }
            Text("تُحفظ تلقائيًا أثناء الكتابة.").font(.app(.caption)).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(16)
        .background(Theme.background)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let id = noteID, let n = store.progress.notes.first(where: { $0.id == id }) {
                currentID = n.id; text = n.text; favorite = n.favorite; general = n.taskID == nil
            } else { focused = true }
        }
        .onChange(of: text) { _, _ in persist() }
        .onChange(of: favorite) { _, _ in persist() }
        .onChange(of: general) { _, _ in persist() }
        .onDisappear { persist(); store.saveNow() }
        .alert("حذف الملاحظة؟", isPresented: $confirmDelete) {
            Button("احذفي", role: .destructive) {
                if let id = currentID { store.mutate { p, _, _ in p.notes.removeAll { $0.id == id } } }
                currentID = nil; text = ""
                dismiss()
            }
            Button("إلغاء", role: .cancel) {}
        }
    }

    private var existingTaskID: String? {
        guard let id = currentID ?? noteID else { return nil }
        return store.progress.notes.first { $0.id == id }?.taskID
    }

    private func persist() {
        guard loaded else { return }
        var newID: UUID?
        store.mutate { p, e, now in
            if let id = currentID, let i = p.notes.firstIndex(where: { $0.id == id }) {
                p.notes[i].text = text
                p.notes[i].favorite = favorite
                p.notes[i].updated = now
                if general { p.notes[i].taskID = nil; p.notes[i].day = nil; p.notes[i].skill = nil }
            } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                newID = e.addNote(text: text, taskID: general ? nil : taskID, now: now, favorite: favorite, &p)
            }
        }
        if let n = newID { currentID = n }
    }
}

struct NoteEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID?
    let taskID: String?
    var body: some View {
        NavigationStack {
            NoteEditorBody(noteID: noteID, taskID: taskID)
                .navigationTitle(noteID == nil ? "ملاحظة سريعة" : "ملاحظة").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
        }
    }
}

struct NoteEditorView: View {
    let noteID: UUID
    var body: some View {
        NoteEditorBody(noteID: noteID, taskID: nil)
            .navigationTitle("ملاحظة").navigationBarTitleDisplayMode(.inline)
    }
}

struct PasteCoachSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String
    @State private var text = ""

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("انسخي ردّ المدرّب في ChatGPT ثم الصقيه هنا. تبقى درجات محاولتك الأصلية كما هي، ولا يوجد اتصال آلي.").font(.app(.subheadline)).foregroundStyle(.secondary)
                Button { if let s = UIPasteboard.general.string { text = s } } label: { Label("الصقي من الحافظة", systemImage: "doc.on.clipboard") }
                    .buttonStyle(SoftButtonStyle())
                Text("معاينة").font(.app(.caption)).foregroundStyle(.secondary)
                TextEditor(text: $text).scrollContentBackground(.hidden).padding(10).frame(minHeight: 240)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).englishField()
                Button("احفظي كملاحظة مرتبطة بالمهمة") {
                    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    store.mutate { p, e, now in _ = e.addNote(text: text, taskID: taskID, now: now, fromCoach: true, &p) }
                    store.toast = "حُفظت ملاحظة المدرّب"
                    dismiss()
                }.buttonStyle(PrimaryButtonStyle())
                Spacer()
            }
            .padding(16).background(Theme.background)
            .navigationTitle("ملاحظة المدرّب").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }
}
