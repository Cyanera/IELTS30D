import Foundation

// MARK: - المحتوى الثابت (Vocabulary.json)

enum VocabQuestionKind: String, Codable, Hashable {
    case meaning   // ما معنى الكلمة؟
    case cloze     // أكملي الفراغ في الجملة
}

struct VocabWord: Codable, Hashable, Identifiable {
    let id: String
    let day: Int
    let en: String
    let ar: String
    let pos: String
    let example: String
    let exampleAr: String
    let collocations: [String]

    var posArabic: String { VocabText.posArabic(pos) }
    /// المثال والكلمة مخفية (لسؤال إكمال الفراغ والمراجعة).
    var clozeSentence: String { VocabText.blank(example, en) }
}

struct VocabQuestion: Codable, Hashable, Identifiable {
    let id: String
    let wordID: String
    let kind: VocabQuestionKind
    /// معرّفات الكلمات الأربع (منها الصحيحة). الترتيب العشوائي يتم وقت العرض.
    let options: [String]
}

struct VocabDay: Codable, Hashable, Identifiable {
    let day: Int
    let theme: String
    let themeAr: String
    let words: [VocabWord]
    let quiz: [VocabQuestion]
    var id: Int { day }
}

enum VocabError: Error, CustomStringConvertible {
    case missingFile
    case invalid(String)
    var description: String {
        switch self {
        case .missingFile: return "ملف المفردات Vocabulary.json غير موجود في حزمة التطبيق."
        case .invalid(let s): return "ملف المفردات غير صالح: \(s)"
        }
    }
}

enum VocabText {
    /// يخفي الكلمة (بحدود كلمة كاملة وبلا حساسية لحالة الأحرف).
    static func blank(_ sentence: String, _ word: String) -> String {
        guard let re = try? NSRegularExpression(
            pattern: "(?<![A-Za-z])" + NSRegularExpression.escapedPattern(for: word) + "(?![A-Za-z])",
            options: [.caseInsensitive]) else { return sentence }
        let range = NSRange(sentence.startIndex..., in: sentence)
        return re.stringByReplacingMatches(in: sentence, options: [], range: range, withTemplate: "_____")
    }

    static func posArabic(_ pos: String) -> String {
        pos.split(separator: "/").map { part -> String in
            switch part.trimmingCharacters(in: .whitespaces) {
            case "noun": return "اسم"
            case "verb": return "فعل"
            case "adjective": return "صفة"
            case "adverb": return "ظرف"
            case "phrase": return "عبارة"
            case "phrasal verb": return "فعل مركّب"
            case "passive verb": return "فعل مبني للمجهول"
            case "preposition": return "حرف جر"
            case "conjunction": return "أداة ربط"
            default: return part.trimmingCharacters(in: .whitespaces)
            }
        }.joined(separator: " / ")
    }
}

/// عنصر اختبار جاهز للعرض.
struct VocabQuizItem: Identifiable, Hashable {
    let question: VocabQuestion
    var id: String { question.id }
    let prompt: String            // السؤال (الجملة ذات الفراغ أو الكلمة)
    let promptIsEnglish: Bool
    let options: [Option]         // الخيارات بترتيب عشوائي
    struct Option: Hashable { let wordID: String; let text: String }
}

struct VocabCatalog {
    static let minutesPerDay = 15
    static let wordsPerDay = 10
    static let totalWords = 300

    let days: [VocabDay]
    private let byID: [String: VocabWord]

    init(days: [VocabDay]) throws {
        self.days = days
        var map: [String: VocabWord] = [:]
        for d in days { for w in d.words { map[w.id] = w } }
        self.byID = map
        try validate()
    }

    static func decode(_ data: Data) throws -> VocabCatalog {
        struct Root: Codable { let version: Int; let days: [VocabDay] }
        do {
            let r = try JSONDecoder().decode(Root.self, from: data)
            return try VocabCatalog(days: r.days)
        } catch let e as VocabError { throw e }
        catch { throw VocabError.invalid("\(error)") }
    }

    static func load(bundle: Bundle = .main) throws -> VocabCatalog {
        guard let url = bundle.url(forResource: "Vocabulary", withExtension: "json") else { throw VocabError.missingFile }
        return try decode(try Data(contentsOf: url))
    }

    private func validate() throws {
        guard days.count == 30, days.map({ $0.day }) == Array(1...30) else { throw VocabError.invalid("يجب أن توجد 30 قائمة") }
        var seen = Set<String>()
        for d in days {
            guard d.words.count == Self.wordsPerDay else { throw VocabError.invalid("القائمة \(d.day) فيها \(d.words.count) كلمة") }
            guard d.quiz.count == Self.wordsPerDay else { throw VocabError.invalid("اختبار القائمة \(d.day) فيه \(d.quiz.count) سؤالًا") }
            for w in d.words {
                guard seen.insert(w.id).inserted else { throw VocabError.invalid("معرّف مكرر \(w.id)") }
                if [w.en, w.ar, w.pos, w.example, w.exampleAr].contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty })
                    || w.collocations.count < 3 { throw VocabError.invalid("بيانات ناقصة في \(w.id)") }
            }
            let ids = Set(d.words.map { $0.id })
            for q in d.quiz {
                guard ids.contains(q.wordID), q.options.count == 4, Set(q.options).count == 4, q.options.contains(q.wordID),
                      q.options.allSatisfy({ byID[$0] != nil }) else { throw VocabError.invalid("سؤال غير صالح \(q.id)") }
            }
        }
    }

    func day(_ n: Int) -> VocabDay? { days.first { $0.day == n } }
    func word(_ id: String) -> VocabWord? { byID[id] }
    var allWords: [VocabWord] { days.flatMap { $0.words } }

    // MARK: عرض الاختبار

    func item(for q: VocabQuestion, using g: inout some RandomNumberGenerator) -> VocabQuizItem {
        guard let w = byID[q.wordID] else { fatalError("كلمة غير موجودة") }
        let opts = q.options.shuffled(using: &g).map { id -> VocabQuizItem.Option in
            let x = byID[id]!
            return .init(wordID: id, text: q.kind == .meaning ? x.ar : x.en)
        }
        switch q.kind {
        case .meaning: return VocabQuizItem(question: q, prompt: w.en, promptIsEnglish: true, options: opts)
        case .cloze: return VocabQuizItem(question: q, prompt: w.clozeSentence, promptIsEnglish: true, options: opts)
        }
    }

    func items(day: Int, using g: inout some RandomNumberGenerator) -> [VocabQuizItem] {
        (self.day(day)?.quiz ?? []).map { item(for: $0, using: &g) }
    }

    /// شرح التصحيح: يُعرض دائمًا، ويتضمن توضيح الخيار الخاطئ إن وُجد.
    func explanation(for q: VocabQuestion, chosen: String?) -> String {
        guard let w = byID[q.wordID] else { return "" }
        var lines: [String] = []
        switch q.kind {
        case .meaning:
            lines.append("الصحيح: «\(w.en)» تعني «\(w.ar)».")
            if let c = chosen, c != q.wordID, let x = byID[c] {
                lines.append("«\(x.ar)» هو معنى «\(x.en)» وليس «\(w.en)».")
            }
        case .cloze:
            lines.append("الصحيح: «\(w.en)» (\(w.ar)). الجملة كاملة: \(w.example)")
            if let c = chosen, c != q.wordID, let x = byID[c] {
                lines.append("«\(x.en)» تعني «\(x.ar)» ولا يستقيم بها معنى الجملة ولا تركيبها.")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - تقدّم المفردات (يُحفظ ضمن AppProgress)

enum VocabKnowledge: String, Codable, Hashable, CaseIterable {
    case know, review, new
    var arabic: String {
        switch self {
        case .know: return "أعرفها"
        case .review: return "تحتاج مراجعة"
        case .new: return "جديدة عليّ"
        }
    }
}

struct VocabWordState: Codable, Hashable {
    var knowledge: VocabKnowledge?
    var studied: Bool = false
    var favorite: Bool = false
    var sentence: String = ""
    var inReview: Bool = false
    /// عدد المراجعات الناجحة المتتالية (0...4).
    var stage: Int = 0
    /// تاريخ الاستحقاق (يوم تقويمي بصيغة yyyy-MM-dd).
    var dueDate: String?
    var mastered: Bool = false
    var wrongCount: Int = 0
    var lastReviewed: Date?

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        knowledge = try c.decodeIfPresent(VocabKnowledge.self, forKey: .knowledge)
        studied = try c.decodeIfPresent(Bool.self, forKey: .studied) ?? false
        favorite = try c.decodeIfPresent(Bool.self, forKey: .favorite) ?? false
        sentence = try c.decodeIfPresent(String.self, forKey: .sentence) ?? ""
        inReview = try c.decodeIfPresent(Bool.self, forKey: .inReview) ?? false
        stage = try c.decodeIfPresent(Int.self, forKey: .stage) ?? 0
        dueDate = try c.decodeIfPresent(String.self, forKey: .dueDate)
        mastered = try c.decodeIfPresent(Bool.self, forKey: .mastered) ?? false
        wrongCount = try c.decodeIfPresent(Int.self, forKey: .wrongCount) ?? 0
        lastReviewed = try c.decodeIfPresent(Date.self, forKey: .lastReviewed)
    }
    private enum K: String, CodingKey { case knowledge, studied, favorite, sentence, inReview, stage, dueDate, mastered, wrongCount, lastReviewed }
}

struct VocabQuizAttempt: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var day: Int
    var date: Date
    var score: Int
    var total: Int
    /// المحاولة الأولى لهذا اليوم هي التي تُحتسب في المتوسط.
    var isFirst: Bool
    /// سؤال ← الكلمة التي اختارتها.
    var answers: [String: String]
    var wrongWordIDs: [String]
}

struct VocabDayRecord: Codable, Hashable {
    var startedAt: Date?
    var completedAt: Date?
    var creditedMinutes: Int = 0
}

struct VocabProgress: Codable, Hashable {
    var words: [String: VocabWordState] = [:]
    var attempts: [VocabQuizAttempt] = []
    var days: [String: VocabDayRecord] = [:]

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: K.self)
        words = try c.decodeIfPresent([String: VocabWordState].self, forKey: .words) ?? [:]
        attempts = try c.decodeIfPresent([VocabQuizAttempt].self, forKey: .attempts) ?? []
        days = try c.decodeIfPresent([String: VocabDayRecord].self, forKey: .days) ?? [:]
    }
    private enum K: String, CodingKey { case words, attempts, days }
}
