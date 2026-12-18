import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @State private var showCoach = false
    @State private var showMini = false
    @State private var showQuickNote = false
    @State private var pushWork = false
    @State private var confirmFinish = false
    @State private var confirmShortClose = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let day = store.currentDay {
                        sessionContent(day: day)
                    } else {
                        MonthSummaryCard()
                        VocabReviewCard()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("اليوم")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $pushWork) {
                if let t = store.displayedTask { TaskWorkView(taskID: t.id) }
            }
            .sheet(isPresented: $showCoach) {
                CoachSheet(taskID: store.displayedTask?.id, day: store.currentDay ?? 1)
                    .environmentObject(store).environment(\.layoutDirection, .rightToLeft)
            }
            .sheet(isPresented: $showMini) {
                MiniSheet(day: store.currentDay ?? 1)
                    .environmentObject(store).environment(\.layoutDirection, .rightToLeft)
            }
            .sheet(isPresented: $showQuickNote) {
                NoteEditorSheet(noteID: nil, taskID: store.displayedTask?.id)
                    .environmentObject(store).environment(\.layoutDirection, .rightToLeft)
            }
        }
    }

    @ViewBuilder
    private func sessionContent(day: Int) -> some View {
        SessionHeader(day: day)
        VocabTodayCard(day: day)
        VocabReviewCard()
        if let msg = comebackMessage { Text(msg).font(.app(.footnote)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
        if let task = store.displayedTask {
            TaskCard(task: task, day: day, onOpenWork: { pushWork = true })
        } else {
            finishCard(day: day)
        }
        if let undo = lastDone(day: day) { undoRow(undo) }
        if store.engine.quickPracticeVisible(day: day, store.progress) { QuickPracticeCard(day: day) }
        DueReviewsCard(day: day)
        RestOfSession(day: day)
        quickActions(day: day)
        if day == 30 && store.engine.isExamTomorrow(store.progress, now: Date()) { examEveCard(day: day) }
    }

    private var comebackMessage: String? {
        guard let d = store.engine.daysSinceLastActivity(store.progress, now: Date()), d >= 5, store.progress.startedAt != nil else { return nil }
        return "أهلًا بعودتك. فتحنا لك الخطوة نفسها التي توقفتِ عندها."
    }

    private func lastDone(day: Int) -> PlanTask? {
        let ts = store.engine.tasks(day: day, store.progress)
        return ts.filter { store.record($0.id).status == .done }
            .max { (store.record($0.id).completedAt ?? .distantPast) < (store.record($1.id).completedAt ?? .distantPast) }
    }

    private func undoRow(_ t: PlanTask) -> some View {
        HStack {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
            Text(rtl("أنجزتِ «\(t.title)»")).font(.app(.footnote)).lineLimit(1)
            Spacer()
            Button("تراجعي") {
                store.mutate { p, e, now in e.undoComplete(t.id, now: now, &p) }
            }.font(.app(.footnote, bold: true)).frame(minHeight: 44)
        }
        .padding(.horizontal, 14)
        .background(Theme.mintSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func finishCard(day: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("أنجزتِ مهام هذه الجلسة", systemImage: "checkmark.seal.fill").font(.app(.headline, bold: true)).foregroundStyle(Theme.mint)
            Text("حين تكونين جاهزة، أنهي الجلسة. لن ننتقل للجلسة التالية قبل ذلك.").font(.app(.subheadline)).foregroundStyle(.secondary)
            Button("أنهي الجلسة \(ar(day))") { confirmFinish = true }.buttonStyle(PrimaryButtonStyle(mint: true))
            Button("نسخ ملخص الجلسة للمدرّب") {
                copyToPasteboard(store.coach.sessionSummary(day: day, store.progress, now: Date()))
                store.toast = "تم النسخ"
            }.buttonStyle(SoftButtonStyle())
        }
        .card()
        .alert("أنهي الجلسة \(ar(day))؟", isPresented: $confirmFinish) {
            Button("أنهي") { store.mutate { p, e, now in e.finishSession(day: day, now: now, &p) }; store.focusTaskID = nil }
            Button("لاحقًا", role: .cancel) {}
        }
    }

    private func quickActions(day: Int) -> some View {
        VStack(spacing: 0) {
            actionRow("ملاحظة سريعة", "square.and.pencil") { showQuickNote = true }
            Divider().padding(.leading, 48)
            actionRow("انسخي للمدرّب", "doc.on.clipboard") { showCoach = true }
            Divider().padding(.leading, 48)
            actionRow("معي ٣٠ دقيقة", "clock") { showMini = true }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
    }

    private func actionRow(_ title: String, _ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).frame(width: 28).foregroundStyle(Theme.accent)
                Text(title).foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.left").font(.app(.footnote)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func examEveCard(day: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("عشية الاختبار", systemImage: "moon.stars").font(.app(.headline, bold: true))
            Text("إن كان وقتك ضيقًا، يكفي ختام مختصر: ١٠ دقائق لمراجعة أهم ثلاثة أخطاء، ثم تجهيز الهوية والتأكد من الموعد. لا نسجّل إنجازًا للمهام المتروكة.")
                .font(.app(.subheadline)).foregroundStyle(.secondary)
            Button("سجّلي الختام المختصر") { confirmShortClose = true }.buttonStyle(SoftButtonStyle())
        }
        .card()
        .alert("تسجيل ختام مختصر؟", isPresented: $confirmShortClose) {
            Button("سجّلي") { store.mutate { p, e, now in e.shortClose(day: day, now: now, &p) } }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("تُغلق الجلسة ٣٠ بوصفها ختامًا مختصرًا، وتبقى المهام غير المنجزة كما هي.") }
    }
}

// MARK: - رأس الجلسة

struct SessionHeader: View {
    @EnvironmentObject var store: AppStore
    let day: Int

    var body: some View {
        let e = store.engine
        let p = store.progress
        let total = e.tasks(day: day, p).count
        let done = e.doneCount(day: day, p)
        let remaining = e.remainingMinutes(day: day, p)
        let actual = e.actualSeconds(day: day, p, now: Date())
        VStack(alignment: .leading, spacing: 10) {
            Text(store.catalog.plan.groups[store.catalog.day(day).week - 1]).font(.app(.caption)).foregroundStyle(.secondary)
            Text("الجلسة \(ar(day)) من ٣٠").font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent)
            Text(rtl(store.catalog.day(day).title)).font(.app(.title2, bold: true)).fixedSize(horizontal: false, vertical: true)
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(Theme.mint)
                .accessibilityLabel("تقدّم الجلسة")
                .accessibilityValue("\(ar(done)) من \(ar(total)) مهام")
            HStack {
                Text("أنجزتِ \(ar(done)) من \(ar(total))")
                Spacer()
                Text("المتبقي المخطّط: \(ArabicFormat.minutes(remaining))")
            }
            .font(.app(.footnote)).foregroundStyle(.secondary)
            if actual >= 60 {
                Text("الوقت الفعلي المسجّل: \(ArabicFormat.hoursMinutes(seconds: actual))").font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
        .card()
    }
}

// MARK: - باقي الجلسة

struct RestOfSession: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    @State private var open = false

    var body: some View {
        let tasks = store.engine.tasks(day: day, store.progress)
        let current = store.displayedTask?.id
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup(isExpanded: $open) {
                VStack(spacing: 0) {
                    ForEach(Array(tasks.enumerated()), id: \.element.id) { idx, t in
                        if t.id != current {
                            NavigationLink { TaskWorkView(taskID: t.id) } label: { row(idx: idx, t: t) }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    if store.record(t.id).status != .done {
                                        Button("اجعليها مهمة الآن") { store.focusTaskID = t.id }
                                    }
                                }
                            if idx < tasks.count - 1 { Divider() }
                        }
                    }
                }
                .padding(.top, 6)
            } label: {
                Text("باقي الجلسة").font(.app(.headline, bold: true)).foregroundStyle(.primary)
                    .frame(minHeight: 44, alignment: .leading)
            }
        }
        .card()
    }

    private func row(idx: Int, t: PlanTask) -> some View {
        let r = store.record(t.id)
        return HStack(spacing: 10) {
            Text(ar(idx + 1)).font(.app(.footnote, bold: true)).foregroundStyle(.secondary).frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text(rtl(t.title)).font(.app(.subheadline)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                Text("\(t.skill.arabicName) · \(ArabicFormat.minutes(t.minutes))").font(.app(.caption)).foregroundStyle(.secondary)
            }
            Spacer()
            StatusMark(status: r.status).labelStyle(.iconOnly)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(r.status.arabicName)
    }
}

// MARK: - اختبري فهمك

struct QuickPracticeCard: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    @State private var answer = ""
    @State private var revealed = false

    var body: some View {
        let qp = store.catalog.day(day).quickPractice
        let outcome = store.progress.quickPractice[DayKey.key(day)]
        VStack(alignment: .leading, spacing: 12) {
            Label("اختبري فهمك", systemImage: "lightbulb").font(.app(.headline, bold: true))
            Text(rtl(qp.question)).font(.app(.body)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            if outcome == nil {
                TextField("إجابتك (اختياري)", text: $answer, axis: .vertical).fieldBackground().englishField()
                if !revealed {
                    Button("اكشفي الحل والسبب") { revealed = true }.buttonStyle(SoftButtonStyle())
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("الحل").font(.app(.caption, bold: true)).foregroundStyle(.secondary)
                        Text(rtl(qp.answer)).font(.app(.body, bold: true))
                        Text(rtl(qp.why)).font(.app(.subheadline)).foregroundStyle(.secondary)
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.mintSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    HStack {
                        Button("فهمتها") { set(.understood) }.buttonStyle(SoftButtonStyle())
                        Button("راجعيها لاحقًا") { set(.later) }.buttonStyle(SoftButtonStyle())
                    }
                }
            } else {
                Label(outcome == .understood ? "فهمتها" : "للمراجعة لاحقًا", systemImage: outcome == .understood ? "checkmark.circle" : "bookmark")
                    .font(.app(.subheadline)).foregroundStyle(.secondary)
            }
            Text("مراجعة اختيارية تُحتسب داخل وقت الجلسة، وليست مهمة إضافية ولا اختبارًا رسميًا. قراءة الحل لا تغني عن الاستماع الفعلي.")
                .font(.app(.caption)).foregroundStyle(.secondary)
        }
        .card()
    }

    private func set(_ o: QuickPracticeOutcome) {
        store.mutate { p, _, _ in p.quickPractice[DayKey.key(day)] = o }
    }
}

// MARK: - المراجعات المستحقة

struct DueReviewsCard: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    @State private var revealed: Set<UUID> = []

    var body: some View {
        let e = store.engine
        let p = store.progress
        let phrases = e.duePhrases(day: day, p)
        let retests = e.dueRetests(day: day, p)
        let drill = e.drillSuggestion(p)
        if !phrases.isEmpty || !retests.isEmpty || drill != nil {
            VStack(alignment: .leading, spacing: 14) {
                Label("مراجعات داخل وقت الجلسة", systemImage: "arrow.triangle.2.circlepath").font(.app(.headline, bold: true))
                if let d = drill { drillView(d) }
                ForEach(retests) { r in retestView(r) }
                ForEach(phrases) { item in phraseView(item.phrase, step: item.step) }
            }
            .card()
        }
    }

    private func drillView(_ d: DrillSuggestion) -> some View {
        let isNow = d.targetDay == day
        return VStack(alignment: .leading, spacing: 6) {
            Text(rtl("تكرّر سبب «\(d.reason.arabicName)» في \(d.skill.arabicName) \(ar(d.count)) مرات")).font(.app(.subheadline, bold: true))
            Text(rtl("تدريب واحد في أول ١٥ دقيقة من \(isNow ? "هذه الجلسة" : "أقرب جلسة تدريب عادية (الجلسة \(ar(d.targetDay ?? day)))"): \(d.text) ثم سؤال جديد من مهمة اليوم أو من المدرّب."))
                .font(.app(.footnote)).foregroundStyle(.secondary)
            if isNow {
                Button("تمّ التدريب") {
                    store.mutate { p, e, now in e.markTreated(skill: d.skill, reason: d.reason, day: day, now: now, &p) }
                }.buttonStyle(SoftButtonStyle())
            }
        }
    }

    private func retestView(_ r: ErrorEntry) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(rtl("إعادة اختبار: سؤال \(r.questionNumber.isEmpty ? "سابق" : r.questionNumber) · \(r.skill.arabicName) · \(r.reason.arabicName)")).font(.app(.subheadline, bold: true))
            if !r.correctAnswer.isEmpty || !r.evidence.isEmpty {
                Text(rtl("حاولي استرجاع الصحيح قبل المراجعة. الدليل: \(r.evidence.isEmpty ? "لم يُسجّل" : r.evidence)")).font(.app(.footnote)).foregroundStyle(.secondary)
            }
            HStack {
                Button("تمكّنت") { store.mutate { p, e, _ in e.resolveError(r.id, &p) } }.buttonStyle(SoftButtonStyle())
                Button("ما زال صعبًا") { store.mutate { p, e, _ in e.reopenError(r.id, &p) } }.buttonStyle(SoftButtonStyle())
            }
        }
    }

    private func phraseView(_ ph: Phrase, step: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(rtl("مراجعة عبارة (+\(ar(step)))")).font(.app(.caption, bold: true)).foregroundStyle(.secondary)
            EnglishText(text: ph.text, font: .headline)
            if revealed.contains(ph.id) {
                if !ph.meaning.isEmpty { Text(rtl(ph.meaning)).font(.app(.subheadline)) }
                if !ph.example.isEmpty { EnglishText(text: ph.example, font: .subheadline) }
                Button("راجعتها") { store.mutate { p, e, _ in e.confirmPhrase(ph.id, step: step, &p) } }.buttonStyle(SoftButtonStyle())
            } else {
                Text("تذكّري المعنى قبل الكشف").font(.app(.footnote)).foregroundStyle(.secondary)
                Button("اكشفي") { revealed.insert(ph.id) }.buttonStyle(SoftButtonStyle())
            }
        }
    }
}

// MARK: - ملخص الشهر

struct MonthSummaryCard: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("أنهيتِ الجلسات الثلاثين", systemImage: "flag.checkered").font(.app(.title3, bold: true)).foregroundStyle(Theme.mint)
            Text("هذا ملخص الشهر. يمكنك الرجوع لأي يوم من تبويب الخطة، وبياناتك كلها في سجلي.").foregroundStyle(.secondary)
            MonthSummaryBody()
        }
        .card()
    }
}

struct MonthSummaryBody: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        let p = store.progress
        let e = store.engine
        VStack(alignment: .leading, spacing: 8) {
            Text("الجلسات المنتهية: \(ar(e.completedSessionCount(p))) من ٣٠")
            Text("الوقت الفعلي المسجّل: \(ArabicFormat.hoursMinutes(seconds: e.totalActualSeconds(p, now: Date())))")
            Text("آخر قياس: \(store.coach.measurementText(p))")
            ForEach(Array(e.topReasons(p, limit: 3).enumerated()), id: \.offset) { _, r in
                Text(rtl("خطأ متكرر: \(r.reason.arabicName) (\(ar(r.count)))"))
            }
            Text("الهدف: ٦٫٥ إجمالًا. هذه معلومات تدريب وليست تنبؤًا بنتيجتك.").font(.app(.footnote)).foregroundStyle(.secondary)
        }
        .font(.app(.subheadline))
    }
}
