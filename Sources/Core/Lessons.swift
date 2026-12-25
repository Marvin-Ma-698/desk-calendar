import Foundation

/// 一所学校的作息：每节课的钟点，前期和后期从哪天上到哪天（“月-日”，后期在第二年结束）
public struct School {
    let periods: [(from: String, to: String)], spring: (first: String, last: String), autumn: (first: String, last: String)
    /// 日本的大学常见的作息。各校不一样，请改成自己学校的
    public static let usual = School(periods: [("09:00", "10:30"), ("10:40", "12:10"), ("13:00", "14:30"), ("14:40", "16:10"), ("16:20", "17:50")], spring: ("04-08", "07-31"), autumn: ("10-01", "01-31"))
}

/// 课表，只按格式读，不用大模型。有两种文件：
/// 讲义日程写着“水曜2限”和每一次的日期；履修登记表只写着“水2 科目名”，日子按学校的学年历推算。
public enum Lessons {
    /// course：这份日程写明了哪门课的每一次，那门课就不用再推算了
    public struct Plan { public var found: [Candidate], course: String? }

    public static var school = Extra.school
    private static let zone = TimeZone(identifier: "Asia/Tokyo")!, week = Array("日月火水木金土")
    private static var days: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = zone; return c }

    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func groups(_ r: NSRegularExpression, _ s: String) -> [String]? {
        r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)).map { m in (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : (s as NSString).substring(with: m.range(at: $0)) } }
    }
    private static func number(_ s: String) -> Int? { Int(s.precomposedStringWithCompatibilityMapping) }
    /// 比较两处写的是不是同一门课
    static func key(_ s: String) -> String { s.precomposedStringWithCompatibilityMapping.lowercased().filter { $0.isLetter || $0.isNumber } }

    public static func read(_ d: SourceDoc, _ moments: [DateFinder.Moment], _ now: Date) -> Plan? { registered(d, now) ?? dated(d, moments, now) }

    /// 星期几：“月”，英文界面写成 “Mon”
    private static func dayName(_ c: Character) -> String { Language.now == .zh ? String(c) : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][week.firstIndex(of: c) ?? 0] }
    private static func lesson(_ d: SourceDoc, _ name: String, _ day: String, _ period: Int, _ room: String, _ line: String, _ notes: String) -> Candidate? {
        guard school.periods.indices.contains(period - 1), let a = Trips.date(day, school.periods[period - 1].from, zone), let b = Trips.date(day, school.periods[period - 1].to, zone) else { return nil }
        var c = Candidate(title: "上课：" + name, start: a, end: b, allDay: false, location: room, notes: notes, kind: .file, sourceKey: d.key, sourceTitle: d.title, sourceLink: d.link, snippet: line, lowConfidence: true)
        c.sure = true; c.zone = zone.identifier
        return c
    }

    // MARK: 写明了每一次日期的讲义日程

    private static let slot = re("([月火水木金土])曜日?の?[\\s　]*第?([1-5１-５])[\\s　]*(?:時?限|节)")
    private static let row = re("^[\\s　]*(?:第?[0-9０-９]{1,2}回?[\\s　.．:：]*)?(?:(?:20[0-9]{2}|令和[\\s　]*[0-9０-９]+)[\\s　]*年[\\s　]*)?[0-9０-９]{1,2}[\\s　]*(?:月[\\s　]*[0-9０-９]{1,2}[\\s　]*日|[/／][\\s　]*[0-9０-９]{1,2}(?![0-9０-９]))[\\s　]*(?:[（(][^）)]{1,3}[）)])?[\\s　:：]*(.*?)[\\s　]*$")
    private static let off = re("休講|休み|中止|停课|予備"), blank = re("[\\s　]+")
    private static let place = re("(?:講義室|教室|場所|会場|地点)[\\s　]*[：:][\\s　]*([^：:\\n。]{2,24})")
    private static let around = "(?:20[0-9]{2}|(?:令和|平成)[\\s　]*[0-9０-９]+|年度?|大学院|学部|前期|後期|講義|授業|科目|日程表?|予定表?|スケジュール|時間割|シラバス|について|の|[\\s　_＿・:：()（）\\-])+"
    private static let ends = re("^" + around + "|" + around + "$"), course = re("授業|講義|科目")

    private static func dated(_ d: SourceDoc, _ moments: [DateFinder.Moment], _ now: Date) -> Plan? {
        let s = d.text as NSString, lines = d.text.components(separatedBy: .newlines)
        guard let at = groups(slot, d.text), let n = number(at[2]), lines.filter({ groups(row, $0) != nil }).count >= 3, let name = name(d, lines) else { return nil }
        let room = groups(place, d.text)?[1].trimmingCharacters(in: .whitespaces) ?? ""
        var out: [Candidate] = []
        for m in moments {
            let line = s.substring(with: s.lineRange(for: m.range)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let what = groups(row, line)?[1] else { continue }
            if m.time != nil { return nil } // 每一次都写了钟点的，让大模型那边去读
            if groups(off, what) != nil { continue }
            let title = blank.stringByReplacingMatches(in: what, range: NSRange(location: 0, length: what.utf16.count), withTemplate: " ")
            guard var c = lesson(d, name + (title.isEmpty ? "" : " " + title.prefix(24)), m.day, n, room, line, L("\(dayName(Character(at[1])))曜\(n)限，钟点按日本大学常见的作息算，请核对")), c.start > now else { continue }
            if week[days.component(.weekday, from: c.start) - 1] != Character(at[1]) { c.sure = false; c.hint = "这天不是平常上课的星期，几点上课请看看" }
            out.append(c)
        }
        return Plan(found: out, course: key(name))
    }
    /// 课名：文件名和开头几行里都有的；没有的话，取开头写着“授業”“講義”的那一行
    private static func name(_ d: SourceDoc, _ lines: [String]) -> String? {
        func bare(_ s: String) -> String { ends.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: s.utf16.count), withTemplate: "") }
        let f = bare(Cleanup.fileName(d.title)), head = lines.prefix(12)
        if key(f).count >= 3, head.contains(where: { key($0).contains(key(f)) }) { return f }
        return head.filter { groups(course, $0) != nil }.map(bare).first { (3...30).contains(key($0).count) }
    }

    // MARK: 履修登记表

    private static let entry = re("^[\\s　]*([月火水木金土])([1-5１-５])[\\s　]+[A-Z0-9]{7}[\\s　]+(.+)$")
    /// “全専攻 後期 (文(院) ) 科目名 姓 名 1.5”
    private static let half = re("(前|後)期[\\s　]*[（(][^（）()]*(?:[（(][^（）()]*[）)])?[^（）()]*[）)][\\s　]*(.+?)[\\s　]+[^\\s　]+[\\s　]+[^\\s　]+[\\s　]+[0-9.]+[\\s　]*$")
    private static let issued = re("(20[0-9]{2})[\\s　]*[/年.\\-][\\s　]*([0-9]{1,2})")

    /// 没有写日期的课：从今天到这学期最后一天，每周一次。开学和结课的日子各校也不一样
    private static func registered(_ d: SourceDoc, _ now: Date) -> Plan? {
        guard d.text.contains("履修登録") else { return nil }
        let rows = d.text.components(separatedBy: .newlines).compactMap { l in groups(entry, l).flatMap { e in groups(half, e[3]).map { (day: Character(e[1]), period: number(e[2]) ?? 1, first: $0[1] == "前", name: $0[2], line: l) } } }
        if rows.isEmpty { return nil }
        let w = groups(issued, d.text), c = days, year = w.flatMap { Int($0[1]) } ?? c.component(.year, from: d.date), month = w.flatMap { Int($0[2]) } ?? c.component(.month, from: d.date), fiscal = month >= 4 ? year : year - 1
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone; f.dateFormat = "yyyy-MM-dd"
        let name = DateFormatter(); name.locale = Language.now.locale; name.timeZone = zone; name.dateFormat = L("M月d日", en: "MMMM d")
        var out: [Candidate] = []
        for r in rows {
            let last = f.date(from: r.first ? "\(fiscal)-" + school.spring.last : "\(fiscal + 1)-" + school.autumn.last)!, until = name.string(from: last)
            var t = max(c.startOfDay(for: now), f.date(from: "\(fiscal)-" + (r.first ? school.spring.first : school.autumn.first))!)
            while t <= last {
                let p = c.dateComponents([.month, .day, .weekday], from: t)
                if week[p.weekday! - 1] == r.day, !closed(p.month!, p.day!, p.weekday == 2),
                   var x = lesson(d, r.name, f.string(from: t), r.period, "", r.line, L("按履修登记表推算：每周\(dayName(r.day))曜\(r.period)限，上课到\(until)。停课或者已经结课的话，删掉就行。")), x.start > now {
                    x.weekly = key(r.name); out.append(x)
                }
                t = c.date(byAdding: .day, value: 1, to: t)!
            }
        }
        return Plan(found: out, course: nil)
    }
    /// 日本的节假日和寒假（春分、秋分不在上课的日子里）
    private static func closed(_ m: Int, _ d: Int, _ monday: Bool) -> Bool {
        [429, 503, 504, 505, 1103, 1123].contains(m * 100 + d) || m == 12 && d >= 29 || m == 1 && d <= 3 || monday && ((m == 10 || m == 1) && (8...14).contains(d) || m == 7 && (15...21).contains(d))
    }
}
