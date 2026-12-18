import SwiftUI

struct LogView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSettings = false

    var body: some View {
        let p = store.progress
        let e = store.engine
        NavigationStack {
            List {
                Section { header }
                Section { baselineCard }
                Section {
                    NavigationLink { ResultsView() } label: { row("النتائج", "chart.bar", count: p.attempts.count) }
                    NavigationLink { ErrorsListView() } label: { row("الأخطاء", "exclamationmark.triangle", count: p.errors.count) }
                    NavigationLink { NotesListView() } label: { row("ملاحظاتي", "note.text", count: p.notes.count) }
                    NavigationLink { PhrasesListView() } label: { row("عباراتي", "text.quote", count: p.phrases.count) }
                    NavigationLink { VocabHomeView() } label: { row("المفردات", "character.book.closed", count: vocabStudied(p)) }
                }
                if e.completedSessionCount(p) == 30 {
                    Section {
                        NavigationLink { ScrollView { MonthSummaryCard().padding() }.background(Theme.background).navigationTitle("ملخص الشهر") } label: {
                            Label("ملخص الشهر", systemImage: "flag.checkered")
                        }.frame(minHeight: 44)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("سجلي")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }.accessibilityLabel("الإعدادات")
                }
            }
            .sheet(isPresented: $showSettings) {
                SettingsView().environmentObject(store).environment(\.layoutDirection, .rightToLeft)
            }
        }
    }

    private func vocabStudied(_ p: AppProgress) -> Int { p.vocab.words.values.filter { $0.studied }.count }

    private func row(_ title: String, _ icon: String, count: Int) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            Text(ar(count)).foregroundStyle(.secondary)
        }.frame(minHeight: 48)
    }

    private var header: some View {
        let p = store.progress
        let e = store.engine
        let reasons = e.topReasons(p, limit: 2)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(ar(e.completedSessionCount(p))) من ٣٠").font(.app(.title2, bold: true))
                Text("جلسة مكتملة").font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            Text("الوقت الفعلي: \(p.timeLogs.isEmpty && p.activeTimer == nil ? "لم يُسجّل" : ArabicFormat.hoursMinutes(seconds: e.totalActualSeconds(p, now: Date())))")
                .font(.app(.subheadline))
            if reasons.isEmpty {
                Text("أكثر أسباب الأخطاء: لم تُسجّل").font(.app(.subheadline)).foregroundStyle(.secondary)
            } else {
                Text(rtl("أكثر أسباب الأخطاء: " + reasons.map { "\($0.reason.arabicName) (\(ar($0.count)))" }.joined(separator: "، "))).font(.app(.subheadline))
            }
            Button { store.tab = .today } label: { Label("كمّلي من مكانك", systemImage: "arrow.uturn.left") }
                .buttonStyle(SoftButtonStyle())
        }
        .padding(.vertical, 4)
    }

    private var baselineCard: some View {
        let b = store.catalog.plan.baseline
        let g = store.catalog.plan.goal
        return VStack(alignment: .leading, spacing: 8) {
            Text("درجتي السابقة").font(.app(.headline, bold: true))
            HStack {
                Text("الإجمالي \(Band.text(b.overall))")
                Spacer()
                Text("L \(Band.text(b.L)) · R \(Band.text(b.R)) · W \(Band.text(b.W)) · S \(Band.text(b.S))").environment(\.layoutDirection, .leftToRight)
            }.font(.app(.subheadline))
            Text("الهدف: \(Band.text(g.overall)) إجمالًا. مسار تدريبي مستهدف L \(Band.text(g.L)) · R \(Band.text(g.R)) · W \(Band.text(g.W)) · S \(Band.text(g.S)). مثال يحقق المتوسط المطلوب، وليس شرط قبول جامعة ولا تنبؤًا بنتيجتك.")
                .font(.app(.caption)).foregroundStyle(.secondary)
        }.padding(.vertical, 4)
    }
}

// MARK: - الفلترة

struct LogFilter: Equatable {
    var skill: Skill?
    var day: Int?
    var status: ReviewStatus?
}

struct FilterBar: View {
    @Binding var filter: LogFilter
    var showStatus = false
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button("كل المهارات") { filter.skill = nil }
                    ForEach([Skill.L, .R, .W, .S], id: \.self) { s in Button(s.arabicName) { filter.skill = s } }
                } label: { chip(filter.skill?.arabicName ?? "المهارة", active: filter.skill != nil) }
                Menu {
                    Button("كل الجلسات") { filter.day = nil }
                    ForEach(1...30, id: \.self) { d in Button("الجلسة \(ar(d))") { filter.day = d } }
                } label: { chip(filter.day.map { "الجلسة \(ar($0))" } ?? "الجلسة", active: filter.day != nil) }
                if showStatus {
                    Menu {
                        Button("كل الحالات") { filter.status = nil }
                        ForEach([ReviewStatus.open, .treated, .resolved, .backlog], id: \.self) { s in Button(s.arabicName) { filter.status = s } }
                    } label: { chip(filter.status?.arabicName ?? "وضع المراجعة", active: filter.status != nil) }
                }
            }
            .padding(.horizontal, 16)
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    private func chip(_ t: String, active: Bool) -> some View {
        Text(t).font(.app(.subheadline, bold: true))
            .padding(.horizontal, 14).frame(minHeight: 44)
            .foregroundStyle(active ? Color.white : Theme.accent)
            .background(active ? Theme.fill : Theme.accent.opacity(0.10), in: Capsule())
    }
}

// MARK: - النتائج

struct ResultsView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = LogFilter()
    @State private var query = ""

    var body: some View {
        let p = store.progress
        let e = store.engine
        let attempts = p.attempts.filter { a in
            (filter.skill == nil || a.skill == filter.skill) && (filter.day == nil || a.day == filter.day)
                && (query.isEmpty || a.source.localizedCaseInsensitiveContains(query) || a.evidence.localizedCaseInsensitiveContains(query) || a.note.localizedCaseInsensitiveContains(query))
        }.sorted { $0.date > $1.date }
        List {
            FilterBar(filter: $filter)
            Section("القياسات الكاملة الأولى (من ٤٠)") {
                measurementRows(skill: .L)
                measurementRows(skill: .R)
                Text("لا تدخل هنا الإعادة ولا التدريب المتقطّع ولا المراجعة، ولا يُخلط بين نماذج أو أيام مختلفة لصنع إجمالي.").font(.app(.caption)).foregroundStyle(.secondary)
            }
            Section("درجات Band للنماذج (يدوية)") {
                ForEach(1...4, id: \.self) { n in
                    NavigationLink { ScrollView { ModelBandsCard(model: n).padding() }.background(Theme.background).navigationTitle("النموذج \(ar(n))") } label: {
                        HStack {
                            Text("النموذج \(ar(n))")
                            Spacer()
                            Text(e.overallForModel(n, p).map { "\(Band.text($0)) · تقدير تدريب" } ?? "لم تُسجّل").font(.app(.footnote)).foregroundStyle(.secondary)
                        }.frame(minHeight: 44)
                    }
                }
            }
            Section("كل المحاولات") {
                if attempts.isEmpty { Text("لا توجد محاولات مسجّلة بعد.").foregroundStyle(.secondary).frame(minHeight: 44) }
                ForEach(attempts) { a in
                    NavigationLink { AttemptDetailView(attemptID: a.id) } label: { attemptRow(a) }
                }
            }
        }
        .navigationTitle("النتائج")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "ابحثي في المصدر أو الدليل")
    }

    @ViewBuilder
    private func measurementRows(skill: Skill) -> some View {
        let list = Scoring.fullMeasurements(store.progress.attempts, skill: skill)
        if list.isEmpty {
            HStack { Text(skill.arabicName); Spacer(); Text("لم تُسجّل").foregroundStyle(.secondary) }.frame(minHeight: 44)
        } else {
            ForEach(list) { a in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("\(skill.arabicName) · \(rtl(a.source))").font(.app(.subheadline))
                        Spacer()
                        Text("\(a.score ?? 0)/40").font(.subheadline.weight(.semibold).monospacedDigit()).environment(\.layoutDirection, .leftToRight)
                    }
                    ProgressView(value: Double(a.score ?? 0), total: 40).tint(Theme.accent)
                    Text(dateText(a.date) + (a.familiar ? " · سبق حلّه" : "")).font(.app(.caption)).foregroundStyle(.secondary)
                }.padding(.vertical, 4)
            }
        }
    }

    private func attemptRow(_ a: Attempt) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(rtl(a.source)).font(.app(.subheadline))
                Text("\(a.skill.arabicName) · \(a.kind.arabicName) · \(dateText(a.date))").font(.app(.caption)).foregroundStyle(.secondary)
            }
            Spacer()
            if let s = a.score, let t = a.total { Text("\(s)/\(t)").font(.subheadline.monospacedDigit()).environment(\.layoutDirection, .leftToRight) }
            else if let b = a.bandManual { Text(Band.text(b)).font(.app(.subheadline)) }
            else if let w = a.wordCount { Text("\(ar(w)) كلمة").font(.app(.caption)).foregroundStyle(.secondary) }
            else { Text("لم تُسجّل").font(.app(.caption)).foregroundStyle(.secondary) }
        }.frame(minHeight: 48)
    }
}

struct AttemptDetailView: View {
    @EnvironmentObject var store: AppStore
    let attemptID: UUID
    var body: some View {
        if let a = store.progress.attempts.first(where: { $0.id == attemptID }) {
            List {
                Section {
                    kv("المصدر", a.source); kv("المهارة", a.skill.arabicName); kv("النوع", a.kind.arabicName)
                    kv("التاريخ", dateText(a.date, time: true)); kv("الجلسة", ar(a.day))
                    if let s = a.score, let t = a.total { kv("الدرجة", "\(s)/\(t)") } else { kv("الدرجة", "لم تُسجّل") }
                    if let ps = a.partScores { kv("الأجزاء", ps.map { $0.map(String.init) ?? "—" }.joined(separator: " · ")) }
                    if !a.skipped.isEmpty { kv("متروكة", NumberParsing.numbersText(a.skipped)) }
                    if !a.guessedQuestions.isEmpty { kv("مخمّنة", NumberParsing.numbersText(a.guessedQuestions)) }
                    if let b = a.bandManual { kv("Band (يدوي)", Band.text(b)) }
                    if a.familiar { kv("ملاحظة", "سبق لي حلّه") }
                }
                if !a.evidence.isEmpty { Section("الدليل") { EnglishText(text: a.evidence) } }
                if !a.writingOriginal.isEmpty {
                    Section("النص الأصلي (\(ar(a.wordCount ?? 0)) كلمة)") { EnglishText(text: a.writingOriginal) }
                    if !a.writingImproved.isEmpty { Section("النسخة المحسّنة") { EnglishText(text: a.writingImproved) } }
                    if !a.coachComment.isEmpty { Section("تعليق المدرّب") { Text(rtl(a.coachComment)) } }
                    if let c = a.criteria, !c.isEmpty {
                        Section("معايير الكتابة") {
                            kv("الاستجابة", c.taskResponse); kv("الترابط", c.coherence); kv("المفردات", c.vocabulary); kv("القواعد", c.grammar)
                        }
                    }
                }
                if !a.transcript.isEmpty { Section("نص إجابتي") { EnglishText(text: a.transcript) } }
                Section {
                    Button("احذفي المحاولة", role: .destructive) {
                        store.mutate { p, _, _ in p.attempts.removeAll { $0.id == attemptID } }
                    }.frame(minHeight: 44)
                }
            }
            .navigationTitle("تفاصيل المحاولة").navigationBarTitleDisplayMode(.inline)
        } else {
            Text("المحاولة غير موجودة.").foregroundStyle(.secondary)
        }
    }
    private func kv(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).foregroundStyle(.secondary); Spacer(); Text(rtl(v)).multilineTextAlignment(.leading) }
    }
}

// MARK: - الأخطاء

struct ErrorsListView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = LogFilter()
    @State private var query = ""
    @State private var edit: (taskID: String, target: ErrorEditTarget)?

    var body: some View {
        let list = store.progress.errors.filter { e in
            (filter.skill == nil || e.skill == filter.skill) && (filter.day == nil || e.day == filter.day) && (filter.status == nil || e.status == filter.status)
                && (query.isEmpty || e.evidence.localizedCaseInsensitiveContains(query) || e.questionType.localizedCaseInsensitiveContains(query)
                    || e.firstAnswer.localizedCaseInsensitiveContains(query) || e.correctAnswer.localizedCaseInsensitiveContains(query)
                    || e.reason.arabicName.contains(query) || e.plan.localizedCaseInsensitiveContains(query))
        }.sorted { $0.date > $1.date }
        List {
            FilterBar(filter: $filter, showStatus: true)
            if let d = store.engine.drillSuggestion(store.progress) {
                Section("تدريب مقترح") {
                    Text(rtl("تكرّر «\(d.reason.arabicName)» في \(d.skill.arabicName) (\(ar(d.count)) مرات). \(d.text)")).font(.app(.subheadline))
                }
            }
            Section {
                if list.isEmpty { Text("لا أخطاء مسجّلة.").foregroundStyle(.secondary).frame(minHeight: 44) }
                ForEach(list) { e in
                  if let wid = e.vocabWordID {
                    NavigationLink { VocabWordDetailView(wordID: wid) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rtl(e.questionType)).font(.app(.subheadline))
                            Text(rtl("اخترتِ «\(e.firstAnswer)» والصحيح «\(e.correctAnswer)»")).font(.app(.caption)).foregroundStyle(.secondary)
                            Text("الجلسة \(ar(e.day)) · \(e.status.arabicName)").font(.app(.caption)).foregroundStyle(.secondary)
                        }.frame(minHeight: 48, alignment: .leading)
                    }
                  } else {
                    Button { edit = (e.taskID, ErrorEditTarget(existing: e)) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(rtl("\(e.skill.arabicName) · سؤال \(e.questionNumber.isEmpty ? "—" : e.questionNumber) · \(e.reason.arabicName)")).font(.app(.subheadline)).foregroundStyle(.primary)
                            Text("الجلسة \(ar(e.day)) · \(e.status.arabicName)\(e.guessedCorrect ? " · صحيح بتخمين" : "")").font(.app(.caption)).foregroundStyle(.secondary)
                        }.frame(minHeight: 48, alignment: .leading)
                    }
                  }
                }
            }
        }
        .navigationTitle("الأخطاء").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "ابحثي في الأخطاء")
        .sheet(isPresented: Binding(get: { edit != nil }, set: { if !$0 { edit = nil } })) {
            if let ed = edit {
                ErrorEditorSheet(taskID: ed.taskID, target: ed.target).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
            }
        }
    }
}

// MARK: - الملاحظات

struct NotesListView: View {
    @EnvironmentObject var store: AppStore
    @State private var filter = LogFilter()
    @State private var query = ""
    @State private var onlyFavorites = false
    @State private var newNote = false
    @State private var deleteID: UUID?

    var body: some View {
        let list = store.progress.notes.filter { n in
            (filter.skill == nil || n.skill == filter.skill) && (filter.day == nil || n.day == filter.day)
                && (!onlyFavorites || n.favorite) && (query.isEmpty || n.text.localizedCaseInsensitiveContains(query))
        }.sorted { $0.updated > $1.updated }
        List {
            FilterBar(filter: $filter)
            Toggle("المفضّلة فقط", isOn: $onlyFavorites).frame(minHeight: 44)
            Section {
                if list.isEmpty { Text("لا ملاحظات.").foregroundStyle(.secondary).frame(minHeight: 44) }
                ForEach(list) { n in
                    NavigationLink { NoteEditorView(noteID: n.id) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rtl(n.text)).lineLimit(3).multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                if n.favorite { Image(systemName: "star.fill").foregroundStyle(.yellow) }
                                if n.fromCoach { Text("من المدرّب") }
                                Text(n.day.map { "الجلسة \(ar($0))" } ?? "عامة")
                                if let s = n.skill { Text("· \(s.arabicName)") }
                                Text("· \(dateText(n.date))")
                            }.font(.app(.caption)).foregroundStyle(.secondary)
                        }.frame(minHeight: 48, alignment: .leading)
                    }
                    .swipeActions {
                        Button("احذفي", role: .destructive) { deleteID = n.id }
                    }
                }
            }
        }
        .navigationTitle("ملاحظاتي").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "ابحثي في الملاحظات")
        .toolbar { ToolbarItem(placement: .topBarLeading) { Button { newNote = true } label: { Image(systemName: "plus") }.accessibilityLabel("ملاحظة عامة") } }
        .sheet(isPresented: $newNote) {
            NoteEditorSheet(noteID: nil, taskID: nil).environmentObject(store).environment(\.layoutDirection, .rightToLeft)
        }
        .alert("حذف الملاحظة؟", isPresented: Binding(get: { deleteID != nil }, set: { if !$0 { deleteID = nil } })) {
            Button("احذفي", role: .destructive) {
                if let id = deleteID { store.mutate { p, _, _ in p.notes.removeAll { $0.id == id } } }
                deleteID = nil
            }
            Button("إلغاء", role: .cancel) { deleteID = nil }
        }
    }
}

// MARK: - العبارات

struct PhrasesListView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var add = false
    @State private var deleteID: UUID?

    var body: some View {
        let e = store.engine
        let day = store.currentDay ?? 30
        let due = Set(e.duePhrases(day: day, store.progress).map { $0.phrase.id })
        let list = store.progress.phrases.filter { query.isEmpty || $0.text.localizedCaseInsensitiveContains(query) || $0.meaning.contains(query) }
            .sorted { $0.date > $1.date }
        List {
            if list.isEmpty { Text("لا عبارات بعد. تُضاف من مهام التصحيح في الاستماع.").foregroundStyle(.secondary).frame(minHeight: 44) }
            ForEach(list) { ph in
                VStack(alignment: .leading, spacing: 4) {
                    EnglishText(text: ph.text, font: .headline)
                    if !ph.meaning.isEmpty { Text(rtl(ph.meaning)).font(.app(.subheadline)) }
                    if !ph.example.isEmpty { EnglishText(text: ph.example, font: .subheadline) }
                    HStack(spacing: 6) {
                        Text("الجلسة \(ar(ph.day))")
                        if due.contains(ph.id) { Text("· مراجعة مستحقة").foregroundStyle(.orange) }
                        else if ph.doneSteps.contains(1) && ph.doneSteps.contains(3) { Text("· تمت المراجعتان").foregroundStyle(Theme.mint) }
                    }.font(.app(.caption)).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .swipeActions { Button("احذفي", role: .destructive) { deleteID = ph.id } }
            }
        }
        .navigationTitle("عباراتي").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "ابحثي في العبارات")
        .toolbar { ToolbarItem(placement: .topBarLeading) { Button { add = true } label: { Image(systemName: "plus") }.accessibilityLabel("أضيفي عبارة") } }
        .sheet(isPresented: $add) { PhraseEditorSheet(taskID: nil).environmentObject(store).environment(\.layoutDirection, .rightToLeft) }
        .alert("حذف العبارة؟", isPresented: Binding(get: { deleteID != nil }, set: { if !$0 { deleteID = nil } })) {
            Button("احذفي", role: .destructive) {
                if let id = deleteID { store.mutate { p, _, _ in p.phrases.removeAll { $0.id == id } } }
                deleteID = nil
            }
            Button("إلغاء", role: .cancel) { deleteID = nil }
        }
    }
}
