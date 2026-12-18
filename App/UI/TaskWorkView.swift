import SwiftUI

/// شاشة العمل على مهمة: النتيجة، الملاحظات، الأخطاء، الكتابة، المحادثة.
struct TaskWorkView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String
    @State private var showCoach = false
    @State private var showNote = false
    @State private var showPasteCoach = false
    @State private var errorEdit: ErrorEditTarget?
    @State private var phraseSheet = false

    private var task: PlanTask { store.catalog.task(taskID) ?? store.catalog.allTasks[0] }

    var body: some View {
        let rec = store.record(taskID)
        ScrollView {
            VStack(spacing: 16) {
                header(rec: rec)
                TimerRow(taskID: taskID).card()
                skillSection
                if task.skill == .L || task.skill == .R || task.skill == .LR { errorsSection }
                if task.skill == .W || task.skill == .S { errorsSection }
                if task.skill == .L && task.mode != .mock { phrasesSection }
                if store.engine.bookTest(forTask: taskID) != nil && (task.skill == .W || task.skill == .S || task.skill == .LR) {
                    ModelBandsCard(model: store.engine.bookTest(forTask: taskID) ?? 1)
                }
                notesSection
                actions(rec: rec)
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .navigationTitle(rtl(task.title))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showCoach) {
            CoachSheet(taskID: taskID, day: store.engine.sessionDay(ofTask: taskID, store.progress))
                .environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(isPresented: $showNote) {
            NoteEditorSheet(noteID: nil, taskID: taskID).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(isPresented: $showPasteCoach) {
            PasteCoachSheet(taskID: taskID).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(item: $errorEdit) { target in
            ErrorEditorSheet(taskID: taskID, target: target).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .sheet(isPresented: $phraseSheet) {
            PhraseEditorSheet(taskID: taskID).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .onDisappear { store.saveNow() }
    }

    // MARK: الرأس

    private func header(rec: TaskRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SkillBadge(skill: task.skill)
                Text(task.mode.arabicName).font(.app(.caption, bold: true)).foregroundStyle(.secondary)
                Spacer()
                StatusMark(status: rec.status).font(.app(.caption))
            }
            Text(rtl(task.instruction)).font(.app(.body)).lineSpacing(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            BookTestChip(task: task)
            LinksSection(task: task)
        }
        .card()
    }

    // MARK: حسب المهارة

    @ViewBuilder
    private var skillSection: some View {
        switch task.skill {
        case .L, .R: ListeningReadingSection(task: task)
        case .LR: ReviewScoresSection(task: task)
        case .W: WritingSection(task: task)
        case .S: SpeakingSection(task: task)
        }
    }

    // MARK: الأخطاء

    private var errorsSection: some View {
        let list = store.progress.errors.filter { $0.taskID == taskID }.sorted { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("الأخطاء").font(.app(.headline, bold: true))
                Spacer()
                Button { errorEdit = ErrorEditTarget(existing: nil) } label: { Label("سجّلي خطأ", systemImage: "plus") }
                    .buttonStyle(SoftButtonStyle())
            }
            if list.isEmpty {
                Text("لا أخطاء مسجّلة لهذه المهمة. يكفي اختيار السبب لحفظ سريع.").font(.app(.footnote)).foregroundStyle(.secondary)
            }
            ForEach(list) { e in
                Button { errorEdit = ErrorEditTarget(existing: e) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rtl("سؤال \(e.questionNumber.isEmpty ? "—" : e.questionNumber) · \(e.reason.arabicName)\(e.guessedCorrect ? " · صحيح بتخمين" : "")")).font(.app(.subheadline)).foregroundStyle(.primary)
                            Text(e.status.arabicName).font(.app(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.left").font(.app(.footnote)).foregroundStyle(.tertiary)
                    }.frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
        }
        .card()
    }

    private var phrasesSection: some View {
        let list = store.progress.phrases.filter { $0.taskID == taskID }
        let day = store.engine.sessionDay(ofTask: taskID, store.progress)
        let left = max(0, 3 - store.progress.phrases.filter { $0.day == day }.count)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("عباراتي").font(.app(.headline, bold: true))
                Spacer()
                Button { phraseSheet = true } label: { Label("أضيفي عبارة", systemImage: "plus") }
                    .buttonStyle(SoftButtonStyle()).disabled(left == 0)
            }
            Text("في آخر ٥ دقائق من التصحيح: حتى ثلاث عبارات مفيدة اليوم. المتاح: \(ar(left)).").font(.app(.footnote)).foregroundStyle(.secondary)
            ForEach(list) { ph in
                VStack(alignment: .leading, spacing: 2) {
                    EnglishText(text: ph.text, font: .subheadline.weight(.semibold))
                    if !ph.meaning.isEmpty { Text(rtl(ph.meaning)).font(.app(.caption)).foregroundStyle(.secondary) }
                }
            }
        }
        .card()
    }

    // MARK: الملاحظات

    private var notesSection: some View {
        let list = store.progress.notes.filter { $0.taskID == taskID }.sorted { $0.date > $1.date }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ملاحظاتي").font(.app(.headline, bold: true))
                Spacer()
                Button { showNote = true } label: { Label("ملاحظة", systemImage: "plus") }.buttonStyle(SoftButtonStyle())
            }
            ForEach(list) { n in
                NavigationLink { NoteEditorView(noteID: n.id) } label: {
                    HStack(alignment: .top) {
                        if n.fromCoach { Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(Theme.accent) }
                        Text(rtl(n.text)).lineLimit(3).multilineTextAlignment(.leading).foregroundStyle(.primary)
                        Spacer()
                        if n.favorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                    }.frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
            Button { showPasteCoach = true } label: { Label("الصقي ملاحظة المدرّب", systemImage: "doc.on.clipboard") }
                .buttonStyle(SoftButtonStyle())
        }
        .card()
    }

    // MARK: الإجراءات

    private func actions(rec: TaskRecord) -> some View {
        VStack(spacing: 10) {
            if rec.status != .done {
                Button("احفظي وأنهي المهمة") {
                    store.mutate { p, e, now in e.complete(taskID, now: now, &p) }
                    store.focusTaskID = nil
                    store.toast = "تم حفظ المهمة"
                    dismiss()
                }.buttonStyle(PrimaryButtonStyle(mint: true))
            } else {
                Button("تراجعي عن الإكمال") { store.mutate { p, e, now in e.undoComplete(taskID, now: now, &p) } }
                    .buttonStyle(SoftButtonStyle())
            }
            HStack {
                Button { showCoach = true } label: { Label("انسخي للمدرّب", systemImage: "doc.on.clipboard") }.buttonStyle(SoftButtonStyle())
                if rec.status != .done {
                    Button {
                        store.mutate { p, e, now in e.deferTask(taskID, now: now, &p) }
                        store.focusTaskID = nil
                        dismiss()
                    } label: { Label("أجّلي", systemImage: "clock.arrow.circlepath") }.buttonStyle(SoftButtonStyle())
                }
            }
        }
    }
}

// MARK: - تصحيح LR المشترك

struct ReviewScoresSection: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask
    @State private var lText = ""
    @State private var rText = ""
    @State private var message: String?
    @State private var loaded = false

    private var day: Int { store.engine.sessionDay(ofTask: task.id, store.progress) }
    private var model: Int? { store.engine.bookTest(forTask: task.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("درجتا النموذج").font(.app(.headline, bold: true))
            if let m = model {
                Text("تُحفظ الدرجتان على محاولة النموذج \(ar(m)) نفسها دون تكرارها.").font(.app(.footnote)).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    scoreField("الاستماع / ٤٠", $lText)
                    scoreField("القراءة / ٤٠", $rText)
                }
                Button("احفظي الدرجتين") { save(m) }.buttonStyle(SoftButtonStyle())
                if let msg = message { Text(msg).font(.app(.footnote)).foregroundStyle(.orange) }
            } else {
                Text("لا يرتبط هذا التصحيح بنموذج من الكتاب. استعملي الأخطاء والملاحظات.").font(.app(.footnote)).foregroundStyle(.secondary)
            }
        }
        .card()
        .onAppear {
            guard !loaded, let m = model else { return }
            loaded = true
            if let s = store.engine.modelAttempt(bookTest: m, skill: .L, store.progress)?.score { lText = String(s) }
            if let s = store.engine.modelAttempt(bookTest: m, skill: .R, store.progress)?.score { rText = String(s) }
        }
    }

    private func scoreField(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            TextField("لم تُسجّل", text: text).keyboardType(.numbersAndPunctuation).fieldBackground().englishField()
        }
    }

    private func save(_ m: Int) {
        var errors: [String] = []
        let entries: [(Skill, String)] = [(.L, lText), (.R, rText)]
        for (skill, text) in entries {
            guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            guard let s = NumberParsing.int(text), s >= 0, s <= 40 else { errors.append("درجة \(skill.arabicName) يجب أن تكون بين ٠ و٤٠"); continue }
            store.mutate { p, e, now in
                let sourceTask = store.catalog.day(store.catalog.baseDayOfTask[task.id] ?? day).tasks.first { $0.skill == skill }?.id ?? task.id
                var a = e.modelAttempt(bookTest: m, skill: skill, p)
                    ?? Attempt(taskID: sourceTask, day: day, skill: skill, date: now, source: e.modelName(m))
                a.bookTest = m; a.score = s; a.total = 40
                if a.partScores != nil && skill == .L { a.partScores = nil }
                _ = e.saveAttempt(a, &p)
            }
        }
        message = errors.isEmpty ? nil : errors.joined(separator: "، ")
        if errors.isEmpty { store.toast = "حُفظت الدرجتان" }
    }
}

// MARK: - درجات Band للنموذج

struct ModelBandsCard: View {
    @EnvironmentObject var store: AppStore
    let model: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("درجات النموذج \(ar(model)) (Band)").font(.app(.headline, bold: true))
            Text("أدخلي الدرجات التي حصلتِ عليها من تقييم خارجي. لا نخمّن Band من مدة التدريب أو من نتيجة جزئية.").font(.app(.footnote)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                bandField("الاستماع", \.L)
                bandField("القراءة", \.R)
                bandField("الكتابة", \.W)
                bandField("المحادثة", \.S)
            }
            if let o = store.engine.overallForModel(model, store.progress) {
                Label("المتوسط: \(Band.text(o)) (تقدير تدريب)", systemImage: "equal.circle").font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent)
            } else {
                Text("المتوسط: لم يُحسب (يلزم إدخال الدرجات الأربع).").font(.app(.footnote)).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func bandField(_ title: String, _ kp: WritableKeyPath<ModelBands, Double?>) -> some View {
        let binding = Binding<String>(
            get: {
                let v = (store.progress.modelBands[String(model)] ?? ModelBands())[keyPath: kp]
                return v.map { Band.text($0) } ?? ""
            },
            set: { text in
                store.mutate { p, _, now in
                    var m = p.modelBands[String(model)] ?? ModelBands()
                    if text.trimmingCharacters(in: .whitespaces).isEmpty { m[keyPath: kp] = nil }
                    else if let v = NumberParsing.double(text), Band.isValid(v) { m[keyPath: kp] = v }
                    else { return }
                    m.date = now
                    p.modelBands[String(model)] = m
                }
            })
        return VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.app(.caption)).foregroundStyle(.secondary)
            BandTextField(binding: binding)
        }
    }
}

/// حقل يقبل الكتابة الحرة ثم يطبّق القيمة عند اكتمال رقم صالح (نصف درجة).
struct BandTextField: View {
    let binding: Binding<String>
    @State private var text = ""
    @State private var started = false
    var body: some View {
        TextField("لم تُسجّل", text: $text)
            .keyboardType(.numbersAndPunctuation).fieldBackground().englishField()
            .onAppear { if !started { text = binding.wrappedValue; started = true } }
            .onChange(of: text) { _, new in binding.wrappedValue = new }
    }
}
