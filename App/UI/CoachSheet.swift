import SwiftUI

enum CoachMode: String, CaseIterable, Identifiable {
    case today = "إيش أسوي اليوم؟"
    case grade = "صحّح محاولتي"
    case summary = "ملخص الجلسة"
    var id: String { rawValue }
}

struct CoachSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let taskID: String?
    let day: Int
    @State private var mode: CoachMode = .today
    @State private var minutes: Int = 0          // 0 = المتبقي المخطّط
    @State private var includeNote = false
    @State private var includeDraft = false
    @State private var mentionRecording = false
    @State private var text = ""
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("تُنسخ إلى الحافظة فقط، وتلصقينها بنفسك في ChatGPT. لا إرسال تلقائي.").font(.app(.subheadline)).foregroundStyle(.secondary)
                    Picker("النوع", selection: $mode) { ForEach(CoachMode.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.menu).frame(minHeight: 44)
                    if mode == .today {
                        Picker("الوقت المتاح", selection: $minutes) {
                            Text("المتبقي المخطّط").tag(0)
                            ForEach([15, 30, 45, 60, 90], id: \.self) { Text(ArabicFormat.minutes($0)).tag($0) }
                        }.pickerStyle(.menu).frame(minHeight: 44)
                    }
                    if mode != .summary {
                        Toggle("أضيفي ملاحظتي", isOn: $includeNote).frame(minHeight: 44)
                        Toggle("أضيفي مسودتي", isOn: $includeDraft).frame(minHeight: 44)
                        Toggle("أذكر أن عندي تسجيلًا سأرفقه", isOn: $mentionRecording).frame(minHeight: 44)
                        Text("ملاحظاتك الشخصية ومسوداتك لا تدخل إلا إذا اخترتِ ذلك.").font(.app(.caption)).foregroundStyle(.secondary)
                    }
                    Text("معاينة قابلة للتحرير").font(.app(.caption)).foregroundStyle(.secondary)
                    TextEditor(text: $text)
                        .scrollContentBackground(.hidden)
                        .padding(10).frame(minHeight: 300)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button { copy() } label: { Label(copied ? "تم النسخ" : "انسخي", systemImage: copied ? "checkmark" : "doc.on.doc") }
                        .buttonStyle(PrimaryButtonStyle(mint: copied))
                    if mode == .grade { Text("أرفقي الرسم أو التسجيل بنفسك عند الحاجة.").font(.app(.caption)).foregroundStyle(.secondary) }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("انسخي للمدرّب").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
            .onAppear { regenerate() }
            .onChange(of: mode) { _, _ in regenerate() }
            .onChange(of: minutes) { _, _ in regenerate() }
            .onChange(of: includeNote) { _, _ in regenerate() }
            .onChange(of: includeDraft) { _, _ in regenerate() }
            .onChange(of: mentionRecording) { _, _ in regenerate() }
        }
    }

    private func regenerate() {
        copied = false
        let opts = CoachOptions(minutesAvailable: minutes == 0 ? nil : minutes, includeNote: includeNote, includeDraft: includeDraft, includeRecordingMention: mentionRecording)
        let p = store.progress
        switch mode {
        case .today: text = store.coach.whatToDo(day: day, taskID: taskID, p, options: opts)
        case .grade:
            if let id = taskID ?? store.engine.resumeTask(day: day, p)?.id {
                text = store.coach.gradeAttempt(taskID: id, p, options: opts, now: Date())
            } else { text = "" }
        case .summary: text = store.coach.sessionSummary(day: day, p, now: Date())
        }
    }

    private func copy() {
        copyToPasteboard(text)
        copied = true
        store.toast = "تم النسخ"
    }
}

struct MiniSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let day: Int

    var body: some View {
        let plan = store.engine.miniPlan(day: day, store.progress)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("وقتك ضيق اليوم؟ هذا ترتيب مختصر من وقتك المخطّط، بلا تقسيم للقياسات.").font(.app(.subheadline)).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(plan.segments.enumerated()), id: \.offset) { _, s in
                            HStack {
                                Text(rtl(s.label)); Spacer(); Text(ArabicFormat.minutes(s.minutes)).foregroundStyle(.secondary)
                            }.frame(minHeight: 36)
                            Divider()
                        }
                    }.card()
                    Text(rtl(plan.message)).font(.app(.footnote)).foregroundStyle(.secondary)
                    Button(plan.canApply ? "سجّلي الدقائق" : "سجّلي مراجعة الأخطاء") {
                        store.mutate { p, e, now in e.applyMini(day: day, now: now, &p) }
                        store.focusTaskID = nil
                        store.toast = "تم التسجيل"
                        dismiss()
                    }.buttonStyle(PrimaryButtonStyle())
                    Text("الجلسة لا تُغلق آليًا، ولا تتضاعف مهام الغد.").font(.app(.caption)).foregroundStyle(.secondary)
                }.padding(16)
            }
            .background(Theme.background)
            .navigationTitle("معي ٣٠ دقيقة").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }
}
