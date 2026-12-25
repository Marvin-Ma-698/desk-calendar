import Foundation
import NaturalLanguage

/// 在连接好的邮箱里找什么
public struct MailQuery: Codable, Equatable, Sendable {
    /// 有一个对上就算，各种语言的说法都可以放进来。空的就是看最近的几封
    public var words: [String]
    /// 点名的那个邮箱，例如 Outlook；没点名就全都找
    public var box: String?
    /// 往回找多少天
    public var days: Int
    public static let usual = 180
    public init(_ words: [String], box: String? = nil, days: Int? = nil) {
        var seen: Set<String> = []
        self.words = Array(words.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { (1...40).contains($0.count) && seen.insert($0.lowercased()).inserted }.prefix(12))
        self.box = box; self.days = min(800, max(1, days ?? Self.usual))
    }
}

/// 找到的一封信。id 从 1 开始，是给模型看的编号
public struct FoundMail: Codable, Equatable, Sendable, Identifiable {
    public var id: Int, key: String
    /// 在哪个邮箱里，例如 Outlook
    public var box: String
    public var subject: String, from: String, date: Date, text: String, link: String
    public init(id: Int, key: String, box: String, subject: String, from: String, date: Date, text: String, link: String = "") {
        self.id = id; self.key = key; self.box = box; self.subject = subject; self.from = from; self.date = date; self.text = text; self.link = link
    }
}

extension MailAccount {
    /// 每个邮箱叫什么，例如 Outlook；学校或公司的用域名。同一家有两个时加上编号
    public static func names(_ l: [MailAccount]) -> [String: String] {
        var n: [String: Int] = [:]
        return l.reduce(into: [:]) { out, a in
            let s = a.provider.short.isEmpty ? a.email.split(separator: "@").last.map(String.init) ?? L("邮箱") : a.provider.short
            n[s, default: 0] += 1; out[a.id] = n[s]! > 1 ? "\(s) \(n[s]!)" : s
        }
    }
    /// 在网页上打开这一封。只有 Gmail 能按编号找
    func link(_ m: ParsedMail) -> String {
        guard provider == .gmail, !m.messageID.isEmpty, let q = "rfc822msgid:\(m.messageID)".addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return provider.webmail }
        return provider.webmail + "mail/u/?authuser=\(email.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)#search/\(q)"
    }
}
extension SourceDoc {
    /// 一封邮件里要看的部分。mine：你的邮箱地址，小写
    init(_ m: ParsedMail, key: String, link: String, mine: [String], date: Date) {
        let title = m.subject.isEmpty ? L("（无主题）") : m.subject, text = Quotes.latest(m.text, subject: m.subject, mine: mine)
        self.init(key: key, kind: .mail, title: title, date: m.date ?? date, text: title + "\n" + text, link: link, ics: m.ics, from: m.from, bulk: m.bulk, offset: m.offset)
        if text != m.text { whole = m.text }
    }
}

/// 替助手到邮箱里找几封信。和扫描一样只读：IMAP 用 EXAMINE 和 BODY.PEEK，不会变成已读；Outlook 只有读取的权限
public final class MailSearch: @unchecked Sendable {
    struct Letter { var mail: FoundMail, doc: SourceDoc, files: [String] = [] }
    struct Found {
        var letters: [Letter] = [], boxes: [String] = [], failed: [(box: String, why: String)] = []
        var words: [String] = [], days = 0
        /// 点名的邮箱里没有，又找了别的
        var wider = false
        /// 只列了最近的几封，没有读全文
        var newest = false
        /// 不能再找了
        var last = false
        /// 又找了一次：编号接着往下排，找到过的不重复
        mutating func add(_ o: Found) {
            for var l in o.letters where !letters.contains(where: { $0.mail.key == l.mail.key }) { l.mail.id = letters.count + 1; letters.append(l) }
            for b in o.boxes where !boxes.contains(b) { boxes.append(b) }
            for f in o.failed where !failed.contains(where: { $0.box == f.box }) { failed.append(f) }
            for w in o.words where !words.contains(w) { words.append(w) }
            days = max(days, o.days); wider = wider || o.wider; newest = o.newest
        }
    }
    /// 找到但还没读全文的。sure：服务器说里面有
    struct Hit { var box = 0; var id: String, subject: String, from: String, date: Date; var preview = "", link = "", sure = false }
    /// 最多读几封全文；只看最近的邮件时，最多列几封
    static let most = 8, list = 30

    let accounts: [MailAccount], secret: (String) -> String?, saveSecret: (String, String) -> Void
    /// 自测时换成连到本机的假服务器
    var client: (MailAccount) -> IMAPClient = { IMAPClient(host: $0.host, timeout: 20) }
    var graph: (MailAccount) -> GraphMail = { GraphMail(clientID: $0.clientID) }
    /// 一个邮箱最多等多少秒
    var patience = 30.0
    public init(_ accounts: [MailAccount], secret: @escaping (String) -> String?, saveSecret: @escaping (String, String) -> Void = { _, _ in }) { self.accounts = accounts; self.secret = secret; self.saveSecret = saveSecret }

    /// 几个邮箱同时找。点名的那个里没有，再找别的
    func find(_ q: MailQuery, now: Date, say: @escaping (String) -> Void = { _ in }) async -> Found {
        let names = MailAccount.names(accounts), aimed = q.box.map { b in accounts.filter { names[$0.id]!.lowercased().hasPrefix(b.lowercased()) } } ?? []
        func go(_ l: [MailAccount]) async -> Found {
            say(l.count == 1 ? L("正在翻 \(names[l[0].id]!) 的邮件…") : L("正在翻 \(l.count) 个邮箱的邮件…"))
            return await look(q, l.map { Self.box($0, names[$0.id]!, self) }, now)
        }
        var f = await go(aimed.isEmpty ? accounts : aimed)
        let rest = accounts.filter { a in !aimed.contains { $0.id == a.id } }
        if f.letters.isEmpty, !aimed.isEmpty, !rest.isEmpty { f.add(await go(rest)); f.wider = !f.letters.isEmpty }
        return f
    }

    private func look(_ q: MailQuery, _ boxes: [Box], _ now: Date) async -> Found {
        defer { boxes.forEach { $0.close() } }
        var f = Found(); f.boxes = boxes.map(\.name); f.words = q.words; f.days = q.days; f.newest = q.words.isEmpty
        let since = now.addingTimeInterval(-Double(q.days) * 86400)
        var hits: [Hit] = []
        await withTaskGroup(of: (Int, [Hit], String?).self) { g in
            for (i, b) in boxes.enumerated() {
                g.addTask { [self] in do { return (i, try await within(patience, b) { try await b.find(q.words, since) }, nil) } catch { return (i, [], error.localizedDescription) } }
            }
            for await (i, l, why) in g {
                if let why { f.failed.append((boxes[i].name, why)) }
                hits += l.map { var h = $0; h.box = i; return h }
            }
        }
        f.boxes.removeAll { b in f.failed.contains { $0.box == b } }
        let chosen = Self.best(hits, q.words, now, boxes.map(\.a.provider))
        func number(_ l: [Letter]) -> [Letter] { l.enumerated().map { var x = $1; x.mail.id = $0 + 1; return x } }
        if f.newest { f.letters = number(chosen.map { letter(nil, $0, boxes[$0.box]) }); return f }
        var got: [Int: Letter] = [:]
        await withTaskGroup(of: [(Int, Letter)].self) { g in
            for (i, b) in boxes.enumerated() {
                let mine = chosen.enumerated().filter { $0.element.box == i }; if mine.isEmpty { continue }
                g.addTask { [self] in // 同一个邮箱里的，一封一封来
                    var l: [(Int, Letter)] = []
                    for (n, h) in mine { l.append((n, letter((try? await within(patience, b) { try await b.load(h) }) ?? nil, h, b))) }
                    return l
                }
            }
            for await l in g { for (n, x) in l { got[n] = x } }
        }
        let all = chosen.indices.compactMap { got[$0] }
        // 服务器觉得像、其实没有提到的，有更好的时候就不要
        let real = all.filter { Self.score(q.words, subject: $0.mail.subject, from: $0.mail.from, text: $0.doc.whole ?? $0.doc.text) > 0 }
        f.letters = number(real.isEmpty ? all : real)
        return f
    }
    /// 等得太久就断开，别的邮箱照常
    private func within<T>(_ seconds: Double, _ b: Box, _ f: @escaping () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { g in
            g.addTask { try await f() }
            g.addTask { try await Task.sleep(nanoseconds: UInt64(seconds * 1e9)); b.close(); throw AppError(L("等了太久没有回答")) }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }
    private func letter(_ d: Data?, _ h: Hit, _ b: Box) -> Letter {
        var m = d.map { MIME.parse($0) } ?? ParsedMail()
        if d == nil { m.subject = h.subject; m.from = h.from; m.date = h.date; m.text = h.preview }
        let link = h.link.isEmpty ? b.a.link(m) : h.link
        let doc = SourceDoc(m, key: b.a.id + "|" + h.id, link: link, mine: accounts.map { $0.email.lowercased() }, date: h.date)
        return Letter(mail: FoundMail(id: 0, key: doc.key, box: b.name, subject: doc.title, from: doc.from, date: doc.date, text: MailText(doc).text, link: link), doc: doc, files: m.files)
    }

    // MARK: 挑哪几封

    /// 大小写、全角半角、繁简都当成一样
    static func fold(_ s: String) -> String { Trips.simplified(s.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)) }
    private static func has(_ s: String, _ w: String) -> Bool {
        guard w.range(of: "^[a-z0-9 .@_-]+$", options: .regularExpression) != nil else { return s.contains(w) }
        // 英文要从词头对起；短的整个词都要对上，exam 不算 example
        return s.range(of: "(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: w) + (w.count < 7 ? "(?:e?s)?(?![a-z0-9])" : ""), options: .regularExpression) != nil
    }
    /// 对得上几个词，主题里的最要紧。一个都没有是 0
    static func score(_ words: [String], subject: String, from: String = "", text: String = "") -> Int {
        let s = fold(subject), f = fold(from), t = fold(text)
        return words.map(fold).reduce(0) { $0 + (has(s, $1) ? 6 : 0) + (has(f, $1) ? 3 : 0) + (has(t, $1) ? 2 : 0) }
    }
    private static let prefix = try! NSRegularExpression(pattern: "^(?:\\s*(?:re|fwd?|aw|转发|轉寄|回复|回覆|答复|転送|返信)\\s*[:：])+\\s*", options: [.caseInsensitive])
    private static func topic(_ s: String) -> String { fold(prefix.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: s.utf16.count), withTemplate: "")).filter { !$0.isWhitespace } }
    /// 对得上的词多的、新的在前。Outlook 转到 Gmail 的是同一封，只留原来的
    static func best(_ l: [Hit], _ words: [String], _ now: Date, _ from: [MailAccount.Provider]) -> [Hit] {
        let newest = words.isEmpty
        func rank(_ h: Hit) -> Double { newest ? h.date.timeIntervalSince(now) : Double(min(14, score(words, subject: h.subject, from: h.from, text: h.preview) + (h.sure ? 2 : 0))) + max(-8, h.date.timeIntervalSince(now) / 86400 / 15) }
        var out: [Hit] = []
        for h in l.map({ ($0, rank($0)) }).sorted(by: { $0.1 > $1.1 }).map(\.0) {
            guard let i = out.firstIndex(where: { abs($0.date.timeIntervalSince(h.date)) < 900 && topic($0.subject) == topic(h.subject) }) else { out.append(h); continue }
            if from.indices.contains(h.box), from[h.box] == .outlook, from[out[i].box] != .outlook { out[i] = h }
        }
        return Array(out.prefix(newest ? list : most))
    }
    /// 给模型看的部分：开头，和提到这些词、写着今后日期的地方附近
    static func part(_ l: Letter, _ words: [String], _ now: Date, limit: Int) -> String {
        let t = l.doc.text.hasPrefix(l.doc.title + "\n") ? String(l.doc.text.dropFirst(l.doc.title.count + 1)) : l.doc.text, n = t as NSString
        var at = DateFinder().moments(in: t, reference: l.doc.date, now: now).map(\.range)
        for w in words {
            var from = 0
            while from < n.length, at.count < 60 { let r = n.range(of: w, options: [.caseInsensitive, .widthInsensitive], range: NSRange(location: from, length: n.length - from)); if r.location == NSNotFound { break }; at.append(r); from = NSMaxRange(r) }
        }
        return LocalModel.excerpt(t, around: at.sorted { $0.location < $1.location }, limit: limit).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 一个邮箱

    fileprivate class Box: @unchecked Sendable {
        let a: MailAccount, name: String, s: MailSearch
        init(_ a: MailAccount, _ name: String, _ s: MailSearch) { self.a = a; self.name = name; self.s = s }
        func find(_ words: [String], _ since: Date) async throws -> [Hit] { [] }
        func load(_ h: Hit) async throws -> Data? { nil }
        func close() {}
    }
    private static func box(_ a: MailAccount, _ name: String, _ s: MailSearch) -> Box { a.provider == .outlook ? Graph(a, name, s) : Mailbox(a, name, s) }

    private final class Graph: Box, @unchecked Sendable {
        private var access = "", g: GraphMail?
        override func find(_ words: [String], _ since: Date) async throws -> [Hit] {
            guard let rt = s.secret(a.secretName) else { throw AppError(L("还没有登录微软账号")) }
            let g = s.graph(a), (access, fresh) = try await g.refresh(rt); self.g = g; self.access = access
            if fresh != rt { s.saveSecret(a.secretName, fresh) }
            func hit(_ b: GraphMail.Brief, _ sure: Bool) -> Hit { Hit(id: b.id, subject: b.subject, from: b.from, date: b.date, preview: b.preview, link: b.link, sure: sure) }
            if words.isEmpty { return try await g.recent(access, since: since, most: 15).map { hit($0, true) } }
            var out: [Hit] = [], trouble: Error?
            do { out = try await g.search(access, words).filter { $0.date >= since }.map { hit($0, true) } } catch { trouble = error }
            // 它的搜索有时认不出中文和日文里的词：再自己看一遍最近的
            if out.count < 3 {
                do { out += try await g.recent(access, since: since, most: 300).filter { b in b.date >= since && !out.contains { $0.id == b.id } && MailSearch.score(words, subject: b.subject, from: b.from, text: b.preview) > 0 }.map { hit($0, false) } }
                catch { if trouble != nil { throw error } }
            }
            return out
        }
        override func load(_ h: Hit) async throws -> Data? { try await g?.message(h.id, access) }
    }

    private final class Mailbox: Box, @unchecked Sendable {
        private let c: IMAPClient
        override init(_ a: MailAccount, _ name: String, _ s: MailSearch) { c = s.client(a); super.init(a, name, s) }
        override func close() { c.close() }
        private static let head = "BODY.PEEK[HEADER.FIELDS (SUBJECT FROM DATE)]"
        private func hits(_ d: [Int: Data], _ sure: Bool) -> [Hit] {
            d.map { n, x in let m = MIME.parse(x); return Hit(id: String(n), subject: m.subject, from: m.from, date: m.date ?? .distantPast, preview: String(m.text.prefix(600)), sure: sure) }.sorted { $0.date > $1.date }
        }
        override func find(_ words: [String], _ since: Date) async throws -> [Hit] {
            guard let pw = s.secret(a.secretName) else { throw AppError(L("没有保存授权码")) }
            try await c.connect(); try await c.login(user: a.email, password: pw)
            let gmail = a.provider == .gmail
            if gmail { try await c.openAll() } else { _ = try await c.openInbox() }
            // Gmail 自己会搜正文，写法和网页上的搜索框一样：大括号里有一个对上就算
            if gmail, !words.isEmpty, let l = try? await c.gmail("newer_than:\(max(1, Int(Date().timeIntervalSince(since) / 86400)))d -in:drafts {" + words.map { w in let x = w.filter { !"\"{}()".contains($0) }; return x.contains(" ") ? "\"\(x)\"" : x }.joined(separator: " ") + "}") {
                return hits(try await c.fetch(Array(l.prefix(40)), Self.head), true)
            }
            let all = try await c.search(since: since)
            if words.isEmpty { return hits(try await c.fetch(Array(all.prefix(15)), "BODY.PEEK[]<0.16000>"), true) }
            // QQ 和网易的服务器搜不准中文：把主题和发件人取回来自己对。不够的话，再看最近几十封的正文
            let l = hits(try await c.fetch(Array(all.prefix(400)), Self.head), false), good = l.filter { MailSearch.score(words, subject: $0.subject, from: $0.from) > 0 }
            if good.count >= 3 { return good }
            let rest = l.filter { h in !good.contains { $0.id == h.id } }.prefix(60).compactMap { Int($0.id) }
            return good + (try await c.fetch(rest, "BODY.PEEK[]<0.24000>")).compactMap { n, x in
                let m = MIME.parse(x); guard MailSearch.score(words, subject: "", text: m.text) > 0 else { return nil }
                return Hit(id: String(n), subject: m.subject, from: m.from, date: m.date ?? .distantPast, preview: m.text, sure: true)
            }
        }
        override func load(_ h: Hit) async throws -> Data? { try await c.fetch(uid: Int(h.id)!) }
    }
}

// MARK: 听懂要找什么

extension Chat {
    /// 同一件事的几种说法。用本机回答、或者还没问模型就先去找的时候用
    static let alike: [[String]] = [
        ["seminar", "セミナー", "ゼミ", "研讨会", "ゼミナール"], ["组会", "組会", "group meeting", "lab meeting", "ラボミーティング", "研究室会议", "进度报告", "進捗報告"], ["讲座", "講演会", "講演", "lecture", "talk"],
        ["会议", "会議", "开会", "meeting", "ミーティング"], ["面试", "面接", "interview"], ["说明会", "説明会", "ガイダンス", "orientation", "briefing"], ["考试", "試験", "测验", "exam", "期末", "テスト"],
        ["答辩", "発表会", "公聴会", "审查会", "defense"], ["论文", "論文", "thesis", "paper"], ["摘要", "要旨", "abstract"], ["奖学金", "奨学金", "scholarship"], ["作业", "課題", "レポート", "assignment", "homework"],
        ["课程", "授業", "講義", "上课", "course", "class"], ["截止", "締切", "期限", "deadline", "due"], ["机票", "航班", "航空券", "フライト", "flight", "itinerary", "飞机"], ["火车", "高铁", "新幹線", "车票", "乗車券", "train"],
        ["酒店", "宾馆", "ホテル", "hotel", "住宿", "宿泊"], ["预约", "预订", "予約", "booking", "reservation", "appointment"], ["快递", "包裹", "配送", "お届け", "delivery", "parcel"], ["体检", "健康診断", "健診", "checkup"],
        ["签证", "ビザ", "在留", "visa"], ["学费", "授業料", "tuition"], ["合同", "契約", "contract"], ["入职", "入社", "onboarding"], ["内定", "录用", "offer"], ["毕业", "卒業", "graduation"], ["演唱会", "コンサート", "live", "concert"], ["活动", "イベント", "event"]]
    private static let mailbox = re("outlook|hotmail|gmail|(?<![a-z])qq|(?<!\\d)(?:163|126)(?!\\d)|网易|微软|谷歌"), letters = re("邮件|邮箱|來信|来信|收件箱|信箱|电邮|郵件|郵箱|メール|\\be-?mails?\\b|\\binbox\\b")
    private static let seek = re("查|找|搜|翻|看|读|有没有|有哪些|收到|什么|几点|几号|哪|多少|吗|[？?]|教えて|探して|いつ|\\b(?:find|search|check|look|show|when|what|did|any)\\b")
    /// “给老师发邮件”是要做的事，不是要查的
    private static let write = re("(?:发|写|回|寄|回复|转发)(?:一?封|个|一下)?(?:邮件|信(?!息)|メール|郵件)|\\b(?:send|write|reply)\\b"), hunt = re("查|找|搜|翻|\\b(?:find|search|check)\\b")
    private static let within = re("(?:" + mailbox.pattern + "|" + letters.pattern + ")(?:里面?|中|上|内)")
    /// “把 Outlook 里的 seminar 加进日历”：要先查。写了是哪一天的，直接加
    private func takes(_ t: String) -> Bool { Self.has(Self.within, t) && Self.asksToAdd(t) && finder.find(in: plain(t), reference: now).isEmpty }
    /// 问的是什么时候、在哪。“区块链是什么”不是
    static let asksWhen = re("什么时候|何时|几[点點号號月]|哪[天日周月]|周几|星期几|礼拜几|在哪|哪里|哪儿|时间|日期|地点|地址|截止|\\b(?:when|where|what time|deadline)\\b|いつ|どこ|何[時日月]|場所")
    /// 说到邮件，而且是要查
    func asksMail(_ t: String) -> Bool { takes(t) || (Self.has(Self.letters, t) || Self.has(Self.mailbox, t)) && Self.has(Self.seek, t) && (!Self.has(Self.write, t) || Self.has(Self.hunt, t)) && ![.add, .change, .delete].contains(intent(t)) }
    /// 点名的邮箱。boxes 是连接好的那些
    static func box(_ t: String, _ boxes: [String]) -> String? {
        let t = t.lowercased(); func says(_ l: [String]) -> Bool { l.contains(where: t.contains) }
        return boxes.first { b in
            switch b.split(separator: " ")[0] {
            case "Outlook": says(["outlook", "hotmail", "微软"])
            case "Gmail": says(["gmail", "谷歌"])
            case "QQ": says(["qq"])
            case "163": says(["163", "网易"])
            default: says([b.lowercased()])
            }
        }
    }
    /// “邮箱里”“Outlook 上”的后半截；“邮件里面试”的“面”不算
    private static let inside = "(?:里面(?![试谈包料膜授])|里边|里(?![程约])|中(?![国文心午秋学间科山信])|上(?![海课班周个次午学司])|的)*"
    private static let where1 = re("(?:" + mailbox.pattern + ")" + inside), where2 = re("(?:" + letters.pattern + ")" + inside)
    private static let common = re("在哪[里儿]?|说了|说过|讲了|写了|写着|帮我|给我|替我|麻烦|请问|查看|查一?下|查查|看一?下|看看|找一?下|找找|搜索|搜一?下|翻一?下|翻翻|有没有|有哪些|是不是|是否|什么时候|什么|哪[天里儿个封些]|多少|几[点号封月]|具体|时间|日期|时候|地点|地方|日程|安排|内容|详情|情况|消息|信息|告诉|能不能|可不可以|可以|知道|收到|发来|发给|发的|写的|说的|提到|关于|有关|相关|里面|加进去?|加入|加到|加上|添加|记到|记下|放进|日历|不是|已经|直连|连上|连接|接通|接上|登录|授权|读不到|看不到|找不到|为什么|怎么|最近|最新|重要|今天|昨天|明天|后天|前天|今晚|[这本上下]+个?(?:周|月|星期|学期)|(?:周|星期)[一二三四五六日天]|[今明去后前]年|\\d+(?:年|月|日|号|点)份?|いつ|教えて|探して|について|ください|\\b(?:the|my|me|is|are|was|when|what|which|where|who|find|search|check|look|show|tell|in|on|at|of|for|from|to|about|any|did|do|does|i|a|an|please|time|date|mail|mails)\\b")
    private static let idle: Set<String> = ["老师", "教授", "先生", "同学", "学校", "公司", "东西", "事情", "通知", "一封", "那封", "这封", "我的", "你的", "一个", "这个", "那个", "没有", "还有", "所有", "全部", "应该", "需要", "知道", "现在", "以后", "之前", "の", "は", "を", "に"]
    /// 话里说的是什么事，连同别的语言的说法。日期、邮箱的名字和“帮我查一下”这些不算
    func topics(_ text: String) -> [String] {
        let keep = NSMutableString(string: Self.swap(Self.where2, Self.swap(Self.where1, plain(text)) { _ in " " }) { _ in " " })
        for h in finder.find(in: keep as String, reference: now).reversed() { keep.replaceCharacters(in: h.range, with: " ") }
        var out: [String] = [], s = Self.swap(Self.re("\\s+"), (keep as String).lowercased()) { _ in " " }
        for g in Self.alike { // 常见的事先认出来
            guard let w = g.filter({ w in w.range(of: "^[a-z ]+$", options: .regularExpression) == nil ? s.contains(w) : s.range(of: "(?<![a-z])" + w + "s?(?![a-z])", options: .regularExpression) != nil }).max(by: { $0.count < $1.count }) else { continue }
            out.append(w); out += g.filter { $0 != w }; s = s.replacingOccurrences(of: w, with: " ")
        }
        s = Self.swap(Self.common, s) { _ in " " }
        var own: [String] = []
        for piece in s.components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: ".-_@0123456789")).inverted) {
            let x = piece.trimmingCharacters(in: CharacterSet(charactersIn: "的了吗呢吧啊呀和跟与在是有把将给从到我你.-_")); guard x.count >= 2, !Self.idle.contains(x) else { continue }
            if x.count <= 8 || x.range(of: "^[a-z0-9.@_-]+$", options: .regularExpression) != nil { own.append(x) }
            guard x.count > 3, x.range(of: "\\p{Han}", options: .regularExpression) != nil else { continue }
            let k = NLTokenizer(unit: .word); k.string = x
            own += k.tokens(for: x.startIndex..<x.endIndex).map { String(x[$0]) }.filter { $0.count >= 2 && $0 != x && !Self.idle.contains($0) }
        }
        return MailQuery(own + out).words // 自己说的词排在前面
    }
    /// 要找的那件事叫什么：你自己说的词，按说的顺序，例如“示例公司面试”。words 是找的时候用的
    func called(_ text: String, _ words: [String]) -> String {
        let s = text.lowercased() as NSString; var l: [(Int, String)] = []
        for w in words { let r = s.range(of: w.lowercased()); if r.location != NSNotFound, !l.contains(where: { $0.1.localizedCaseInsensitiveContains(w) }) { l.removeAll { w.localizedCaseInsensitiveContains($0.1) }; l.append((r.location, (text as NSString).substring(with: r))) } }
        let own = l.sorted { $0.0 < $1.0 }.prefix(3).map(\.1); guard !own.isEmpty else { return words.first ?? "" }
        return own.dropFirst().reduce(own[0]) { a, b in a + (a.last!.isASCII || b.first!.isASCII ? " " : "") + b }
    }
    /// 明说了要查邮件时，要找什么。said 是前一句话：“不是连上 Outlook 了吗”接着上一句找
    public func mailQuery(_ t: String, _ boxes: [String], said: String = "") -> MailQuery? {
        guard !boxes.isEmpty, t.count <= 80, !t.contains(where: \.isNewline), asksMail(t) else { return nil } // 贴进来的一大段里提到“邮件”的不算
        let own = topics(t), w = own.isEmpty ? topics(said) : own, box = Self.box(t, boxes) ?? (own.isEmpty ? Self.box(said, boxes) : nil)
        if w.isEmpty { return Self.has(Self.re("最近|最新|新(?:的)?邮件|今天|昨天|这周|本周|重要"), t) ? MailQuery([], box: box, days: 14) : nil }
        return MailQuery(w, box: box)
    }
    private static let put = re("帮我.{0,12}(?:加|记|安排|添|写)|提醒我|添加|新建|加一?[个条项](?!班)|记一?下|[加放写记存导][到进入上](?!班)|安排上|都加|\\b(?:add|put|save|schedule|remind)\\b|追加|入れて|登録して")
    /// 明确要加进日历。只是来查的，找到了也先问一声
    static func asksToAdd(_ t: String) -> Bool { has(put, t) }
}
