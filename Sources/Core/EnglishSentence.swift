import Foundation

/// 用英文说的一句话。先换成后面认得的说法和语序，再和中文走同一条路：
/// “Move the dentist to 4pm” → “dentist 改到 4pm”，“every month on the 5th” → “每月5号”，“next week” → “下周”
extension Chat {
    private static let count = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "twelve": 12]
    private static let some = "(half an?|\\d{1,3}|an?|one|two|three|four|five|six|seven|eight|nine|ten|twelve)", unit = "(minute|min|hour|hr|day|night|week|month)s?"
    private static let dayPart = "(morning|afternoon|evening|night)", dayParts = ["morning": "早上", "afternoon": "下午"]
    private static let names = "(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|(?-i:Mon|Tues?|Wed|Thu(?:rs?)?|Fri|Sat|Sun)\\b\\.?)"
    private static func weekday(_ s: String) -> String { ["mo": "一", "tu": "二", "we": "三", "th": "四", "fr": "五", "sa": "六"][s.lowercased().prefix(2), default: "日"] }
    private static func dayLetters(in s: String) -> String { let r = re("\\b" + names); let n = s as NSString; return r.matches(in: s, range: NSRange(location: 0, length: n.length)).map { weekday(n.substring(with: $0.range)) }.joined() }

    // MARK: 日期和时间

    private static let lasts = re("\\bfor\\s+(?:(an?|one|two|three|four)\\s+and\\s+a\\s+half\\s+hours?|an\\s+hour\\s+and\\s+a\\s+half|\(some)\\s+\(unit))\\b")
    private static let clock = re("(?<![/.\\-])(?<!\\b(?:\(DateFinder.monthNames))\\.?\\s)\\b(\\d{1,2})((?:[:：]\\d{2})?)\\s*(?:o['’]?clock)?\\s+(?:in\\s+the\\s+(morning|afternoon|evening)|at\\s+(night))\\b"), oclock = re("\\b(\\d{1,2})\\s*o['’]?clock\\b")
    private static let past = re("\\b(?:at\\s+)?(half|(?:a\\s+)?quarter)\\s+(past|to)\\s+(\\d{1,2})\\b")
    private static let weekFirst = re("\\bnext\\s+week\\s*,?\\s*(?:on\\s+)?(?=\(names))")
    private static let ofMonth = re("\\b(?:on\\s+)?the\\s+(\\d{1,2})(?:st|nd|rd|th)\\s+of\\s+(next|this|every|each)\\s+month\\b"), monthEnd = re("\\b(?:at\\s+)?(?:the\\s+)?end\\s+of\\s+(?:(the|this|next)\\s+(month|year)|(\(DateFinder.monthNames))\\b)")
    // 重复的
    private static let everyWeek = re("\\b(?:every|each|weekly\\s+on|every\\s+week\\s+on)\\s+(\(names)s?(?:\\s*(?:,|and|&|,\\s*and)\\s*\(names)s?)*)"), plural = re("\\b(?:on\\s+)?((?:mon|tues|wednes|thurs|fri|satur|sun)days(?:\\s*(?:,|and|&|,\\s*and)\\s*(?:mon|tues|wednes|thurs|fri|satur|sun)days)*)\\b")
    private static let everyOther = re("\\b(?:every\\s+(?:other|second)\\s+|(?:every\\s+(?:two|2|other)\\s+weeks?|biweekly|fortnightly)\\s+on\\s+)(\(names))s?"), working = re("\\b(?:every\\s+(?:weekday|working\\s+day)|(?:on\\s+)?weekdays)\\b")
    private static let everyPart = re("\\bevery\\s+\(dayPart)\\b"), monthly = re("\\b(?:every|each)\\s+month\\s+on\\s+the\\s+(\\d{1,2})(?:st|nd|rd|th)\\b|\\bmonthly\\s+on\\s+the\\s+(\\d{1,2})(?:st|nd|rd|th)\\b|\\b(?:on\\s+)?the\\s+(\\d{1,2})(?:st|nd|rd|th)\\s*,?\\s*(?:every\\s+month|monthly)\\b")
    private static let yearly = re("[ ,]*\\b(?:every\\s+year|each\\s+year|yearly|annually)\\b(?:\\s+on\\b)?"), nextYear = re("(\\d{1,2}月\\d{1,2}日)\\s*,?\\s*next\\s+year\\b|\\bnext\\s+year\\s*,?\\s*(?:on\\s+)?(\\d{1,2}月\\d{1,2}日)")
    // 今天、明天
    private static let near = re("\\b(today|tomorrow)(?:['’]s)?\\b"), dark = re("\\b(tomorrow|this)\\s+(?:evening|night)\\b(?!\\s+(?:at\\s+)?\\d)|\\btonight(?:['’]s)?\\b")
    private static let loose = re("(?<=今天|明天|后天|日|号|周[一二三四五六日])(\\s*)(?:in\\s+the\\s+)?\(dayPart)\\b(?!\\s*(?:at\\s+)?\\d)")
    private static let spans = re("\\b(?:the\\s+)?(next|this|coming)\\s+(week|weekend|month)\\b|\\b(?:on\\s+|over\\s+)?the\\s+weekend\\b|\\b(?:the\\s+)?(?:next|coming)\\s+(?:few|couple\\s+of)\\s+(?:days|weeks)\\b|\\bcoming\\s+up\\b|\\bupcoming\\b|\\bmy\\s+week\\b")
    private static let feast = re("\\b(?:on\\s+)?(christmas\\s+eve|christmas\\s+day|new\\s+year['’]?s\\s+eve|new\\s+year['’]?s\\s+day|valentine['’]?s\\s+day|halloween)\\b")

    /// 在认几月几日之前要换的
    func englishBefore(_ text: String) -> String {
        var s = Self.each(Self.lasts, text) { g in
            guard let k = g(2)?.lowercased(), let u = g(3)?.lowercased() else { return "for \(((g(1).flatMap { Self.count[$0.lowercased()] } ?? 1) * 60) + 30) minutes" }
            if k.hasPrefix("half") { return u.hasPrefix("h") ? "for 30 minutes" : nil }
            return "for \(Int(k) ?? Self.count[k]!) \(u)s"
        }
        s = Self.each(Self.past, s) { g in
            let h = g.number(3)!, half = g(1)!.lowercased() == "half", to = g(2)!.lowercased() == "to"; guard (1...23).contains(h) else { return nil }
            return to ? half ? nil : String(format: "at %d:45", h == 1 ? 12 : h - 1) : "at \(h):\(half ? "30" : "15")"
        }
        s = Self.each(Self.clock, s) { g in Self.dayParts[(g(3) ?? "").lowercased(), default: "晚上"] + g(1)! + (g(2)!.isEmpty ? "点" : g(2)!) }
        s = Self.each(Self.oclock, s) { g in g(1)! + "点" }
        s = Self.each(Self.everyOther, s) { g in "每两周的周\(Self.weekday(g(1)!)) " }
        s = Self.each(Self.everyWeek, s) { g in "每周\(Self.dayLetters(in: g(1)!)) " }
        s = Self.each(Self.plural, s) { g in "每周\(Self.dayLetters(in: g(1)!)) " }
        s = Self.each(Self.working, s) { _ in "每周一二三四五 " }
        s = Self.each(Self.everyPart, s) { g in g.after.range(of: "^\\s*(?:at\\s+)?\\d", options: .regularExpression) != nil ? "每天 " + g(1)! : "每天 (" + g(1)!.lowercased() + ")" }
        s = Self.each(Self.monthly, s) { g in "每月\((g(1) ?? g(2) ?? g(3))!)号 " }
        s = Self.each(Self.ofMonth, s) { g in ["next": "下个月", "this": "这个月"][g(2)!.lowercased(), default: "每月"] + g(1)! + "号 " }
        s = Self.each(Self.monthEnd, s) { g in
            if let m = g(3) { return "\(Self.monthOf(m))月底 " }
            let next = g(1)!.lowercased() == "next"; return g(2)!.lowercased() == "year" ? (next ? "明年底 " : "年底 ") : (next ? "下个月底 " : "月底 ")
        }
        return Self.each(Self.weekFirst, s) { _ in "next " }
    }
    /// 几月几日都认好以后要换的
    func englishAfter(_ text: String) -> String {
        var s = Self.each(Self.nextYear, text) { g in "明年" + (g(1) ?? g(2)!) + " " }
        if Self.has(Self.yearly, s) { s = Self.each(Self.yearly, s) { _ in " " }.replacingOccurrences(of: "(?:\\d{4}年)?(\\d{1,2}月\\d{1,2}日)", with: "每年$1", options: .regularExpression) }
        s = Self.each(Self.dark, s) { g in g(1)?.lowercased() == "tomorrow" ? "明晚 " : "今晚 " }
        s = Self.each(Self.near, s) { g in g(1)!.lowercased() == "today" ? "今天 " : "明天 " }
        s = Self.each(Self.loose, s) { g in " (" + g(2)!.lowercased() + ")" }
        s = Self.each(Self.spans, s) { g in
            guard let w = g(1)?.lowercased() else { let w = g(0)!.lowercased(); return w.hasSuffix("weekend") ? "这周末 " : w.hasSuffix("my week") ? "这周 " : "接下来 " }
            let u = g(2)!.lowercased(); return (w == "this" || w == "coming" && u == "weekend" ? "这" : "下") + (u == "month" ? "个月 " : u == "week" ? "周 " : "周末 ")
        }
        return Self.each(Self.feast, s) { g in
            guard finder.find(in: g.clause, reference: now).isEmpty else { return nil }
            let k = g(1)!.lowercased().filter { $0.isLetter }, (m, d) = ["christmaseve": (12, 24), "christmasday": (12, 25), "newyearseve": (12, 31), "newyearsday": (1, 1), "valentinesday": (2, 14)][k] ?? (10, 31)
            return cal.nextDate(after: cal.startOfDay(for: now).addingTimeInterval(-1), matching: DateComponents(month: m, day: d), matchingPolicy: .nextTime).map { written($0) + " " }
        }
    }
    private static let bareMonth = re("\\b(?:in|for|during|show|of|list)\\s+(\(DateFinder.monthNames))\\b(?!\\s*\\d)|\\b(january|february|april|june|july|august|september|october|november|december)\\b(?!\\s*\\d)")
    /// 问“in January”：整个一月
    func months(_ s: String) -> String { Self.each(Self.bareMonth, s) { g in "\(Self.monthOf((g(1) ?? g(2))!))月 " } }
    private static func monthOf(_ s: String) -> Int { (["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].firstIndex(of: String(s.lowercased().prefix(3))) ?? 0) + 1 }

    // MARK: 语序

    private static let polite = "^[ ]*(?:(?:please|pls|hey|hi|ok|okay|can you|could you|would you|will you|let['’]?s|i (?:want|need|have) to|i['’]?d like to)[ ,]+)*"
    private static let which = "(?:(?:the|my|our|that|this|it)\\b\\s*)?"
    private static let moving = re(polite + "(?:move|reschedule|change|shift|push|postpone|delay|bring|put off)\\s+\(which)(.*?)\\s*(?:\\b(?:back|forward|up|out)\\s+)?(?:\\bfrom\\s+(.+?)\\s+)?\\b(?:to|until|till)\\s+(.+?)(?:\\s+(?:instead|please))?[ .!?]*$")
    private static let shifting = re(polite + "(?:move|push|postpone|delay|bring|put off|shift|make)\\s+\(which)(.*?)\\s*(?:\\b(back|forward|up|out|ahead)\\s+)?(?:\\bby\\s+)?\(some)\\s+(minute|min|hour|hr|day|week)s?\\s*(later|earlier|back|forward|up|ahead)?[ .!?]*$")
    private static let naming = re(polite + "(?:rename\\s+\(which)(.*?)\\s*\\b(?:to|as)|(?:call|name)\\s+it)\\s+[\"“]?(.+?)[\"”]?[ .!?]*$")
    private static let placing = re(polite + "(?:change|set|update)\\s+the\\s+(?:location|place|venue|room)\\s+(?:(?:of|for)\\s+\(which)(.+?)\\s+)?to\\s+(.+?)[ .!?]*$|^the\\s+(?:location|place|venue|room)\\s+(?:is|will\\s+be)\\s+(.+?)[ .!?]*$")

    /// 英文把“改哪一条”放在动词后面。换成中文的语序，别的话原样不动
    func turned(_ text: String) -> String {
        guard text.range(of: "[A-Za-z]{2}", options: .regularExpression) != nil else { return text }
        func one(_ r: NSRegularExpression, _ f: (Found) -> String?) -> String? { let t = Self.each(r, text, f); return t == text ? nil : t }
        return one(Self.shifting) { g in
            let u = ["min": "分钟", "hou": "小时", "hr": "小时", "day": "天"][g(4)!.lowercased().prefix(3), default: "周"], k = g(3)!.lowercased(), way = ((g(2) ?? "") + " " + (g(5) ?? "")).lowercased()
            if g(2) == nil, g(5) == nil, text.range(of: "\\b(?:by|postpone|delay|push|put off)\\b", options: [.regularExpression, .caseInsensitive]) == nil { return nil }
            return g(1)! + " " + (way.range(of: "forward|up|ahead|earlier", options: .regularExpression) != nil ? "提前" : "推迟") + (k.hasPrefix("half") ? "半" + u : "\(Int(k) ?? Self.count[k]!)" + u)
        } ?? one(Self.placing) { g in g(3).map { "地点是" + $0 } ?? (g(1) ?? "") + " 地点改成" + g(2)! }
          ?? one(Self.naming) { g in (g(1) ?? "") + " 改名为" + g(2)! }
          ?? one(Self.moving) { g in
            // “Move to the new flat on Jan 5”是一件要做的事：to 后面紧跟着日期、时间或地点，才是改
            let to = g(3)!; guard finder.pieces(in: plain(to, as: .change), reference: now).first.map({ $0.range.location < 4 }) ?? false || Self.spot(to) != nil || to.range(of: "^(?:room|hall|building)\\b", options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
            return g(1)! + (g(2).map { " " + $0 } ?? "") + " 改到 " + to
        } ?? text
    }

    // MARK: 比名字

    /// 说哪一条时用不上的词
    private static let empty = Set("the an my our your its it that this these those on at in to for of with and or from by is are was were be been am do does did have has had can could will would should shall may please what whats when where which who how many much long there any anything something everything some event events plan plans planned planning schedule scheduled calendar show list tell give me you we us they next last week weekend month year day days today tomorrow tonight morning afternoon evening night time times date move change cancel delete remove reschedule postpone delay push bring make put off back forward earlier later start starts end ends going happening up out about if so then now again thing things monday tuesday wednesday thursday friday saturday sunday clock pm".split(separator: " ").map(String.init))
    /// 中日文两个字一组，英文整个词算一个
    static func terms(_ text: String) -> Set<String> {
        var out: Set<String> = [], word = "", run: [Character] = [], alone: Set<String> = []
        func flush() {
            if !word.isEmpty { let w = word.count > 3 && word.hasSuffix("s") && !word.hasSuffix("ss") ? String(word.dropLast()) : word; if w.count > 1, !empty.contains(word), !empty.contains(w) { out.insert(w) }; word = "" }
            if run.count == 1 { alone.insert(String(run)) } else if run.count > 1 { for i in 0..<run.count - 1 { out.insert(String(run[i...i + 1])) } }
            run = []
        }
        for c in text.lowercased() {
            if c.isASCII, c.isLetter || c.isNumber && !word.isEmpty { if !run.isEmpty { flush() }; word.append(c) }
            else if c.isLetter || c.isNumber { if !word.isEmpty { flush() }; run.append(c) }
            else if c != "'" && c != "’" { flush() }
        }
        flush(); return out.isEmpty ? alone : out
    }
    /// 有多像。英文的一个词顶中文的两组；长一点的词，开头一样也算
    static func likeness(_ a: Set<String>, _ b: Set<String>) -> Int {
        a.reduce(0) { n, x in
            guard x.first!.isASCII, x.first!.isLetter else { return n + (b.contains(x) ? 1 : 0) }
            return n + (b.contains(x) || x.count > 3 && b.contains { $0.count > 3 && ($0.hasPrefix(x) || x.hasPrefix($0)) } ? 2 : 0)
        }
    }
}
