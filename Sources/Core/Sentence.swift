import Foundation

/// 从一句话里读出要新建的事：先按日期和时间分成几小段，缺的那一半从旁边补上，再给每件事起名字。
extension Chat {
    public struct Item: Equatable {
        public var title: String, start: Date, end: Date?, allDay: Bool
        public var place: String?, notes: String?
        public var rule: Repeat?
    }
    /// 每隔几天、几周、几个月或几年一次，到哪天为止
    public struct Repeat: Codable, Equatable, Sendable {
        public enum Unit: String, Codable, Sendable { case day, week, month, year }
        public var unit: Unit, step: Int, until: Date?
        public init(_ unit: Unit, step: Int = 1, until: Date? = nil) { self.unit = unit; self.step = step; self.until = until }
    }

    // MARK: 图片和表格里的一行

    private static let clause = re("[，,。；;\\n]+|(?:然后|还有|以及)(?=[^，,。]*\\d)")
    static let between = re("^[ 　]*(?:到|至|[-–—~〜～]|から)[ 　]*$")
    private static func parts(_ s: String) -> [String] {
        let n = s as NSString; var out: [String] = [], at = 0
        for m in clause.matches(in: s, range: NSRange(location: 0, length: n.length)) { out.append(n.substring(with: NSRange(location: at, length: m.range.location - at))); at = NSMaxRange(m.range) }
        return (out + [n.substring(from: at)]).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
    /// 每个有日期或时间的小句是一件事；只有时间的，跟着前一句的日期。字照原样，不猜
    public func rows(_ s: String) -> [Item] {
        var clauses: [String] = [], lead = ""
        for p in Self.parts(s) {
            if Self.has(Self.timed, p) || !finder.find(in: p, reference: now).isEmpty { clauses.append(lead + p); lead = "" }
            else if clauses.isEmpty { lead += p + "，" } else { clauses[clauses.count - 1] += "，" + p }
        }
        var day: Date?
        return clauses.compactMap { c in
            var c = c, hits = finder.find(in: c, reference: now)
            if hits.isEmpty, let day { c = Self.stamp(day, cal) + " " + c; hits = finder.find(in: c, reference: now) }
            guard let h = hits.first(where: \.hasTime) ?? hits.first else { return nil }
            var end = h.end, cut = hits.map(\.whole)
            // “1月5日到8日”：连着几天
            if !h.hasTime, hits.count > 1, !hits[1].hasTime, hits[1].start > h.start {
                let a = NSMaxRange(h.range), gap = NSRange(location: a, length: hits[1].range.location - a)
                if Self.has(Self.between, (c as NSString).substring(with: gap)) { end = hits[1].start; cut.append(gap) }
            }
            day = cal.startOfDay(for: h.start)
            let (t, late) = name(c, cut, typed: false, ranged: h.end != nil), (rest, p) = Self.place(in: t)
            return Item(title: late && !rest.isEmpty && !rest.contains("截止") ? "截止：" + rest : rest, start: h.start, end: end, allDay: !h.hasTime, place: p)
        }
    }

    // MARK: 直接打的一句话

    /// 一件事要用到的字：日期、时间和名字可能散在几个小句里
    private struct Bit {
        var text: String, day: Bool, time: Bool, words: Bool
        var place: String?, notes: [String] = [], until: Date?
        var bare: Bool { !day && !time }
    }
    private func bit(_ t: String) -> Bit {
        let l = finder.pieces(in: t, reference: now)
        return Bit(text: t, day: l.contains(where: \.isDay), time: l.contains { !$0.isDay }, words: !name(t, l.map(\.range), typed: true, ranged: false).0.isEmpty)
    }
    private static let only = re("^(?:(?:准时|正式)?开始|开场|入场|集合|见面?|出发|到场|签到)$"), upTo = re("[ 　]*(?:(?:一直|直)?(?:到|至|截止到?|截至)|\\b(?:until|till))[ 　]*$")
    private static let times = re("(?:一?共|总共|连续|持续)[ 　]*(\\d{1,2}|\(han){1,3})[ 　]*个?(次|回|周|星期|礼拜|天|月)")

    /// 打的一句话里有几件事。没有日期的返回空；没说要做什么的，名字是空的
    public func items(_ text: String) -> [Item] {
        let s = ends(settle(plain(repeating(foreign(DateFinder.normalize(text))))))
        var bits: [Bit] = []
        for p in Self.parts(s) {
            for t in split(p) {
                let b = bit(t); if b.bare, !b.words { continue } // “谢谢”“帮我加两个日程”
                guard var l = bits.popLast() else { bits.append(b); continue }
                let marked = l.words && l.text.contains { Self.marks[$0] != nil }
                func join(_ t: String, _ sep: String) { l.text += sep + t; let n = bit(l.text); l.day = n.day; l.time = n.time; l.words = n.words }
                if marked, b.bare, Self.has(Self.times, b.text) { join(b.text, " ") } // “一共8次”
                else if marked, b.day, !b.time, !b.words, let d = finder.find(in: b.text, reference: now).first?.start { l.until = d; l.text = Self.swap(Self.upTo, l.text) { _ in "" } } // “到3月底”
                else if b.bare, !l.bare, let p = Self.spot(b.text) { l.place = p }
                else if b.bare, l.words, !l.bare { l.notes.append(name(b.text, [], typed: true, ranged: false).0) } // “记得带电脑”
                else if l.bare { join(b.text, "，") }                                       // “写论文，明天下午三点”
                else if !l.words { join(b.text, b.day && l.day ? "、" : " ") }              // “下周二，下午三点，开组会”“1月5日，1月6日，上课”
                else if !(l.day && b.day), !(l.time && b.time), !b.words || !b.day && Self.has(Self.only, name(b.text, finder.pieces(in: b.text, reference: now).map(\.range), typed: true, ranged: false).0) {
                    let n = b.text as NSString; join(finder.pieces(in: b.text, reference: now).map { n.substring(with: $0.range) }.joined(separator: " "), " ") // “6月14号入职，上午9点开始”
                } else { bits += [l, b]; continue }
                bits.append(l)
            }
        }
        var day: Date?
        return bits.filter { !$0.bare }.flatMap { read($0, &day) }
    }
    /// “一共8次”“持续5周”：最后一次在哪天
    private func last(_ k: Int, _ u: String, _ r: Repeat, _ first: Date) -> Date {
        if "次回".contains(u) { return cal.date(byAdding: r.unit == .day ? .day : r.unit == .week ? .weekOfYear : r.unit == .month ? .month : .year, value: (k - 1) * r.step, to: first)! }
        return cal.date(byAdding: .day, value: -1, to: cal.date(byAdding: u == "天" ? .day : u == "月" ? .month : .weekOfYear, value: k, to: cal.startOfDay(for: first))!)!
    }

    // MARK: 重复

    /// 说了“每周”“每天”的地方，留一个看不见的记号
    private static let marks: [Character: Repeat] = ["\u{E000}": Repeat(.day), "\u{E001}": Repeat(.week), "\u{E002}": Repeat(.week, step: 2), "\u{E003}": Repeat(.month), "\u{E004}": Repeat(.year)]
    private static let weekly = re("(每(?:两|2)个?(?:周|星期)|每?隔(?:一|1)?个?(?:周|星期)|双周|每个?(?:周|星期|礼拜))[ 　]*的?[ 　]*(?:周|星期|礼拜)?([一二三四五六日天](?:[ 　]*[、，,和及与跟/]?[ 　]*(?:周|星期|礼拜)?[一二三四五六日天](?![一二三四五六七八九十]*[点點號号月日天个]))*)")
    private static let daily = re("每[天日](?:的|都)?|天天(?=[ 　]*(?:早|晚|上午|下午|中午|\\d))|每个?(?=早上|晚上|上午|下午|中午|早晨|晚\\d|早\\d|[早晚]\(han))|\\bevery ?day\\b(?: at)?|\\bdaily\\b(?: at)?"), monthly = re("每个?月的?[ 　]*(?=(?:\\d{1,2}|\(han){1,3})[ 　]*[号號日])"), yearly = re("每年的?[ 　]*(?=(?:\\d{1,2}|\(han){1,3})[ 　]*[月/])")
    private func repeating(_ text: String) -> String {
        guard text.range(of: "每|隔|天天|双周|\\bevery|\\bdaily", options: [.regularExpression, .caseInsensitive]) != nil else { return text }
        var s = Self.each(Self.weekly, text) { g in
            let mark = g(1)!.range(of: "[两2隔双]", options: .regularExpression) == nil ? "\u{E001}" : "\u{E002}"
            return g(2)!.filter { "一二三四五六日天".contains($0) }.map { mark + "周" + String($0) }.joined() + " "
        }
        s = Self.each(Self.monthly, s) { _ in "\u{E003}" }; s = Self.each(Self.yearly, s) { _ in "\u{E004}" }
        return Self.each(Self.daily, s) { _ in "\u{E000}今天" }
    }

    // MARK: 分段

    /// 没写年份的日期：过去两周以上的，说的是明年
    private func settle(_ s: String) -> String {
        Self.swap(Self.yearless, s) { g in
            let y = cal.component(.year, from: now), m = Int(g(1)!)!, d = Int(g(2)!)!
            guard Self.valid(m, d), let a = cal.date(from: DateComponents(year: y, month: m, day: d)) else { return nil }
            return "\(a < now.addingTimeInterval(-14 * 86400) ? y + 1 : y)年\(m)月\(d)日"
        }
    }
    private static let yearless = re("(?<![\\d年])(\\d{1,2})月(\\d{1,2})日")
    private static let oneClock = "(?:\(part)[ 　]*)?\\d{1,2}[ 　]*(?:[:：]\\d{2}|[点點时時](?:\\d{1,2}分|半)?)", oneDay = "(?:\\d{4}年)?\\d{1,2}月\\d{1,2}日"
    /// “明天9点开会，11点结束”“1月5日出差到1月8日”：到什么时候，说在了后面
    private static let apart = re("(\(oneClock))([^\\d，,。；;]{1,20}?)(?:(?:到|至|直到)[ 　]*(\(oneClock))(?:结束|为止|散会|下课|放学)?|[，, 　]*(\(oneClock))[ 　]*(?:结束|为止|散会|下课|放学))(?=[ 　]*(?:$|[，,。；;]))")
    private static let away = re("(?<![\u{E000}-\u{E004}\\d年])(\(oneDay))([^\\d，,。；;]{1,20}?)(?:到|至|直到)[ 　]*(\(oneDay))(?=[ 　]*(?:$|[，,。；;]))")
    private func ends(_ s: String) -> String {
        Self.swap(Self.away, Self.swap(Self.apart, s) { g in g(1)! + "到" + (g(3) ?? g(4)!) + " " + g(2)! }) { g in g(1)! + "到" + g(3)! + " " + g(2)! }
    }

    /// 日期和时间之间只有这些字，就还是同一处
    private static let glue = re("^(?:[ 　，,、/&（）()~〜～–—\\-:：的在从到至和跟与及于是\u{E000}-\u{E004}]|から|まで|の|に|以及|还有|\\b(?:at|on|from|to|and|in|by|the)\\b)*$")
    private static let online = re("^在?(?:zoom|teams|google meet|meet|腾讯会议|飞书|钉钉|线上|网上|online)")
    private static let joint = re("(?<=[^ 　])[ 　]*(?:和|与|及|以及|还有|然后|接着)[ 　]*$")
    /// 一个小句里可能有几件事：“1月5日开会1月6日看牙”
    private func split(_ p: String) -> [String] {
        let n = p as NSString; var groups: [(range: NSRange, day: Bool, time: Bool)] = []
        func gap(_ a: Int, _ b: Int) -> String { n.substring(with: NSRange(location: a, length: max(0, b - a))) }
        for x in finder.pieces(in: p, reference: now) {
            if let g = groups.last, Self.has(Self.glue, gap(NSMaxRange(g.range), x.range.location)) { groups[groups.count - 1] = (NSUnionRange(g.range, x.range), g.day || x.isDay, g.time || !x.isDay) }
            else { groups.append((x.range, x.isDay, !x.isDay)) }
        }
        guard groups.count > 1 else { return [p] }
        func said(_ i: Int) -> String { name(gap(i == 0 ? 0 : NSMaxRange(groups[i - 1].range), i == groups.count ? n.length : groups[i].range.location), [], typed: true, ranged: false).0 }
        let before = !said(0).isEmpty && said(groups.count).isEmpty // 事情说在日期前面
        var out: [String] = [], at = 0, have = (day: groups[0].day, time: groups[0].time)
        for i in 1..<groups.count {
            let g = groups[i], a = said(i), b = said(i + 1)
            var same = !(have.day && g.day) && !(have.time && g.time) // “周五高铁上午10点到南京”：各说了一半
            // “1月5日组会下午3点体检”：两边都认得出是一件事
            if same, !before, !g.day, !a.isEmpty, !b.isEmpty, !Self.has(Self.online, b), Self.spot(b) == nil { let x = EventKind.of(a).tone, y = EventKind.of(b).tone; same = x == .plain || y == .plain || x == y }
            if same { have = (have.day || g.day, have.time || g.time); continue }
            let cut = before ? NSMaxRange(groups[i - 1].range) : g.range.location
            // 记号跟着后面的日期
            var c = cut; while !before, c > at, let u = UnicodeScalar(n.character(at: c - 1)), Self.marks[Character(u)] != nil { c -= 1 }
            out.append(Self.swap(Self.joint, gap(at, c)) { _ in "" }); at = c; have = (g.day, g.time)
        }
        return out + [gap(at, n.length)]
    }

    // MARK: 读出每一件

    private static let wholeDay = re("一?整天|全天|全日|終日|一日中|\\ball[- ]day\\b")
    private static let lasting = re("(?<!提前|推迟|延后|提早|迟到|休息|最后|最近|过去|第|每|隔|前|\\d)(?:(?:持续|大概|大约|预计|为期|时长|用时|一?共|约|\\bfor)[ 　]*)?(?:(\\d{1,3}|\(han){1,3})[ 　]*个?(半)?|(半)[ 　]*个?)[ 　]*(小时|钟头|分钟|天(?:(?:\\d{1,2}|\(han))[夜晚])?|晚(?![饭餐上会宴班自点课场间安霞])|hours?\\b|hrs?\\b|h\\b|minutes?\\b|mins?\\b|days?\\b|nights?\\b|weeks?\\b)(?![后後前内以之左右半]|\\s+(?:before|after|ago|later|from|until|till|notice))")
    /// 几秒，或者几天
    private func lasting(_ s: String) -> (range: NSRange, seconds: Double, days: Int)? {
        let n = s as NSString
        for m in Self.lasting.matches(in: s, range: NSRange(location: 0, length: n.length)) {
            func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : n.substring(with: m.range(at: i)) }
            let k = Double(g(1).flatMap(Self.number) ?? 0) + (g(2) != nil || g(3) != nil ? 0.5 : 0), u = g(4)!.lowercased(); guard k > 0 else { continue }
            if u.hasPrefix("week") { return (m.range, 0, Int(k * 7) - 1) }
            if u.hasPrefix("night") { return (m.range, 0, Int(k)) }
            if u.hasPrefix("天") || u.hasPrefix("day") { if k >= 2, k == k.rounded() { return (m.range, 0, Int(k) - 1) }; continue }
            if u == "晚" { if k == k.rounded() { return (m.range, 0, Int(k)) }; continue }
            return (m.range, k * (u == "分钟" || u.hasPrefix("m") ? 60 : 3600), 0)
        }
        return nil
    }
    private func read(_ b: Bit, _ day: inout Date?) -> [Item] {
        let s = b.text, n = s as NSString, all = finder.pieces(in: s, reference: now), days = all.filter(\.isDay).map(\.range), times = all.filter { !$0.isDay }.map(\.range)
        func text(_ r: NSRange) -> String { n.substring(with: r) }
        /// 这一天的这个时间
        func at(_ d: String, _ t: NSRange?) -> (start: Date, end: Date?)? { finder.find(in: t.map { d + " " + text($0) } ?? d, reference: now).first.map { ($0.start, $0.end) } }
        // “下周一和周三”“下周五到周二”：后面那个没说是哪一周，就在前一天之后
        var rule = s.compactMap { Self.marks[$0] }.first, names: [Int: String] = [:], prior: Date?
        for d in days {
            guard var x = at(text(d), nil)?.start else { continue }
            if rule == nil, let l = prior, x < l, text(d).range(of: "^(?:周|星期|礼拜)", options: .regularExpression) != nil { while x < l { x = cal.date(byAdding: .day, value: 7, to: x)! }; names[d.location] = Self.stamp(x, cal) }
            prior = x
        }
        /// 那一天，写成认得出的样子
        func name(_ d: NSRange) -> String { names[d.location] ?? text(d) }
        func linked(_ a: NSRange, _ b: NSRange) -> Bool { Self.has(Self.between, text(NSRange(location: NSMaxRange(a), length: max(0, b.location - NSMaxRange(a))))) }
        var cut = all.map(\.range), when: [(start: Date, end: Date?, all: Bool)] = [], once = false
        let long = lasting(s), whole = Self.wholeDay.firstMatch(in: s, range: NSRange(location: 0, length: n.length))
        if days.isEmpty {
            let today = Self.stamp(day ?? now, cal), first = times.first.flatMap { at(today, $0)?.start } ?? now
            let d = day == nil && first <= now ? Self.stamp(cal.date(byAdding: .day, value: 1, to: now)!, cal) : today
            when = times.compactMap { at(d, $0) }.map { ($0.start, $0.end, false) }
        } else if days.count > 1, linked(days[0], days[1]) || times.count > 1 && all.count > 3 && linked(all[1].range, days[1]) {
            // “1月5日到8日”“1月5日9点到1月8日17点”“1月5日到8日每天9点”
            guard let a = at(name(days[0]), nil)?.start, let z = at(name(days[1]), nil)?.start, z >= a else { return [] }
            once = true
            if times.count > 1, let x = at(name(days[0]), times[0])?.start, let y = at(name(days[1]), times[1])?.start { when = [(x, y, false)] }
            else if let t = times.first, let k = cal.dateComponents([.day], from: a, to: z).day, k < 14 { when = (0...k).compactMap { at(Self.stamp(cal.date(byAdding: .day, value: $0, to: a)!, cal), t) }.map { ($0.start, $0.end, false) } }
            else { when = [(a, z, true)] }
        } else if times.isEmpty { when = days.compactMap { at(name($0), nil) }.map { ($0.start, nil, true) } }
        else if days.count == 1 || times.count == 1 { when = days.flatMap { d in times.compactMap { at(name(d), $0) } }.map { ($0.start, $0.end, false) } } // “周一和周三下午3点”“明天9点和14点”
        else { when = days.compactMap { d in (times.first { $0.location > d.location } ?? times.last).flatMap { at(name(d), $0) } }.map { ($0.start, $0.end, false) } }
        // 同一天说了两遍的只算一次
        var seen: Set<Date> = []; when = when.filter { seen.insert($0.start).inserted }
        if let m = whole { cut.append(m.range) }
        if let l = long, !once {
            if l.days > 0, times.isEmpty { cut.append(l.range); when = when.map { ($0.start, cal.date(byAdding: .day, value: l.days, to: $0.start), true) } }
            if l.seconds > 0, !times.isEmpty { cut.append(l.range); when = when.map { ($0.start, $0.end ?? $0.start.addingTimeInterval(l.seconds), false) } }
        }
        guard let first = when.first, let final = when.last else { return [] }
        day = cal.startOfDay(for: final.start)
        if once { rule = nil }; rule?.until = b.until
        if let r = rule, let m = Self.times.firstMatch(in: s, range: NSRange(location: 0, length: n.length)), let k = Self.number(text(m.range(at: 1))), k > 0 { cut.append(m.range); rule!.until = last(k, text(m.range(at: 2)), r, first.start) }
        var (t, late) = self.name(s, cut, typed: true, ranged: when.contains { $0.end != nil })
        // 只说了日期和“三楼会议室”“入职示例公司”：那就是要做的事，不再当地点
        let (rest, found) = Self.place(in: t), bare = rest.isEmpty, p = found ?? (bare ? nil : b.place); t = bare ? b.place ?? "" : rest
        // “今晚看电影”：没说几点，留下“晚上”
        if times.isEmpty, !t.isEmpty, days.contains(where: { ["今晚", "明晚", "tonight"].contains(text($0).lowercased()) }), t.range(of: "[晚夜]|night|evening|dinner", options: [.regularExpression, .caseInsensitive]) == nil { t = t.range(of: "[\\p{Han}ぁ-ヺ]", options: .regularExpression) != nil ? "晚上" + t : t + " (evening)" }
        if late, !t.isEmpty { t = "截止：" + t }
        return when.prefix(24).map { w in
            var a = w.start, z = w.end
            // “每天早上8点”说在下午：从明天开始；“每周四上午9点”说在周四下午：从下周四开始
            if let r = rule, r.unit == .day || r.unit == .week, !w.all, a <= now { let k = r.unit == .day ? 1 : 7; a = cal.date(byAdding: .day, value: k, to: a)!; z = z.map { cal.date(byAdding: .day, value: k, to: $0)! } }
            return Item(title: t, start: a, end: z, allDay: w.all, place: p, notes: b.notes.isEmpty ? nil : b.notes.joined(separator: L("，", en: ", ")), rule: rule)
        }
    }

    // MARK: 起名字

    private static let family = "们的妈爸哥姐弟妹奶爷儿女老朋同"
    private static let fillers = [
        "^(?:(?:请(?!假|客|教|示|柬|愿|病|安|帖|辞)|麻烦(?:你)?|那(?![不个边里些天场年])(?:么|就)?|嗯+|好的|好(?=[，, ])|对了|你(?:可以|能不能|可不可以|能)?(?=[帮替给]我)|(?:可以|能不能|可不可以|能)(?=[帮替给]我)|ok\\b)[ ，,]*)+",
        "^(?:帮我)?(?:添加|[加放写记])[到进入](?:我的)?(?:日历|日程)(?:里|上|中)?[:：，, ]*",
        "^(?:(?:帮|给|替)(?:我|忙))?[在 ]*(?:(?:我的)?(?:日历|日程)(?:上|里|中)?)?(?:添加|增加|新建|创建|加上|加|建|安排|记录|记|设置|设|标|写上|放|定)(?:到日历|进日历)?(?:一下|(?:\\d|\(han))*[个条项场](?!班|假)(?:日程|提醒|行程|事件|安排)?(?:叫(?!车|外卖))?|(?:日程|提醒|行程|事件)(?=[:：，, ]|$))[:：，, ]*(?:时间)?",
        "^(?:帮|替)我(?![\(family)])[在 ]*(?:添加|增加|新建|创建|加上|加|建|安排|记录|记|设置|设|标|写上|放|定)?[:：，, ]*", "^给我[在 ]*(?:添加|增加|新建|创建|加上|加|建|安排|记录|记|设置|设|标|写上|放|定)[:：，, ]*",
        "^添加(?![剂物])[:：，, ]*", "^就?是(?![否不非枝日个])[:：，, ]*", "^(?:到时候)?(?:提醒我?|记得|记住|别忘了?|不要忘了?)(?:一下)?[:：，, ]*",
        "^(?:我(?![\(family)家])(?:要(?![闻求])|得|想|需要|打算|准备|计划)?|需要|要(?![闻求点])|得(?![到奖了])|有(?![机氧限关效声趣人事空没时钱])(?:一?[个场次节])?)[:：，, ]*",
        "^(?:(?:please|pls|can you|could you|would you)[ ,]+)*(?:put|add|enter|save|write|pencil in|mark|note)\\s+(?=.+\\s(?:to|on|in|into)\\s+(?:my|the)\\s+(?:calendar|schedule|diary)\\b)",
        "^(?:(?:please|pls|can you|could you|would you|i (?:have|need)(?: to\\b| an?\\b)?|i'?ve got(?: an?\\b)?|there(?:'s| is)(?: an?\\b)?|remind me(?: to\\b| about\\b| of\\b)?|remember to|don'?t forget(?: to\\b)?|add|(?:create|set up|make|schedule)(?=\\s+(?:an?|the)\\s+)|schedule|book(?=\\s+(?:an?\\s+)?(?:meeting|call|appointment)\\b))\\b[ ,:]*(?:(?:an?|the|new)\\s+)*(?:(?:event|reminder|appointment)\\b(?=\\s*(?:for|to|called|:))\\s*(?:for|to|called|:)?)?[ ,:]*)+"].map(re)
    private static let tail = re("(?:[，,。！!？?~～ ]*(?:谢谢你?|可以吗|好吗|行吗|(?<![酒网贴])吧|啊|哦|呢)?[，,。！!~～ ]*|(?:请|帮我|麻烦)*(?:加|放|写|记|添加)?(?:到|进|在)(?:我的)?(?:日历|日程)(?:里|上|中)?(?:去)?|(?:请|帮我|麻烦)+(?:加上|加一下|记一下|记下来|安排一下|添加一下)|(?:到时候|记得|请|麻烦)*(?:提前[^，,。]{1,6})?提醒(?:我|一下)+|[ ,]*\\b(?:to|on|in|into) (?:my|the) (?:calendar|schedule|diary)|[ ,]+(?:please|pls|thanks|thank you)[.!]*)+$")
    private static let kanaTail = re("(?<=.)(?:が(?:ある|あります|入った|入りました)(?:よ|ので|から)?|を(?:追加|登録|入れて)(?:して)?(?:ください|下さい)?)$")
    /// 日期后面的“前”“之前”“まで”：是期限
    private static let before = re("^[ 　]*(?:(?:之|以)?前(?!往|去|台|面|天|任|辈|端|后|往)|まで(?:に)?|截止|截至|为止)")
    private static let due = re("截止|截至|ddl|deadline|\\bdue\\b|締め?切|〆切|期限"), rowDue = re("截止|截至|到期|ddl|deadline|\\bdue\\b|締切|締め切|期限|まで|(?:之|以)前|(?<=[日天点分半一二三四五六日])[ 　]*前(?!往|去|台|面|天|任|辈|端|后)")
    private static let dueWords = re("的?[ 　]*(?:截止(?:日期|时间|日)?|截至|ddl|deadline|\\bdue(?: date| on| by)?\\b|〆切り?|締め?切り?|期限)[ 　]*(?:是|为|在|は|：|:)?[ 　]*"), hand = re("(?<=[^ 　]{2})[ 　]*(?:要|得|需要)?(?:上交|提?交)$")
    private static let kanaHead = re("^(?:から|までに|まで|には|では|に|で|は|の|を)(?=[^ 　])")
    private static let beforeCut = re("(?:[ 　，,、（(【\\[:：\u{E000}-\u{E004}]|(?<![存现正])在|(?<![关由对])于|(?<!不)是|从|(?<![报签迟遇找见收拿买赶提达迎])[到至]|(?<=[^ 　])(?:和|与|及|以及|还有|然后|接着)|\\b(?:at|on|from|in|the|this|of|for|and)\\b)+$"), english = re("\\b(?:by|before|until|till)[ 　]*$")
    /// “Rent is due on the 1st”剩下的“Rent is”；“(morning) call mum”：上午放到后面去
    private static let dangling = re("(?<=\\w)\\s+(?:is|are|will be|has to be|needs? to be)\\s*$|^\\s*(?:is|are|'s)\\b\\s*"), partFirst = re("^\\s*(\\((?:morning|afternoon|evening|night)\\))\\s+(.+)$")
    private static let afterCut = "^[ 　，,、的：:~〜～–—\\-）)】\\]\u{E000}-\u{E004}]+"

    /// 去掉日期、时间和“帮我加一个”这类话，剩下的就是要做的事。late：这是期限。图片和表格里的字照原样，只去掉日期
    func name(_ c: String, _ cut: [NSRange], typed: Bool, ranged: Bool) -> (String, late: Bool) {
        let s = c as NSString; var keep = IndexSet(integersIn: 0..<s.length), late = false
        for r in cut {
            keep.remove(integersIn: r.location..<NSMaxRange(r))
            // “周五前”“周五之前”里的“前”
            let rest = NSRange(location: NSMaxRange(r), length: s.length - NSMaxRange(r))
            if let m = Self.before.firstMatch(in: c, range: rest) { keep.remove(integersIn: m.range.location..<NSMaxRange(m.range)); if !(typed && ranged && s.substring(with: m.range).range(of: "まで|为止", options: .regularExpression) != nil) { late = true } }
        }
        var t: String
        if typed {
            var pieces: [String] = []
            for r in keep.rangeView {
                var x = s.substring(with: NSRange(location: r.lowerBound, length: r.count))
                if r.upperBound < s.length { // 后面就是日期
                    if Self.has(Self.english, x) { late = late || !ranged; x = Self.swap(Self.english, x) { _ in "" } }
                    x = Self.swap(Self.beforeCut, x) { _ in "" }
                }
                if r.lowerBound > 0 { x = Self.swap(Self.kanaHead, x) { _ in "" }; x = x.replacingOccurrences(of: Self.afterCut, with: "", options: .regularExpression) }
                if !x.trimmingCharacters(in: .whitespaces).isEmpty, !Self.has(Self.glue, x) { pieces.append(x) }
            }
            t = pieces.joined(separator: " ").replacingOccurrences(of: "(?<=\\p{Han}) +(?=\\p{Han})", with: "", options: .regularExpression)
            let whole = c.range(of: "(?:加|放|写|记|添加)(?:到|进|在)(?:我的)?(?:日历|日程)", options: .regularExpression) != nil
            for r in Self.fillers + [Self.tail, Self.kanaTail] + (whole ? [Self.re("^把(?=.)")] : []) { t = Self.swap(r, t) { _ in "" }.trimmingCharacters(in: .whitespaces) }
            if Self.has(Self.due, t) { late = true; t = Self.swap(Self.dueWords, t) { _ in " " } }
            if late { t = Self.swap(Self.hand, t.trimmingCharacters(in: .whitespaces)) { _ in "" } }
            t = Self.swap(Self.partFirst, Self.swap(Self.dangling, t) { _ in "" }) { g in g(2)! + " " + g(1)! }
            t = t.replacingOccurrences(of: "[（(][ 　]*[）)]|[\u{E000}-\u{E004}]", with: "", options: .regularExpression)
        } else {
            t = keep.rangeView.map { s.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }.joined(separator: " ")
            late = late || Self.has(Self.rowDue, c)
            t = t.replacingOccurrences(of: "^[ 　，,、的在从到至：:~〜–—\\-]+|[ 　，,、：:~〜–—\\-]+$", with: "", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: "^[ 　，,、的：:]+|[ 　，,、：:的]+$|(?<=\\p{Han}) +(?=\\p{Han})", with: "", options: .regularExpression).replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
        return (t, late)
    }
    /// 没有日期的话里，要做的是什么
    func subject(_ t: String) -> String {
        let x = name(t.replacingOccurrences(of: "^.*?安排(?:一?个)?时间", with: "", options: .regularExpression), [], typed: true, ranged: false); return x.late && !x.0.isEmpty ? "截止：" + x.0 : x.0
    }

    // MARK: 地点

    private static let spotted = re("[，,。；; ]*(?:地点|地址|位置)(?:就?在|是|为|：|:)?[ 　]*([^，,。；;]+)[，,。；;]*")
    /// 一看就是地点的词；后面一组要带上名字才算，例如“三楼”“图书馆”
    private static let site = "(?:[^ 　，,。的]{0,12}(?:学校|公司|(?<![大专国作画独人商])家(?![乡具长庭教电务])里?|医院|银行|机场|车站|图书馆|教室|办公室|会议室|实验室|食堂|酒店|线上|网上|zoom|teams)|[^ 　，,。的]{1,12}(?:楼|层|室|馆|店|厅|院|校|大学|(?<!网)站|中心|大厦|号|公园|广场|咖啡|诊所|研究所|门口))(?:[A-Za-z]?\\d{1,4}[室号楼层]?)?(?:里面?|内|旁边|附近|门口)?"
    private static let enAlone = re("^\\s*(?:(?:at|in)\\s+)?(?:the\\s+)?((?:room|hall|building|gate|suite)\\s+[A-Za-z]?\\d[A-Za-z0-9-]{0,5}|library|zoom|online)\\s*$"), enFoot = re("\\s+(?:at|in)\\s+(?:the\\s+)?((?:[A-Za-z0-9'’&.-]+\\s+){0,4}?(?:library|office|room|hall|building|clinic|hospital|caf[eé]|restaurant|school|campus|station|airport|gym|park|bar|pub|theat(?:er|re)|cinema|museum|lab|house|home|church|hotel|studio|stadium|cent(?:er|re))(?:\\s+[A-Za-z]?\\d{1,4})?|(?:room|hall|building|gate|suite)\\s+[A-Za-z]?\\d[A-Za-z0-9-]{0,5})$"), head = re("^在[ 　]*(\(site))(?![楼层室馆店厅院校站中号])[ 　]*(?=[^ 　的上里]{2})"), foot = re("[ 　，,]*(?<![约见定放住忘现存正])在[ 　]*(\(site))$"), sign = re("[ 　，,]*[@＠][ 　]*([^，,。；;@＠]+)$"), alone = re("^在?(\(site))$")
    /// “答辩，地点在三楼” → 答辩、三楼
    static func place(in t: String) -> (String, String?) {
        let n = t as NSString, all = NSRange(location: 0, length: n.length)
        for r in [spotted, sign, head, foot, enFoot] {
            guard let m = r.firstMatch(in: t, range: all) else { continue }
            let rest = n.replacingCharacters(in: m.range, with: "").trimmingCharacters(in: .whitespaces); if rest.count > 1 || r == spotted && !rest.isEmpty { return (rest, n.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)) }
        }
        return (t, nil)
    }
    /// 单独说的一个地点
    static func spot(_ t: String) -> String? {
        let n = t as NSString, all = NSRange(location: 0, length: n.length)
        return (spotted.firstMatch(in: t, range: all) ?? sign.firstMatch(in: t, range: all) ?? alone.firstMatch(in: t, range: all) ?? enAlone.firstMatch(in: t, range: all)).map { n.substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespaces) }
    }

    // MARK: 节日

    private static let feast = re("((?:今|明|后|後|来|來|去)年|(\\d{4})年)?[ 　]*的?[ 　]*(元旦节?|元日|圣诞(?:前夜|夜|节)?|平安夜|クリスマス(?:イブ)?|跨年夜|大晦日|情人节|バレンタイン(?:デー)?|妇女节|愚人节|劳动节|五一(?![班路])|儿童节|教师节|国庆节?|万圣节?|双十一|除夕夜?|大年三十|春节|大年初[一二三四五六七]|元宵节?|清明节?|端午节?|七夕节?|中秋节?|重阳节?)(?!的?(?:礼物|树|帽|老人|歌|卡|装|月饼|礼盒|限定|促销|大促|快乐|假期|作业|档|联欢|气氛|氛围|版|款|外观|[后後]|之后|以后|回来))")
    /// 话里提到的节日：“元旦”
    static func feast(in t: String) -> String? { let n = t as NSString; return feast.firstMatch(in: t, range: NSRange(location: 0, length: n.length)).map { n.substring(with: $0.range(at: 3)) } }
    /// 元旦、国庆、中秋……说的是哪一天。那一句里已经有日期的，它只是名字的一部分
    func feasts(_ s: String) -> String {
        Self.each(Self.feast, s) { g in
            guard finder.find(in: g.clause, reference: now).isEmpty else { return nil }
            let k = g(3)!, this = cal.component(.year, from: now), y = g(2).flatMap { Int($0) } ?? g(1).map { this + ["今": 0, "去": -1, "后": 2, "後": 2][String($0.prefix(1)), default: 1] }
            let fixed: [(String, Int, Int)] = [("元旦", 1, 1), ("元日", 1, 1), ("圣诞前夜", 12, 24), ("圣诞夜", 12, 24), ("圣诞", 12, 25), ("平安夜", 12, 24), ("クリスマスイブ", 12, 24), ("クリスマス", 12, 25), ("跨年", 12, 31), ("大晦日", 12, 31), ("情人节", 2, 14), ("バレンタイン", 2, 14), ("妇女节", 3, 8), ("愚人节", 4, 1), ("劳动节", 5, 1), ("五一", 5, 1), ("儿童节", 6, 1), ("教师节", 9, 10), ("国庆", 10, 1), ("万圣", 10, 31), ("双十一", 11, 11)]
            let today = cal.startOfDay(for: now), from = y.map { cal.date(from: DateComponents(year: $0, month: 1, day: 1))! } ?? today
            func next(_ c: Calendar, _ m: Int, _ d: Int, _ a: Date) -> Date? { c.nextDate(after: a.addingTimeInterval(-1), matching: DateComponents(month: m, day: d), matchingPolicy: .nextTime).map(cal.startOfDay) }
            if let f = fixed.first(where: { k.hasPrefix($0.0) }) { return next(cal, f.1, f.2, from).map(written) }
            if k.hasPrefix("清明") { // 公历 4 月 4 日或 5 日
                func day(_ y: Int) -> Date { let x = y % 100; return cal.date(from: DateComponents(year: y, month: 4, day: Int(Double(x) * 0.2422 + 4.81) - x / 4))! }
                let a = day(y ?? this); return written(a < from ? day(this + 1) : a)
            }
            var moon = Calendar(identifier: .chinese); moon.timeZone = cal.timeZone
            if k.hasPrefix("除夕") || k == "大年三十" { return next(moon, 1, 1, cal.date(byAdding: .day, value: 1, to: from)!).map { written(cal.date(byAdding: .day, value: -1, to: $0)!) } }
            let lunar: [(String, Int, Int)] = [("春节", 1, 1), ("元宵", 1, 15), ("端午", 5, 5), ("七夕", 7, 7), ("中秋", 8, 15), ("重阳", 9, 9)]
            let md = k.hasPrefix("大年初") ? (1, Self.number(String(k.last!)) ?? 1) : lunar.first { k.hasPrefix($0.0) }.map { ($0.1, $0.2) }
            return md.flatMap { next(moon, $0.0, $0.1, from) }.map(written)
        }
    }
}
