import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var exporting = false
    @State private var exportDoc = BackupDocument(data: Data())
    @State private var importing = false
    @State private var exportError: String?
    @State private var final155Blocked = false

    var body: some View {
        NavigationStack {
            Form {
                examSection
                final155Section
                backupSection
                aboutSection
            }
            .navigationTitle("الإعدادات").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("تم") { dismiss() } } }
            .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: Backup.fileName()) { result in
                if case .failure(let e) = result { exportError = e.localizedDescription } else { store.toast = "تم تصدير النسخة" }
            }
            .modifier(BackupImporter(isPresented: $importing))
            .alert("لا يمكن تغيير الخيار الآن", isPresented: $final155Blocked) {
                Button("حسنًا", role: .cancel) {}
            } message: { Text("يُفعَّل قبل بدء الجلسة ٢٧ فقط.") }
            .alert("تعذّر التصدير", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("حسنًا", role: .cancel) {}
            } message: { Text(exportError ?? "") }
        }
    }

    private var examSection: some View {
        let has = store.progress.settings.examDate != nil
        return Section {
            Toggle("لدي موعد اختبار", isOn: Binding(
                get: { has },
                set: { on in store.mutate { p, _, now in p.settings.examDate = on ? (p.settings.examDate ?? Calendar.current.date(byAdding: .day, value: 30, to: now)) : nil } }
            )).frame(minHeight: 44)
            if has {
                DatePicker("الموعد", selection: Binding(
                    get: { store.progress.settings.examDate ?? Date() },
                    set: { d in store.mutate { p, _, _ in p.settings.examDate = d } }
                ), displayedComponents: .date).frame(minHeight: 44)
            }
        } header: { Text("موعد الاختبار (اختياري)") } footer: {
            Text("لا يُربط اليوم الأول بتاريخ ثابت. الموعد يُستخدم فقط لعرض خيار ختام مختصر عشية الاختبار. لا يحجز التطبيق اختبارًا ولا يعدك بدرجة.")
        }
    }

    private var final155Section: some View {
        let on = store.progress.settings.final155
        let can = store.engine.canToggleFinal155(store.progress)
        return Section {
            Toggle("عندي ١٥٥ دقيقة للمحاكاة الأخيرة", isOn: Binding(
                get: { on },
                set: { v in
                    var ok = true
                    store.mutate { p, e, _ in ok = e.setFinal155(v, &p) }
                    if !ok { final155Blocked = true }
                }
            )).disabled(!can && !on).frame(minHeight: 44)
        } header: { Text("المحاكاة الأخيرة") } footer: {
            Text(can || on
                 ? "عند التفعيل قبل بدء الجلسة ٢٧ تصبح الجلسة ٢٧: ٣٥ + ٦٠ + ٦٠ دقيقة، والجلسة ٢٨: ٢٥ + ٤٥ + ١٥. تبقى معرّفات المهام ونتائجها كما هي. الافتراضي ١٢٠ و١٢٠."
                 : "تعذّر التغيير لأن الجلسة ٢٧ أو ٢٨ بدأت.")
        }
    }

    private var backupSection: some View {
        let v = store.backupPreviewOfCurrent
        return Section {
            Button { exportBackup() } label: { Label("صدّري نسخة احتياطية (JSON)", systemImage: "square.and.arrow.up") }.frame(minHeight: 44)
            Button { importing = true } label: { Label("استرجعي من نسخة", systemImage: "square.and.arrow.down") }.frame(minHeight: 44)
            Text("الحالي: \(ar(v.tasksDone)) مهمة مكتملة · \(ar(v.attempts)) محاولة · \(ar(v.errors)) خطأ · \(ar(v.notes)) ملاحظة · \(ar(v.vocabWordsStudied)) كلمة مدروسة").font(.app(.caption)).foregroundStyle(.secondary)
        } header: { Text("النسخ الاحتياطي") } footer: {
            Text("النسخة ملف نصي بإصدار، تحفظينه في Files أو iCloud Drive. التسجيلات الصوتية محلية على الجهاز وخارج النسخة النصية. قبل أي استبدال نحفظ نسخة من بياناتك الحالية.")
        }
    }

    private var aboutSection: some View {
        Section {
            Text("يعمل التطبيق دون اتصال: الخطة والسجل والتدريبات القصيرة والمؤقت. المواقع الخارجية وحدها تحتاج إنترنت. لا حساب ولا خادم ولا تحليلات، وبياناتك على هذا الجهاز فقط.")
                .font(.app(.footnote)).foregroundStyle(.secondary)
        } header: { Text("عن التطبيق") }
    }

    private func exportBackup() {
        do { exportDoc = try store.exportBackup(); exporting = true }
        catch { exportError = error.localizedDescription }
    }
}
