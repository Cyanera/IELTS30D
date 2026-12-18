import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        TabView(selection: $store.tab) {
            TodayView()
                .tabItem { Label("اليوم", systemImage: "sun.max") }
                .tag(AppTab.today)
            PlanView()
                .tabItem { Label("الخطة", systemImage: "list.bullet.rectangle") }
                .tag(AppTab.plan)
            LogView()
                .tabItem { Label("سجلي", systemImage: "book.closed") }
                .tag(AppTab.log)
        }
        .toast($store.toast)
        .sheet(item: $store.issue) { issue in
            RecoveryView(issue: issue)
                .environmentObject(store)
                .environment(\.layoutDirection, .rightToLeft)
                .interactiveDismissDisabled(store.recoveryPending)
        }
        .overlay(alignment: .top) {
            if let e = store.saveError {
                Text(e).font(.app(.footnote)).padding(8).background(.orange.opacity(0.9), in: Capsule()).padding(.top, 4)
            }
        }
    }
}

struct RecoveryView: View {
    @EnvironmentObject var store: AppStore
    let issue: LoadIssue
    @State private var pickFile = false
    @State private var confirmFresh = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "lifepreserver").font(.system(size: 44)).foregroundStyle(Theme.accent)
            switch issue {
            case .corrupt:
                Text("ملف التقدّم تعذّرت قراءته").font(.app(.title3, bold: true))
                Text("لم نحذف شيئًا ولم نصفّر بياناتك. نقلنا الملف التالف جانبًا في مجلد التطبيق. يمكنك الاسترجاع من نسخة احتياطية أنشأتِها سابقًا من Files.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button("استرجعي من نسخة احتياطية") { pickFile = true }.buttonStyle(PrimaryButtonStyle())
                Button("ابدئي من جديد", role: .destructive) { confirmFresh = true }
                    .frame(minHeight: 44)
            case .recovered:
                Text("استرجعنا آخر نسخة سليمة").font(.app(.title3, bold: true))
                Text("كان ملف التقدّم الأخير تالفًا، فاستخدمنا النسخة التي قبله تلقائيًا. قد تكون آخر دقائق من عملك غير موجودة. الملف التالف محفوظ جانبًا.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button("حسنًا") { store.dismissIssue() }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(24)
        .modifier(BackupImporter(isPresented: $pickFile))
        .alert("البدء من جديد؟", isPresented: $confirmFresh) {
            Button("ابدئي من جديد", role: .destructive) { store.startFresh() }
            Button("إلغاء", role: .cancel) {}
        } message: { Text("ستبدأ بيانات فارغة. الملف التالف يبقى محفوظًا جانبًا.") }
    }
}

/// اختيار ملف نسخة احتياطية ← تحقق ← معاينة العدد ← تأكيد ← استبدال (بعد حفظ نسخة سابقة).
struct BackupImporter: ViewModifier {
    @EnvironmentObject var store: AppStore
    @Binding var isPresented: Bool
    @State private var pending: AppProgress?
    @State private var preview: BackupPreview?
    @State private var errorText: String?
    @State private var showAlert = false

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $isPresented, allowedContentTypes: [.json]) { result in handle(result) }
            .alert(errorText == nil ? "استبدال البيانات الحالية؟" : "تعذّر الاستيراد", isPresented: $showAlert) {
                if errorText == nil {
                    Button("استبدلي", role: .destructive) {
                        if let p = pending { store.applyImport(p) }
                        pending = nil
                    }
                    Button("إلغاء", role: .cancel) { pending = nil }
                } else {
                    Button("حسنًا", role: .cancel) { errorText = nil }
                }
            } message: {
                Text(errorText ?? previewText)
            }
    }

    private var previewText: String {
        guard let v = preview else { return "" }
        return "النسخة فيها \(ar(v.tasksDone)) مهمة مكتملة، \(ar(v.attempts)) محاولة، \(ar(v.errors)) خطأ، \(ar(v.notes)) ملاحظة، \(ar(v.phrases)) عبارة، \(ar(v.vocabWordsStudied)) كلمة مفردات مدروسة، \(ar(v.sessionsClosed)) جلسة منتهية. تاريخ النسخة: \(dateText(v.exportedAt, time: true)). سنحفظ نسخة من بياناتك الحالية قبل الاستبدال. الصوت محلي ولا يدخل في النسخة النصية."
    }

    private func handle(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let e):
            errorText = "\(e.localizedDescription)"; showAlert = true
        case .success(let url):
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let (p, v) = try store.inspectBackup(data)
                pending = p; preview = v; errorText = nil; showAlert = true
            } catch {
                errorText = "\(error)"; showAlert = true
            }
        }
    }
}
