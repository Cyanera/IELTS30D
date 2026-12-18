import SwiftUI

struct PlanView: View {
    @EnvironmentObject var store: AppStore
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            List {
                summarySection
                ForEach(Array(store.catalog.plan.groups.enumerated()), id: \.offset) { gi, name in
                    Section {
                        ForEach(store.catalog.days.filter { $0.week == gi + 1 }) { d in
                            NavigationLink { SessionDetailView(day: d.day) } label: { SessionRow(day: d.day) }
                        }
                    } header: {
                        Text(rtl(name)).font(.app(.subheadline, bold: true)).textCase(nil)
                    }
                }
                Section {
                    DisclosureGroup("المصادر المرجعية") {
                        ForEach(store.catalog.plan.resources, id: \.url) { r in ResourceRow(resource: r) }
                    }
                    .frame(minHeight: 44)
                } footer: {
                    Text("للرجوع فقط. تدريب اليوم تجدينه في تبويب اليوم دون حاجة لهذه القائمة.")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("الخطة")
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

    private var summarySection: some View {
        let e = store.engine
        let done = e.completedSessionCount(store.progress)
        return Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("أنهيتِ \(ar(done)) من ٣٠ جلسة").font(.app(.headline, bold: true))
                ProgressView(value: Double(done), total: 30).tint(Theme.mint).accessibilityLabel("تقدّم الخطة")
                Text("الرقم هو ما يحكم تقدّمك، حتى لو تجاوز التدريب ثلاثين يومًا تقويميًا.").font(.app(.caption)).foregroundStyle(.secondary)
                if done == 30 {
                    NavigationLink { ScrollView { MonthSummaryCard().padding() }.background(Theme.background).navigationTitle("ملخص الشهر") } label: {
                        Label("ملخص الشهر", systemImage: "flag.checkered")
                    }.frame(minHeight: 44)
                }
            }.padding(.vertical, 4)
        }
    }
}

struct SessionRow: View {
    @EnvironmentObject var store: AppStore
    let day: Int
    var body: some View {
        let e = store.engine
        let p = store.progress
        let d = store.catalog.day(day)
        let closed = e.isClosed(day: day, p)
        let current = e.currentSessionDay(p) == day
        let total = e.tasks(day: day, p).count
        let done = e.doneCount(day: day, p)
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(closed ? Theme.mintSoft : Theme.accent.opacity(0.08))
                if closed { Image(systemName: "checkmark").font(.app(.footnote, bold: true)).foregroundStyle(Theme.mint) }
                else { Text(ar(day)).font(.app(.footnote, bold: true)).foregroundStyle(Theme.accent) }
            }.frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(rtl(d.title)).font(.app(.subheadline, bold: true)).multilineTextAlignment(.leading)
                HStack(spacing: 6) {
                    Text(ArabicFormat.minutes(e.plannedMinutes(day: day, p)))
                    Text("· \(ar(done))/\(ar(total))")
                    if let n = d.bookTest { Text("· نموذج \(ar(n))").foregroundStyle(Theme.accent) }
                    if current { Text("· الحالية").foregroundStyle(Theme.mint).fontWeight(.semibold) }
                }.font(.app(.caption)).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("الجلسة \(day)، \(d.title)")
        .accessibilityValue(closed ? "منتهية" : "\(done) من \(total) مهام")
    }
}

struct ResourceRow: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openURL) private var openURL
    let resource: PlanResource
    var body: some View {
        HStack {
            Text(rtl(resource.label)).font(.app(.subheadline))
            Spacer()
            Button { copyToPasteboard(resource.url); store.toast = "تم نسخ الرابط" } label: { Image(systemName: "doc.on.doc").frame(width: 44, height: 44) }
                .accessibilityLabel("انسخي الرابط")
            Button("افتحي") { if let u = URL(string: resource.url) { openURL(u) } }.buttonStyle(SoftButtonStyle())
        }.buttonStyle(.plain)
    }
}

struct SessionDetailView: View {
    @EnvironmentObject var store: AppStore
    let day: Int

    private func sessionSubtitle(_ d: PlanDay, _ e: Engine, _ p: AppProgress) -> String {
        var s = ArabicFormat.minutes(e.plannedMinutes(day: day, p))
        if let n = d.bookTest { s += " · Barron’s Academic · النموذج " + ar(n) }
        return s
    }

    var body: some View {
        let e = store.engine
        let p = store.progress
        let d = store.catalog.day(day)
        let tasks = e.tasks(day: day, p)
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(rtl(d.title)).font(.app(.title3, bold: true))
                    Text(sessionSubtitle(d, e, p)).font(.app(.subheadline)).foregroundStyle(.secondary)
                    if let s = p.sessionStarted[DayKey.key(day)] { Text("بدأتِ في \(dateText(s))").font(.app(.caption)).foregroundStyle(.secondary) }
                    if let c = p.sessionClosed[DayKey.key(day)] { Text("أُنهيت في \(dateText(c))").font(.app(.caption)).foregroundStyle(Theme.mint) }
                    if p.shortCloseDays.contains(day) { Text("ختام مختصر").font(.app(.caption)).foregroundStyle(.orange) }
                    Text("فتح الجلسة للقراءة لا يغيّر موضع استئنافك.").font(.app(.caption)).foregroundStyle(.secondary)
                }
            }
            Section {
                NavigationLink { VocabDayView(day: day) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "character.book.closed").foregroundStyle(Theme.accent).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("مفردات اليوم").font(.app(.subheadline))
                            Text("١٠ كلمات · \(ArabicFormat.minutes(VocabCatalog.minutesPerDay))").font(.app(.caption)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if store.vocabEngine.isCompleted(day: day, p) { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint) }
                    }.frame(minHeight: 48)
                }
            }
            Section("المهام") {
                ForEach(Array(tasks.enumerated()), id: \.element.id) { i, t in
                    NavigationLink { TaskWorkView(taskID: t.id) } label: {
                        HStack(spacing: 10) {
                            Text(ar(i + 1)).font(.app(.footnote, bold: true)).foregroundStyle(.secondary).frame(width: 22)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rtl(t.title)).font(.app(.subheadline))
                                Text("\(t.skill.arabicName) · \(ArabicFormat.minutes(t.minutes)) · \(t.mode.arabicName)").font(.app(.caption)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            StatusMark(status: e.record(t.id, p).status).labelStyle(.iconOnly)
                        }.frame(minHeight: 48)
                    }
                }
            }
            if e.isClosed(day: day, p) {
                Section {
                    Button("إعادة فتح الجلسة") { store.mutate { p, e, _ in e.reopenSession(day: day, &p) } }.frame(minHeight: 44)
                } footer: { Text("تعيد الجلسة إلى «الحالية» إن لم تكن بعدها جلسات مفتوحة قبلها.") }
            }
            Section {
                Button { copyToPasteboard(store.coach.sessionSummary(day: day, p, now: Date())); store.toast = "تم النسخ" } label: {
                    Label("انسخي ملخص الجلسة للمدرّب", systemImage: "doc.on.clipboard")
                }.frame(minHeight: 44)
            }
        }
        .navigationTitle("الجلسة \(ar(day))")
        .navigationBarTitleDisplayMode(.inline)
    }
}
