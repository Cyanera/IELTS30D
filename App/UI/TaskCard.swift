import SwiftUI

/// بطاقة المهمة الحالية في «اليوم».
struct TaskCard: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask
    let day: Int
    let onOpenWork: () -> Void
    @State private var showEditTime = false

    var body: some View {
        let rec = store.record(task.id)
        let tasks = store.engine.tasks(day: day, store.progress)
        let number = (tasks.firstIndex { $0.id == task.id } ?? 0) + 1
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("المهمة \(ar(number)) · \(ArabicFormat.minutes(task.minutes))").font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent)
                Spacer()
                SkillBadge(skill: task.skill)
            }
            Text(rtl(task.title)).font(.app(.title3, bold: true)).fixedSize(horizontal: false, vertical: true)
            if rec.status == .deferred {
                Label("مؤجلة. تظهر هنا في ختام الجلسة", systemImage: "clock.arrow.circlepath").font(.app(.footnote)).foregroundStyle(.orange)
            }
            if rec.creditedMinutes > 0 && rec.status != .done {
                Text("أُنجز \(ArabicFormat.minutes(rec.creditedMinutes)) من \(ArabicFormat.minutes(task.minutes))").font(.app(.footnote)).foregroundStyle(Theme.mint)
            }
            BookTestChip(task: task)
            Text(rtl(task.instruction)).font(.app(.body)).lineSpacing(4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            if task.links.isEmpty && store.engine.bookTest(forTask: task.id) == nil {
                Text("لا يوجد رابط لهذه المهمة: السؤال داخل التعليمات أو يعتمد على تمرين سابق.").font(.app(.caption)).foregroundStyle(.secondary)
            }
            LinksSection(task: task)
            TimerRow(taskID: task.id)
            primaryButton(rec: rec)
            HStack {
                Button { onOpenWork() } label: { Label("سجّلي النتيجة والملاحظات", systemImage: "square.and.pencil") }
                    .buttonStyle(SoftButtonStyle())
                Spacer()
                menu(rec: rec)
            }
        }
        .card(padding: 18)
        .editTimeAlert(isPresented: $showEditTime, taskID: task.id)
    }

    private func hasWork(_ rec: TaskRecord) -> Bool {
        let draft = store.draft(task.id)
        if !draft.isEmpty { return true }
        if !store.engine.attempts(forTask: task.id, store.progress).isEmpty { return true }
        if rec.creditedMinutes > 0 { return true }
        return store.engine.actualSeconds(taskID: task.id, store.progress, now: Date()) >= 60
    }

    @ViewBuilder
    private func primaryButton(rec: TaskRecord) -> some View {
        switch rec.status {
        case .notStarted, .deferred:
            Button("ابدئي") {
                store.mutate { p, e, now in e.start(task.id, now: now, &p) }
            }.buttonStyle(PrimaryButtonStyle())
        case .inProgress:
            if hasWork(rec) {
                Button("احفظي وأنهي المهمة") { finish() }.buttonStyle(PrimaryButtonStyle(mint: true))
            } else {
                Button("كمّلي") { onOpenWork() }.buttonStyle(PrimaryButtonStyle())
            }
        case .done:
            Button("تراجعي عن الإكمال") {
                store.mutate { p, e, now in e.undoComplete(task.id, now: now, &p) }
            }.buttonStyle(SoftButtonStyle())
        }
    }

    private func finish() {
        store.mutate { p, e, now in e.complete(task.id, now: now, &p) }
        store.focusTaskID = nil
        store.toast = "تم حفظ المهمة"
    }

    private func menu(rec: TaskRecord) -> some View {
        Menu {
            if rec.status != .done {
                Button { store.mutate { p, e, now in e.deferTask(task.id, now: now, &p) }; store.focusTaskID = nil } label: {
                    Label("أجّلي المهمة", systemImage: "clock.arrow.circlepath")
                }
            }
            Button { showEditTime = true } label: { Label("عدّلي الوقت الفعلي", systemImage: "timer") }
            Button { finish() } label: { Label("احفظي وأنهي المهمة", systemImage: "checkmark.circle") }
        } label: {
            Image(systemName: "ellipsis.circle").font(.app(.title3)).frame(width: 44, height: 44)
        }
        .accessibilityLabel("خيارات المهمة")
    }
}

/// يعرض رقم نموذج الكتاب والقسم حتى دون رابط.
struct BookTestChip: View {
    @EnvironmentObject var store: AppStore
    let task: PlanTask
    var body: some View {
        if let n = store.engine.bookTest(forTask: task.id) {
            let section: String = {
                switch task.skill {
                case .L: return "قسم الاستماع"
                case .R: return "قسم القراءة"
                case .W: return "قسم الكتابة"
                case .S: return "قسم المحادثة"
                case .LR: return "تصحيح الاستماع والقراءة"
                }
            }()
            let familiar = store.engine.modelAttempt(bookTest: n, skill: task.skill, store.progress)?.familiar ?? false
            HStack(spacing: 8) {
                Image(systemName: "books.vertical")
                Text(rtl("Barron’s Academic · النموذج \(ar(n)) · \(section)"))
                if familiar { Text("· سبق حلّه").foregroundStyle(.orange) }
            }
            .font(.app(.footnote, bold: true)).foregroundStyle(Theme.accent)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

struct EditTimeModifier: ViewModifier {
    @EnvironmentObject var store: AppStore
    @Binding var isPresented: Bool
    let taskID: String
    @State private var text = ""
    func body(content: Content) -> some View {
        content.alert("الوقت الفعلي بالدقائق", isPresented: $isPresented) {
            TextField("مثلًا ٢٥", text: $text).keyboardType(.numbersAndPunctuation)
            Button("احفظي") {
                if let m = NumberParsing.double(text), m >= 0, m < 1000 {
                    store.mutate { p, e, now in e.setActualMinutes(taskID: taskID, minutes: m, now: now, &p) }
                }
                text = ""
            }
            Button("إلغاء", role: .cancel) { text = "" }
        } message: { Text("اكتبي إجمالي الوقت الذي استغرقته المهمة فعليًا.") }
    }
}
extension View {
    func editTimeAlert(isPresented: Binding<Bool>, taskID: String) -> some View {
        modifier(EditTimeModifier(isPresented: isPresented, taskID: taskID))
    }
}

// MARK: - الروابط

struct LinksSection: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openURL) private var openURL
    let task: PlanTask
    @State private var fallbackOpen = false

    var body: some View {
        let primary = LinkClassifier.primary(task)
        let alts = LinkClassifier.alternate(task)
        let showFallback = !task.links.isEmpty || task.skill == .L
        VStack(alignment: .leading, spacing: 10) {
            ForEach(primary) { item in linkRow(item) }
            if showFallback {
                DisclosureGroup(isExpanded: $fallbackOpen) {
                    fallbackContent(alts: alts).padding(.top, 8)
                } label: {
                    Text("الرابط ما فتح؟").font(.app(.subheadline, bold: true)).foregroundStyle(Theme.accent).frame(minHeight: 44, alignment: .leading)
                }
            }
        }
    }

    private func open(_ urlString: String) {
        store.prepareToLeave(taskID: task.id)
        if let u = URL(string: urlString) { openURL(u) }
    }

    private func roleName(_ r: LinkRole) -> String {
        switch r { case .lesson: return "درس"; case .exercise: return "تمرين"; case .alternate: return "بديل" }
    }

    private func linkRow(_ item: ClassifiedLink) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                if task.links.count > 1 { Text(roleName(item.role)).font(.app(.caption2, bold: true)).foregroundStyle(.secondary) }
                Text(rtl(item.link.label)).font(.app(.subheadline, bold: true)).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            Button {
                copyToPasteboard(item.link.url); store.toast = "تم نسخ الرابط"
            } label: { Image(systemName: "doc.on.doc").frame(width: 44, height: 44) }
                .accessibilityLabel("انسخي رابط \(item.link.label)")
            Button("افتحي") { open(item.link.url) }.buttonStyle(SoftButtonStyle())
        }
        .padding(.horizontal, 12).padding(.vertical, 4)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func fallbackContent(alts: [ClassifiedLink]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let used = store.record(task.id).usedAlternate {
                Label("البديل المستخدم: \(used)", systemImage: "arrow.triangle.branch").font(.app(.footnote)).foregroundStyle(Theme.mint)
            }
            if task.id == "d01-t1" { firstTaskFallback }
            ForEach(alts) { item in
                HStack {
                    Text(rtl(item.link.label)).font(.app(.subheadline))
                    Spacer()
                    Button("افتحي") { markUsed(item.link.label); open(item.link.url) }.buttonStyle(SoftButtonStyle())
                }
            }
            if task.skill == .L && task.id != "d01-t1" {
                Button { markUsed("المجلس الثقافي البريطاني"); open(store.catalog.plan.resources[3].url) } label: {
                    Label("بديل المجلس الثقافي البريطاني", systemImage: "arrow.up.right.square")
                }.buttonStyle(SoftButtonStyle())
                Text("لا تستبدلي السماع بنص مكتوب وتحتسبيه قياسًا.").font(.app(.caption)).foregroundStyle(.secondary)
            }
            if task.links.contains(where: { $0.url.contains("/lesson/") }) {
                Button {
                    copyToPasteboard(store.coach.writtenExampleRequest(taskID: task.id, store.progress)); store.toast = "تم النسخ"
                } label: { Label("انسخي طلب مثال مكتوب للمدرّب", systemImage: "doc.on.clipboard") }.buttonStyle(SoftButtonStyle())
            }
        }
    }

    private var firstTaskFallback: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("إن تعذّر Listening Practice 2: استخدمي «حجز الدورة الصيفية» بدلًا منه بمقام ٨ أسئلة، ثم «حجز الفندق» في المهمة الثالثة.")
                .font(.app(.footnote)).foregroundStyle(.secondary)
            if let summer = store.catalog.task("d01-t3")?.links.first {
                Button {
                    store.mutate { p, e, now in
                        var r = e.record("d01-t1", p); r.usedAlternate = "حجز الدورة الصيفية (٨ أسئلة)"; p.tasks["d01-t1"] = r
                        var r3 = e.record("d01-t3", p); r3.usedAlternate = "حجز الفندق"; p.tasks["d01-t3"] = r3
                    }
                    open(summer.url)
                } label: { Label("افتحي حجز الدورة الصيفية", systemImage: "arrow.up.right.square") }.buttonStyle(SoftButtonStyle())
            }
        }
    }

    private func markUsed(_ label: String) {
        store.mutate { p, e, _ in
            var r = e.record(task.id, p); r.usedAlternate = label; p.tasks[task.id] = r
        }
    }
}

// MARK: - المؤقت

struct TimerRow: View {
    @EnvironmentObject var store: AppStore
    let taskID: String
    @State private var confirmReset = false
    @State private var confirmSwitch = false
    @State private var showEdit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                clock(now: ctx.date)
            }
            controls
        }
        .padding(12)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .alert("إعادة ضبط المؤقت؟", isPresented: $confirmReset) {
            Button("أعيدي الضبط", role: .destructive) { store.mutate { p, e, _ in e.resetTimer(&p) } }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("يعود عدّاد المؤقت الحالي إلى الصفر. الوقت المسجّل سابقًا يبقى.") }
        .alert("مؤقت جارٍ لمهمة أخرى", isPresented: $confirmSwitch) {
            Button("احفظي وقتها وابدئي هنا") { store.mutate { p, e, now in e.startTimer(taskID, now: now, &p) } }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("يوجد مؤقت واحد نشط فقط. سنحفظ الوقت المنقضي للمهمة الأخرى.") }
        .editTimeAlert(isPresented: $showEdit, taskID: taskID)
    }

    private func clock(now: Date) -> some View {
        let e = store.engine
        let p = store.progress
        let total = e.actualSeconds(taskID: taskID, p, now: now)
        let planned = store.catalog.task(taskID)?.minutes ?? 0
        let over = total >= Double(planned * 60) && planned > 0
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("الوقت الفعلي").font(.app(.caption)).foregroundStyle(.secondary)
                Text(ArabicFormat.clock(total)).font(.system(.title2, design: .rounded).monospacedDigit().weight(.semibold))
                    .environment(\.layoutDirection, .leftToRight)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("المخطّط").font(.app(.caption)).foregroundStyle(.secondary)
                Text(ArabicFormat.minutes(planned)).font(.app(.subheadline))
                if over { Text("تجاوزتِ المخطّط").font(.app(.caption2)).foregroundStyle(.orange) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("الوقت الفعلي \(Int(total / 60)) دقيقة، المخطّط \(planned) دقيقة")
    }

    private var controls: some View {
        let t = store.progress.activeTimer
        let mine = t?.taskID == taskID
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], alignment: .leading, spacing: 8) {
            if !mine {
                Button("شغّلي المؤقت") {
                    if t != nil { confirmSwitch = true }
                    else { store.mutate { p, e, now in e.startTimer(taskID, now: now, &p) } }
                }.buttonStyle(SoftButtonStyle())
            } else if t?.isRunning == true {
                Button("إيقاف مؤقت") { store.mutate { p, e, now in e.pauseTimer(now: now, &p) } }.buttonStyle(SoftButtonStyle())
            } else {
                Button("استئناف") { store.mutate { p, e, now in e.resumeTimer(now: now, &p) } }.buttonStyle(SoftButtonStyle())
            }
            if mine {
                Button("حفظ الوقت") { store.mutate { p, e, now in e.stopAndLogTimer(now: now, &p) }; store.toast = "حُفظ الوقت" }.buttonStyle(SoftButtonStyle())
                Button("تصفير") { confirmReset = true }.buttonStyle(SoftButtonStyle())
            }
            Button("تعديل") { showEdit = true }.buttonStyle(SoftButtonStyle())
        }
    }
}
