import Foundation

// MARK: - الخطة الثابتة (Plan.json داخل الحزمة)

enum Skill: String, Codable, CaseIterable, Hashable {
    case L, R, W, S, LR

    var arabicName: String {
        switch self {
        case .L: return "الاستماع"
        case .R: return "القراءة"
        case .W: return "الكتابة"
        case .S: return "المحادثة"
        case .LR: return "الاستماع والقراءة"
        }
    }
    var symbol: String {
        switch self {
        case .L: return "headphones"
        case .R: return "book"
        case .W: return "pencil.line"
        case .S: return "mic"
        case .LR: return "checkmark.seal"
        }
    }
    /// المهارات القابلة للفلترة (LR تُحسب ضمن الاستماع والقراءة).
    var basicSkills: [Skill] { self == .LR ? [.L, .R] : [self] }
}

enum TaskMode: String, Codable, Hashable {
    case practice, diagnostic, mock, review
    var arabicName: String {
        switch self {
        case .practice: return "تدريب"
        case .diagnostic: return "تشخيص"
        case .mock: return "قياس"
        case .review: return "مراجعة"
        }
    }
    var isMeasurement: Bool { self == .mock || self == .diagnostic }
}

struct PlanLink: Codable, Hashable {
    let label: String
    let url: String
}

struct QuickPractice: Codable, Hashable {
    let question: String
    let answer: String
    let why: String
}

struct PlanTask: Codable, Hashable, Identifiable {
    let id: String
    let skill: Skill
    let title: String
    let minutes: Int
    let mode: TaskMode
    let instruction: String
    let links: [PlanLink]
}

struct PlanDay: Codable, Hashable, Identifiable {
    let day: Int
    let week: Int
    let title: String
    let minutes: Int
    let bookTest: Int?
    let quickPractice: QuickPractice
    let tasks: [PlanTask]
    var id: Int { day }
}

struct ScoreSet: Codable, Hashable {
    let overall: Double
    let L: Double
    let R: Double
    let W: Double
    let S: Double
}

struct PlanResource: Codable, Hashable {
    let label: String
    let url: String
}

struct Plan: Codable {
    let version: Int
    let id: String
    let language: String
    let exam: String
    let baseline: ScoreSet
    let goal: ScoreSet
    let groups: [String]
    let resources: [PlanResource]
    let days: [PlanDay]
}

enum PlanError: Error, CustomStringConvertible {
    case missingFile
    case invalid(String)
    var description: String {
        switch self {
        case .missingFile: return "ملف الخطة Plan.json غير موجود في حزمة التطبيق."
        case .invalid(let s): return "ملف الخطة غير صالح: \(s)"
        }
    }
}

/// فهرس سريع للخطة + تحقق البنية.
final class PlanCatalog {
    let plan: Plan
    private(set) var taskByID: [String: PlanTask] = [:]
    private(set) var baseDayOfTask: [String: Int] = [:]
    private(set) var orderOfTask: [String: Int] = [:]

    init(plan: Plan) throws {
        self.plan = plan
        guard plan.days.count == 30 else { throw PlanError.invalid("عدد الأيام \(plan.days.count)") }
        var n = 0
        for (i, d) in plan.days.enumerated() {
            guard d.day == i + 1 else { throw PlanError.invalid("ترتيب الأيام") }
            guard d.week >= 1 && d.week <= plan.groups.count else { throw PlanError.invalid("المجموعة في اليوم \(d.day)") }
            guard d.tasks.reduce(0, { $0 + $1.minutes }) == d.minutes else { throw PlanError.invalid("مدة اليوم \(d.day)") }
            for t in d.tasks {
                guard taskByID[t.id] == nil else { throw PlanError.invalid("معرّف مكرر \(t.id)") }
                taskByID[t.id] = t
                baseDayOfTask[t.id] = d.day
                orderOfTask[t.id] = n
                n += 1
            }
        }
        guard n == 114 else { throw PlanError.invalid("عدد المهام \(n)") }
        guard plan.days.reduce(0, { $0 + $1.minutes }) == 3540 else { throw PlanError.invalid("المجموع الكلي") }
    }

    static func decode(_ data: Data) throws -> PlanCatalog {
        do {
            let plan = try JSONDecoder().decode(Plan.self, from: data)
            return try PlanCatalog(plan: plan)
        } catch let e as PlanError {
            throw e
        } catch {
            throw PlanError.invalid("\(error)")
        }
    }

    static func load(bundle: Bundle = .main) throws -> PlanCatalog {
        guard let url = bundle.url(forResource: "Plan", withExtension: "json") else { throw PlanError.missingFile }
        return try decode(try Data(contentsOf: url))
    }

    var days: [PlanDay] { plan.days }
    func day(_ n: Int) -> PlanDay { plan.days[max(1, min(30, n)) - 1] }
    func task(_ id: String) -> PlanTask? { taskByID[id] }
    var allTasks: [PlanTask] { plan.days.flatMap { $0.tasks } }

    /// أيام الاختبار: نموذج كتاب أو مهمة قياس/تشخيص.
    func isTestDay(_ n: Int) -> Bool {
        let d = day(n)
        return d.bookTest != nil || d.tasks.contains { $0.mode.isMeasurement }
    }
    /// يوم تدريب عادي: لا نموذج ولا قياس ولا تشخيص.
    func isRegularPracticeDay(_ n: Int) -> Bool { !isTestDay(n) }
}

// MARK: - تصنيف الروابط

enum LinkRole { case lesson, exercise, alternate }

struct ClassifiedLink: Identifiable, Hashable {
    let link: PlanLink
    let role: LinkRole
    let index: Int
    var id: String { "\(index)-\(link.url)" }
}

enum LinkClassifier {
    /// بدائل لا تُعرض إلا تحت «الرابط ما فتح؟»
    static let alternates: [String: Set<String>] = [
        "d01-t3": ["حجز الفندق"],
        "d02-t1": ["IELTS Listening sample test"],
        "d03-t1": ["حجز دورة خبز"],
        "d26-t2": ["مطابقة العناوين، التدريب الثاني", "إكمال الجمل، التدريب الثاني"],
        "d29-t1": ["تمرين الاتجاهات الأول"],
    ]

    static func classify(_ task: PlanTask) -> [ClassifiedLink] {
        task.links.enumerated().map { i, l in
            let role: LinkRole
            if alternates[task.id]?.contains(l.label) == true { role = .alternate }
            else if l.url.contains("/lesson/") { role = .lesson }
            else { role = .exercise }
            return ClassifiedLink(link: l, role: role, index: i)
        }
    }
    static func primary(_ task: PlanTask) -> [ClassifiedLink] { classify(task).filter { $0.role != .alternate } }
    static func alternate(_ task: PlanTask) -> [ClassifiedLink] { classify(task).filter { $0.role == .alternate } }
}

// MARK: - نوع مهمة الكتابة

enum WritingKind: String, Codable {
    case report   // تقرير كامل: 150 كلمة على الأقل في 20 دقيقة
    case essay    // مقال: 250 كلمة على الأقل في 40 دقيقة
    case both     // مهمتان (تقرير ثم مقال)
    case partial  // فقرة/مقدمة/خطة: بلا حد أدنى للكلمات

    var minimumWords: Int? {
        switch self {
        case .report: return 150
        case .essay: return 250
        default: return nil
        }
    }

    static let table: [String: WritingKind] = [
        "d05-t3": .essay, "d10-t3": .essay, "d17-t3": .essay, "d19-t3": .essay, "d24-t3": .essay,
        "d09-t3": .report, "d12-t3": .report, "d16-t3": .report, "d18-t3": .report,
        "d22-t3": .report, "d25-t3": .report, "d26-t3": .report,
        "d07-t2": .both, "d14-t2": .both, "d21-t2": .both, "d28-t2": .both,
    ]
    static func of(taskID: String) -> WritingKind { table[taskID] ?? .partial }
}

/// عدد حقول الإجابة المرقمة الافتراضي لمهمة (اختياري).
enum AnswerSlots {
    static let table: [String: Int] = ["d01-t1": 10]
    static func count(taskID: String) -> Int { table[taskID] ?? 0 }
}

/// عدد الأسئلة الافتراضي لمقام المحاولة.
enum DefaultTotals {
    static func total(for task: PlanTask) -> Int? {
        switch task.id {
        case "d01-t1": return 10
        case "d01-t3": return 8
        case "d01-t4": return 8
        default: break
        }
        if task.mode.isMeasurement && (task.skill == .L || task.skill == .R) { return 40 }
        return nil
    }
}
