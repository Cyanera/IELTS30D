import SwiftUI
import UniformTypeIdentifiers

enum AppTab: Hashable { case today, plan, log }

enum LoadIssue: Identifiable {
    case corrupt(URL)
    case recovered(URL)
    var id: String {
        switch self { case .corrupt: return "corrupt"; case .recovered: return "recovered" }
    }
}

final class StoreHolder: ObservableObject {
    let store: AppStore?
    let error: String?
    init() {
        do {
            let catalog = try PlanCatalog.load()
            let vocab = try VocabCatalog.load()
            if ProcessInfo.processInfo.arguments.contains("-uitest-fresh") {
                // اختبارات الواجهة: بيانات فارغة في مجلد مؤقت
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ielts30-ui-\(UUID().uuidString)")
                store = AppStore(catalog: catalog, vocab: vocab, directory: dir)
            } else {
                store = AppStore(catalog: catalog, vocab: vocab)
            }
            error = nil
        } catch {
            store = nil
            self.error = "\(error)"
        }
    }
}

final class AppStore: ObservableObject {
    let catalog: PlanCatalog
    let vocab: VocabCatalog
    let engine: Engine
    let vocabEngine: VocabEngine
    let files: ProgressFileStore
    let coach: Coach
    @Published private(set) var progress: AppProgress
    @Published var tab: AppTab = .today
    @Published var focusTaskID: String?
    @Published var issue: LoadIssue?
    @Published var saveError: String?
    @Published var toast: String?
    private(set) var recoveryPending = false
    private var saveWork: DispatchWorkItem?

    init(catalog: PlanCatalog, vocab: VocabCatalog, directory: URL = ProgressFileStore.defaultDirectory()) {
        self.catalog = catalog
        self.vocab = vocab
        self.engine = Engine(catalog: catalog)
        self.vocabEngine = VocabEngine(vocab: vocab, engine: Engine(catalog: catalog))
        self.coach = Coach(engine: Engine(catalog: catalog))
        self.files = ProgressFileStore(directory: directory)
        switch files.load() {
        case .fresh(let p): progress = p
        case .loaded(let p): progress = p
        case .recovered(let p, let q): progress = p; issue = .recovered(q)
        case .corrupt(let q): progress = AppProgress(); recoveryPending = true; issue = .corrupt(q)
        }
    }

    // MARK: التعديل والحفظ

    func mutate(_ change: (inout AppProgress, Engine, Date) -> Void) {
        guard !recoveryPending else { return }
        var p = progress
        change(&p, engine, Date())
        progress = p
        scheduleSave()
    }

    /// تعديل خاص بالمفردات (نفس الحفظ المؤجل والذري).
    func mutateVocab(_ change: (inout AppProgress, VocabEngine, Date) -> Void) {
        guard !recoveryPending else { return }
        var p = progress
        change(&p, vocabEngine, Date())
        progress = p
        scheduleSave()
    }

    private func scheduleSave() {
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: w)
    }

    func saveNow() {
        saveWork?.cancel()
        guard !recoveryPending else { return }
        do { try files.save(progress); saveError = nil }
        catch { saveError = "تعذّر حفظ البيانات: \(error.localizedDescription)" }
    }

    func appDidBecomeActive() {
        mutate { p, _, now in p.lastOpenedAt = now }
    }

    // MARK: قراءة سريعة

    var now: Date { Date() }
    var currentDay: Int? { engine.currentSessionDay(progress) }
    func record(_ id: String) -> TaskRecord { engine.record(id, progress) }
    func draft(_ id: String) -> TaskDraft { progress.drafts[id] ?? TaskDraft() }

    func draftBinding<T>(_ id: String, _ kp: WritableKeyPath<TaskDraft, T>) -> Binding<T> {
        Binding(
            get: { self.draft(id)[keyPath: kp] },
            set: { v in
                self.mutate { p, e, now in
                    var d = p.drafts[id] ?? TaskDraft()
                    d[keyPath: kp] = v
                    p.drafts[id] = d
                    if e.record(id, p).status == .inProgress { e.touch(id, now: now, &p) }
                }
            })
    }

    /// يحفظ كل شيء قبل فتح رابط خارجي ويثبّت موضع الاستئناف.
    func prepareToLeave(taskID: String) {
        mutate { p, e, now in
            e.start(taskID, now: now, &p)
            p.lastOpenedTaskID = taskID
        }
        saveNow()
    }

    var displayedTask: PlanTask? {
        guard let day = currentDay else { return nil }
        if let f = focusTaskID, let t = catalog.task(f), engine.tasks(day: day, progress).contains(where: { $0.id == f }),
           record(f).status != .done { return t }
        return engine.resumeTask(day: day, progress)
    }

    // MARK: النسخ الاحتياطي

    func exportBackup() throws -> BackupDocument {
        saveNow()
        return BackupDocument(data: try Backup.export(progress))
    }

    func inspectBackup(_ data: Data) throws -> (AppProgress, BackupPreview) {
        try Backup.inspect(data, catalog: catalog)
    }

    func applyImport(_ p: AppProgress) {
        if !recoveryPending { _ = try? files.snapshotBeforeReplace(progress) }
        recoveryPending = false
        progress = p
        issue = nil
        saveNow()
    }

    func startFresh() {
        recoveryPending = false
        progress = AppProgress()
        issue = nil
        saveNow()
    }

    func dismissIssue() { if !recoveryPending { issue = nil } }

    var backupPreviewOfCurrent: BackupPreview { Backup.preview(of: progress, exportedAt: Date()) }

    func recordingURL(_ name: String) -> URL { files.recordingsDirectory.appendingPathComponent(name) }
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let d = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = d
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
