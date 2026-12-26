import Foundation

/// 听懂直接打字说的一句话。日期和时间全由程序算，模型只帮着起名字、找是哪一条，所以时间不会编错。
public struct Chat {
    let now: Date, cal: Calendar, finder: DateFinder
    public init(now: Date, calendar: Calendar = .current) { self.now = now; var c = calendar; c.firstWeekday = 2; cal = c; finder = DateFinder(calendar: c) }

    static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)) != nil }
    /// 把匹配到的每一处换掉。f 返回 nil 就不动；g(i) 是第 i 个括号里的字
    static func swap(_ r: NSRegularExpression, _ s: String, _ f: (_ g: (Int) -> String?) -> String?) -> String {
        let n = s as NSString; var out = "", at = 0
        for m in r.matches(in: s, range: NSRange(location: 0, length: n.length)) {
            guard let x = f({ i in m.range(at: i).location == NSNotFound ? nil : n.substring(with: m.range(at: i)) }) else { continue }
            out += n.substring(with: NSRange(location: at, length: m.range.location - at)) + x; at = NSMaxRange(m.range)
        }
        return out + n.substring(from: at)
    }

    // MARK: 把日期换成认得的写法

    static let han = "[零〇一二两兩三四五六七八九十]"
    /// 二十八 → 28
    static func number(_ s: String) -> Int? {
        if let n = Int(s) { return n }
        let v: [Character: Int] = ["零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        guard let i = s.firstIndex(of: "十") else { return s.count == 1 ? v[s.first!] : s.count == 2 && "零〇".contains(s.first!) ? v[s.last!] : nil } // 三点零五
        let a = s[..<i], b = s[s.index(after: i)...].filter { $0 != "零" && $0 != "〇" }
        guard a.count <= 1, b.count <= 1, let hi = a.isEmpty ? 1 : v[a.first!], let lo = b.isEmpty ? 0 : v[b.first!] else { return nil }
        return hi * 10 + lo
    }
    private static let weekday = re("((?:周|星期|礼拜|週)[一二三四五六日天])(?=\(han))")
    private static let count = re("(?<!\(han))(?!(?<=[早晚快慢有差多少大小好近远高低])一[点點])(\(han){1,3})(?=\\s*(?:[点點](?![点儿都也])|[时時](?![间間候期])|月(?![亮饼])|[号號](?![称码])|日(?![常程记本语])|天(?:之|以)?[后後]|个?(?:周|星期|礼拜)(?:之|以)?[后後]|个?半?(?:小时|钟头)|分钟|个半?月(?:之|以)?[后後]))")
    private static let minutes = re("(\\d{1,2}[点點])(?:([一三])刻|(\(han){2,3})分?(?![点點个個天人位])|(\(han))分(?!钟)|(\\d{2})(?![\\d分点點时時:：个個天人位号號日月年元块])|钟)")
    private static let later = re("(?:(\\d{1,3})\\s*(?:个)?(半)?|(半)\\s*个?)\\s*(分钟|小时|钟头|天|周|星期|礼拜|个?月)(?:之|以)?[后後](?:的?(?:周|星期|礼拜)([一二三四五六日天]))?")
    /// “过三天”就是“三天后”
    private static let passing = re("(?<![超不经通路度难])(?:[再等])?过((?:\\d{1,3}|\(han){1,3}|半)个?半?(?:天|周|星期|礼拜|个?月|小时|钟头|分钟))(?:[之以]?[后後])?")
    private static let words = re("大[后後]天|[明今][早晨](?:上)?|凌晨|清晨|早晨|清早|一大?早(?!点)|半夜|深夜|夜里|夜晚|晚间|(?<![\\p{Han}])[早晚](?=\\s*\\d)|(?<=[天日号一二三四五六]\\s?)[早晚](?=\\s*\\d)")
    private static let nextMonth = re("(下下?|这|本|這)个?月(?:的)?(\\d{1,2})[号號日]")
    private static let monthEnd = re("(?<!\\d)(\\d{1,2})月(?:底|末)|(下)?个?(?:本|这个?)?(月底|月末)|(今|明)?年底")
    private static let weekend = re("(下)?(?:个)?(?:这|本)?(?:个)?周末")
    private static let dayOnly = re("(?<![\\d月/.\\-])(\\d{1,2})\\s*\(ri)(?!\(counted))"), dayBefore = re("(\\d{1,2})\\s*[号號日]\\s*(?:到|至|[-–—~〜～]|から)\\s*$")
    private static let clock = re("(上午|早上|中午|下午|晚上|傍晚|午前|午後|今晚|明晚)?(的)?\\s*(?<![\\d:：.])(\\d{1,2})(?=[:：]\\d{2}|\\s*[点點时時](?![间間候]))")
    private static let evening = re("晚饭|晚餐|夜宵|聚餐|酒局|喝酒|演唱会|看电影|晚会|晚宴|夜跑|\\bdinner\\b|\\bconcert\\b"), morning = re("起床|早起|晨跑|晨练|早饭|早餐|早读|早班|日出|\\bbreakfast\\b")
    /// “晚上8点到10点”：后一个跟着前一个
    private static let earlier = re("(\(part)|今晚|明晚)?[ 　]*\\d{1,2}[ 　]*(?:[点點时時](?:\\d{1,2}分|半)?|[:：]\\d{2})[ 　]*(?:到|至|[-–—~〜～]|から)[ 　]*$")

    /// “旅行：1/5到1/8”“时间：1/5下午3点”：冒号后面是日期，不是几点几分
    private static let colon = re("(?:时间|日期|日時|(?<![\\d 　]))[ 　]*[:：](?=[ 　]*\\d{1,2}/\\d{1,2}(?![\\d/]))")

    /// typed：直接打的字，没说上午下午、没说哪天的替他补上；change：改时间，没说的部分照旧；picture：图片里的字，时间照原样
    public enum Source { case typed, change, picture }
    /// 换成 DateFinder 认得的写法：“二十八号三点半” → “12月28日下午3点半”
    public func plain(_ text: String, as source: Source = .typed) -> String {
        let today = cal.startOfDay(for: now)
        let mine = source != .picture, day = written
        func plus(_ u: Calendar.Component, _ n: Int, _ d: Date? = nil) -> Date { cal.date(byAdding: u, value: n, to: d ?? today)! }
        /// 某个月的第几天；那个月没有这一天返回 nil
        func nth(_ n: Int, month: Int) -> Date? {
            let m = cal.dateInterval(of: .month, for: plus(.month, month))!.start, d = plus(.day, n - 1, m)
            return n >= 1 && cal.isDate(d, equalTo: m, toGranularity: .month) ? d : nil
        }
        var s = DateFinder.normalize(text)
        if mine { s = foreign(Self.swap(Self.colon, s) { _ in " " }) }
        s = Self.swap(Self.weekday, s) { g in g(1)! + " " }
        if mine { s = Self.swap(Self.passing, s) { g in g(1)! + "后" } }
        s = Self.swap(Self.count, s) { g in Self.number(g(1)!).map(String.init) }
        if mine { s = numeric(s) }
        s = Self.swap(Self.minutes, s) { g in g(1)! + (g(2).map { $0 == "一" ? "15分" : "45分" } ?? (g(3) ?? g(4) ?? g(5)).flatMap(Self.number).map { "\($0)分" } ?? "") }
        s = Self.swap(Self.words, s) { g in
            let w = g(0)!
            if w.hasPrefix("大") { return day(plus(.day, 3)) }
            if w.hasPrefix("明") { return "明天早上" }; if w.hasPrefix("今") { return "今天早上" }
            return w == "凌晨" ? "上午" : w.contains("早") || w.contains("晨") ? "早上" : "晚上"
        }
        if mine { s = hours(s) }
        s = Self.swap(Self.later, s) { g in
            let n = g(1).flatMap { Int($0) } ?? 0, half = g(2) != nil || g(3) != nil, u = g(4)!
            switch u {
            case "分钟", "小时", "钟头":
                let d = now.addingTimeInterval(Double(n) * (u == "分钟" ? 60 : 3600) + (half ? 1800 : 0)), r = Date(timeIntervalSince1970: (d.timeIntervalSince1970 / 300).rounded() * 300)
                return day(r) + String(format: " %02d:%02d ", cal.component(.hour, from: r), cal.component(.minute, from: r))
            case "天": return day(plus(.day, n))
            case "周", "星期", "礼拜": // 两周后的周五：那一周的周五
                return day(g(5).map { plus(.day, 7 * n + Self.weekdays.firstIndex(of: $0 == "天" ? "日" : $0)!, cal.dateInterval(of: .weekOfYear, for: now)!.start) } ?? plus(.day, 7 * n))
            default: return day(plus(.month, n, half ? plus(.day, 15) : nil))
            }
        }
        s = Self.swap(Self.nextMonth, s) { g in nth(Int(g(2)!)!, month: g(1) == "下" ? 1 : g(1) == "下下" ? 2 : 0).map(day) }
        s = Self.swap(Self.monthEnd, s) { g in
            if g(0)!.hasSuffix("年底") { return "\(cal.component(.year, from: now) + (g(4) == "明" ? 1 : 0))年12月31日" }
            guard let m = g(1).flatMap({ Int($0) }) else { return day(plus(.day, -1, cal.dateInterval(of: .month, for: plus(.month, g(2) == nil ? 0 : 1))!.end)) }
            return (1...12).contains(m) ? day(plus(.day, -1, cal.dateInterval(of: .month, for: plus(.month, (m - cal.component(.month, from: now) + 12) % 12))!.end)) : nil
        }
        s = Self.swap(Self.weekend, s) { g in day(plus(.day, (g(1) == nil ? 0 : 7) + 5, cal.dateInterval(of: .weekOfYear, for: now)!.start)) }
        s = feasts(s)
        s = Self.each(Self.dayOnly, s) { g in
            let n = g.number(1)!; guard (1...31).contains(n) else { return nil }
            func next(_ n: Int, _ a: Date) -> Date? { (0...3).lazy.compactMap { nth(n, month: $0) }.first { $0 >= a } }
            // “20号到25号”：后一个在前一个之后
            let first = Self.dayBefore.firstMatch(in: g.before, range: NSRange(location: 0, length: g.before.utf16.count)).flatMap { Int((g.before as NSString).substring(with: $0.range(at: 1))) }.flatMap { next($0, today) }
            return next(n, first ?? today).map(day)
        }
        // 只说几点、没说上午下午：1 到 6 点当作下午；晚饭一类的当作晚上；今天已经过去的，再往后推半天
        let elsewhere = source == .change || finder.moments(in: s, reference: now, now: now).contains { $0.day != Self.stamp(now, cal) }
        s = Self.each(Self.clock, s) { g in
            guard mine, g(1) == nil, let h = Int(g(3)!), !g(3)!.hasPrefix("0"), h < 12, h > 0 else { return nil }
            if let m = Self.earlier.firstMatch(in: g.before, range: NSRange(location: 0, length: g.before.utf16.count)), m.range(at: 1).location != NSNotFound, ["下午", "晚上", "傍晚", "午後", "今晚", "明晚"].contains((g.before as NSString).substring(with: m.range(at: 1))) { return nil }
            let gone = !elsewhere && cal.date(bySettingHour: h, minute: 59, second: 0, of: now)! < now && cal.date(bySettingHour: h + 12, minute: 59, second: 0, of: now)! > now
            return h < 7 ? (Self.has(Self.morning, g.clause) ? "早上\(h)" : "下午\(h)") : gone || Self.has(Self.evening, g.clause) ? "晚上\(h)" : nil
        }
        // 有几点、没有哪一天：下一次到这个时间的那天
        if source == .typed, Self.has(Self.timed, s), finder.find(in: s, reference: now).isEmpty, let h = finder.find(in: "今天" + s, reference: now).first(where: \.hasTime) { s = (h.start > now ? "今天" : "明天") + s }
        return s
    }
    static func stamp(_ d: Date, _ cal: Calendar) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!) }

    // MARK: 想做什么

    public enum Intent: Equatable { case add, change, delete, ask, other }
    /// 说在开头或最后的才是要删；“去银行取消信用卡”是一件要做的事
    private static let del = re("^(?:(?:请|麻烦|帮我|给我|替我|那|嗯|好的?|我(?:想|要)?|把)[ ，,]*)*(?:删|取消|去掉|移除|撤掉|撤销)|(?:删[掉除]?|取消|去掉|移除|撤掉)(?:掉|了|吧|一下|它|可以吗|好吗|行吗)*[ 　]*(?:$|[，,。！!；;～~])|不(?:去|开(?!心)|上|参加|来)[^，。]{0,8}了|^(?:(?:please|pls|can you|could you)[ ,]+)*(?:remove|delete|cancel|drop|call off)\\b")
    static let moved = re("(?:时间)?(?:改|挪|移|换|调|推迟|延后|延期|延|提前|提早|推)(?:到|成|为|至|在)|(?<=[点點分半日号號\\d][ 　]?)(?:→|->)")
    private static let shift = re("(推迟|延后|往后推|往后挪|晚|提前|提早|往前挪|早)(?:了)?\\s*(?:(\\d{1,3}|\(han){1,3})\\s*个?(半)?|(半)个?)\\s*(分钟|小时|钟头|天|周|星期|礼拜)(?=(?:再?(?:开始?|举行|进行))?(?:吧|了|一下|可以吗|好吗|行吗)*[ 　]*(?:$|[，,。！!；;～~]))")
    private static let rename = re("(?:改名|名字|标题)(?:叫|改成|改为|成|为)+[“\"「]?(.+?)[”\"」]?$|改叫[“\"「]?(.+?)[”\"」]?$")
    private static let venue = re("(?:地点|地方|教室|会议室)(?:改成|改为|改到|换成|换到|是|在)[“\"「]?(.+?)[”\"」]?$")
    private static let question = re("[？?]|(?<!(?:问|确认|核对|检查|去看)[^，,。；;]{0,8})是(?:不是|否)|什么|哪天|哪些|哪个|在哪|哪里|哪儿|几点|几号|多少|有没有|有空(?!去|再|来|就|的话)|空不空|忙不忙|吗[。！!]?$|^(?:请|帮我|给我)*(?:查|看)(?:一?下|看)|列出|有啥|怎么样|^[^，。]{1,8}呢[。！!~]?$|(?:今天|明天|后天|周|星期|月)[^，。]{0,4}(?:的)?(?:安排|日程|行程)$|^(?:(?:please|pls|can you|could you)[ ,]+)*(?:what(?:['’]?s)?|when(?:['’]?s)?|which|where(?:['’]?s)?|who|show|list|tell me|do i|do we|am i|are we|is there|are there|is my|have i|any|how)\\b")
    private static let order = re("帮我(?:加|记|建|安排|添|定|设)|提醒我|添加|新建|加一?[个条项](?!班)|记一?下|[加放写记][到进入](?:我的)?(?:日历|日程)|\\b(?:remind me|set a reminder)\\b|^(?:(?:please|pls|can you|could you|would you)[ ,]+)*(?:add|schedule|create|set up|pencil in)\\b|^(?:(?:please|pls|can you|could you|would you)[ ,]+)*(?:put|enter|save|write|mark|note)\\b.+\\b(?:to|on|in|into) (?:my|the) (?:calendar|schedule|diary)\\b")

    private static let wrong = re("^(?:不对|不是|错了|说错了|搞错了|记错了|应该)[，,。 ]*(?:应该)?(?:是|在)?[，, ]*(.+)$|^(?:no|nope|sorry|wrong|oops|actually|i mean|i meant)[,.! ]+(?:(?:sorry|i mean|i meant|it['’]?s|it is|it should be|make it|that['’]?s|on|at)[, ]+)*(.+)$")
    /// “不对，是后天” → “后天”
    static func correction(_ t: String) -> String? { wrong.firstMatch(in: t, range: NSRange(location: 0, length: t.utf16.count)).map { m in (t as NSString).substring(with: m.range(at: m.range(at: 1).location == NSNotFound ? 2 : 1)) } }

    public func intent(_ said: String) -> Intent {
        let text = turned(said)
        if !Self.has(Self.order, text) {
            if moves(text) || Self.has(Self.shift, plain(text)) || Self.has(Self.rename, text) || Self.has(Self.venue, text) && items(text).isEmpty { return .change }
            if Self.has(Self.del, text) { return .delete }
            if Self.has(Self.question, text) { return .ask }
        }
        let l = items(text); return l.isEmpty || l.allSatisfy { idle($0, text) } ? .other : .add
    }
    /// “改到”后面是日期、时间或地点。“把美元换成日元”不是
    private func moves(_ t: String) -> Bool {
        guard let m = Self.moved.firstMatch(in: t, range: NSRange(location: 0, length: t.utf16.count)) else { return false }
        let to = (t as NSString).substring(from: NSMaxRange(m.range)); return t.hasPrefix("把") || t.hasPrefix("将") || !finder.pieces(in: plain(to, as: .change), reference: now).isEmpty || Self.spot(to) != nil
    }
    private static let mood = re("^(?:我|感觉|觉得|真的?|好|很|太|有点儿?|超级?|非常|特别|挺|蛮|不太?|没什么|一点都?不|都|也|还|又)*(?:累|困|烦|开心|高兴|快乐|难过|伤心|无聊|郁闷|生气|热|冷|凉快?|暖和?|忙|饿|不错|舒服|难受|焦虑|紧张|倒霉|美好|好|糟糕?|崩溃)(?:死|极|透|坏)?(?:了|啊|呀|哦|呢|吧|的|哈)*$|天气|下(?:大|小|暴)?[雨雪]|刮风|台风|气温|降温|快乐$|^(?:i['’]?m|i am|i feel|feeling|so|very|really|it['’]?s|it is|it will|what a)\\b.*\\b(?:tired|happy|sad|hungry|bored|cold|hot|sick|great|nice|good|bad|awful|weather|rain(?:ing|y)?|snow(?:ing|y)?|sunny)\\b|^(?:rain|snow)(?:ing|y)?$")
    /// “今天好累”“明天会下雨”“今天吃了火锅”：有日期，但不是要做的事
    private func idle(_ i: Item, _ text: String) -> Bool {
        guard i.allDay, i.end == nil, !i.title.isEmpty else { return false }
        return Self.has(Self.mood, i.title) || cal.isDate(i.start, inSameDayAs: now) && text.range(of: "了[。！!~～ ]*$|[吃喝看买去做写玩跑睡见聊学打洗拿收听走逛考练][完过到好]?了(?![吧吗])", options: .regularExpression) != nil && text.range(of: "要|该|得", options: .regularExpression) == nil
    }

    /// 想加，但没说哪天
    static func wantsAdd(_ t: String) -> Bool { has(order, t) }
    private static let plan = re("^(?:去|提?交|写(?!得)|买|开(?!心|玩笑)|见(?!笑)|约|参加|上课|考(?!虑|古)|面试|入职|离职|搬|体检|复诊|取|拿|寄|还(?!好|行|是|没|有|在|不)|修|办|签|预约|报名|报到|打电话|打扫|洗|剪|健身|跑步|出差|旅行|旅游|回国|回家|坐|飞|接(?!下来|着)|送|复习|聚餐|吃|约会|毕业|答辩|讲座|看(?!起来|来)|做(?!得|的))|^(?:submit|pay|buy|call|meet|visit|pick up|finish|write|book|dentist|interview|lunch|dinner|exam|flight|trip)\\b")
    /// 没说哪天，但听得出是一件要做的事
    /// 提到了那件事，但不是要做：“补牙疼不疼”“论文怎么降重”“喜欢打篮球”
    private static let chatter = re("怎么|怎样|如何|为什么|为啥|推荐|喜欢|讨厌|(.)不\\1|[疼痛](?:死|得|了|啊)*$|睡不着|坏了$|(?:好|太|真)(?:难|贵|慢|吃|看|玩|用)(?:了|啊|呀)*$|\\b(?:how|why|recommend|suggest|love|hate)\\b|(?<!['’]d |would )\\blike\\b")
    func isPlan(_ t: String) -> Bool {
        let s = subject(t); return (2...40).contains(s.count) && !Self.has(Self.question, t) && !Self.has(Self.mood, s) && (Self.wantsAdd(t) || !Self.has(Self.chatter, t) && (Self.has(Self.plan, s) || EventKind.of(s).tone != .plain))
    }
    /// 话里说了哪一天。只说了几点的不算
    func namesDay(_ t: String) -> Bool { finder.pieces(in: plain(t, as: .change), reference: now).contains(where: \.isDay) }
    private static let deep = re("之前|之后|以前|别的|其他|准备|建议|怎么|为什么|冲突|撞|合适|推荐|空闲|比较空|\\b(?:should|suggest|before|after|free|busy)\\b")
    /// 列一列安排答不了的问题
    static func isDeep(_ t: String) -> Bool { has(deep, t) }

    // MARK: 问哪几天

    private static let span = re("(今|明|后)[天日晚]|今晚|(下下?|这|本|這)?个?(?:周|星期|礼拜|週)([一二三四五六日天末])?|(下下?|这|本|這)个?月|(?<!\\d)(\\d{1,2})月(?!\\s*\\d)|最近|接下来|未来|以后")
    /// 问的是从哪天到哪天。没说返回 nil
    public func range(_ text: String) -> DateInterval? {
        let s = plain(text), today = cal.startOfDay(for: now)
        func days(_ d: Date, _ n: Int) -> DateInterval { DateInterval(start: cal.startOfDay(for: d), end: cal.date(byAdding: .day, value: n, to: cal.startOfDay(for: d))!) }
        let hits = finder.find(in: s, reference: now), said = months(foreign(text)), n = said as NSString
        for m in Self.span.matches(in: said, range: NSRange(location: 0, length: n.length)) {
            func g(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : n.substring(with: m.range(at: i)) }
            let w = n.substring(with: m.range), week = cal.dateInterval(of: .weekOfYear, for: now)!.start
            if ["最近", "接下来", "未来", "以后"].contains(w) { return days(today, 14) }
            if let k = g(5).flatMap({ Int($0) }), (1...12).contains(k) {
                let y = cal.component(.year, from: now) + (k < cal.component(.month, from: now) ? 1 : 0); return cal.dateInterval(of: .month, for: cal.date(from: DateComponents(year: y, month: k, day: 1))!)
            }
            if let k = g(4) { return cal.dateInterval(of: .month, for: cal.date(byAdding: .month, value: k == "下" ? 1 : k == "下下" ? 2 : 0, to: today)!) }
            let off = g(2) == "下" ? 7 : g(2) == "下下" ? 14 : 0
            if g(3) == "末" { return days(cal.date(byAdding: .day, value: off + 5, to: week)!, 2) }
            // “周”后面没有写星期几，才是整个星期
            if g(1) == nil, g(3) == nil, w.contains(where: { "周星礼週".contains($0) }), g(2) != nil {
                let a = cal.date(byAdding: .day, value: off, to: week)!; return DateInterval(start: max(today, a), end: cal.date(byAdding: .day, value: 7, to: a)!)
            }
        }
        guard let a = hits.first else { return nil }
        if hits.count > 1, let b = hits.last, b.start > a.start, Self.has(Self.between, (s as NSString).substring(with: NSRange(location: NSMaxRange(a.range), length: max(0, b.range.location - NSMaxRange(a.range))))) { return DateInterval(start: cal.startOfDay(for: a.start), end: days(b.start, 1).end) }
        return days(a.start, 1)
    }

    // MARK: 改哪一条、改成什么

    /// 日历里的一条
    public struct Entry: Codable, Equatable, Sendable {
        public var id: Int, title: String, start: Date, end: Date, allDay: Bool, place: String
        /// 只读的，改不了也删不掉
        public var locked: Bool
        /// 刚刚在对话里加进去的
        public var fresh: Bool
        public init(id: Int, title: String, start: Date, end: Date, allDay: Bool, place: String = "", locked: Bool = false, fresh: Bool = false) {
            self.id = id; self.title = title; self.start = start; self.end = end; self.allDay = allDay; self.place = place; self.locked = locked; self.fresh = fresh
        }
    }
    private static let noise = re("(?<=推迟|延后|提前|提早|往后推|往后挪|往前挪|晚|早)了?[ 　]*(?:\\d{1,3}|\(han){1,3}|半)个?半?(?:分钟|小时|钟头|天|周|星期|礼拜)|把|将|那个|这个|那场|这场|日程|安排|帮我|给我|请|一下|的|了|吧|删掉|删除|取消|去掉|移除|撤掉|不去|不开|推迟|延后|提前|提早|时间|地点|什么时候|几点|哪天|几号|是|在|有|会不会|[？?。，,！! ]")
    /// 说的是哪几条，最像的在前面。分数差得不多时都列出来，由用户来选
    public func find(_ said: String, in list: [Entry]) -> [Entry] {
        let text = turned(said), all = NSRange(location: 0, length: text.utf16.count), cut = [Self.moved, Self.rename].compactMap { $0.firstMatch(in: text, range: all)?.range.location }.min() ?? all.length
        let n = plain((text as NSString).substring(to: cut)) as NSString, hits = finder.find(in: n as String, reference: now)
        var keep = IndexSet(integersIn: 0..<n.length); hits.forEach { keep.remove(integersIn: $0.range.location..<NSMaxRange($0.range)) }
        let words = Self.swap(Self.noise, keep.rangeView.map { n.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }.joined(separator: " ")) { _ in " " }, mine = Self.terms(words), kind = EventKind.of(words)
        let scored = list.compactMap { e -> (Double, Entry)? in
            var p = Double(Self.likeness(mine, Self.terms(e.title + " " + e.place))) * 1.5
            if p == 0, mine.contains(where: { $0.count == 1 && e.title.contains($0) }) { p = 1 }
            if p == 0, kind.icon != nil, EventKind.of(e.title) == kind { p = 1.5 } // “航班”和“坐飞机去……”
            if !hits.isEmpty { p += hits.contains { cal.isDate($0.start, inSameDayAs: e.start) } ? 3 : -4 }
            if hits.contains(where: { $0.hasTime && $0.start == e.start }) { p += 2 }
            if mine.isEmpty && hits.isEmpty { p = e.fresh ? 3 : 0 } else if e.fresh { p += 0.5 }
            return p >= 1.5 ? (p, e) : nil
        }.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.start < $1.1.start }
        guard let best = scored.first else { return [] }
        return scored.filter { best.0 - $0.0 < 1 }.map(\.1)
    }
    /// 名字对得上的，不看日期。用来回答“论文什么时候交”
    public func named(_ text: String, in list: [Entry]) -> [Entry] {
        let s = plain(text), n = s as NSString; var keep = IndexSet(integersIn: 0..<n.length); finder.find(in: s, reference: now).forEach { keep.remove(integersIn: $0.range.location..<NSMaxRange($0.range)) }
        let words = Self.swap(Self.noise, keep.rangeView.map { n.substring(with: NSRange(location: $0.lowerBound, length: $0.count)) }.joined(separator: " ")) { _ in " " }, mine = Self.terms(words)
        let l = list.map { (Self.likeness(mine, Self.terms($0.title + " " + $0.place)), $0) }, best = l.map(\.0).max() ?? 0
        if best == 0 { let k = EventKind.of(words); return k.icon == nil ? [] : list.filter { EventKind.of($0.title) == k } }
        return l.filter { $0.0 == best }.map(\.1)
    }
    private static let long = Language.allCases.reduce(into: [Language: DateFormatter]()) { let f = DateFormatter(); f.locale = $1.locale; f.dateFormat = $1 == .zh ? "M月d日（EEE）" : "EEE, MMM d"; $0[$1] = f }
    func day(_ d: Date) -> String { Self.long[.now]!.string(from: d) }
    func when(_ d: Date, _ allDay: Bool) -> String { day(d) + (allDay ? "" : L("", en: ", ") + time(d)) }
    func time(_ d: Date) -> String { String(format: "%02d:%02d", cal.component(.hour, from: d), cal.component(.minute, from: d)) }
    /// 给人看的一行：1月9日（周六）09:40–12:30 坐飞机去台北
    func plainLine(_ e: Entry) -> String {
        let one = cal.isDate(e.start, inSameDayAs: e.end)
        let when = e.allDay ? one ? L("\(day(e.start))全天") : L("\(day(e.start))到\(day(e.end))") : self.when(e.start, false) + "–" + (one ? time(e.end) : self.when(e.end, false))
        return when + L(" ", en: ": ") + e.title.prefix(60) + (e.place.isEmpty ? "" : L("，", en: ", ") + e.place.prefix(40))
    }
    /// 给模型看的一行：#12 2027-01-09 09:40–12:30 坐飞机去台北 @ 地点
    func line(_ e: Entry, id: Bool) -> String {
        let a = Self.stamp(e.start, cal), b = Self.stamp(e.end, cal), when = e.allDay ? a + (a == b ? "" : " – " + b) + " all day" : a + " " + time(e.start) + "–" + (a == b ? "" : b + " ") + time(e.end)
        return (id ? "#\(e.id) " : "- ") + when + " " + e.title.replacingOccurrences(of: "\n", with: " ").prefix(80) + (e.place.isEmpty ? "" : " @ " + e.place.replacingOccurrences(of: "\n", with: " ").prefix(60)) + (e.allDay && Holiday.of(e.title, readOnly: e.locked)?.work == false ? " (public holiday)" : "") + (e.locked ? " (read-only)" : "") + (e.fresh ? " (just added in this conversation)" : "")
    }

    public struct Change: Equatable { public var title: String?, start: Date?, end: Date?, allDay: Bool?, place: String? }
    /// 这一条要改成什么样。看不出来返回 nil
    public func change(_ text: String, _ e: Entry) -> Change? {
        let s = plain(turned(text), as: .change), n = s as NSString, len = e.end.timeIntervalSince(e.start), all = NSRange(location: 0, length: n.length)
        func g(_ m: NSTextCheckingResult, _ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : n.substring(with: m.range(at: i)).trimmingCharacters(in: .whitespaces) }
        if let m = Self.rename.firstMatch(in: s, range: all), let t = g(m, 1) ?? g(m, 2), !t.isEmpty { return Change(title: t) }
        if let m = Self.venue.firstMatch(in: s, range: all), let t = g(m, 1), !t.isEmpty { return Change(place: t) }
        if let m = Self.moved.firstMatch(in: s, range: all) {
            let to = n.substring(from: NSMaxRange(m.range)).trimmingCharacters(in: .whitespaces), from = cal.startOfDay(for: e.start)
            if finder.pieces(in: to, reference: now).isEmpty, let p = Self.spot(to) { return Change(place: p) } // “改到三楼会议室”
            // 只说了几点：还是那一天
            let bare = Self.swap(Self.re("^(?:今天|明天)(?=.)"), to) { _ in nil }, hits = finder.find(in: bare, reference: now)
            if let h = hits.first(where: \.hasTime) { return Change(start: h.start, end: h.end ?? h.start.addingTimeInterval(e.allDay ? 3600 : len), allDay: false) }
            if let h = finder.find(in: Self.stamp(from, cal) + " " + bare, reference: now).first(where: \.hasTime), hits.isEmpty {
                return Change(start: h.start, end: h.end ?? h.start.addingTimeInterval(e.allDay ? 3600 : len), allDay: false)
            }
            if let h = hits.first { // 只说了哪天：还是那个钟点
                let days = cal.dateComponents([.day], from: from, to: h.start).day!
                return Change(start: cal.date(byAdding: .day, value: days, to: e.start), end: cal.date(byAdding: .day, value: days, to: e.end))
            }
        }
        if let m = Self.shift.firstMatch(in: s, range: all) {
            let back = ["提前", "提早", "往前挪", "早"].contains(g(m, 1)!), half = g(m, 3) != nil || g(m, 4) != nil, k = Double(g(m, 2).flatMap(Self.number) ?? 0) + (half ? 0.5 : 0), u = g(m, 5)!
            if ["天", "周", "星期", "礼拜"].contains(u) {
                let d = Int(k * (u == "天" ? 1 : 7)) * (back ? -1 : 1); return Change(start: cal.date(byAdding: .day, value: d, to: e.start), end: cal.date(byAdding: .day, value: d, to: e.end))
            }
            guard !e.allDay else { return nil }
            let x = k * (u == "分钟" ? 60 : 3600) * (back ? -1 : 1); return Change(start: e.start.addingTimeInterval(x), end: e.end.addingTimeInterval(x))
        }
        return nil
    }

    // MARK: 当作公共假期

    private static let turning = "作为|当[作成做]?|算[作成是]|按照?|(?:添?加|改|换|变|标记?|标注|设置?|记录?|写|弄|调整?|归|列)[回为成作]{1,2}|(?:添?加|标记?|放|归|列)[到进入](?![ 　]*(?:我的)?(?:日程|安排|行程))|\\b(?:as|into|to)\\b|\\b(?:make|mark|call)\\s+(?:it|this|that|them|these)(?:\\s+as)?\\b|(?<=\\b(?:make|mark|set)\\b.{1,40})(?<!\\b(?:on|for|in|over|during|after|before)\\s)(?=\\ban?\\s)"
    private static let being = "(?<be>是|算|\\b(?:is|are|be)\\b|(?<=\\bit|\\bthat)['’]s\\b)", never = "(?<no>不要|不用|不应该|不该|别|而?不是|并非|不|\\b(?:not|instead of|rather than|don['’]?t)\\b)"
    /// 一处说法：“作为日本的公共假期”“而不是日程”。最后一种是“公共假期，不是日程”，前面什么都没有
    private static let marking = re("(?:\(never)[ 　]*(?:\(turning)|是|算)?|\(turning)|\(being)|(?:^|[，,。；;：:])(?=[^，,。；;]{0,16}[，, ]*而?不[是要]))[ 　]*(?:一?个|\\b(?:an?|the)\\b)?[ 　]*(?:(?:\(Holiday.land))(?:的|の|['’]s)?[ 　]*)?"
        + "(?:\(Holiday.word)|假期|假日|holidays?|(?<plan>(?:普通|一般|正常|平常|(?:normal|regular|ordinary)\\s+)?的?(?:日程|安排|行程|事件|events?)))"
        + "(?=[ 　]*(?:$|[，,。.！!？?；;、）)]|添加|加|处理|对待|来|显示|标|记|算|吧|了|就|而|不|啊|呀|哦|呢|吗|里|中|的(?:形式|方式|样子)|可以|行|好|谢|\\b(?:instead|please|not|rather|in|for|and)\\b))")
    /// “作为公共假期添加，而不是日程”：要当作公共假期（on）；“改回普通日程”：不再当作假期。没说这个返回 nil。
    /// turn：说的是“当作”“改成”，不是“1月11日是公共假期”；place：写在一起的是哪里；rest：去掉这些话以后剩下的，说的是哪一条、哪几天
    func marks(_ t: String) -> (on: Bool, turn: Bool, place: Holiday.Place?, rest: String)? {
        let n = t as NSString, asked = Self.has(Self.question, t); var on = false, off = false, turn = false, place: Holiday.Place?, rest = "", at = 0
        for m in Self.marking.matches(in: t, range: NSRange(location: 0, length: n.length)) {
            func has(_ k: String) -> Bool { m.range(withName: k).location != NSNotFound }
            let said = n.substring(with: m.range)
            if asked && (has("be") || t.contains("是不是")) { continue } // “1月11日是日本的公共假期吗”
            if has("be"), !has("plan"), !Holiday.mentioned(in: said), Holiday.place(in: said) == nil { continue } // “1/5到1/8是假期”，可能是自己休假
            switch (has("plan"), has("no")) {
            case (false, false): on = true; turn = turn || !has("be"); place = Holiday.place(in: said) ?? place
            case (true, false), (false, true): off = true
            case (true, true): break // “不是日程”，没说那是什么
            }
            rest += n.substring(with: NSRange(location: at, length: m.range.location - at)) + " "; at = NSMaxRange(m.range)
        }
        return on || off ? (on, turn, place, rest + n.substring(from: at)) : nil
    }
    /// 只说了“它”“这几天”“刚才那条”，没说是什么事
    static func isVague(_ t: String) -> Bool { !swap(vague, t) { _ in "" }.contains(where: \.isLetter) }
    private static let vague = re("请|麻烦|帮我|给我|替我|重新|直接|[把将]|它们?|[这那](?:[几些]?[天个条件]|段时间|些?日子|些)?|刚才?|刚|上面|前面|[个条]|添加|加上?|[改换变]|一下|应该|其实|[就也都]|全部?|不对|错了|[吧了啊哦呢吗的是而要我想说能里中]|谢谢你?|可以|好|行|日程|安排|行程|删[掉除]?|去掉|取消|\\b(?:it|this|that|these|those|them|please|make|mark|add|change|turn|set|instead|rather|can|could|you|the|events?|all|i|meant?|actually|no|sorry|should|be|is|are)\\b")
}
