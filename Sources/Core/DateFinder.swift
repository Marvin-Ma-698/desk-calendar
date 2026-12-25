import Foundation

public struct DateHit {
    public var range: NSRange
    public var start: Date
    public var end: Date?
    public var hasTime: Bool
    /// 连结束时间一起的范围
    public var whole: NSRange
}

/// 本机初筛：在中、日、英文文本里找日期和时间，只把日期附近的片段留下来。
public struct DateFinder {
    let cal: Calendar
    public init(calendar: Calendar = .current) { cal = calendar }

    private static func re(_ p: String) -> NSRegularExpression {
        // \\d 会匹配全角等各种数字，而 Int() 不认识，所以只匹配 0-9；全角数字由 normalize 先转换
        try! NSRegularExpression(pattern: p.replacingOccurrences(of: "\\d", with: "[0-9]"), options: [.caseInsensitive])
    }
    /// 全角数字转成半角。每个字符的长度不变，所以找到的位置对原文仍然有效。
    static func normalize(_ s: String) -> String {
        guard s.utf16.contains(where: { (0xFF10...0xFF19).contains($0) }) else { return s }
        return String(decoding: s.utf16.map { (0xFF10...0xFF19).contains($0) ? $0 - 0xFEE0 : $0 }, as: UTF16.self)
    }
    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    /// 写全的月份和常见的缩写。“maybe 5”“market 12”不是日期
    static let monthNames = "jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?"
    /// may 也是“可以”：小写的，后面要有年份；大写的，后面不能是 I、we 这些词
    private static let monthPat = "(" + monthNames.replacingOccurrences(of: "|may|", with: "|(?-i:May|MAY)(?!\\s+(?:i|we|you|he|she|they|it|be|the|this|your|have|not)\\b)|may(?=[ ,0-9a-z]{0,8}\\b20\\d{2}\\b)|") + ")(?![a-z])\\.?"
    /// 同一行里的空格。用点、斜杠隔开的日期不会断成两行：“in 2027.⏎1. 2.”是编号
    private static let sp = "[ \\t\\u00A0\\u3000]"
    private static let ymd = re("(?<!\\d)(20\\d{2})(?:\\s*年\\s*|\(sp)*[/.\\-]\(sp)*)(\\d{1,2})(?:\\s*月\\s*|\(sp)*[/.\\-]\(sp)*)(\\d{1,2})(?!\\d)\\s*[日号號]?")
    private static let md = re("(?<![\\d年])(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*[日号號]")
    private static let slash = re("(?<![\\d/])(\\d{1,2})\\s*/\\s*(\\d{1,2})\\s*(?=[（(]\\s*[月火水木金土日一二三四五六])")
    /// 文献里的写法：“2004 May 7”“2019⏎Jan  5”。年份在前面，不看的话会当成明年的
    private static let enYMD = re("(?<![\\d.,/\\-])((?:19|20)\\d{2}),?\\s+\(monthPat)\(sp)+(\\d{1,2})(?:st|nd|rd|th)?\\b(?![:\\d])(?!,?\\s+20\\d{2})")
    /// 月和日可以被换行隔开，但“in May.⏎⏎8. Contract”里的 8 是下一条的编号。中间空了一行的，几号要单独占一行
    private static let enMDY = re("\\b\(monthPat)(?:\(sp)+|(?<!\\.)\(sp)*\\r?\\n\(sp)*(?!\\d{1,2}[.)、])|(?<!\\.)\\s+(?=\\d{1,2}(?:st|nd|rd|th)?\(sp)*(?:\\r?\\n|$)))(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(20\\d{2}))?\\b(?!:)")
    /// “Volume 26 April 1, 2015”里的 26 是卷号，不是 4 月 26 日
    private static let enDMY = re("\\b(\\d{1,2})(?:st|nd|rd|th)?(?:\(sp)+(?:\\r?\\n\(sp)*)?|\\r?\\n\(sp)*|(?<=\\n\(sp){0,3}\\d{1,2})\\s+)(?:of\\s+)?\(monthPat)(?:,?\\s+(20\\d{2}))?\\b(?!\\s+\\d{1,2}(?:st|nd|rd|th)?,?\\s+20\\d{2})")
    /// “12-15 10:52”“12/28 14:00”：后面紧跟着时间的才当日期
    private static let bare = re("(?<![\\d/.\\-–年月])(?<!\\d[:：])(\\d{1,2})[/\\-](\\d{1,2})[ 　]+(?=\\d{1,2}[:：]\\d{2})")
    private static let rel = re("(今天|今晚|今日|明天|明晚|明日|后天|後天|\\btoday\\b|\\btonight\\b|\\btomorrow\\b)")
    private static let week = re("(下下|下|本|这|這)?(?:个|個)?(?:周|星期|礼拜)([一二三四五六日天])")
    private static let ampm = "(上午|早上|中午|下午|晚上|傍晚|午前|午後)?\\s*"
    private static let clock = "(?:(\\d{1,2})\\s*(?:[:：]\\s*(\\d{2})|[点點时時](?![间間])(?:\\s*(\\d{1,2})\\s*分|(半))?)\\s*([ap]\\.?m\\b\\.?)?|(\\d{1,2})\\s*([ap]\\.?m\\b\\.?)|(正午|\\bnoon\\b))"
    private static let time = re(ampm + "(?<!\\d)" + clock)
    /// “3-5 PM”“下午3-5点”里没有单位的开始时间
    private static let bareStart = re("(上午|早上|中午|下午|晚上|傍晚|午前|午後)?\\s*(?<!\\d)(\\d{1,2})\\s*(?:[-–—~〜～至到]|to)\\s*$")
    private static let rangeSep = re("^\\s*(?:\\([^)]{1,8}\\))?\\s*(?:[-–—~〜～至到]|から|to\\b)\\s*")

    public static let keywords = re("会议|会議|开会|例会|组会|面试|面接|讲座|講演|研讨|答辩|报告会|汇报|截止|截至|締切|締め切り|期限|提交|提出|报名|申込|预约|预定|予約|航班|机票|登机|高铁|火车|车次|入住|退房|考试|試験|演出|演唱会|活动|典礼|体检|复诊|就诊|说明会|説明会|开始时间|时间[:：]|日时|日時|セミナー|ゼミ|\\b(?:meeting|interview|deadline|due|seminar|webinar|conference|workshop|appointment|reservation|booking|flight|departure|check-?in|exam|defen[cs]e|event|schedule[d]?|rsvp|call|zoom|teams|submission|register|registration)\\b")

    private func sub(_ m: NSTextCheckingResult, _ i: Int, _ s: NSString) -> String? {
        let r = m.range(at: i)
        return r.location == NSNotFound ? nil : s.substring(with: r)
    }

    private func make(_ y: Int?, _ m: Int?, _ d: Int?, _ ref: Date) -> Date? {
        guard let m, let d, (1...12).contains(m), (1...31).contains(d) else { return nil }
        let year = y ?? cal.component(.year, from: ref)
        func build(_ yy: Int) -> Date? {
            var c = DateComponents(); c.year = yy; c.month = m; c.day = d
            guard let r = cal.date(from: c), cal.component(.day, from: r) == d else { return nil }
            return r
        }
        guard y == nil else { return build(year) }
        // 没写年份：离参考日期半年以前的算明年，半年以后的算去年
        guard let r = build(year) ?? build(year + 1) else { return nil }
        let gap = r.timeIntervalSince(ref) / 86400
        if gap < -183 { return build(year + 1) }
        if gap > 183 { return build(year - 1) }
        return r
    }

    private func parseTime(_ m: NSTextCheckingResult, _ s: NSString) -> (h: Int, m: Int, half: Int)? {
        if sub(m, 9, s) != nil { return (12, 0, 2) }
        let prefix = sub(m, 1, s) ?? ""
        guard var h = Int(sub(m, 2, s) ?? sub(m, 7, s) ?? "") else { return nil }
        var min = Int(sub(m, 3, s) ?? sub(m, 4, s) ?? "0") ?? 0
        if sub(m, 5, s) != nil { min = 30 }
        let suffix = (sub(m, 6, s) ?? sub(m, 8, s) ?? "").lowercased()
        var half = 0 // 0 未注明, 1 上午, 2 下午
        if ["下午", "晚上", "傍晚", "午後"].contains(prefix) || suffix.hasPrefix("p") { half = 2 }
        if ["上午", "早上", "午前"].contains(prefix) || suffix.hasPrefix("a") { half = 1 }
        if half == 2 && h < 12 { h += 12 }
        if prefix == "中午" && h < 11 { h += 12 }
        if half == 1 && h == 12 { h = 0 }
        guard h <= 24, min < 60 else { return nil }
        return (h, min, half)
    }

    /// “客服热线：……（每日 09:00-21:00）”“診療時間 9:00〜12:00”：不是日程
    private static let hours = re("营业时间|營業時間|営業時間|受付時間|診療時間|开放时间|开馆时间|办公时间|客服|热线|熱線|服务电话|お問い合わせ|お問合せ|問合せ|年中無休|office hours|opening hours|business hours|monday to friday|mon(?:day)?\\s*[-–]\\s*fri|平日|工作日|每日|每天|毎日|\\+\\d{1,3}[ -]?\\d|(?<!\\d)0\\d{1,3}-\\d{2,4}-\\d{3,4}")
    /// 并列的日期之间：“2月8日（月）、2月10日（水）13:30〜17:00”，时间对两天都算数
    private static let listed = re("^[ 　]*(?:[（(]?(?:[月火水木金土日一二三四五六](?:曜日?)?|(?:周|星期)[一二三四五六日天]|(?:mon|tue|wed|thu|fri|sat|sun)[a-z]*)[）)]?)?[ 　]*(?:[、,，・/&＆]|和|と|及び|及|与|以及|and)[ 　]*$")
    /// 原文里的一个时刻
    public struct Moment: Equatable {
        /// yyyy-MM-dd 和 HH:mm，照原文写，是当地时间；没写时间的只有日期
        public var day: String, time: String?
        /// 时间（没有时间的是日期）在原文里的位置
        public var range: NSRange
        /// 时间和它的日期之间隔了几个字，写在同一行时是 0
        public var far = 0
        public var label: String { time.map { day + " " + $0 } ?? day }
    }
    /// 文字里从今天到约一年内的所有时刻，按出现的顺序。每个时间配它前面最近的日期；前面没有日期的，配紧跟在后面的
    public func moments(in text: String, reference: Date, now: Date) -> [Moment] {
        let text = Self.normalize(text), s = text as NSString, spans = daySpans(text, reference)
        let lo = cal.startOfDay(for: now), hi = now.addingTimeInterval(400 * 86400)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = cal.timeZone; f.dateFormat = "yyyy-MM-dd"
        let clock = DateFormatter(); clock.locale = f.locale; clock.timeZone = cal.timeZone; clock.dateFormat = "HH:mm"
        var out: [Moment] = []
        func add(_ d: Date, _ t: String?, _ r: NSRange, _ far: Int = 0) {
            guard cal.startOfDay(for: d) >= lo && d <= hi else { return }
            let m = Moment(day: f.string(from: d), time: t, range: r, far: far)
            if !out.contains(where: { $0.label == m.label && NSIntersectionRange($0.range, r).length > 0 }) { out.append(m) }
        }
        for d in spans { add(d.1, nil, d.0) }
        for m in Self.time.matches(in: text, range: NSRange(location: 0, length: s.length)) {
            guard var t = parseTime(m, s) else { continue }
            let row = s.lineRange(for: NSRange(location: NSMaxRange(m.range) - 1, length: 0))
            if row.length < 160, Self.hours.firstMatch(in: text, range: row) != nil, !spans.contains(where: { NSIntersectionRange($0.0, row).length > 0 }) { continue }
            // 匹配到的开头可能带着空格和换行，不算在位置里
            let at = [1, 2, 7, 9].map { m.range(at: $0).location }.min()!, prev = spans.last { NSMaxRange($0.0) <= at && at - NSMaxRange($0.0) < 600 }
            guard let d = prev ?? spans.first(where: { $0.0.location >= NSMaxRange(m.range) && $0.0.location - NSMaxRange(m.range) < 40 }) else { continue }
            if d.2 && t.half == 0 && t.h < 12 { t.h += 12 }
            let clock = t.h == 24 ? "23:59" : String(format: "%02d:%02d", t.h, t.m) // “24:00”写在当天，免得跑到第二天去
            let r = NSRange(location: at, length: NSMaxRange(m.range) - at), far = NSIntersectionRange(s.lineRange(for: d.0), m.range).length > 0 ? 0 : abs(at - NSMaxRange(d.0))
            add(d.1, clock, r, far)
            guard far == 0, var k = spans.firstIndex(where: { $0.0 == d.0 }) else { continue }
            while k > 0 {
                let a = NSMaxRange(spans[k - 1].0), gap = NSRange(location: a, length: max(0, spans[k].0.location - a))
                guard gap.length < 16, Self.listed.firstMatch(in: text, range: gap) != nil else { break }
                k -= 1; add(spans[k].1, clock, r)
            }
        }
        // “下午3-5点”这种写法，开始的时间没有单位，要靠 find 才认得出
        for h in find(in: text, reference: reference, window: lo...hi) where h.hasTime {
            for x in [h.start, h.end].compactMap({ $0 }) where !out.contains(where: { $0.time != nil && $0.label == f.string(from: x) + " " + clock.string(from: x) }) {
                let midnight = f.string(from: x.addingTimeInterval(-60)) + " 23:59" // “24:00”上面已经记在前一天了
                if clock.string(from: x) != "00:00" || !out.contains(where: { $0.label == midnight }) { add(x, clock.string(from: x), h.range) }
            }
        }
        return out.sorted { $0.range.location < $1.range.location }
    }

    /// 文字里的日期：位置、那天的零点、是不是写着“今晚”一类的词。text 要先经过 normalize
    /// typed：直接打的一句话，“周一和周三”是两天；文件里挨在一起的星期几多半是表头
    private func daySpans(_ text: String, _ ref: Date, typed: Bool = false) -> [(NSRange, Date, Bool)] {
        let s = text as NSString
        let full = NSRange(location: 0, length: s.length)
        var days: [(NSRange, Date, Bool)] = [] // range, day, evening
        var covered = IndexSet()
        func add(_ r: NSRange, _ d: Date?, evening: Bool = false) {
            let span = r.location..<NSMaxRange(r)
            guard let d, !covered.intersects(integersIn: span) else { return }
            covered.insert(integersIn: span)
            days.append((r, d, evening))
        }
        for m in Self.ymd.matches(in: text, range: full) {
            add(m.range, make(Int(sub(m, 1, s)!), Int(sub(m, 2, s)!), Int(sub(m, 3, s)!), ref))
        }
        for m in Self.md.matches(in: text, range: full) {
            add(m.range, make(nil, Int(sub(m, 1, s)!), Int(sub(m, 2, s)!), ref))
        }
        for m in Self.slash.matches(in: text, range: full) {
            add(m.range, make(nil, Int(sub(m, 1, s)!), Int(sub(m, 2, s)!), ref))
        }
        func mon(_ x: String) -> Int { (Self.months.firstIndex(of: String(x.lowercased().prefix(3))) ?? 0) + 1 }
        // 先认后面写着年份的，再认年份写在前面的，最后才是没写年份的
        let dmy = Self.enDMY.matches(in: text, range: full).map { ($0, sub($0, 3, s), sub($0, 2, s)!, sub($0, 1, s)!) }, mdy = Self.enMDY.matches(in: text, range: full).map { ($0, sub($0, 3, s), sub($0, 1, s)!, sub($0, 2, s)!) }
        for (m, y, a, b) in dmy + mdy where y != nil { add(m.range, make(Int(y!), mon(a), Int(b), ref)) }
        for m in Self.enYMD.matches(in: text, range: full) { add(m.range, make(Int(sub(m, 1, s)!), mon(sub(m, 2, s)!), Int(sub(m, 3, s)!), ref)) }
        for (m, y, a, b) in dmy + mdy where y == nil { add(m.range, make(nil, mon(a), Int(b), ref)) }
        for m in Self.bare.matches(in: text, range: full) {
            add(NSRange(location: m.range.location, length: NSMaxRange(m.range(at: 2)) - m.range.location), make(nil, Int(sub(m, 1, s)!), Int(sub(m, 2, s)!), ref))
        }
        let today = cal.startOfDay(for: ref)
        for m in Self.rel.matches(in: text, range: full) {
            let w = sub(m, 1, s)!.lowercased()
            let off = ["明天", "明晚", "明日", "tomorrow"].contains(w) ? 1 : (["后天", "後天"].contains(w) ? 2 : 0)
            add(m.range, cal.date(byAdding: .day, value: off, to: today), evening: ["今晚", "明晚", "tonight"].contains(w))
        }
        let exact = covered
        for m in Self.week.matches(in: text, range: full) {
            // 紧跟在具体日期后面的“周三”只是补充说明
            if (typed ? exact : covered).intersects(integersIn: max(0, m.range.location - 4)..<m.range.location + 1) { continue }
            let target = ["一": 0, "二": 1, "三": 2, "四": 3, "五": 4, "六": 5, "日": 6, "天": 6][sub(m, 2, s)!]!
            let now = (cal.component(.weekday, from: today) + 5) % 7
            let pre = sub(m, 1, s)
            var off = target - now
            if pre == "下" { off += 7 } else if pre == "下下" { off += 14 } else if pre == nil && off < 0 { off += 7 }
            add(m.range, cal.date(byAdding: .day, value: off, to: today))
        }
        days.sort { $0.0.location < $1.0.location }
        return days
    }

    /// 一句话里的每一处日期和时间，按先后排好。“3点到5点”算一处。text 要先经过 normalize
    func pieces(in text: String, reference ref: Date) -> [(range: NSRange, isDay: Bool)] {
        let s = text as NSString, days = daySpans(text, ref, typed: true).map(\.0)
        var out = days.map { (range: $0, isDay: true) }, at = 0
        for m in Self.time.matches(in: text, range: NSRange(location: 0, length: s.length)) where parseTime(m, s) != nil {
            let a = [1, 2, 7, 9].map { m.range(at: $0).location }.min()!; var r = NSRange(location: a, length: NSMaxRange(m.range) - a)
            guard a >= at, !days.contains(where: { NSIntersectionRange($0, r).length > 0 }) else { continue }
            let tail = NSRange(location: NSMaxRange(r), length: min(24, s.length - NSMaxRange(r)))
            if let sep = Self.rangeSep.firstMatch(in: text, range: tail) {
                let l = NSMaxRange(sep.range), rest = NSRange(location: l, length: NSMaxRange(tail) - l)
                if let b = Self.time.firstMatch(in: text, options: [.anchored, .withTransparentBounds], range: rest), parseTime(b, s) != nil { r = NSUnionRange(r, b.range) }
            }
            at = NSMaxRange(r); out.append((r, false))
        }
        return out.sorted { $0.range.location < $1.range.location }
    }

    /// window：只需要这段时间内的结果时传入，可以少做很多无用的时间解析
    public func find(in text: String, reference ref: Date, window: ClosedRange<Date>? = nil) -> [DateHit] {
        let text = Self.normalize(text)
        let s = text as NSString
        let days = daySpans(text, ref)

        func wanted(_ i: Int) -> Bool { i < days.count && (window?.contains(days[i].1) ?? true) }
        var hits: [DateHit] = [], prevHadTime = false
        for (i, d) in days.enumerated() {
            guard wanted(i) || wanted(i + 1) else { prevHadTime = false; continue }
            let after = NSMaxRange(d.0)
            let next = i + 1 < days.count ? days[i + 1].0.location : s.length
            let prev = i > 0 ? NSMaxRange(days[i - 1].0) : 0
            let fwd = NSRange(location: after, length: max(0, min(next, after + 30) - after))
            let back0 = max(prev, d.0.location - 20)
            let back = NSRange(location: back0, length: d.0.location - back0)
            var tm = Self.time.firstMatch(in: text, options: [.withTransparentBounds], range: fwd)
            // 英文常写成 “3 PM on Dec 28”
            let forward = tm != nil
            if tm == nil, !prevHadTime {
                tm = Self.time.matches(in: text, options: [.withTransparentBounds], range: back).last
            }
            guard let tm, var t = parseTime(tm, s) else {
                prevHadTime = false
                hits.append(DateHit(range: d.0, start: d.1, end: nil, hasTime: false, whole: d.0)); continue
            }
            if d.2 && t.half == 0 && t.h < 12 { t.h += 12; t.half = 2 }
            var end: Date?, whole = NSUnionRange(d.0, tm.range)
            let tailLoc = NSMaxRange(tm.range)
            let tail = NSRange(location: tailLoc, length: min(24, s.length - tailLoc))
            if let sep = Self.rangeSep.firstMatch(in: text, range: tail) {
                let l = NSMaxRange(sep.range)
                if let m2 = Self.time.firstMatch(in: text, options: [.anchored, .withTransparentBounds], range: NSRange(location: l, length: NSMaxRange(tail) - l)),
                   var t2 = parseTime(m2, s) {
                    if t2.half == 2 && t.half == 0 && t.h < 12 && t.h + 12 <= t2.h { t.h += 12 }
                    if t.half == 2 && t2.half == 0 { // “晚上8点到10点”“晚上11点到1点”“晚上10点到12点”
                        if t2.h < 12 { if t2.h + 12 > t.h { t2.h += 12 } } else if t2.h == 12 && t.h > 12 { t2.h = 24 }
                    }
                    end = cal.date(bySettingHour: t2.h % 24, minute: t2.m, second: 0, of: d.1); whole = NSUnionRange(whole, m2.range)
                }
            }
            if end == nil, forward,
               let b = Self.bareStart.firstMatch(in: text, range: NSRange(location: after, length: max(0, tm.range.location - after))),
               var h0 = Int(sub(b, 2, s)!), h0 <= 24 {
                let pre = sub(b, 1, s) ?? ""
                if ["下午", "晚上", "傍晚", "午後"].contains(pre) {
                    if h0 < 12 { h0 += 12 }
                    if t.half == 0 && t.h < 12 { t.h += 12 }
                } else if pre.isEmpty && t.half == 2 && h0 < 12 && h0 + 12 <= t.h { h0 += 12 }
                end = cal.date(bySettingHour: t.h % 24, minute: t.m, second: 0, of: d.1)
                t = (h0, 0, 0)
            }
            let base = t.h == 24 ? cal.date(byAdding: .day, value: 1, to: d.1)! : d.1
            guard let start = cal.date(bySettingHour: t.h % 24, minute: t.m, second: 0, of: base) else { continue }
            if let e = end, e <= start { end = cal.date(byAdding: .day, value: 1, to: e) }
            let u = NSUnionRange(d.0, tm.range)
            hits.append(DateHit(range: u, start: start, end: end, hasTime: true, whole: whole))
            prevHadTime = true
        }
        return hits
    }

    public struct Snippet { public var text: String; public var hits: [DateHit] }

    /// 找出值得进一步识别的片段：日期在今天到约一年内，并且附近出现日程类词语。
    /// 每份内容最多取 limit 个字；超出时 clipped 为 true。
    public func snippets(in text: String, reference: Date, now: Date, requireKeyword: Bool, limit: Int = 6000) -> (items: [Snippet], clipped: Bool) {
        let s = text as NSString
        let lo = cal.startOfDay(for: now), hi = now.addingTimeInterval(400 * 86400)
        var out: [(r: NSRange, hits: [DateHit])] = [], total = 0, clipped = false
        for h in find(in: text, reference: reference, window: lo...hi) where h.start >= lo && h.start <= hi {
            let a = max(0, h.range.location - 180), b = min(s.length, NSMaxRange(h.range) + 220)
            let w = s.rangeOfComposedCharacterSequences(for: NSRange(location: a, length: b - a))
            let key = Self.keywords.firstMatch(in: text, range: w) != nil
            guard key || (h.hasTime && !requireKeyword) else { continue }
            let last = out.last.flatMap { NSMaxRange($0.r) >= w.location ? $0 : nil }
            let r = last.map { NSUnionRange($0.r, w) } ?? w
            let grow = r.length - (last?.r.length ?? 0)
            if total + grow > limit { clipped = true; break }
            total += grow
            if let last { out[out.count - 1] = (r, last.hits + [h]) } else { out.append((r, [h])) }
        }
        return (out.map { Snippet(text: s.substring(with: $0.r), hits: $0.hits) }, clipped)
    }

    /// 不用 Claude 时的本机识别结果。
    public func localCandidates(_ doc: SourceDoc, _ snips: [Snippet]) -> [Candidate] {
        let s = doc.text as NSString
        var out: [(line: Int, item: Candidate)] = []
        for sn in snips {
            for h in sn.hits where out.count < 5 {
                var title = doc.title, line = 0
                if doc.kind == .file {
                    let at = h.range.location, row = s.lineRange(for: NSRange(location: at, length: 0)), text = s.substring(with: row), here = NSRange(location: at - row.location, length: 0)
                    let own = Cleanup.phrase(line: text, date: here) ?? Cleanup.title(line: text, date: here)
                    line = row.location; title = own ?? Cleanup.fileName(doc.title)
                    if !Cleanup.isTodo(title, line: text, date: here, named: own != nil) { continue }
                }
                let c = Candidate(title: title, start: h.start, end: h.end ?? h.start.addingTimeInterval(3600), allDay: !h.hasTime,
                                  kind: doc.kind, sourceKey: doc.key, sourceTitle: doc.title, sourceLink: doc.link,
                                  snippet: sn.text, lowConfidence: true)
                if !out.contains(where: { $0.item.isSame(as: c) }) { out.append((line, c)) }
            }
        }
        // 文件的同一行里，先写了日期，又写了那天的几点：是一件事，留下有时间的
        guard doc.kind == .file else { return out.map(\.item) }
        return out.filter { x in !x.item.allDay || !out.contains { $0.line == x.line && !$0.item.allDay && cal.isDate($0.item.start, inSameDayAs: x.item.start) } }.map(\.item)
    }
}
