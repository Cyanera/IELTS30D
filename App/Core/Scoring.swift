import Foundation

// MARK: - الأرقام العربية والإنجليزية

enum NumberParsing {
    /// يحوّل الأرقام العربية-الهندية والفارسية إلى لاتينية، والفاصلة العربية إلى نقطة.
    static func normalize(_ s: String) -> String {
        var out = ""
        for ch in s {
            switch ch {
            case "٠", "۰": out.append("0")
            case "١", "۱": out.append("1")
            case "٢", "۲": out.append("2")
            case "٣", "۳": out.append("3")
            case "٤", "۴": out.append("4")
            case "٥", "۵": out.append("5")
            case "٦", "۶": out.append("6")
            case "٧", "۷": out.append("7")
            case "٨", "۸": out.append("8")
            case "٩", "۹": out.append("9")
            case "٫", "،", ",": out.append(".")
            default: out.append(ch)
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func int(_ s: String) -> Int? {
        let t = normalize(s)
        if t.isEmpty { return nil }
        if let i = Int(t) { return i }
        if let d = Double(t), d == d.rounded(), abs(d) < 1e6 { return Int(d) }
        return nil
    }

    static func double(_ s: String) -> Double? {
        let t = normalize(s)
        if t.isEmpty { return nil }
        return Double(t)
    }

    /// يستخرج أرقام الأسئلة من نص مثل «3، 7 و٨ 10-12».
    static func questionNumbers(_ s: String) -> [Int] {
        let t = normalize(s).replacingOccurrences(of: "–", with: "-").replacingOccurrences(of: "—", with: "-")
        var result: [Int] = []
        var current = ""
        func flush() { if let n = Int(current) { result.append(n) }; current = "" }
        let chars = Array(t)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isNumber && c.isASCII { current.append(c) }
            else if c == "-" , let start = Int(current), i + 1 < chars.count {
                // نطاق a-b
                var j = i + 1
                var endStr = ""
                while j < chars.count, chars[j].isASCII, chars[j].isNumber { endStr.append(chars[j]); j += 1 }
                if let end = Int(endStr), end >= start, end - start < 200 {
                    current = ""
                    result.append(contentsOf: Array(start...end))
                    i = j
                    continue
                } else { flush() }
            } else { flush() }
            i += 1
        }
        flush()
        var seen = Set<Int>()
        return result.filter { seen.insert($0).inserted }.sorted()
    }

    static func numbersText(_ ns: [Int]) -> String { ns.map(String.init).joined(separator: "، ") }

    /// يقسم أجوبة ملصوقة إلى سطور، ويزيل ترقيمًا في أول السطر («1. » أو «١) »).
    static func answerLines(_ pasted: String) -> [String] {
        let lines = pasted.components(separatedBy: CharacterSet.newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.map { line in
            let n = normalize(line)
            var chars = Array(n)
            var k = 0
            while k < chars.count, chars[k].isASCII, chars[k].isNumber { k += 1 }
            if k > 0, k < chars.count, [".", ")", ":", "-", "،"].contains(String(chars[k])) {
                chars = Array(chars[(k + 1)...])
                return String(chars).trimmingCharacters(in: .whitespaces)
            }
            return line
        }
    }

    /// يعدّ الكلمات الإنجليزية/العربية بفصل المسافات.
    static func wordCount(_ s: String) -> Int {
        s.split { $0.isWhitespace || $0.isNewline }.filter { $0.contains { $0.isLetter || $0.isNumber } }.count
    }
}

// MARK: - الدرجات (Band)

enum Band {
    /// الدرجة الصالحة: بين 0 و9 بأنصاف الدرجات.
    static func isValid(_ b: Double) -> Bool {
        b >= 0 && b <= 9 && (b * 2) == (b * 2).rounded()
    }

    /// متوسط أربع درجات ثم أقرب نصف للأعلى عند التعادل (6.25 ← 6.5 ، 6.75 ← 7.0).
    static func overall(_ l: Double, _ r: Double, _ w: Double, _ s: Double) -> Double? {
        let all = [l, r, w, s]
        guard all.allSatisfy(isValid) else { return nil }
        let avg = (l + r + w + s) / 4
        return (avg * 2).rounded(.toNearestOrAwayFromZero) / 2
    }

    static func text(_ b: Double?) -> String {
        guard let b = b else { return "لم تُسجّل" }
        return b == b.rounded() ? String(format: "%.1f", b) : String(format: "%.1f", b)
    }
}

// MARK: - مجاميع المحاولات

enum Scoring {
    /// مجموع استماع كامل من أربعة أجزاء، nil إن نقص جزء أو خرج عن 0...10.
    static func listeningTotal(_ parts: [Int?]) -> Int? {
        guard parts.count == 4 else { return nil }
        var sum = 0
        for p in parts {
            guard let p = p, p >= 0, p <= 10 else { return nil }
            sum += p
        }
        return sum
    }

    static func isValidScore(_ score: Int?, total: Int?) -> Bool {
        guard let s = score, let t = total else { return false }
        return t > 0 && s >= 0 && s <= t
    }

    /// القياسات الكاملة الأولى من 40 لمهارة واحدة بترتيب التاريخ (تستبعد الإعادة والمتقطع والمراجعة).
    static func fullMeasurements(_ attempts: [Attempt], skill: Skill) -> [Attempt] {
        attempts.filter { $0.skill == skill && $0.isFullMeasurement }.sorted { $0.date < $1.date }
    }
}

// MARK: - صيغ العرض العربية

enum ArabicFormat {
    private static let digits: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]
    static func digitsAr(_ n: Int) -> String {
        String(String(n).map { c -> Character in
            if let v = c.wholeNumberValue, c.isASCII { return digits[v] }
            return c
        })
    }
    static func minutes(_ n: Int) -> String {
        switch n {
        case 1: return "دقيقة"
        case 2: return "دقيقتان"
        case 3...10: return "\(digitsAr(n)) دقائق"
        default: return "\(digitsAr(n)) دقيقة"
        }
    }
    static func clock(_ seconds: Double) -> String {
        let s = Int(max(0, seconds).rounded(.down))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
    static func hoursMinutes(seconds: Double) -> String {
        let total = Int((seconds / 60).rounded())
        let h = total / 60, m = total % 60
        if h == 0 { return minutes(m) }
        if m == 0 { return "\(digitsAr(h)) ساعة" }
        return "\(digitsAr(h)) ساعة و\(digitsAr(m)) د"
    }
}
