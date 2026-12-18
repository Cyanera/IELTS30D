import Foundation

// MARK: - حالة المهمة

enum TaskStatus: String, Codable, Hashable {
    case notStarted, inProgress, done, deferred
    var arabicName: String {
        switch self {
        case .notStarted: return "لم تبدأ"
        case .inProgress: return "جارية"
        case .done: return "مكتملة"
        case .deferred: return "مؤجلة"
        }
    }
}

struct TaskRecord: Codable, Hashable {
    var status: TaskStatus = .notStarted
    /// دقائق الدراسة المخطّطة المنجزة (لا علاقة لها بالوقت الفعلي).
    var creditedMinutes: Int = 0
    var creditedBeforeDone: Int = 0
    var startedAt: Date?
    var completedAt: Date?
    var lastActiveAt: Date?
    /// المسودة محفوظة قبل فتح رابط
    var usedAlternate: String?
}

/// مسودة جزء كتابة (تقرير أو مقال أو فقرة).
struct WritingPartDraft: Codable, Hashable {
    var text: String = ""
    var improved: String = ""
    var coachComment: String = ""
    var minutes: String = ""
    var criteria = WritingCriteriaNotes()
    var weakRewrite: String = ""
    var bandText: String = ""
    var evidence: String = ""

    init() {}
    var isEmpty: Bool {
        text.isEmpty && improved.isEmpty && coachComment.isEmpty && minutes.isEmpty && criteria.isEmpty
            && weakRewrite.isEmpty && bandText.isEmpty && evidence.isEmpty
    }

    private enum CodingKeys: String, CodingKey { case text, improved, coachComment, minutes, criteria, weakRewrite, bandText, evidence }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        improved = try c.decodeIfPresent(String.self, forKey: .improved) ?? ""
        coachComment = try c.decodeIfPresent(String.self, forKey: .coachComment) ?? ""
        minutes = try c.decodeIfPresent(String.self, forKey: .minutes) ?? ""
        criteria = try c.decodeIfPresent(WritingCriteriaNotes.self, forKey: .criteria) ?? WritingCriteriaNotes()
        weakRewrite = try c.decodeIfPresent(String.self, forKey: .weakRewrite) ?? ""
        bandText = try c.decodeIfPresent(String.self, forKey: .bandText) ?? ""
        evidence = try c.decodeIfPresent(String.self, forKey: .evidence) ?? ""
    }
}

/// مسودة المهمة: تُحفظ أثناء الكتابة.
struct TaskDraft: Codable, Hashable {
    var answers: [String] = []
    var guessed: [Bool] = []
    var pastedAnswers: String = ""
    var scratch: String = ""
    /// جزءان على الأكثر: التقرير ثم المقال
    var parts: [WritingPartDraft] = [WritingPartDraft(), WritingPartDraft()]
    var prepWords: [String] = ["", "", "", ""]
    var transcript: String = ""
    var interrupted: Bool = false
    var voiceMemoNote: Bool = false
    var recordings: [String] = []

    init() {}

    /// كل نصوص الكتابة الأصلية مجتمعة (للنسخ إلى المدرّب).
    var writingText: String {
        parts.map { $0.text }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var isEmpty: Bool {
        answers.allSatisfy { $0.isEmpty } && pastedAnswers.isEmpty && scratch.isEmpty && parts.allSatisfy { $0.isEmpty }
            && prepWords.allSatisfy { $0.isEmpty } && transcript.isEmpty && recordings.isEmpty && !voiceMemoNote
    }

    private enum CodingKeys: String, CodingKey {
        case answers, guessed, pastedAnswers, scratch, parts, prepWords, transcript, interrupted, voiceMemoNote, recordings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        answers = try c.decodeIfPresent([String].self, forKey: .answers) ?? []
        guessed = try c.decodeIfPresent([Bool].self, forKey: .guessed) ?? []
        pastedAnswers = try c.decodeIfPresent(String.self, forKey: .pastedAnswers) ?? ""
        scratch = try c.decodeIfPresent(String.self, forKey: .scratch) ?? ""
        parts = try c.decodeIfPresent([WritingPartDraft].self, forKey: .parts) ?? []
        while parts.count < 2 { parts.append(WritingPartDraft()) }
        prepWords = try c.decodeIfPresent([String].self, forKey: .prepWords) ?? ["", "", "", ""]
        transcript = try c.decodeIfPresent(String.self, forKey: .transcript) ?? ""
        interrupted = try c.decodeIfPresent(Bool.self, forKey: .interrupted) ?? false
        voiceMemoNote = try c.decodeIfPresent(Bool.self, forKey: .voiceMemoNote) ?? false
        recordings = try c.decodeIfPresent([String].self, forKey: .recordings) ?? []
    }
}

// MARK: - المحاولات

enum AttemptKind: String, Codable, CaseIterable, Hashable {
    case firstNew, retake, interrupted, review
    var arabicName: String {
        switch self {
        case .firstNew: return "أولى جديدة"
        case .retake: return "إعادة"
        case .interrupted: return "تدريب متقطّع"
        case .review: return "مراجعة"
        }
    }
}

struct WritingCriteriaNotes: Codable, Hashable {
    var taskResponse: String = ""
    var coherence: String = ""
    var vocabulary: String = ""
    var grammar: String = ""
    var isEmpty: Bool { taskResponse.isEmpty && coherence.isEmpty && vocabulary.isEmpty && grammar.isEmpty }
}

struct Attempt: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var taskID: String
    var day: Int
    var skill: Skill
    var date: Date
    /// رقم المصدر أو اسم النموذج (مثل «Barron’s · النموذج 1»)
    var source: String
    var kind: AttemptKind = .firstNew
    var score: Int?
    var total: Int?
    /// استماع كامل: أربعة أجزاء من 10
    var partScores: [Int?]?
    var skipped: [Int] = []
    var guessedQuestions: [Int] = []
    /// قراءة: أوقات القطع الثلاث بالدقائق
    var passageMinutes: [Double?]?
    var bookTest: Int?
    var familiar: Bool = false
    /// درجة Band أدخلتها يدويًا (ليست مخمّنة)
    var bandManual: Double?
    var evidence: String = ""
    var note: String = ""
    // كتابة
    var writingOriginal: String = ""
    var writingImproved: String = ""
    var coachComment: String = ""
    var writingTask: Int?          // 1 تقرير، 2 مقال
    var wordCount: Int?
    var actualSeconds: Double?
    var criteria: WritingCriteriaNotes?
    var weakParagraphRewrite: String = ""
    // محادثة
    var prepWords: [String] = []
    var transcript: String = ""
    var recordingFile: String?
    var voiceMemoNote: Bool = false
    var partial: Bool = false

    /// قياس كامل مؤهل للمقارنة: أولى جديدة، من 40، غير متقطعة.
    var isFullMeasurement: Bool {
        kind == .firstNew && total == 40 && score != nil && (skill == .L || skill == .R)
    }
}

// MARK: - الأخطاء

enum ErrorReason: String, Codable, CaseIterable, Hashable {
    case soundDiscrimination, spelling, numbersNames, distractor, paraphrase, noEvidence
    case lostSequence, wordLimit, timePressure, organization, grammar, vocabulary, other

    var arabicName: String {
        switch self {
        case .soundDiscrimination: return "عدم تمييز الصوت"
        case .spelling: return "تهجئة أو جمع"
        case .numbersNames: return "أرقام وأسماء"
        case .distractor: return "مشتّت أو تغيير رأي"
        case .paraphrase: return "اختلاف صياغة"
        case .noEvidence: return "غياب الدليل"
        case .lostSequence: return "فقدان التسلسل"
        case .wordLimit: return "حد الكلمات"
        case .timePressure: return "ضيق الوقت"
        case .organization: return "تنظيم الفكرة"
        case .grammar: return "قواعد"
        case .vocabulary: return "مفردات"
        case .other: return "أخرى"
        }
    }
    /// تدريب مقترح من أول 15 دقيقة
    var drill: String {
        switch self {
        case .soundDiscrimination: return "أعيدي سماع السطر نفسه ببطء واكتبي ما التقطتِه قبل رؤية الحل."
        case .spelling: return "اكتبي الكلمة بتهجئتها الصحيحة وجمعها ثلاث مرات، ثم أعيدي كتابتها من الذاكرة."
        case .numbersNames: return "أملي على نفسك رقمين واسمين من التسجيل وقارنيها بالنص."
        case .distractor: return "ضعي خطًا تحت الخيار المذكور ثم المرفوض، واكتبي كلمة التراجع في الجملة."
        case .paraphrase: return "اكتبي زوجين من السؤال والنص بالمعنى نفسه وبصياغة مختلفة."
        case .noEvidence: return "حدّدي الجملة الدالة قبل اختيار الجواب، ثم اكتبيها."
        case .lostSequence: return "أعيدي المقطع وعلّمي الإشارة التي انتقل بعدها المتحدث للسؤال التالي."
        case .wordLimit: return "عدّي الكلمات في إجابتك وقارنيها بالحد المطلوب قبل التسليم."
        case .timePressure: return "حلّي ثلاثة أسئلة بمؤقت قصير ثم راجعي ما تركتِه."
        case .organization: return "اكتبي فكرة الفقرة في جملة واحدة ثم رتّبي الأدلة تحتها."
        case .grammar: return "اختاري جملة خاطئة من نصك وأعيدي كتابتها بثلاث صور صحيحة."
        case .vocabulary: return "استبدلي ثلاث كلمات عامة في نصك بكلمات أدق مع جملة لكل واحدة."
        case .other: return "اختاري الخطأ الأوضح وأعيدي حلّه مع كتابة الدليل."
        }
    }
}

enum ReviewStatus: String, Codable, Hashable {
    case open        // جديد
    case treated     // عولج، بانتظار إعادة اختبار بعد جلستين
    case resolved    // تأكدت منه
    case backlog     // تجاوز موعده الجلسة 30، يبقى في قائمة المراجعة
    var arabicName: String {
        switch self {
        case .open: return "للمراجعة"
        case .treated: return "عولج"
        case .resolved: return "مُنجز"
        case .backlog: return "قائمة المراجعة"
        }
    }
}

struct ErrorEntry: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var taskID: String
    var day: Int
    var skill: Skill
    var date: Date
    var attemptID: UUID?
    var questionNumber: String = ""
    var questionType: String = ""
    var firstAnswer: String = ""
    var correctAnswer: String = ""
    var reason: ErrorReason = .other
    var evidence: String = ""
    var plan: String = ""
    var status: ReviewStatus = .open
    /// صحيح بالتخمين: ليس خطأً، لكن درجته محفوظة
    var guessedCorrect: Bool = false
    var treatedAtDay: Int?
    var retestDay: Int?
    var treatedDate: Date?
    /// خطأ مفردات: معرّف الكلمة (nil لأخطاء الخطة العادية).
    var vocabWordID: String?

    /// مفتاح يمنع التكرار عند إعادة حفظ نفس الخطأ.
    var dedupeKey: String? {
        let q = questionNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        return q.isEmpty ? nil : "\(taskID)#\(skill.rawValue)#\(q)#\(guessedCorrect ? "g" : "e")"
    }
}

// MARK: - الملاحظات والعبارات

struct Note: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var text: String
    var date: Date
    var updated: Date
    var taskID: String?
    var day: Int?
    var skill: Skill?
    var favorite: Bool = false
    var fromCoach: Bool = false
}

struct Phrase: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var text: String
    var meaning: String
    var example: String
    var day: Int
    var taskID: String?
    var date: Date
    var doneSteps: [Int] = []
}

// MARK: - المؤقت والوقت الفعلي

struct ActiveTimer: Codable, Hashable {
    var taskID: String
    var accumulated: Double
    var runningSince: Date?
    var isRunning: Bool { runningSince != nil }
    func elapsed(at now: Date) -> Double {
        accumulated + (runningSince.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }
}

enum TimeSource: String, Codable { case timer, manual }

struct TimeLog: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var taskID: String
    var day: Int
    var seconds: Double
    var date: Date
    var source: TimeSource
    var interrupted: Bool = false
}

// MARK: - الإعدادات والتقدّم

enum QuickPracticeOutcome: String, Codable { case understood, later }

struct MiniSession: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var day: Int
    var date: Date
    var taskID: String?
    var creditedMinutes: Int
    var note: String
}

struct AppSettings: Codable, Hashable {
    var examDate: Date?
    /// خيار 155 دقيقة للمحاكاة الأخيرة (غير مفعّل افتراضيًا)
    var final155: Bool = false
}

/// درجات Band لنموذج واحد (تُدخل يدويًا). المتوسط يُحسب فقط عند اكتمال الأربع.
struct ModelBands: Codable, Hashable {
    var L: Double?
    var R: Double?
    var W: Double?
    var S: Double?
    var date: Date = Date()
    var isTrainingEstimate: Bool = true
}

struct AppProgress: Codable, Hashable {
    static let currentSchema = 1
    var schemaVersion: Int = AppProgress.currentSchema
    var planID: String = "ahad-ielts-30"
    var startedAt: Date?
    var lastOpenedAt: Date?
    var settings = AppSettings()
    var tasks: [String: TaskRecord] = [:]
    var drafts: [String: TaskDraft] = [:]
    var attempts: [Attempt] = []
    var errors: [ErrorEntry] = []
    var notes: [Note] = []
    var phrases: [Phrase] = []
    var timeLogs: [TimeLog] = []
    var activeTimer: ActiveTimer?
    var sessionStarted: [String: Date] = [:]     // مفتاحه رقم الجلسة نصًا
    var sessionClosed: [String: Date] = [:]
    var shortCloseDays: [Int] = []
    var quickPractice: [String: QuickPracticeOutcome] = [:]
    var miniSessions: [MiniSession] = []
    var lastOpenedTaskID: String?
    var pendingCoachNotes: [String: String] = [:]
    var modelBands: [String: ModelBands] = [:]
    var vocab = VocabProgress()

    init() {}

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, planID, startedAt, lastOpenedAt, settings, tasks, drafts, attempts, errors, notes
        case phrases, timeLogs, activeTimer, sessionStarted, sessionClosed, shortCloseDays, quickPractice
        case miniSessions, lastOpenedTaskID, pendingCoachNotes, modelBands, vocab
    }

    /// فك ترميز متسامح: المفاتيح الناقصة تأخذ قيمًا افتراضية (لنسخ أقدم).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? AppProgress.currentSchema
        planID = try c.decodeIfPresent(String.self, forKey: .planID) ?? "ahad-ielts-30"
        startedAt = try c.decodeIfPresent(Date.self, forKey: .startedAt)
        lastOpenedAt = try c.decodeIfPresent(Date.self, forKey: .lastOpenedAt)
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        tasks = try c.decodeIfPresent([String: TaskRecord].self, forKey: .tasks) ?? [:]
        drafts = try c.decodeIfPresent([String: TaskDraft].self, forKey: .drafts) ?? [:]
        attempts = try c.decodeIfPresent([Attempt].self, forKey: .attempts) ?? []
        errors = try c.decodeIfPresent([ErrorEntry].self, forKey: .errors) ?? []
        notes = try c.decodeIfPresent([Note].self, forKey: .notes) ?? []
        phrases = try c.decodeIfPresent([Phrase].self, forKey: .phrases) ?? []
        timeLogs = try c.decodeIfPresent([TimeLog].self, forKey: .timeLogs) ?? []
        activeTimer = try c.decodeIfPresent(ActiveTimer.self, forKey: .activeTimer)
        sessionStarted = try c.decodeIfPresent([String: Date].self, forKey: .sessionStarted) ?? [:]
        sessionClosed = try c.decodeIfPresent([String: Date].self, forKey: .sessionClosed) ?? [:]
        shortCloseDays = try c.decodeIfPresent([Int].self, forKey: .shortCloseDays) ?? []
        quickPractice = try c.decodeIfPresent([String: QuickPracticeOutcome].self, forKey: .quickPractice) ?? [:]
        miniSessions = try c.decodeIfPresent([MiniSession].self, forKey: .miniSessions) ?? []
        lastOpenedTaskID = try c.decodeIfPresent(String.self, forKey: .lastOpenedTaskID)
        pendingCoachNotes = try c.decodeIfPresent([String: String].self, forKey: .pendingCoachNotes) ?? [:]
        modelBands = try c.decodeIfPresent([String: ModelBands].self, forKey: .modelBands) ?? [:]
        vocab = try c.decodeIfPresent(VocabProgress.self, forKey: .vocab) ?? VocabProgress()
    }
}

enum DayKey {
    static func key(_ d: Int) -> String { String(d) }
}
