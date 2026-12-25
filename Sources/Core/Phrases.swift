import Foundation

/// 直接打字时，日期和时间有很多种写法：明年6/14、6.14、20270614、1/5-1/8、next Tuesday、来週の水曜、下午3-5点……
/// 这里先换成“2027年6月14日”“下周三”“下午3点到5点”这样没有歧义的写法，后面只要认这几种。
extension Chat {
    /// 一处匹配：第几个括号里的字，前面和后面的字
    struct Found {
        let n: NSString, m: NSTextCheckingResult
        func callAsFunction(_ i: Int) -> String? { m.range(at: i).location == NSNotFound ? nil : n.substring(with: m.range(at: i)) }
        func number(_ i: Int) -> Int? { self(i).flatMap { Int($0) } }
        var before: String { n.substring(to: m.range.location) }
        var after: String { n.substring(from: NSMaxRange(m.range)) }
        private static let stop = CharacterSet(charactersIn: "，,。；;！!？?\n")
        /// 这一处所在的小句，不算它自己
        var clause: String {
            let a = n.rangeOfCharacter(from: Self.stop, options: .backwards, range: NSRange(location: 0, length: m.range.location)), at = a.location == NSNotFound ? 0 : NSMaxRange(a), end = NSMaxRange(m.range)
            let b = n.rangeOfCharacter(from: Self.stop, range: NSRange(location: end, length: n.length - end))
            return n.substring(with: NSRange(location: at, length: m.range.location - at)) + " " + n.substring(with: NSRange(location: end, length: (b.location == NSNotFound ? n.length : b.location) - end))
        }
    }
    /// 把匹配到的每一处换掉，看得到前后文。f 返回 nil 就不动
    static func each(_ r: NSRegularExpression, _ s: String, _ f: (Found) -> String?) -> String {
        let n = s as NSString; var out = "", at = 0
        for m in r.matches(in: s, range: NSRange(location: 0, length: n.length)) {
            guard let x = f(Found(n: n, m: m)) else { continue }
            out += n.substring(with: NSRange(location: at, length: m.range.location - at)) + x; at = NSMaxRange(m.range)
        }
        return out + n.substring(from: at)
    }

    // MARK: 日语和英语

    private static let jaDay = re("(明[々明]後日|しあさって)|(明後日|あさって)|(あした|明日)|(今晩)|(明晩)")
    private static let jaWeek = re("(?:(再来週|来週|今週|次|今度|毎週)[ 　]*の?[ 　]*)?([月火水木金土日])曜日?")
    private static let jaMonth = re("(再来月|来月|今月)[ 　]*の?[ 　]*(?:(\\d{1,2})[ 　]*日|(末))")
    private static let jaLater = re("(\\d{1,3})[ 　]*(日|週間|[ヶかカヵケ]月|時間)[後后]")
    private static let jaTime = re("(夜中|夜|朝|夕方|お?昼)の?(?=[ 　]*\\d{1,2}[ 　]*[時时:：点])|(お昼)(?![ご休寝])")
    static let weekdays = ["一", "二", "三", "四", "五", "六", "日"]
    private static let kanji = ["月": "一", "火": "二", "水": "三", "木": "四", "金": "五", "土": "六", "日": "日"]

    private static let some = "(\\d{1,3}|an?|one|two|three|four|five|six|seven|eight|nine|ten)", unit = "(min(?:ute)?|hour|day|week|month)s?"
    private static let enCount = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10]
    private static let enLater = re("\\bin \(some)\\s+\(unit)\\b(?:'? time)?|\\b\(some)\\s+\(unit)\\s+(?:from now|later)\\b"), enAfter = re("\\b(?:the )?day after tomorrow\\b")
    /// 写全的星期几；缩写要大写开头，不然 sun、sat 都是别的意思
    private static let weekName = "(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday|(?-i:Mon|Tues?|Wed|Thu(?:rs?)?|Fri|Sat|Sun))\\b\\.?"
    private static let month = "(\(DateFinder.monthNames))\\b\\.?"
    /// “Thu, Jan 7”“Jan 7 (Thu)”里的星期几只是补充
    private static let enNear = re("\\b\(weekName),?\\s+(?=\(month)\\s*\\d)|(\\b\(month)\\s+\\d{1,2}(?:st|nd|rd|th)?),?\\s*\\(?\\b\(weekName)\\)?")
    private static let enWeek = re("(?:\\b(next|this|on|coming|every)\\s+)?\\b(\(weekName))(\\s+next week\\b)?")
    private static let enThe = re("\\b(?:on\\s+)?the\\s+(\\d{1,2})(?:st|nd|rd|th)\\b(?!\\s+(?:floor|street|ave|grade|chapter|page|time|day|week|edition|year|anniversary|meeting|class|lecture|session|round))")
    private static let enRange = re("\\b\(month)\\s+(\\d{1,2})(?:st|nd|rd|th)?\\s*(?:-|–|—|to|through|until|till)\\s*(?:\(month)\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\b(?!\\s*[:：]|\\s*[ap]\\.?m)(?:,?\\s+(20\\d{2})\\b)?")
    private static let enMDY = re("\\b\(month)\\s+(\\d{1,2})(?:st|nd|rd|th)?\\b(?!\\s*[:：]|\\s*[ap]\\.?m\\b)(?:,?\\s+(20\\d{2})\\b(?!\\s*[:：]))?")
    private static let enDMY = re("\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?\(month)(?!\\s*\\d{1,2}\\b)(?:,?\\s+(20\\d{2})\\b)?")
    private static let enPart = re("\\b(this\\s+)?(morning|afternoon|evening|night)(?:\\s+at)?\\s+(\\d{1,2})(?!\\d)(\\s*(?:[:：]\\d|[ap]\\.?m\\b))?|\\bthis\\s+(morning|afternoon|evening)\\b")
    private static let enAt = re("\\bat\\s+(\\d{1,2})(?=\\s*(?:$|[,.;!?，。]|\\p{Han}|(?:on|with|in|at|for|tomorrow|today|tonight|next|this)\\b))|\\bmidnight\\b"
        // “tomorrow at 10 group meeting”：紧跟在日期后面。“look at 3 papers”不是几点
        + "|(?<=(?:周[一二三四五六日]|[日号后天]|\\btomorrow|\\btoday|\\btonight)\\s{0,3})at\\s+(\\d{1,2})(?=\\s+[a-z])(?!\\s+(?:min(?:ute)?|h(?:ou)?r|day|week|month|year|people|person|percent|floor|street|st|ave|km|kg|mile)s?\\b)")
    private static func monthNumber(_ s: String) -> Int { (["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].firstIndex(of: String(s.lowercased().prefix(3))) ?? 0) + 1 }

    /// 日语和英语里说日期的词，换成中文的说法
    func foreign(_ text: String) -> String {
        var s = text
        if s.range(of: "[ぁ-ゖァ-ヺ々]|曜|来[週月]|今[週月晩夜]|明[後晩日]|[後后]|時|毎", options: .regularExpression) != nil {
            s = Self.each(Self.jaDay, s) { g in g(1) != nil ? "大后天" : g(2) != nil ? "后天" : g(3) != nil ? "明天" : g(4) != nil ? "今晚" : "明晚" }
            s = Self.each(Self.jaWeek, s) { g in
                let d = Self.kanji[g(2)!]!
                guard let p = g(1), "次今度".contains(p) else { return ["再来週": "下下周", "来週": "下周", "今週": "这周", "毎週": "每周"][g(1) ?? "", default: "周"] + d }
                let off = (Self.weekdays.firstIndex(of: d)! - (cal.component(.weekday, from: now) + 5) % 7 + 7) % 7
                return written(cal.date(byAdding: .day, value: off == 0 ? 7 : off, to: cal.startOfDay(for: now))!)
            }
            s = Self.each(Self.jaMonth, s) { g in let p = ["再来月": "下下个月", "来月": "下个月"][g(1)!, default: "这个月"]; return g(2).map { p + $0 + "号" } ?? (p == "下个月" ? "下个月底" : p == "这个月" ? "月底" : nil) }
            s = Self.each(Self.jaLater, s) { g in g(1)! + ["日": "天", "週間": "周", "時間": "小时"][g(2)!, default: "个月"] + "后" }
            s = Self.each(Self.jaTime, s) { g in g(2) != nil ? "中午" : ["夜中": "凌晨", "夜": "晚上", "朝": "早上", "夕方": "傍晚"][g(1)!, default: "中午"] }
            s = s.replacingOccurrences(of: "毎", with: "每")
        }
        s = s.replacingOccurrences(of: "週(?!間|刊|末)", with: "周", options: .regularExpression)
        guard s.range(of: "[A-Za-z]{2}", options: .regularExpression) != nil else { return s }
        s = englishBefore(s)
        s = Self.each(Self.enAfter, s) { _ in "后天" }
        s = Self.each(Self.enLater, s) { g in
            let k = (g(1) ?? g(3))!.lowercased(), u = (g(2) ?? g(4))!.lowercased().prefix(3)
            return "\(Int(k) ?? Self.enCount[k]!)" + (["min": "分钟", "hou": "小时", "day": "天", "wee": "周"][u] ?? "个月") + "后 "
        }
        s = Self.each(Self.enNear, s) { g in g(2) ?? "" }
        s = Self.each(Self.enRange, s) { g in
            let m = Self.monthNumber(g(1)!), d = g.number(2)!, e = g.number(4)!, n = g(3).map(Self.monthNumber) ?? (e > d ? m : m % 12 + 1)
            guard Self.valid(m, d), Self.valid(n, e) else { return nil }
            let y = g.number(5); return (y.map { "\(n < m ? $0 - 1 : $0)年" } ?? "") + "\(m)月\(d)日到" + (y.map { "\($0)年" } ?? "") + "\(n)月\(e)日 "
        }
        func one(_ m: String, _ d: Int, _ y: String?) -> String? { let m = Self.monthNumber(m); return Self.valid(m, d) ? (y.map { $0 + "年" } ?? "") + "\(m)月\(d)日 " : nil }
        s = Self.each(Self.enMDY, s) { g in one(g(1)!, g.number(2)!, g(3)) }
        s = Self.each(Self.enDMY, s) { g in one(g(2)!, g.number(1)!, g(3)) }
        s = Self.each(Self.enWeek, s) { g in
            let p = g(1)?.lowercased(); return (p == "next" || g(3) != nil ? "下周" : p == "every" ? "每周" : "周") + ["mo": "一", "tu": "二", "we": "三", "th": "四", "fr": "五", "sa": "六"][g(2)!.lowercased().prefix(2), default: "日"] + " "
        }
        s = Self.each(Self.enThe, s) { g in g(1)! + "号 " }
        let part = ["morning": "早上", "afternoon": "下午"]
        s = Self.each(Self.enPart, s) { g in
            if let w = g(5) { return "今天" + part[w.lowercased(), default: "晚上"] }
            return (g(1) == nil ? "" : "今天") + part[g(2)!.lowercased(), default: "晚上"] + g(3)! + (g(4) ?? "点")
        }
        return englishAfter(Self.each(Self.enAt, s) { g in (g(1) ?? g(2)).map { $0 + "点" } ?? "24点" })
    }

    // MARK: 数字写的日期

    static func valid(_ m: Int, _ d: Int) -> Bool { (1...12).contains(m) && d >= 1 && d <= [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m - 1] }
    func written(_ d: Date) -> String { let c = cal.dateComponents([.year, .month, .day], from: d); return "\(c.year!)年\(c.month!)月\(c.day!)日" }

    /// “10日语考试”里的“日”是后面那个词的，不是“10日”
    static let ri = "(?:[号號]|日(?!语|語|本(?!周|月|人|次|校|院|科)|元(?!旦|宵)|式|系|韩|剧|料|文(?:考|课|作|版|书|翻)))"
    /// “3号楼”“2号线”不是日期
    static let counted = "[线楼店院馆车厅门机位桌码会教间出]"
    private static let to = "(?:到|至|から|[-–—~〜～])"
    private static let packed = re("(?<![\\d.])(20\\d{2})(0[1-9]|1[0-2])(0[1-9]|[12]\\d|3[01])(?!\\d)"), western = re("(?<![\\d./])(\\d{1,2})/(\\d{1,2})/(20\\d{2})(?!\\d)")
    private static let hanYear = re("[零〇一二三四五六七八九]{4}(?=年)")
    private static let yearWord = re("(今年|明年|[后後]年|再来年|[来來]年|去年)[ 　]*[的の]?[ 　]*(?=\\d{1,2}[ 　]*(?:月|[/.\\-][ 　]*\\d))")
    /// “1月7、14、21日”：后面几个也是一月的
    private static let list = re("(\\d{1,2})月[ 　]*(\\d{1,2})[ 　]*[日号號]?((?:[ 　]*[、，,和及与跟&][ 　]*\\d{1,2}(?![\\d月/.])[ 　]*[日号號]?)*[ 　]*[、，,和及与跟&][ 　]*\\d{1,2}[ 　]*\(ri)(?!\(counted)))"), more = re("(\\d{1,2})[ 　]*[日号號]?")
    /// 年（可以没有）、月、日，后面还可以跟着“到几号”
    private static let token = re("(?<![\\d./\\-:：])(?:(20\\d{2}|\\d{2}(?=[ 　]*年)|(?:2[4-9]|3\\d)(?=([/.\\-])\\d{1,2}\\2\\d{1,2}(?!\\d)))[ 　]*(?:年|[/.\\-])[ 　]*)?(\\d{1,2})[ 　]*(月|[/.\\-])[ 　]*(\\d{1,2})(?!\\d)([ 　]*\(ri))?"
        + "([ 　]*\(to)[ 　]*(?:(?:20\\d{2}[ 　]*(?:年|[/.\\-])[ 　]*)?(\\d{1,2})[ 　]*(?:月|[/.\\-])[ 　]*)?(\\d{1,2})(?!\\d|[ 　]*(?:[:：点點时時分个個天人页]|[ap]\\.?m\\b))([ 　]*\(ri))?)?")
    /// 数字后面跟着这些，就不是日期：1.5小时、3-5点、1/2决赛、2-3个人
    private static let measure = re("^[ 　]*(?:[点點时時:：%％‰℃°]|[ap]\\.?m\\b|[km]?[gl]\\b|[kcm]m\\b|pro\\b|ultra\\b)|^[./\\-]\\d|^(?:个(?!人)|個(?!人)|元(?![旦宵])|块|塊|万(?!圣)|亿|千|百|米|公里|斤|公斤|小时|钟头|分钟|分(?![享析组班手院])|度(?!假)|倍|折|版(?!本)|寸|天(?![气津台文])|年(?![会终货度夜])|月(?![会考底])|周(?![一二三四五六日天末会年])|岁|升(?![级学])|级|星(?![巴期])|人(?![事民类工])|名(?![古师])|位|次|页|章|节(?![日目])|题|楼|层|排(?![练队])|座(?!谈)|比(?!赛)|以上|以下|左右|多|强|决赛|決勝|班(?![会级车])|杯|圈|份|部(?![门长署])|集(?![合训])|话(?!剧)|期(?![末中间])|代(?![课码表购])|型)")
    private static let quantity = re("(?:(?:完成|做完|看完|写完|读完|搞定)了?|占|约|剩下?|还有|第|共|评分|得分|打分|分数|身高|体重|视力|价格|售价|单价|汇率|绩点|均分|平均|温度|体温|版本|[花用涨跌跑走得]了?|[¥￥$€£#＃]|\\b(?:v|ver|version|page|part|no|vol|ch|chapter|section)\\.?)[ 　]*$")
    private static let latin = re("[A-Za-z][ 　]*$"), clockNext = re("^[ 　]*(?:\\d{1,2}[ 　]*[:：点點时時]|上午|早上|中午|下午|晚上|傍晚|凌晨|午前|午後)"), partOfDay = re("(?:上午|早上|中午|下午|晚上|傍晚|凌晨|今晚|明晚|午前|午後)[ 　]*$")
    private static let store = (re("(?:去|在|到|来)[ 　]*$"), re("^[ 　]*(?:买|便利|取|拿|寄|打印|店)")), dayLike = re("\\d{1,2}[ 　]*[/月][ 　]*\\d{1,2}")
    /// 日期后面、日期前面的星期几只是补充说明
    private static let echo = re("(\\d日|今天|明天|后天|今晚|明晚)[ 　]*(?:[（(][ 　]*(?:周|星期|礼拜)?[一二三四五六日天月火水木金土](?:曜日?)?(?:[・･][祝休])?[ 　]*[）)]|[,，]?[ 　]*的?(?:周|星期|礼拜)[一二三四五六日天](?![ 　]*\(to)))")
    private static let ahead = re("(?<!每)(?:下下|下|这|本)?个?(?:周|星期|礼拜)[一二三四五六日天][ 　]*[（(,，]?[ 　]*(?=(?:\\d{4}年)?\\d{1,2}月\\d{1,2}日)")

    /// 明年6/14、6.14、27/6/14、20270614、1/5-1/8 → 几月几日。没写年份的，年份留给后面定
    func numeric(_ text: String) -> String {
        let y = cal.component(.year, from: now)
        var s = Self.each(Self.packed, text) { g in let m = g.number(2)!, d = g.number(3)!; return Self.valid(m, d) ? "\(g(1)!)年\(m)月\(d)日" : nil }
        s = Self.each(Self.western, s) { g in var (m, d) = (g.number(1)!, g.number(2)!); if m > 12 { (m, d) = (d, m) }; return Self.valid(m, d) ? "\(g(3)!)年\(m)月\(d)日" : nil }
        s = Self.each(Self.hanYear, s) { g in String(g(0)!.map { Character(String(Self.number(String($0)) ?? 0)) }) }
        s = Self.each(Self.yearWord, s) { g in "\(y + (["今年": 0, "去年": -1, "后年": 2, "後年": 2, "再来年": 2][g(1)!] ?? 1))年" }
        s = Self.each(Self.list, s) { g in
            var m = g.number(1)!, last = g.number(2)!, out = "\(m)月\(last)日"
            let rest = Self.each(Self.more, g(3)!) { x in let d = x.number(1)!; if d < last { m = m % 12 + 1 }; last = d; return "\(m)月\(d)日" }
            out += rest; return out
        }
        s = Self.each(Self.token, s) { g in
            var m = g.number(3)!, d = g.number(5)!; let sep = g(4)!, year = g.number(1).map { $0 < 100 ? $0 + 2000 : $0 }
            if year == nil, sep == "." || sep == "-", g(7) == nil, let t = hour(g, m, d) { return t }
            // 5-10号：从 5 号到 10 号
            if year == nil, sep == "-", g(6) != nil, g(7) == nil, m < d, d <= 31 { return "\(m)号到\(d)号" }
            if year == nil, sep == "/", m > 12, d <= 12, g(0) != "24/7" { (m, d) = (d, m) }
            guard Self.valid(m, d) else { return nil }
            if year == nil {
                if sep == "月" { if g(6) == nil, g(7) == nil, Self.has(Self.measure, g.after) { return nil } } else if notDate(g, m, d) { return nil }
            }
            let first = (year.map { "\($0)年" } ?? "") + "\(m)月\(d)日"
            guard let e = g.number(9) else { return first }
            let n = g.number(8) ?? (e > d ? m : m % 12 + 1)
            guard Self.valid(n, e), g(10) != nil || !Self.has(Self.measure, g.after) else { return first + g(7)! }
            return first + "到" + (year.map { "\(n < m ? $0 + 1 : $0)年" } ?? "") + "\(n)月\(e)日"
        }
        s = Self.each(Self.ahead, s) { _ in "" }
        return Self.each(Self.echo, s) { g in g(1)! + " " }
    }
    /// “明天 3-5 开会”“明天9.30开会”“下午3-5”：说的是几点，不是几月几日
    private func hour(_ g: Found, _ m: Int, _ d: Int) -> String? {
        let before = g.before, after = g.after, dash = g(4) == "-"
        guard g(6) == nil, !Self.has(Self.clockNext, after), !Self.has(Self.measure, after), !Self.has(Self.quantity, before), dash ? m < d && d <= 24 : m <= 24 && d < 60 && g(5)!.count == 2 else { return nil }
        let around = before + " " + after
        guard Self.has(Self.partOfDay, before) || Self.has(Self.dayLike, around) || !finder.find(in: around, reference: now).isEmpty || around.range(of: "\\d{1,2}[号號]|周末|[后後]天", options: .regularExpression) != nil else { return nil }
        return dash ? "\(m)点到\(d)点" : "\(m)点\(d)分"
    }
    /// 没有年份的 6.14、6-14、6/14，看前后文是不是别的数字
    private func notDate(_ g: Found, _ m: Int, _ d: Int) -> Bool {
        let sep = g(4)!, before = g.before, after = g.after
        if sep == "-", let x = after.first, "个個".contains(x) { return true } // 3-5个人
        if g(0) == "24/7" || Self.has(Self.quantity, before) || g(7) == nil && Self.has(Self.measure, after) { return true }
        if sep != "/", !Self.has(Self.clockNext, after), Self.has(Self.latin, before) { return true } // iOS 18.2、GPT-4
        return sep == "-" && m == 7 && d == 11 && g(7) == nil && (Self.has(Self.store.0, before) || Self.has(Self.store.1, after)) // 便利店
    }

    // MARK: 几点

    static let part = "(?:上午|早上|中午|下午|晚上|傍晚|午前|午後)"
    private static let about = re("(?:大概|大约|大約|差不多|约莫)在?(?=[ 　]*\(part)?[ 　]*\\d)|(?<=[点點时時分半])(?:左右|前后(?!端)|整(?![理体個个天夜合形修容顿]))|(?<=\\d[:：]\\d{2})(?:左右|整)")
    private static let hours = re("(?<![\\d.:：/月年\\-])(\\d{1,2})[ 　]*(?:[-–—~〜～]|到|至)[ 　]*(?=\\d{1,2}[ 　]*[点點时時](?![间間候]))")
    private static let halves = re("(?<![\\d.:：/])(\\d{1,2})[ 　]*(?:[-–—~〜～]|to)[ 　]*(\\d{1,2})[ 　]*([ap])\\.?m\\b\\.?")
    private static let bareHour = re("(\(part))[ 　]*(\\d{1,2})(?![ 　]*[点點时時:：.个個人分节場场次件\\d])(?=$|[ 　,，。；;到至\\-–~开去来见在和跟要有]|出发)")
    private static let midnight = re("(今晚|明晚|晚上)[ 　]*12[ 　]*(?=[点點时時:：])"), noon = re("中午(饭(?!局))?(?![ 　]*\\d|休(?!息))")
    static let timed = re("(?<!\\d)\\d{1,2}\\s*(?:[:：]\\s*\\d{2}|[点點时時](?![间間候]))|正午|\\bnoon\\b|\\d\\s*[ap]\\.?m\\b")

    /// 下午3-5点、3-5pm、晚上12点、中午 → 都写成几点到几点
    func hours(_ text: String) -> String {
        var s = Self.each(Self.about, text) { _ in "" }
        s = Self.each(Self.hours, s) { g in g(1)! + "点到" }
        s = Self.each(Self.halves, s) { g in
            let a = g.number(1)!, b = g.number(2)!, x = g(3)!.lowercased(), same = a == 12 || a < b && b != 12
            return "\(a)" + (same ? x : x == "p" ? "a" : "p") + "m到\(b)\(x)m"
        }
        s = Self.each(Self.bareHour, s) { g in g(1)! + g(2)! + "点" }
        s = Self.each(Self.midnight, s) { g in ["今晚": "今天", "明晚": "明天"][g(1)!, default: ""] + "24" }
        return Self.each(Self.noon, s) { g in Self.has(Self.timed, g.clause) ? nil : "中午12点" + (g(1) == nil ? "" : "午饭") }
    }
}
