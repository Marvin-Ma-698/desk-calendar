import Foundation

/// 把读到的内容变成日程：核对时间和名字，换算时区，取一个一眼就能看懂的标题。
/// 能确定是用户自己的、时间也对得上的，标成 sure，可以自动加入日历；其余的等用户确认
public enum Composer {
    static let undecided = "还没定下来，对方在问你"
    private static func re(_ p: String, _ o: NSRegularExpression.Options = [.caseInsensitive]) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: o) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)) != nil }

    /// 自己订的才会这样写
    private static let booked = re("预[订约]成功|成功(?:为您)?预[订约]|出票成功|已出票|出行确认单|行程单|电子客票|购票成功|支付成功|(?:购买|订购)了|车票信息|值机|登机|预订确认|予約(?:が|を)?(?:完了|確定|確認|内容|番号|承)|ご予約|ご購入|ご搭乗|eチケット|発券|booking (?:reference|confirmation|number|id|is confirmed|confirmed)|reservation (?:is )?confirmed|your (?:booking|reservation|itinerary|e-?ticket|ticket|flight|trip|table)|e-?ticket (?:receipt|number)|confirmation (?:number|code)|check-?in")
    private static let cancelledTitle = re("取消|退票|退款|退订成功|cancel(?:l?ed|lation)|refund|キャンセル(?!料|待|ポリシー)|払い?戻し|欠航")
    private static let cancelledBody = re("(?:已|被|成功)(?:为您)?(?:取消|退票)|(?:取消|退票)成功|航班取消|(?:has|have) been cancell?ed|キャンセル(?:され|が完了|を承|いたしました|しました)")
    /// 还在商量，没有定下来
    private static let tentative = re("可以吗|行吗|好吗|怎么样|如何|方便吗|是否方便|有空|或者|待定|暂定|候補|いかがでしょうか|ご都合|調整|どちらか|would .{0,30}work|are you (?:available|free)|does .{0,30}work|how about|what about|tentative|tbd|let me know if|would be (?:great|nice|good|helpful) if|(?:would|is) it (?:be )?possible|(?:could|can) you (?:start|join|come|make it)|[?？]")
    /// 整封都是在约时间
    private static let choosing = re("候補日|候補の|候选时间|备选时间|日程調整|ご都合の(?:よい|良い|いい)|いずれか|任选|投票|when2meet|doodle|\\bpoll\\b")
    private static let changed = re("变更|变动|改期|调整|延误|延迟|schedule change|has changed|delay|変更のお知らせ|遅延")
    private static let own = re("组会|組会|例会|ゼミ|ラボ|定例|课题组|課題組|lab meeting|group meeting|journal club|抄读会|文献会")

    /// 只留文字和数字，用来核对名字是不是原文里的
    private static func plain(_ s: String) -> String { (s.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? s).lowercased().filter { $0.isLetter || $0.isNumber } }
    /// 名字是不是出自原文。大模型常会省掉一两个虚词（“1月の組会”写成“1月組会”），所以大部分对得上就行
    private static func said(_ name: String, _ text: String, _ hay: String) -> Bool {
        let n = plain(name)
        if n.count < 2 { return false }
        if hay.contains(n) { return true }
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        if n.allSatisfy(\.isASCII) { let t = Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)); return words.count >= 2 && words.allSatisfy { t.contains($0) } }
        let c = Array(n), pairs = (0..<c.count - 1).map { String(c[$0...$0 + 1]) }
        return c.count >= 4 && Double(pairs.filter { hay.contains($0) }.count) >= 0.75 * Double(pairs.count)
    }

    /// r 为空表示没有用大模型，这时只认机票
    public static func candidates(_ d: SourceDoc, _ r: Reading?, _ moments: [DateFinder.Moment], home: TimeZone, now: Date) -> [Candidate] {
        let head = d.title + "\n" + String(d.text.prefix(400))
        guard !has(cancelledTitle, d.title), !has(cancelledBody, head), r?.mail != .cancellation else { return [] }
        let legs = Trips.legs(in: d.text, moments)
        var out = r?.mail == .advertisement && !has(booked, d.text) ? [] : flights(legs, d, sure: has(booked, d.text) && r?.mail != .advertisement)
        let first = joining(d, r, moments, home); out += first.map { [$0.what] } ?? []
        guard var r, r.mail != .advertisement else { return out.filter { $0.end > now } }
        // 学校发的上课、答辩通知，大模型有时说成“系统消息”；真的在说维护、账号的除外
        let system = r.mail == .notice
        if system, d.kind == .mail, has(school, d.from), !bill(r, d), !has(upkeep, d.title) { r.mail = .announcement }
        let hay = plain(d.text), simple = Trips.simplified(d.text)
        func add(_ e: Finding) {
            guard var a = moments.first(where: { $0.label == e.start }), a.day != first?.day else { return }
            var b = e.end.flatMap { l in moments.first { $0.label == l } }
            let s = d.text as NSString
            // 它只挑了日期，但紧跟着就写了时间
            if a.time == nil, b == nil || b!.day == a.day, ![.hotel, .flight, .train].contains(e.kind), let x = moments.first(where: { m in
                let gap = m.range.location - NSMaxRange(a.range)
                return m.day == a.day && m.time != nil && (0..<30).contains(gap) && !has(notStart, s.substring(with: NSRange(location: NSMaxRange(a.range), length: gap)))
            }) {
                a = x; b = moments.first { $0.day == x.day && ($0.time ?? "") > x.time! && (0..<6).contains($0.range.location - NSMaxRange(x.range)) }
            }
            if a.time != nil, before(doors, a, s), let x = moments.first(where: { $0.day == a.day && $0.time != nil && $0.time! > a.time! && before(begins, $0, s) }) { a = x; if b?.label == x.label { b = nil } }
            // 机票以程序核对过的为准
            if e.kind == .flight, legs.contains(where: { $0.departs == a.time || $0.arrives == a.time || (e.number ?? "").hasSuffix($0.number) || $0.day == a.day }) { return }
            // “2月24日（水） 時間は後で知らせます⏎2月25日（木）”：下一行只写着第二天的，是连着两天
            if a.time == nil, b == nil || b!.day == a.day, [.meeting, .talk, .show, .other].contains(e.kind), !isDue(a, s), let n = moments.first(where: {
                (0..<60).contains($0.range.location - NSMaxRange(a.range)) && $0.time == nil && nextDay(a.day) == $0.day && alone($0, s)
            }) { b = n }
            // “2月8日、2月10日 13:30〜17:00”是两天各一场，不是从 8 日开到 10 日。同一处写的时间，日期不同
            let twins = a.time == nil || [.hotel, .flight, .train].contains(e.kind) ? [] : moments.filter { $0.time != nil && $0.range == a.range && $0.day != a.day }
            for x in [a] + twins {
                let y = twins.isEmpty ? b : b?.time.flatMap { t in moments.first { $0.day == x.day && $0.time == t } }
                if let c = event(e, x, y, d, r, hay, simple, home) { out.append(c) }
            }
        }
        r.events.forEach(add)
        let more = sections(d, r, moments, have: out); more.forEach(add)
        if r.events.isEmpty && more.isEmpty && legs.isEmpty && first == nil && !system { out = due(d, moments, simple, home) }
        out = out.reduce(into: []) { l, c in
            guard let i = l.firstIndex(where: { $0.isSame(as: c) }) else { l.append(c); return }
            // 同一个时刻要交两样东西的，两样都写上：“截止：审查愿的提交、论文题目的报告”
            let t = l[i].title, x = c.title
            if c.sure == true, l[i].sure == true, t.hasPrefix("截止："), x.hasPrefix("截止："), !Cleanup.sameThing(String(t.dropFirst(3)), String(x.dropFirst(3))), t.count + x.count <= 48 { l[i].title = t + "、" + x.dropFirst(3) }
        }
        // 一封里列了很多件事的，多半是资讯
        if out.count > 5 && legs.isEmpty { for i in out.indices { out[i].sure = false; out[i].hint = "一封里有很多条，像是资讯" } }
        return out.filter { $0.end > now }
    }

    /// 说的是“你要去做”的标题。文件里提到的多半不是，除非那份文件就是预订确认
    private static let claims = re("^(?:开会|预约|吃饭|面试|收快递|看医生|看牙医|剪头发|看演出|看演唱会|看电影|看比赛|看展|活动|续费|住|坐)")
    private static let person = re("(?:教授|講師|讲师|助教|先生|老师|老師|博士|氏)$")
    private static let dueTitle = re("(?:期限|締切日?|截止(?:日期|时间)?|提出日)$")
    private static let handIn = re("提出|提交|期限|締切|締め切り|〆切|截止|截至|deadline|\\bdue\\b|submi|まで")
    /// PDF、Word 里的日期。名字像一件事的用大模型读到的，其余用日期旁边的原话（plain）。
    /// 能自动加入的只有：像通知的文件里要交的、要上的课、答辩，和预订确认
    public static func document(_ d: SourceDoc, _ r: Reading, _ moments: [DateFinder.Moment], _ plain: [Candidate], home: TimeZone, now: Date) -> [Candidate] {
        var x = d; x.title = Cleanup.fileName(d.title)
        let mention = "文件里提到的，要不要加由你定"
        // 简历、表格、论文里的日期是顺带提到的，大模型容易张冠李戴；通知和预订确认才信它
        let s = d.text as NSString, order = r.mail == .booking && has(booked, d.text), r = !order && has(titledNotice, x.title) && has(formal, d.text) && !bill(r, d) ? Reading(.announcement, r.events) : r
        let billed = bill(r, d), trust = order || r.mail == .announcement || r.mail == .notice
        var out: [Candidate] = candidates(x, r, moments, home: home, now: now).compactMap { c in
            if !trust || has(claims, c.title) && !order { return nil }
            let day = DateFormatter(); day.locale = Locale(identifier: "en_US_POSIX"); day.timeZone = c.allDay ? .current : c.zone.flatMap(TimeZone.init(identifier:)) ?? .current; day.dateFormat = "yyyy-MM-dd"
            // 说是截止日期的，附近要真的写着“提出”“期限”
            if c.title.hasPrefix("截止："), !moments.contains(where: { m in
                let a = max(0, m.range.location - 60), b = min(s.length, NSMaxRange(m.range) + 20)
                return m.day == day.string(from: c.start) && has(handIn, s.substring(with: NSRange(location: a, length: b - a)))
            }) { return nil }
            var c = c
            c.hint = c.sure == true ? nil : mention; c.sourceTitle = d.title
            if let p = plain.first(where: { Calendar.current.isDate($0.start, inSameDayAs: c.start) }) { c.snippet = p.snippet }
            return c
        }
        let course = out.first { $0.title.hasPrefix("上课：") }?.title
        // 已经有了的不用再列：同一天的，或者在入住和退房之间的
        for p in plain where !out.contains(where: { c in Calendar.current.isDate(c.start, inSameDayAs: p.start) ? c.allDay || p.allDay || abs(c.start.timeIntervalSince(p.start)) < 60 : p.start > c.start && p.start < c.end.addingTimeInterval(c.allDay ? 86400 : 0) }) {
            var p = p
            let due = Cleanup.isBareDue(p.title) || has(dueTitle, p.title), label = DateFormatter(); label.locale = Locale(identifier: "en_US_POSIX"); label.dateFormat = p.allDay ? "yyyy-MM-dd" : "yyyy-MM-dd HH:mm"
            guard let m = moments.first(where: { $0.label == label.string(from: p.start) }) else { out.append(p); continue }
            // 付钱的期限：账单不列；别的通知里的先问，学费除外
            let pay = has(money, near(m, s, 40)) && !has(tuition, d.text); if pay && billed { continue }
            // 时间按这份文件说的是哪里来算，不是电脑现在的时区
            let (z, known) = p.allDay ? (.current, true) : zone(m, "", d, Trips.simplified(d.text), home)
            if !p.allDay, let start = Trips.date(m.day, m.time!, z) { p.end = start.addingTimeInterval(due ? 1800 : p.end.timeIntervalSince(p.start)); p.start = start; p.zone = z.identifier }
            if due { p.title = "截止：" + (Cleanup.isBareDue(p.title) ? heading(m, s)?.text ?? x.title : undue(p.title)) }
            p.sure = trust && !order && known && !pay && (due ? asked(.deadline, "", m, d) : course != nil && Cleanup.round(p.title) != nil && !has(calledOff, near(m, s))); p.hint = p.sure == true ? nil : mention
            out.append(p)
        }
        // 一份日程表里的每一回：“上课：生物化学 第3回”
        if let course {
            for i in out.indices where !out[i].allDay {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = out[i].zone.flatMap(TimeZone.init(identifier:)) ?? .current; f.dateFormat = "yyyy-MM-dd HH:mm"
                guard let m = moments.first(where: { $0.label == f.string(from: out[i].start) }), let n = Cleanup.round(s.substring(with: s.lineRange(for: m.range))) else { continue }
                out[i].title = course + " " + n
            }
        }
        if out.count > 12 { for i in out.indices { out[i].sure = false; out[i].hint = "一份文件里有很多条，请看看是不是都要" } }
        return out
    }

    /// 系统维护、账号一类。“情報システム論”是一门课，所以不能只看“システム”
    private static let upkeep = re("メンテ|停止|障害|復旧|不具合|ログイン|パスワード|アカウント|maintenance|outage|\\blog-?in\\b|password|\\baccounts?\\b|维护|故障|账号|帐号|密码")
    /// 说钱的通知。学费要自己去交，不算
    private static func bill(_ r: Reading, _ d: SourceDoc) -> Bool { r.mail == .notice && has(money, d.text) && !has(tuition, d.text) }
    /// 文件名自己说是通知的，不管大模型说它是什么
    private static let titledNotice = re("通知|お知らせ|日程表|募集要項|募集要领|募集案内|時間割|课程表|課程表|实施要领|実施要領")
    /// “概要提出期限”里的“期限”，前面已经有“截止：”了
    private static let dueTail = re("(?<=.{3})(?:の)?(?:期限|締切日?|截止(?:日期|时间)?)$")
    private static func undue(_ t: String) -> String { dueTail.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: t.utf16.count), withTemplate: "") }
    private static let headline = re("^[ \\t　]*(?:[＜<〈《【\\[■●◆◇○▪・]+|[0-9０-９]{1,2}[．.、)）]|[（(][0-9０-９一二三四五六]{1,2}[）)])[ \\t　]*([^\\n]{3,48}?)[ \\t　]*[＞>〉》】\\]]*[ \\t　]*$"), aside = re("[（(][^）)]*[）)]")
    /// 日期上面最近的小标题：“＜論文題目届（別紙１）の提出について＞”→“論文題目届の提出”
    private static func heading(_ m: DateFinder.Moment, _ s: NSString) -> (at: Int, text: String)? {
        var at = s.lineRange(for: m.range).location
        for _ in 0..<6 where at > 0 {
            let l = s.lineRange(for: NSRange(location: at - 1, length: 0)), t = s.substring(with: l).trimmingCharacters(in: .newlines); at = l.location
            guard let h = headline.firstMatch(in: t, range: NSRange(location: 0, length: t.utf16.count)) else { continue }
            let x = (t as NSString).substring(with: h.range(at: 1)), y = brief(aside.stringByReplacingMatches(in: x, range: NSRange(location: 0, length: x.utf16.count), withTemplate: ""))
            return plain(y).count >= 3 && y.rangeOfCharacter(from: .decimalDigits) == nil ? (at, y) : nil
        }
        return nil
    }
    /// 学校的通知常分成几节：“＜発表会＞日時 2月24日”。大模型偶尔会漏掉一节，这里按小标题补上：每一节下面的第一个日期。
    /// have 是已经列出来的：看的是最后有没有列出来，不是大模型有没有提到——它提到了但归错了类的，会在别的规则那里被去掉
    private static func sections(_ d: SourceDoc, _ r: Reading, _ moments: [DateFinder.Moment], have: [Candidate]) -> [Finding] {
        guard r.mail == .announcement || r.mail == .notice, d.kind == .file ? has(formal, d.title + "\n" + d.text.prefix(2000)) : has(school, d.from) else { return [] }
        let s = d.text as NSString; var out: [Finding] = [], seen = Set<Int>()
        func listed(_ m: DateFinder.Moment) -> Bool {
            have.contains { c in
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = c.allDay ? .current : c.zone.flatMap(TimeZone.init(identifier:)) ?? .current; f.dateFormat = "yyyy-MM-dd"
                return f.string(from: c.start) <= m.day && m.day <= f.string(from: c.end)
            }
        }
        for m in moments.sorted(by: { $0.range.location < $1.range.location }) {
            guard let h = heading(m, s), seen.insert(h.at).inserted, !listed(m) else { continue }
            if has(expected, h.text), !isDue(m, s) { out.append(Finding(.meeting, whole(h.text, d), m.label)) }
            else if has(handOver, h.text) { out.append(Finding(.deadline, h.text, m.label)) }
        }
        return out
    }
    private static let handOver = re("(?:提出|提交|締切|截止)(?:日|期限|方法|日時)?$")
    /// 小标题只写“発表会”时，用标题里的全名“卒業論文発表会”
    private static func whole(_ h: String, _ d: SourceDoc) -> String {
        guard h.count <= 4, let x = (d.title + "\n" + d.text.prefix(300)).range(of: "[\\p{Han}\\p{Katakana}ー]{2,10}" + NSRegularExpression.escapedPattern(for: h), options: .regularExpression) else { return h }
        return String((d.title + "\n" + d.text.prefix(300))[x])
    }
    private static let wrapper = re("^关于|(?:的)?(?:通知|公告|提醒)$|(?:に(?:つ|関)[いす](?:て|る)(?:の)?)?(?:の)?(?:お知らせ|ご案内|ご連絡)$|について$")
    /// “关于提交开题报告的通知”→“提交开题报告”
    private static func brief(_ t: String) -> String {
        let x = wrapper.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: t.utf16.count), withTemplate: "").trimmingCharacters(in: .whitespaces)
        return plain(x).count >= 3 ? x : t
    }

    private static func nextDay(_ day: String) -> String? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "GMT"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: day).map { f.string(from: $0.addingTimeInterval(86400)) }
    }
    private static let onlyWeekday = re("^[\\s　]*(?:[（(][^）)\\n]{1,4}[）)])?[\\s　]*$")
    /// 这一行除了日期和星期，什么都没写
    private static func alone(_ m: DateFinder.Moment, _ s: NSString) -> Bool {
        let l = s.lineRange(for: m.range), b = NSMaxRange(m.range)
        return s.substring(with: NSRange(location: l.location, length: m.range.location - l.location)).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && has(onlyWeekday, s.substring(with: NSRange(location: b, length: max(0, NSMaxRange(l) - b))))
    }

    // MARK: 学校的通知

    private static let school = re("[.@](?:ac\\.[a-z]{2}|edu(?:\\.[a-z]{2})?)>?\\s*$")
    /// 文件要像一份通知或日程表，不是谁写的稿子
    private static let formal = re("提出先|提出場所|提出方法|教務|事務(?:室|区|掛|局)|お知らせ|通知|募集要項|募集要领|日程表|時間割|シラバス|syllabus|课程表|課程表|履修|学生各位|同学们|各位同学|教务|研究生院")
    private static let schedule = re("[ _　]*(?:講義|授業|课程|課程)?(?:の)?(?:日程表?|时间表|時間割|スケジュール|安排表?|schedule)$")
    /// 学校在哪个国家，写的就是哪里的时间
    private static let country = re("\\.(jp|cn|kr|tw|hk|sg|uk)>?\\s*$"), clocks = ["jp": "Asia/Tokyo", "cn": "Asia/Shanghai", "kr": "Asia/Seoul", "tw": "Asia/Taipei", "hk": "Asia/Hong_Kong", "sg": "Asia/Singapore", "uk": "Europe/London"]
    private static func schoolZone(_ from: String) -> TimeZone? {
        guard has(school, from), let m = country.firstMatch(in: from, range: NSRange(location: 0, length: from.utf16.count)) else { return nil }
        return clocks[(from as NSString).substring(with: m.range(at: 1)).lowercased()].flatMap(TimeZone.init(identifier:))
    }
    private static let give = re("提出|提交|申請書|申请(?:书|表|材料)|納付|缴纳|\\bsubmit|hand in"), signUp = re("応募|申込|申し込み|エントリー|参加登録|報名|报名|regist|rsvp|アンケート|survey|问卷|問卷"), openCall = re("演題|論文募集|征稿|投稿|call for|abstract"), callFor = re("募集|公募|招募|招聘"), scholar = re("奨学|奖学金|獎學金|scholarship|授業料|学费|學費|入学金"), calledOff = re("休講|停课|取消|中止|延期"), others = re("公聴会|審査会|博士|公開|公开|さん|同学")
    private static let off = re("休講|停课|中止"), offBefore = re("(?:休講日?|停课(?:日期|时间)?|中止)[：: 　]*$"), makeUp = re("補講|补课|振替|振り替え|改为|改到|延期")
    /// 停课、中止的那一天，不用去了。“1月12日の講義は休講とし、補講を1月19日に行います”里不用去的只有 12 日
    private static func isOff(_ m: DateFinder.Moment, _ s: NSString, _ d: SourceDoc) -> Bool {
        if has(off, d.title) && !has(makeUp, d.title + d.text) { return true }
        let b = NSMaxRange(m.range), a = max(0, m.range.location - 16)
        // 到句号、下一个日期或者换行两次为止
        let rest = s.substring(with: NSRange(location: b, length: min(80, s.length - b))), stop = rest.range(of: "。|\\n\\s*\\n|[0-9０-９]{1,2} ?[月/] ?[0-9０-９]", options: .regularExpression)?.lowerBound ?? rest.endIndex
        return has(off, String(rest[..<stop])) || has(offBefore, s.substring(with: NSRange(location: a, length: m.range.location - a)))
    }
    private static func near(_ m: DateFinder.Moment, _ s: NSString, _ n: Int = 80) -> String {
        let a = max(0, m.range.location - n), b = min(s.length, NSMaxRange(m.range) + n)
        return s.substring(with: NSRange(location: a, length: b - a))
    }
    /// 学校通知里要交的、要上的课、必须去的，和专门约你的一样算数。报名、问卷、征稿不算，那是自愿的
    private static func asked(_ kind: Finding.Kind, _ name: String, _ m: DateFinder.Moment, _ d: SourceDoc) -> Bool {
        let around = near(m, d.text as NSString)
        guard d.kind == .file ? has(formal, d.title + "\n" + d.text.prefix(2000)) : has(school, d.from), !has(calledOff, around) else { return false }
        if kind == .deadline {
            if has(openCall, d.title + around) { return false }
            return has(scholar, d.title + around) || !(d.kind == .mail && has(callFor, d.title)) && (has(give, around) || !has(signUp, around))
        }
        // 邮件里的公聴会多半是别人的，去不去由你定
        return isLesson(name, d) && kind == .talk || has(compulsory, d.text) || has(expected, name + d.title) && (d.kind == .file || !has(others, name + d.title))
    }

    /// 群发的，报不报名随你：招募、说明会、谁都能听的课。奖学金、学费和一定要办的手续不算
    private static let invite = re("(?:参加者|参加候補者|参加学生|受講者|受講生|希望者|派遣(?:学生|者)|モニター|スタッフ|ボランティア|アルバイト|チューター|志愿者)(?:の|を)?[^。\\n]{0,12}(?:募集|招募)|参加(?:を希望|可能|無料|は無料|費)|どなたでも|(?:興味|関心)(?:の|が|を)(?:ある|お持ち)|興味・関心|奮って|ふるって|歓迎|(?:研修|留学|派遣|交流|体験|インターン(?:シップ)?|育成)(?:プログラム)?[^。\\n]{0,20}(?:募集|応募|申込|申し込み|エントリー)|(?:説明会|セミナー|イベント|講座|ワークショップ|コンテスト|コンペ|交流会|見学会|相談会|懇談会|フェア)[^。]{0,30}(?:申込|申し込み|参加登録|募集|エントリー)|欢迎(?:报名|参加|大家|各位)|感兴趣|(?:自愿|踊跃|积极)(?:报名|参加)|招募|\\bopen to (?:all|everyone|anyone)\\b|if you(?:'| a)re interested|feel free to (?:join|attend)|volunteers? (?:needed|wanted)")
    private static let must = re("奨学|奖学金|獎學金|助成金|授業料|学费|學費|入学金|免除|履修|受講(?:者|生)(?:各位|の皆|へ)|休講|補講|教室変更|必修|必須|必ず(?:ご)?(?:参加|出席|提出)|全員|論文|学位|修了|卒業|毕业|在留|健康診断|体检|試験|考试|(?:承諾|誓約|同意|申告)書|採択|合格|内定|学生証|scholarship|tuition|\\bvisa\\b|compulsory|mandatory|required to")
    private static func optional(_ m: DateFinder.Moment, _ d: SourceDoc, lesson: Bool = false) -> Bool {
        let around = near(m, d.text as NSString)
        return d.kind == .mail && has(invite, d.title + "\n" + (lesson ? d.text : around)) && !has(must, d.title + "\n" + d.text.prefix(200) + "\n" + around)
    }
    /// 商家、网站群发的，里面的日期不列。征稿和选考的除外：那可能是你投的
    private static let applied = re("演題|論文|征稿|投稿|学会|call for|abstract|conference|symposium|選考|適性検査|受検|面接|面试|笔试|测评|内定|录用|assessment|online test")
    private static func mass(_ m: DateFinder.Moment, _ d: SourceDoc) -> Bool { d.kind == .mail && Cleanup.isBulk(d) && !has(school, d.from) && !has(applied, d.title + "\n" + near(m, d.text as NSString, 40)) }
    /// 以前自动加入的这一条，按现在的规则是不是随你去不去的
    public static func isOptional(_ c: Candidate) -> Bool {
        guard c.kind == .mail, let t = c.mail else { return false }
        let d = SourceDoc(key: c.sourceKey, kind: .mail, title: c.sourceTitle, date: t.date, text: c.sourceTitle + "\n" + t.text, link: "", from: t.from)
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = c.allDay ? .current : c.zone.flatMap(TimeZone.init(identifier:)) ?? .current; f.dateFormat = "yyyy-MM-dd"
        return DateFinder().moments(in: d.text, reference: t.date, now: t.date).contains { $0.day == f.string(from: c.start) && optional($0, d, lesson: c.title.hasPrefix("上课")) }
    }

    // MARK: 入职

    private static let hiring = re("offer letter|job offer|accept(?:ed|ing)? (?:the|your|our|this) offer|employment (?:contract|agreement|offer)|onboarding|talent acquisition|录用|入职|入職|内定|入社|雇用契約|労働条件")
    private static let vacancy = re("招聘|校招|网申|求人|募集|エントリー|新卒採用|career fair|hiring|apply now|job alert")
    private static let begin = re("\\b(?:start(?:ing)?|join(?:ing)?|commenc\\w+|first day|onboard(?:ing)?)\\b|入职|入職|入社|报到|到岗"), instead = re("interview|meeting|\\bcall\\b|webinar|training|exam|assessment|session|面试|面接|笔试|体检|培训|説明会|懇親会|研修")
    private static let pause = re("[。！？!?]|\\.(?=\\s|$)|\\n\\s*\\n|\\n(?=[^\\n]{0,20}[:：])")
    /// 日期所在的那句话。英文邮件会在一句话中间换行，所以单独一个换行不算
    private static func sentence(_ m: DateFinder.Moment, _ s: NSString) -> String {
        let a = max(0, m.range.location - 160), end = NSMaxRange(m.range), b = min(s.length, end + 80), t = s as String
        let from = pause.matches(in: t, range: NSRange(location: a, length: m.range.location - a)).last.map { NSMaxRange($0.range) } ?? a
        return s.substring(with: NSRange(location: from, length: (pause.firstMatch(in: t, range: NSRange(location: end, length: b - end)).map { NSMaxRange($0.range) } ?? b) - from))
    }
    /// 去新公司上班的第一天。一封信里先写的算数：下面可能还跟着你上一封回信
    private static func joining(_ d: SourceDoc, _ r: Reading?, _ moments: [DateFinder.Moment], _ home: TimeZone) -> (day: String, what: Candidate)? {
        guard d.kind == .mail, r?.mail != .advertisement, !Cleanup.isBulk(d), has(hiring, d.text), !has(vacancy, d.title) else { return nil }
        let s = d.text as NSString
        guard let m = moments.first(where: { let x = sentence($0, s); return has(begin, x) && !has(instead, x) }) else { return nil }
        let open = has(tentative, sentence(m, s)), who = company(d), title = who.isEmpty ? "入职" : "入职：" + who, why = undecided
        if let t = moments.first(where: { $0.day == m.day && $0.time != nil && $0.far == 0 && (0..<30).contains($0.range.location - m.range.location) }) {
            let (z, known) = zone(t, "", d, Trips.simplified(d.text), home)
            if let start = Trips.date(t.day, t.time!, z) { return (m.day, make(title, start, start.addingTimeInterval(3600), "", "", d, z, sure: !open && known, open ? why : "没写是哪里的时间")) }
        }
        return Trips.date(m.day, "00:00", .current).map { (m.day, make(title, $0, $0, allDay: true, "", "", d, .current, sure: !open, why)) }
    }
    private static let firm = re("株式会社 ?[\\p{Han}\\p{Katakana}ーA-Za-z0-9&]{2,14}|[\\p{Han}\\p{Katakana}ーA-Za-z0-9&]{2,14}(?:株式会社|有限公司|集团)"), verb = re("^.*(?:加入|入职|选择|来自|欢迎|我们|成为|您|在|与|和)"), address2 = re("\\S*(?:@|://|www\\.)\\S*")
    private static let staff = re("[ 　]*(?:人事部?|人力资源部?|採用(?:担当|チーム)?|HR|Recruit(?:ing|ment)?|Talent(?: Acquisition)?|Careers?|招聘)[ 　]*", []), hosts: Set<String> = ["com", "net", "org", "mail", "gmail", "outlook", "hotmail", "live", "yahoo", "icloud", "foxmail", "recruit", "career", "careers", "jobs"]
    /// 公司的名字：发件人网址里、信里也写着的那个词；或者“〇〇株式会社”“某某有限公司”
    private static func company(_ d: SourceDoc) -> String {
        let t = address2.stringByReplacingMatches(in: d.text, range: NSRange(location: 0, length: d.text.utf16.count), withTemplate: " ")
        for w in (d.from.components(separatedBy: "@").last ?? "").lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "-" }).map(String.init) where d.from.contains("@") && w.count >= 3 && !hosts.contains(w) {
            if let x = t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: w) + "\\b", options: [.regularExpression, .caseInsensitive]) { return String(t[x]) }
        }
        let shown = d.from.components(separatedBy: "<")[0].trimmingCharacters(in: CharacterSet(charactersIn: "\" '"))
        if has(staff, shown) || has(firm, shown) { let x = staff.stringByReplacingMatches(in: shown, range: NSRange(location: 0, length: shown.utf16.count), withTemplate: ""); if plain(x).count >= 2 { return x } }
        guard let x = firm.firstMatch(in: t, range: NSRange(location: 0, length: t.utf16.count)).map({ (t as NSString).substring(with: $0.range) }) else { return "" }
        let y = verb.stringByReplacingMatches(in: x, range: NSRange(location: 0, length: x.utf16.count), withTemplate: ""); return y.count >= 4 ? y : x
    }

    private static func make(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false, _ location: String, _ notes: String, _ d: SourceDoc, _ zone: TimeZone, sure: Bool, _ why: String = "") -> Candidate {
        var c = Candidate(title: String(title.prefix(60)), start: start, end: end, allDay: allDay, location: location, notes: notes, kind: d.kind, sourceKey: d.key, sourceTitle: d.title, sourceLink: d.link,
                          snippet: String(d.text.prefix(400)), lowConfidence: true)
        c.sure = sure; c.hint = sure ? nil : why; c.zone = zone.identifier; c.mail = d.kind == .mail ? MailText(d) : nil
        return c
    }

    // MARK: 机票

    private static func flights(_ legs: [Leg], _ d: SourceDoc, sure: Bool) -> [Candidate] {
        legs.enumerated().map { i, l in
            let next = i + 1 < legs.count ? legs[i + 1] : nil
            let through = next.map { $0.from.city == l.to.city && $0.to.city != l.from.city && $0.start > l.end && $0.start.timeIntervalSince(l.end) < 86400 } ?? false
            let title = through ? "坐飞机去\(l.to.city)转机" : i > 0 && l.to.city == legs[0].from.city ? "坐飞机回\(l.to.city)" : "坐飞机去\(l.to.city)"
            var c = Calendar(identifier: .gregorian); c.timeZone = l.from.zone
            let gone = c.dateComponents([.year, .month, .day], from: l.start); c.timeZone = l.to.zone
            let late = c.dateComponents([.year, .month, .day], from: l.end) != gone, shifted = l.from.zone.secondsFromGMT(for: l.start) != l.to.zone.secondsFromGMT(for: l.end)
            return make(title, l.start, l.end, l.fromName, "\(l.number)  \(l.departs) \(l.fromName) → \(late ? L("次日") + " " : "")\(l.arrives) \(l.toName)" + (shifted ? L("（都是当地时间）") : ""), d, l.from.zone, sure: sure && !l.changed && !has(changed, d.title), l.changed || has(changed, d.title) ? "航班时间有变动" : "没看出是不是你订的")
        }
    }

    // MARK: 截止日期

    private static let dueBefore = re("(?:截止|截至|締切|締め切り|〆切|期限|deadline|due|(?<![A-Za-z])by)[^\\n]{0,24}$"), dueAfter = re("^[^\\n。]{0,10}(?:まで|截止|之前|以前|前(?:提交|完成|回复|报名|发)|必着|締切)")
    private static func isDue(_ m: DateFinder.Moment, _ s: NSString) -> Bool {
        let a = max(0, m.range.location - 40), b = NSMaxRange(m.range)
        // 为了排版会写成“提 出 期 限”
        return has(dueBefore, Cleanup.tighten(s.substring(with: NSRange(location: a, length: m.range.location - a)))) || has(dueAfter, s.substring(with: NSRange(location: b, length: min(30, s.length - b))))
    }
    /// 大模型说没有日程，但写着“1月18日（月）まで”的通知
    private static func due(_ d: SourceDoc, _ moments: [DateFinder.Moment], _ simple: String, _ home: TimeZone) -> [Candidate] {
        let s = d.text as NSString
        return moments.filter { isDue($0, s) && !optional($0, d) && !mass($0, d) && !has(Cleanup.perk, near($0, s, 40)) }.reduce(into: [DateFinder.Moment]()) { l, m in if !l.contains(where: { $0.day == m.day }) { l.append(m) } }.prefix(2).compactMap { x in
            // 同一天写了几点的，用有时间的那个
            let m = moments.first { $0.day == x.day && $0.time != nil && $0.far == 0 && isDue($0, s) } ?? x, whole = m.time == nil || m.time == "23:59", (z, known) = whole ? (.current, true) : zone(m, "", d, simple, home)
            return Trips.date(m.day, whole ? "00:00" : m.time!, z).map { make("截止：" + brief(subject(d.title)), $0, whole ? $0 : $0.addingTimeInterval(1800), allDay: whole, "", "", d, z, sure: asked(.deadline, "", m, d) && has(due(for: d.title), near(m, s)) && known, "通知里的截止日期") }
        }
    }
    /// 大模型没读出来的，附近还要写着交什么；奖学金常常只写“応募”
    private static func due(for title: String) -> NSRegularExpression { has(scholar, title) ? apply : give }
    private static let apply = re("提出|提交|応募|申請|申请|納付|缴纳|缴费")
    private static let tags = re("^(?:(?:re|fwd?|回复|转发|答复|返信|転送)[:：]\\s*|[\\p{So}\\uFE0F]|\\s*(?:【[^】]*】|[\\[［][^\\]］]*[\\]］]|[（(][^）)]*[）)]))+\\s*")
    /// 去掉邮件主题开头的“Re:”“【重要】”
    private static func bare(_ t: String) -> String {
        let x = tags.stringByReplacingMatches(in: t, range: NSRange(location: 0, length: t.utf16.count), withTemplate: "")
        return x.count >= 6 ? x : t
    }
    static func subject(_ t: String) -> String { String(bare(t).prefix(44)) }

    // MARK: 其他

    private static let coach = re("高速バス|夜行バス|深夜バス|リムジンバス|高速巴士|大巴|长途汽车|客运站|highway bus|\\bcoach\\b")
    private static let shinkansen = re("新幹線|新干线|のぞみ|ひかり|こだま|みずほ|さくら|はやぶさ|かがやき|スマートEX|EX予約"), chinese = re("^[GDC][0-9]{1,4}$"), japanRail = re("[駅乗]"), chinaRail = re("车次|检票口|12306|铁路|汽车站|客运站|火车站"), slow = re("^[ZTKYLS]?[0-9]{1,4}$")
    private static let halls: [String: String] = ["新大阪": "大阪", "新横滨": "横滨", "新神户": "神户", "新山口": "山口", "新青森": "青森", "品川": "东京", "上野": "东京"]
    /// 车站名换成城市：“济南西”→“济南”，“北京南”→“北京”
    static func town(_ station: String) -> String {
        var s = Trips.simplified(station)
        if let i = s.firstIndex(of: "站"), i > s.startIndex { s = String(s[..<i]) } // “东京站八重洲南口”
        s = s.filter(\.isLetter)
        if let h = halls[s] { return h }
        for x in ["虹桥", "东", "西", "南", "北"] where s.hasSuffix(x) && s.count - x.count >= 2 { return String(s.dropLast(x.count)) }
        return s
    }

    private static let kana = re("[ぁ-ゖァ-ヺ]", []), cuisine = re("\\p{Han}{2}(?:料理|菜|烤鸭|小笼|生煎|拉面|火锅|风味|本帮)")
    /// 写明了的时区。简称只认大写，CST 可能是中国也可能是美国，不认
    private static let zones: [(NSRegularExpression, String)] = [
        ("北京时间|中国时间|上海时间|中国標準時|中国时区|Beijing(?: Time|, Shanghai)|(?:GMT|UTC) ?\\+0?8(?::?00)?(?![0-9])", "Asia/Shanghai"), ("日本时间|日本時間|东京时间|東京時間|(?<![A-Za-z])JST(?![A-Za-z])|Osaka, Sapporo, Tokyo|(?:GMT|UTC) ?\\+0?9(?::?00)?(?![0-9])", "Asia/Tokyo"),
        ("韩国时间|首尔时间|(?<![A-Za-z])KST(?![A-Za-z])", "Asia/Seoul"), ("香港时间|(?<![A-Za-z])HKT(?![A-Za-z])", "Asia/Hong_Kong"), ("新加坡时间|(?<![A-Za-z])SGT(?![A-Za-z])", "Asia/Singapore"),
        ("美东时间|Eastern (?:Standard |Daylight )?Time|(?<![A-Za-z])E[SD]?T(?![A-Za-z])", "America/New_York"), ("美西时间|Pacific (?:Standard |Daylight )?Time|(?<![A-Za-z])P[SD]?T(?![A-Za-z])", "America/Los_Angeles"),
        ("伦敦时间|London [Tt]ime|(?<![A-Za-z])(?:BST|GMT)(?![A-Za-z]| ?[+-])", "Europe/London"), ("(?<![A-Za-z])CES?T(?![A-Za-z])", "Europe/Paris"), ("(?<![A-Za-z])UTC(?![A-Za-z]| ?[+-])", "GMT"),
    ].map { (re($0.0, []), $0.1) }

    /// 原文里标着“公演名：”“会议主题：”的，比大模型挑的更准
    private static let label = re("(?:^|\\n)[ \\t・■●▪◆○]*(?:公演名|演出名称|节目名称|イベント名|活动名称|活动主题|会议主题|会议名称|会議名|議題|講演題目|演題|讲座题目|题目|主题|件名|Topic|Event|Title)[ \\t]*[:：][ \\t]*([^\\n]{2,80})")
    private static func labelled(_ d: SourceDoc) -> String? {
        let s = d.text as NSString, m = label.matches(in: d.text, range: NSRange(location: 0, length: s.length))
        return m.count == 1 ? s.substring(with: m[0].range(at: 1)).trimmingCharacters(in: .whitespaces) : nil
    }
    /// “诊所”“Meeting”“ご予約”这种名字等于没说；地址也不是名字
    private static let vague = re("^(?:the |a |your |our )?(?:诊所|診所|医院|病院|クリニック|牙科|歯科|门诊|会议|會議|会議|面談|面谈|打ち合わせ|打合せ|ミーティング|meeting(?: request)?|call|appointment|interview|dinner|lunch|予約|ご予約|預約|预约|复诊|再診|訂位|订位|晚饭|晚餐|午饭|午餐|聚餐|吃饭|見学|来店|ご来店|来院|美发|カット|haircut)$"), address = re("^[^\\n]{0,14}(?:[都道府県省]|市)[^\\n]{0,12}(?:区|町|村|丁目|番地|路|号|街)[0-9\\- ]*[^\\n]{0,6}$|^[0-9]+ [A-Z][a-z]+ (?:Road|Street|St|Ave)")
    private static let meetingID = re("会议号|会議 ?ID|ミーティング ?ID|meeting id|パスコード|passcode|入会链接|join (?:zoom )?meeting|会議に参加する")
    /// 开场（可以入场）和开演是两个时间，日历上要的是开演
    private static let doors = re("(?:開場|开场|入場|入场|doors(?: open)?)(?:时间|時間)?[ 　:：]*$"), begins = re("(?:開演|开演|演出时间|開始|开始|starts?|show)(?:时间|時間)?[ 　:：]*$")
    private static func before(_ r: NSRegularExpression, _ m: DateFinder.Moment, _ s: NSString) -> Bool {
        let a = max(0, m.range.location - 14); return has(r, s.substring(with: NSRange(location: a, length: m.range.location - a)))
    }

    /// 这个时间是哪里的时间，以及有没有把握
    static func zone(_ m: DateFinder.Moment, _ place: String, _ d: SourceDoc, _ simple: String, _ home: TimeZone) -> (TimeZone, Bool) {
        let s = d.text as NSString, line = s.lineRange(for: m.range), lo = max(line.location, m.range.location - 60), hi = min(s.length, NSMaxRange(m.range) + 60), near = NSRange(location: lo, length: max(0, hi - lo))
        // 离时间最近的那个标记：“北京时间14:00 / 日本时间15:00”
        let marks = zones.flatMap { r, id in r.matches(in: d.text, range: near).map { (abs($0.range.location < m.range.location ? m.range.location - NSMaxRange($0.range) : $0.range.location - NSMaxRange(m.range)), id) } }
        if let z = marks.min(by: { $0.0 < $1.0 }) { return (TimeZone(identifier: z.1)!, true) }
        let named = zones.filter { has($0.0, d.text) }
        if named.count == 1 { return (TimeZone(identifier: named[0].1)!, true) }
        if named.count > 1 { return (home, false) }
        // “四川料理”“北京烤鸭”不是在四川、北京
        func real(_ x: String) -> String { cuisine.stringByReplacingMatches(in: x, range: NSRange(location: 0, length: x.utf16.count), withTemplate: "") }
        let p = real(Trips.simplified(place)), all = real(simple)
        let there = Set(Airport.all.filter { p.contains($0.city) }.map(\.zone))
        if kana.numberOfMatches(in: d.text, range: NSRange(location: 0, length: s.length)) >= 8 { let z = TimeZone(identifier: "Asia/Tokyo")!; return (z, there.isEmpty || there == [z]) }
        if there.count == 1 { return (there.first!, true) }
        if there.isEmpty, let z = schoolZone(d.from) { return (z, true) }
        let here = home.secondsFromGMT(for: d.date), sent = d.offset ?? 0
        if sent != 0 && sent != here { return sent == 28800 && simple.range(of: "\\p{Han}", options: .regularExpression) != nil ? (TimeZone(identifier: "Asia/Shanghai")!, false) : (home, false) }
        // 提到了别的时区的城市，就不敢肯定
        return (home, !Airport.all.contains { $0.zone.secondsFromGMT(for: d.date) != here && all.contains($0.city) })
    }

    private static let meetingLink = re("https://[^\\s<>\"]*(?:zoom\\.us/j/|zoom\\.com\\.cn/j/|teams\\.microsoft\\.com/|teams\\.live\\.com/|meet\\.google\\.com/|meeting\\.tencent\\.com/|voovmeeting\\.com/|webex\\.com/)[^\\s<>\"]*")

    private static func event(_ e: Finding, _ a: DateFinder.Moment, _ b: DateFinder.Moment?, _ d: SourceDoc, _ r: Reading, _ hay: String, _ simple: String, _ home: TimeZone) -> Candidate? {
        let s = d.text as NSString, titled = [.show, .meeting, .talk].contains(e.kind) ? labelled(d) : nil
        var name = titled ?? e.name.trimmingCharacters(in: .whitespacesAndNewlines), known = titled != nil || said(name, d.text, hay)
        if titled == nil, e.kind == .talk, has(person, name) { known = false } // 讲课人的名字不是讲座的名字
        if !known, e.kind == .talk, d.kind == .file, has(formal, d.title), isLesson(d.title, d) { name = schedule.stringByReplacingMatches(in: d.title, range: NSRange(location: 0, length: d.title.utf16.count), withTemplate: ""); known = plain(name).count >= 3 }
        // 文件里只叫“概要”“題目届”的，用日期上面的小标题，说得全：“論文概要の提出”
        if d.kind == .file, isDue(a, s) || has(handOver, name), let h = heading(a, s) {
            let core = plain(undue(name)); if core.count < 5 || Cleanup.isBareDue(name), has(handOver, h.text) || core.count >= 2 && plain(h.text).contains(core) { name = h.text; known = true }
        }
        // 说不清是哪里的，用发件人的名字
        if known, [.appointment, .meeting, .meal].contains(e.kind), has(vague, name) || has(address, name) { let x = sender(d.from); if !x.isEmpty { name = x } }
        let place = e.place.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { plain($0).count >= 2 && hay.contains(plain($0)) ? $0 : nil } ?? ""
        /// 日期和时间写在一起才算对得上：同一行，或者隔得很近
        let near = a.far <= 40
        let sentence = s.substring(with: s.lineRange(for: a.range)), open = has(tentative, sentence.count < 300 ? sentence : "") || has(choosing, d.text)
        let mine = r.mail == .booking || r.mail == .personal || e.kind == .interview || has(own, name + d.title) || (e.kind == .meeting && has(meetingID, d.text))
        // 演出、讲座、饭局的名字里常有城市；快递的“东京某某商店”是寄件人，不能算
        var (z, zoneKnown) = zone(a, [.show, .talk, .meal, .appointment].contains(e.kind) ? place + " " + name : place, d, simple, home), kind = e.kind
        // 只列要去做的事。续费、账单、收据不列；群发的活动也不列，报了名会收到确认，那时再加
        let lo = max(0, a.range.location - 24)
        if has(renewal, s.substring(with: NSRange(location: lo, length: min(s.length, NSMaxRange(a.range) + 24) - lo))) { return nil }
        // 积分和优惠券到期、别人签名里的休假日期，都不是要做的事
        if [.deadline, .meeting, .talk, .other].contains(kind) && (has(Cleanup.perk, Self.near(a, s, 40)) || has(away, sentence)) { return nil }
        if kind == .hotel && r.mail != .booking && !has(lodging, name) { return nil }
        // “論文提出日”“申請書の提出期限”：名字自己就说了是要交的，大模型有时会归成预约或会议
        let handed = (d.kind == .file || r.mail == .announcement || r.mail == .notice) && ![.flight, .train, .hotel, .delivery, .interview].contains(kind) && known && has(handOver, name)
        if handed { kind = .deadline }
        if r.mail == .notice && ![.delivery, .flight, .train].contains(kind) {
            guard handed || isDue(a, s), !has(money, d.text) || has(tuition, d.text) else { return nil }
            kind = .deadline
        }
        if [.meeting, .talk, .show, .other].contains(kind) && isOff(a, s, d) { return nil }
        if r.mail == .announcement && [.meeting, .talk, .appointment, .show, .meal, .other].contains(kind) {
            if isDue(a, s) { kind = .deadline }
            else if !mine && !has(expected, name + d.title) && !has(compulsory, d.text) && !(kind == .talk && isLesson(name, d)) { return nil }
        }
        if !mine && (kind == .deadline && (optional(a, d) || mass(a, d)) || kind == .talk && isLesson(name, d) && optional(a, d, lesson: true)) { return nil }
        let wanted = asked(kind, name, a, d)
        var title = "", notes = "", location = place, sure = (mine || wanted) && known && near && !open
        let why = open ? undecided : !mine && !wanted ? r.mail == .notice ? "通知里的日期" : "发给很多人的通知" : !near ? "日期和时间隔得远，请核对" : !known ? "名字没核对上，请看邮件" : ""

        if kind == .flight || kind == .train {
            guard let from = e.from, let to = e.to else { return nil }
            let whole = (e.number ?? "").uppercased(), number = whole.range(of: kind == .train ? "[A-Z]?[0-9]{1,4}" : "([A-Z]{2}|[A-Z][0-9]|[0-9][A-Z]) ?[0-9]{2,4}", options: .regularExpression).map { whole[$0].filter { $0 != " " } } ?? ""
            let road = has(coach, d.text) && !has(shinkansen, d.text)
            if has(shinkansen, d.text) || has(chinese, number) || road { kind = .train }
            if kind == .flight {
                guard let x = Airport.of(city: Trips.simplified(from)), let y = Airport.of(city: Trips.simplified(to)), x.city != y.city else { return nil }
                title = "坐飞机去" + y.city; z = x.zone; zoneKnown = true; sure = mine && !number.isEmpty && hay.contains(number.lowercased()) && simple.contains(x.city) && simple.contains(y.city)
                notes = "\(number)  \(from) → \(to)"; location = from
                if let t = a.time, let u = b?.time, var end = Trips.date(b!.day, u, y.zone), let start = Trips.date(a.day, t, z) { if end <= start { end += 86400 }; if end.timeIntervalSince(start) < 72000 { return make(title, start, end, location, notes, d, z, sure: sure, "机场没能核对，请看邮件") } }
            } else {
                let x = town(from), y = town(to)
                guard !y.isEmpty, x != y else { return nil }
                let japan = has(shinkansen, d.text) || has(japanRail, d.text) || kana.numberOfMatches(in: d.text, range: NSRange(location: 0, length: s.length)) >= 8, china = has(chinese, number) || has(chinaRail, d.text)
                title = (road ? "坐大巴去" : japan ? has(shinkansen, d.text) ? "坐新干线去" : "坐电车去" : has(chinese, number) ? "坐高铁去" : "坐火车去") + y
                z = japan ? TimeZone(identifier: "Asia/Tokyo")! : china ? TimeZone(identifier: "Asia/Shanghai")! : home; zoneKnown = japan || china
                sure = (mine || has(booked, d.text)) && a.far <= 160 && simple.contains(x) && simple.contains(y)
                notes = "\(number.isEmpty || has(slow, number) && number.first!.isNumber ? e.number ?? "" : number)  \(from) → \(to)".trimmingCharacters(in: .whitespaces); location = from + (road || from.contains("站") || from.contains("駅") ? "" : japan ? "駅" : "站")
            }
        } else {
            title = known || kind == .talk && d.kind == .file ? named(kind, known ? name : d.title, d, crowd: r.mail == .announcement) : subject(d.title)
            if let m = meetingLink.firstMatch(in: d.text, range: NSRange(location: 0, length: s.length)) { notes = L("会议链接：\(s.substring(with: m.range))") }
        }

        // 只有日期的、住酒店的、写着 23:59 截止的，都是全天
        if a.time == nil || kind == .hotel || (kind == .deadline && a.time == "23:59") {
            var c = Calendar(identifier: .gregorian); c.timeZone = .current
            guard let start = Trips.date(a.day, "00:00", .current), var end = b.flatMap({ Trips.date($0.day, "00:00", .current) }) ?? Optional(start) else { return nil }
            if kind == .hotel { if end <= start { end = c.date(byAdding: .day, value: 1, to: start)! } } else if end < start || kind == .deadline { end = start }
            guard end.timeIntervalSince(start) < 60 * 86400 else { return nil }
            return make(title, start, end, allDay: true, location, notes, d, .current, sure: sure && (wanted || [.hotel, .deadline, .other, .show].contains(kind)), why.isEmpty ? "没写几点" : why)
        }
        guard let start = Trips.date(a.day, a.time!, z) else { return nil }
        var end = start.addingTimeInterval(kind == .deadline ? 1800 : 3600)
        if kind != .deadline, let b, let t = b.time, let x = Trips.date(b.day, t, z), x > start, x.timeIntervalSince(start) <= 43200 { end = x }
        return make(title, start, end, location, notes, d, z, sure: sure && zoneKnown, why.isEmpty ? "没写是哪里的时间" : why)
    }

    private static let dentist = re("歯科|歯医者|齿科|牙科|牙医|洗牙|口腔|dental|dentist"), doctor = re("医院|病院|诊所|診所|クリニック|医科|内科|外科|皮膚科|眼科|\\bclinic\\b|\\bhospital\\b|门诊|門診"), hair = re("美容室|美容院|理发|理髪|\\bhair\\b|\\bsalon\\b|ヘアサロン")
    private static let concert = re("演唱会|演唱會|音乐会|音樂會|コンサート|ライブ|\\blive\\b|concert|\\btour\\b|巡演|ツアー"), film = re("电影|電影|映画|影城|影院|cinema|movie"), exhibition = re("展览|展覧|美术展|美術展|特展|exhibition"), game = re("比赛|試合|联赛|球赛|\\bmatch\\b|\\bgame\\b")
    private static let lesson = re("授業|講義|(?<!士)[课課]程|上课|集中講|休講|\\bclass\\b|\\blecture\\b|\\bcourse\\b"), interviewWord = re("(?:第?[一二三四五1-5]次)?(?:オンライン)?(?:线上|視頻|视频|最終|最终)?(?:面接|面试|面試|interview)(?:のご案内|のご連絡|邀请|通知|(?:时间|安排)?(?:确认|安排|通知)?)?"), meetingWord = re("会$|会议|會議|组会|組会|ミーティング|打ち合わせ|打合せ|面談|ゼミ|\\b(?:meeting|sync|call|seminar|discussion|1:1|standup|catch-?up)\\b")
    /// 钱的事；其中学费要自己去交
    private static let money = re("账单|帳單|还款|扣款|扣费|订阅|收据|发票|付款|支付|receipt|invoice|billing|statement|payment|subscription|請求|引き落と|お支払|領収|明細"), tuition = re("学费|學費|授業料|入学金|納付")
    /// 群发的，但不能不去：答辩、考试，或者写明了必须参加
    private static let expected = re("発表会|发表会|答辩|口試|公聴会|審査会|考试|試験|\\bexam|defen[cs]e"), compulsory = re("必ず(?:ご)?(?:参加|出席)|(?:参加|出席)必須|全員(?:参加|出席)|(?:必须|务必)(?:参加|出席|到场)|必修|attendance is (?:mandatory|required)|mandatory|required to attend")
    private static let exam = re("考试|試験|考査|\\bexams?\\b")
    private static let seminar = re("セミナー|讲座|講演|研究会|seminar|talk")
    private static let away = re("\\bOoO\\b|out of (?:the )?office|不在(?:に|と|です|期間)|休暇を(?:いただ|取得)|休假"), lodging = re("hotel|hostel|\\binn\\b|resort|airbnb|酒店|宾馆|饭店|旅馆|民宿|客栈|旅館|ホテル|ゲストハウス|宿")
    private static func isLesson(_ name: String, _ d: SourceDoc) -> Bool { has(lesson, d.text) && !has(seminar, name + d.title) && !(d.kind == .mail && has(upkeep, d.title)) }
    private static let renewal = re("续订|续费|续期|自动扣费|renew|next (?:billing|payment)|自動更新|自動継続|次回(?:更新|請求|お支払)|更新日")
    /// 日期后面的时间不是开始的时间
    private static let notStart = re("受付|营业|營業|営業|開場|开场|入場|入场|开门|締切|まで|截止|\\n")
    private static let submit = re("^(?:申请|申込|提交|提出|投稿|截止)?(?:截止(?:日期|时间)?|締切(?:日)?|締め切り|deadline|due(?: date)?)[:： ]*|[:： ]*(?:申请|提交)?(?:截止(?:日期|时间)?|締切(?:日)?|締め切り|(?:submission )?deadline)$")

    /// 前面是要做什么，后面是原文里的名字
    private static func named(_ k: Finding.Kind, _ name: String, _ d: SourceDoc, crowd: Bool) -> String {
        let n = String(name.prefix(44)), latin = n.unicodeScalars.first.map { $0.isASCII && $0.properties.isAlphabetic } ?? false
        func with(_ p: String) -> String { p.contains(n) ? p : p + "：" + n }
        switch k {
        case .hotel: return "住" + (latin ? " " : "") + n
        case .appointment:
            let all = n + d.title + d.from
            return with(has(dentist, all) ? "看牙医" : has(doctor, all) ? "看医生" : has(hair, all) ? "剪头发" : "预约")
        case .show: return with(has(concert, n) ? "看演唱会" : has(film, n + d.title) ? "看电影" : has(exhibition, n) ? "看展" : has(game, n) ? "看比赛" : "看演出")
        case .meal: return with("吃饭")
        case .delivery: return with("收快递")
        case .talk: return has(expected, n) ? n : with(isLesson(n, d) ? "上课" : "听讲座")
        case .meeting:
            let core = re("[（(【][^）)】]*[）)】]\\s*$").stringByReplacingMatches(in: n, range: NSRange(location: 0, length: n.utf16.count), withTemplate: "")
            // 考试安排里的科目；群发通知里的不是约你开会
            return has(meetingWord, core) ? n : has(exam, d.title) ? with("考试") : with(crowd ? "活动" : "开会")
        case .deadline:
            let y = bare(n), x = brief(submit.stringByReplacingMatches(in: y, range: NSRange(location: 0, length: y.utf16.count), withTemplate: "").trimmingCharacters(in: .whitespaces))
            if d.kind == .file, plain(x).count >= 2 { return "截止：" + undue(x) }
            // “Abstract submission deadline”只说了交什么，没说是哪个会议，这时用邮件主题
            return "截止：" + (plain(x).count >= (latin ? 16 : 5) ? x : brief(subject(d.title)))
        case .interview:
            // 名字里只有“一次面接”时，用发件人的名字
            let x = interviewWord.stringByReplacingMatches(in: n, range: NSRange(location: 0, length: n.utf16.count), withTemplate: "").trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-–—:：・/")))
            let who = plain(x).count >= 2 ? x : sender(d.from)
            return who.isEmpty ? "面试" : "面试：" + who
        case .other: return has(exam, d.title) && !has(expected, n) && !has(meetingWord, n) ? with("考试") : n
        case .flight, .train: return n
        }
    }
    /// “樱花牙科预约”“やまぶき内科 予約係”里的后半截
    private static let role = re("[ 　]*(?:オンライン)?(?:予約(?:係|センター|受付|案内|窓口|確認)?|预约(?:系统|中心|平台)?|予約システム|通知|案内|お知らせ|自動(?:配信|送信)|客服|自动回复|no-?reply|notifications?|reservations?|booking|via zoom)[ 　]*$")
    /// 发件人的显示名：“株式会社サンプル 採用担当 <hr@example.com>”
    static func sender(_ from: String) -> String {
        let n = role.stringByReplacingMatches(in: from.components(separatedBy: "<").first ?? "", range: NSRange(location: 0, length: (from.components(separatedBy: "<").first ?? "").utf16.count), withTemplate: "").trimmingCharacters(in: CharacterSet(charactersIn: "\" '【】"))
        return n.contains("@") || plain(n).count < 2 ? "" : String(n.prefix(30))
    }
}
