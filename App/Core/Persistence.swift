import Foundation

enum Codecs {
    static func encoder(pretty: Bool = true) -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        return e
    }
    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }
}

// MARK: - ملف النسخة الاحتياطية

struct BackupFile: Codable {
    var format: String = "ielts30-backup"
    var version: Int = 1
    var exportedAt: Date
    var planID: String
    var progress: AppProgress
}

struct BackupPreview: Equatable {
    var exportedAt: Date
    var tasksDone: Int
    var attempts: Int
    var errors: Int
    var notes: Int
    var phrases: Int
    var timeLogs: Int
    var sessionsClosed: Int
    var vocabWordsStudied: Int = 0
    var vocabQuizzes: Int = 0
}

enum BackupError: Error, Equatable, CustomStringConvertible {
    case notBackup, newerVersion(Int), wrongPlan(String), unknownTasks(Int), unreadable(String)
    var description: String {
        switch self {
        case .notBackup: return "هذا الملف ليس نسخة احتياطية من التطبيق."
        case .newerVersion(let v): return "النسخة من إصدار أحدث (\(v)) لا يدعمه هذا التطبيق."
        case .wrongPlan(let p): return "النسخة تخص خطة أخرى (\(p))."
        case .unknownTasks(let n): return "النسخة تحوي \(n) معرّف مهمة غير موجود في الخطة."
        case .unreadable(let s): return "تعذّرت قراءة الملف: \(s)"
        }
    }
}

enum Backup {
    static let supportedVersion = 1

    static func export(_ p: AppProgress, now: Date = Date()) throws -> Data {
        let file = BackupFile(exportedAt: now, planID: p.planID, progress: p)
        return try Codecs.encoder().encode(file)
    }

    static func fileName(now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmm"
        return "IELTS30-backup-\(f.string(from: now)).json"
    }

    static func preview(of p: AppProgress, exportedAt: Date) -> BackupPreview {
        BackupPreview(exportedAt: exportedAt,
                      tasksDone: p.tasks.values.filter { $0.status == .done }.count,
                      attempts: p.attempts.count, errors: p.errors.count, notes: p.notes.count,
                      phrases: p.phrases.count, timeLogs: p.timeLogs.count, sessionsClosed: p.sessionClosed.count,
                      vocabWordsStudied: p.vocab.words.values.filter { $0.studied }.count,
                      vocabQuizzes: p.vocab.attempts.filter { $0.isFirst }.count)
    }

    /// يتحقق من الملف ويعيد التقدّم والمعاينة دون تغيير أي شيء.
    static func inspect(_ data: Data, catalog: PlanCatalog) throws -> (AppProgress, BackupPreview) {
        let probe: [String: Any]
        do {
            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw BackupError.notBackup }
            probe = obj
        } catch let e as BackupError { throw e } catch { throw BackupError.unreadable("\(error)") }
        guard (probe["format"] as? String) == "ielts30-backup" else { throw BackupError.notBackup }
        if let v = probe["version"] as? Int, v > supportedVersion { throw BackupError.newerVersion(v) }
        let file: BackupFile
        do { file = try Codecs.decoder().decode(BackupFile.self, from: data) }
        catch { throw BackupError.unreadable("\(error)") }
        guard file.planID == catalog.plan.id else { throw BackupError.wrongPlan(file.planID) }
        let p = file.progress
        var unknown = 0
        for k in p.tasks.keys where catalog.task(k) == nil { unknown += 1 }
        for a in p.attempts where catalog.task(a.taskID) == nil { unknown += 1 }
        if unknown > 0 { throw BackupError.unknownTasks(unknown) }
        return (p, preview(of: p, exportedAt: file.exportedAt))
    }
}

// MARK: - الحفظ الذري على القرص

final class ProgressFileStore {
    enum LoadResult {
        case fresh(AppProgress)
        case loaded(AppProgress)
        case recovered(AppProgress, quarantined: URL)
        case corrupt(quarantined: URL)
    }

    let directory: URL
    var fileURL: URL { directory.appendingPathComponent("Progress.json") }
    var previousURL: URL { directory.appendingPathComponent("Progress.previous.json") }
    var backupsDirectory: URL { directory.appendingPathComponent("Backups", isDirectory: true) }
    var recordingsDirectory: URL { directory.appendingPathComponent("Recordings", isDirectory: true) }
    private let fm = FileManager.default

    init(directory: URL) {
        self.directory = directory
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    static func defaultDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("IELTS30", isDirectory: true)
    }

    func load() -> LoadResult {
        guard fm.fileExists(atPath: fileURL.path) else {
            if let prev = readProgress(previousURL) { return .recovered(prev, quarantined: previousURL) }
            return .fresh(AppProgress())
        }
        if let p = readProgress(fileURL) { return .loaded(p) }
        // ملف فاسد: انقله جانبًا ولا تصفّر بصمت
        let stamp = Int(Date().timeIntervalSince1970)
        let q = directory.appendingPathComponent("Progress.corrupt-\(stamp).json")
        try? fm.removeItem(at: q)
        try? fm.moveItem(at: fileURL, to: q)
        if let prev = readProgress(previousURL) { return .recovered(prev, quarantined: q) }
        return .corrupt(quarantined: q)
    }

    private func readProgress(_ url: URL) -> AppProgress? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? Codecs.decoder().decode(AppProgress.self, from: data)
    }

    func save(_ p: AppProgress) throws {
        let data = try Codecs.encoder(pretty: false).encode(p)
        if fm.fileExists(atPath: fileURL.path) {
            try? fm.removeItem(at: previousURL)
            try? fm.copyItem(at: fileURL, to: previousURL)
        }
        try data.write(to: fileURL, options: [.atomic])
    }

    /// نسخة من الحالة الحالية قبل أي استبدال.
    @discardableResult
    func snapshotBeforeReplace(_ p: AppProgress, now: Date = Date()) throws -> URL {
        try fm.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        let url = backupsDirectory.appendingPathComponent("before-import-" + Backup.fileName(now: now))
        try Backup.export(p, now: now).write(to: url, options: [.atomic])
        return url
    }
}
