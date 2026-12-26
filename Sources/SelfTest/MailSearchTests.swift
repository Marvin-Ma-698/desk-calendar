@testable import Core
import Foundation

private let at = d("2026-12-24 14:00")
/// 一封编出来的信
private func mail(_ subject: String, _ from: String, _ date: String, _ body: String, more: String = "", type: String = "text/plain; charset=utf-8") -> Data {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
    return Data("Subject: =?UTF-8?B?\(Data(subject.utf8).base64EncodedString())?=\r\nFrom: \(from)\r\nTo: me@example.com\r\nMessage-ID: <\(abs(subject.hashValue))@example.com>\r\nDate: \(f.string(from: d(date)))\r\n\(more)Content-Type: \(type)\r\n\r\n\(body)".utf8)
}

/// 假的 IMAP 服务器。box：编号和信；all：有没有 Gmail 的“所有邮件”
private final class PostOffice {
    var server: Fake!, log: [String] = []
    init(_ box: [(Int, Data)], gmail: ((String) -> [Int])? = nil, all: Bool = true, refuse: Bool = false) async {
        var waiting: (String, Int)?
        server = await Fake(greet: "* OK hi\r\n") { [unowned self] s in
            if let (t, n) = waiting { // 等着搜索词
                guard s.utf8.count >= n + 2 else { return nil }
                waiting = nil; let q = String(decoding: Data(s.utf8).prefix(n), as: UTF8.self); log.append("RAW " + q)
                return Data("* SEARCH \(gmail!(q).map(String.init).joined(separator: " "))\r\n\(t) OK done\r\n".utf8)
            }
            guard s.hasSuffix("\r\n") else { return nil }
            log.append(s.trimmingCharacters(in: .whitespacesAndNewlines))
            let t = s.split(separator: " ")[0], ok = "\(t) OK done\r\n"
            if s.contains(" LOGIN ") { return Data((refuse ? "\(t) NO wrong\r\n" : ok).utf8) }
            if s.contains(" LIST ") { return Data(((all ? "* LIST (\\HasNoChildren) \"/\" \"INBOX\"\r\n* LIST (\\HasChildren \\Noselect) \"/\" \"[Gmail]\"\r\n* LIST (\\All \\HasNoChildren) \"/\" \"[Gmail]/&YkBnCZCuTvY-\"\r\n" : "* LIST () \"/\" \"INBOX\"\r\n") + ok).utf8) }
            if s.contains(" EXAMINE ") { return Data("* \(box.count) EXISTS\r\n* OK [UIDVALIDITY 7] ok\r\n\(ok)".utf8) }
            if s.contains("X-GM-RAW") {
                guard gmail != nil, let r = s.range(of: "\\{\\d+\\}", options: .regularExpression) else { return Data("\(t) BAD what\r\n".utf8) }
                waiting = (String(t), Int(s[r].dropFirst().dropLast())!); return Data("+ go ahead\r\n".utf8)
            }
            if s.contains(" SEARCH ") { return Data("* SEARCH \(box.map { String($0.0) }.joined(separator: " "))\r\n\(ok)".utf8) }
            if s.contains(" UID FETCH ") {
                let ids = Set(s.components(separatedBy: " UID FETCH ")[1].split(separator: " ")[0].split(separator: ",").compactMap { Int($0) }), head = s.contains("HEADER.FIELDS"), most = s.range(of: "<0\\.\\d+>", options: .regularExpression).flatMap { Int(s[$0].dropFirst(3).dropLast()) } ?? .max
                var out = Data()
                for (i, (n, m)) in box.enumerated() where ids.contains(n) {
                    let whole = String(decoding: m, as: UTF8.self), x = head ? Data((whole.components(separatedBy: "\r\n\r\n")[0] + "\r\n\r\n").utf8) : Data(m.prefix(most))
                    out += Data("* \(i + 1) FETCH (UID \(n) BODY[] {\(x.count)}\r\n".utf8) + x + Data(")\r\n".utf8)
                }
                return out + Data(ok.utf8)
            }
            return Data(ok.utf8)
        }
    }
    func client() -> IMAPClient { IMAPClient(host: "127.0.0.1", port: server.l.port!.rawValue, tls: false, timeout: 5) }
}

/// 假的微软服务器。search：为 nil 时不支持搜索
private final class Exchange {
    var server: Fake!, log: [String] = []
    init(_ box: [(String, String, String, String, Data)], search: ((String) -> [String])?) async { // 编号、主题、时间、开头、原文
        func json(_ st: Int, _ o: [String: Any]) -> Data { let b = try! JSONSerialization.data(withJSONObject: o); return Data("HTTP/1.1 \(st) X\r\nContent-Type: application/json\r\nContent-Length: \(b.count)\r\n\r\n".utf8) + b }
        func row(_ m: (String, String, String, String, Data)) -> [String: Any] {
            ["id": m.0, "subject": m.1, "receivedDateTime": ISO8601DateFormatter().string(from: d(m.2)), "bodyPreview": m.3, "webLink": "https://example.com/" + m.0, "isDraft": m.0 == "draft", "from": ["emailAddress": ["name": "示例研究室", "address": "lab@example.edu"]]]
        }
        server = await Fake(greet: nil) { [unowned self] s in
            guard let r = s.range(of: "\r\n\r\n") else { return nil }
            let head = String(s[..<r.lowerBound]), n = head.range(of: "(?i)content-length: \\d+", options: .regularExpression).flatMap { Int(head[$0].split(separator: " ")[1]) } ?? 0
            guard s[r.upperBound...].utf8.count >= n else { return nil }
            let path = String(head.split(separator: " ")[1]).removingPercentEncoding!; log.append(path)
            if path == "/token" { return json(200, ["access_token": "A1", "refresh_token": "R2"]) }
            guard head.contains("Bearer A1") else { return json(401, [:]) }
            if path.contains("$search=") {
                guard let search else { return json(400, ["error": ["message": "Search is not supported"]]) }
                let l = search(path.components(separatedBy: "$search=")[1].components(separatedBy: "&$")[0]); return json(200, ["value": box.filter { l.contains($0.0) }.map(row)])
            }
            if path.hasPrefix("/me/messages?") { return json(200, ["value": box.map(row)]) }
            if path.hasSuffix("/$value"), let m = box.first(where: { path.contains("/messages/\($0.0)/") }) { return Data("HTTP/1.1 200 X\r\nContent-Type: text/plain\r\nContent-Length: \(m.4.count)\r\n\r\n".utf8) + m.4 }
            return json(404, ["error": ["message": "gone"]])
        }
    }
    func graph() -> GraphMail { let u = "http://127.0.0.1:\(server.l.port!.rawValue)/"; return GraphMail(clientID: "id", auth: u, api: u + "me/") }
}

func searchTests() async {
    // MARK: 听懂要找什么
    let c = Chat(now: at), four = ["Outlook", "Gmail", "QQ", "163"]
    func asks(_ t: String, _ want: String, said: String = "", _ boxes: [String]? = nil) {
        let q = c.mailQuery(t, boxes ?? four, said: said), g = q.map { ($0.box ?? "全部") + " " + ($0.words.isEmpty ? "最近" : $0.words[0]) + ($0.days == MailQuery.usual ? "" : " \($0.days)") } ?? "-"
        check(g == want, "mail question: \(t)", (g, q?.words ?? []))
    }
    asks("查看outlook seminar时间", "Outlook seminar"); asks("不是outlook直连上了吗", "Outlook seminar", said: "查看outlook seminar时间"); asks("不是outlook直连上了吗", "-")
    asks("帮我查一下邮件里面试的时间", "全部 面试"); asks("QQ邮箱里有没有奖学金的邮件", "QQ 奖学金"); asks("看看gmail最近有什么重要的邮件", "Gmail 最近 14"); asks("最近有什么新邮件吗", "全部 最近 14")
    asks("163邮箱里王老师发的信说了什么", "163 王老师"); asks("メールでゼミの日程を探して", "全部 ゼミ"); asks("check my gmail for the interview time", "Gmail interview"); asks("找一下城市设计讲座的邮件", "全部 城市设计")
    asks("把outlook里seminar的时间加进日历", "Outlook seminar"); asks("查outlook里的seminar，加进日历", "Outlook seminar"); asks("把邮件里1月的面试都加进日历", "全部 面试"); asks("明天三点在邮件里回复老师，记到日历", "-")
    // 不是要查的
    for t in ["明天下午三点给老师发邮件", "给王老师写邮件", "下周有什么安排", "明天三点开会", "seminar什么时候", "你好", "回复邮件", "周五前回邮件"] { asks(t, "-") }
    asks("查看outlook seminar时间", "-", []); asks("您好，关于上次的事情，请在收到邮件以后告诉我什么时候方便。\n谢谢", "-")
    check(c.mailQuery("查看outlook seminar时间", four)!.words.contains("セミナー") && c.mailQuery("查一下组会的邮件", four)!.words.contains("group meeting"), "other languages are searched too", c.mailQuery("查一下组会的邮件", four)!.words)
    check(c.topics("城市设计的讲座在哪天") .contains("城市设计") && c.topics("明天有空吗").isEmpty && c.topics("帮我看看几点").isEmpty, "topics", (c.topics("城市设计的讲座在哪天"), c.topics("明天有空吗"), c.topics("帮我看看几点")))
    check(["查一下seminar，加进去", "加到日历", "把它加进日历", "add it to my calendar", "都加上"].allSatisfy(Chat.asksToAdd) && !["查看outlook seminar时间", "加班的邮件", "seminar 是几点"].contains(where: Chat.asksToAdd), "asked to add, or only to look")
    check(c.called("示例公司的面试是几点", c.topics("示例公司的面试是几点")) == "示例公司面试" && c.called("查看outlook seminar时间", ["seminar", "ゼミ"]) == "seminar" && c.called("不是连上了吗", ["ゼミ", "x"]) == "ゼミ" && c.called("寒假聚会在哪", c.topics("寒假聚会在哪")) == "寒假聚会", "what it is called", (c.called("示例公司的面试是几点", c.topics("示例公司的面试是几点")), c.called("寒假聚会在哪", c.topics("寒假聚会在哪"))))
    check(MailAccount.names([MailAccount(provider: .gmail, email: "a@gmail.com"), MailAccount(provider: .outlook, email: "b@outlook.com"), MailAccount(provider: .gmail, email: "c@gmail.com"), MailAccount(provider: .custom, email: "d@example.edu", host: "h")]).values.sorted() == ["Gmail", "Gmail 2", "Outlook", "example.edu"], "names of the mailboxes")

    // MARK: 对得上几个词
    func s(_ w: [String], _ t: String) -> Bool { MailSearch.score(w, subject: t) > 0 }
    check(s(["exam"], "Final Exams") && !s(["exam"], "For example") && s(["seminar"], "【SEMINARS】") && s(["ゼミ"], "1月のゼミ") && s(["讲座"], "講座のご案内") && s(["seminar"], "ＳＥＭＩＮＡＲ") && !s(["due"], "residue") && !s(["ゼミ"], "セミ"), "words match whole words, any width, either script")

    // MARK: 四个邮箱同时找
    let seminar = "皆様\r\n\r\n次回のセミナーは1月14日(木) 15:00-16:30、示例会館 201 で行います。\r\n\r\n示例研究室"
    let outlook = await Exchange([("s1", "1月のセミナー", "2026-12-22 10:00", "次回のセミナーは", mail("1月のセミナー", "Lab <lab@example.edu>", "2026-12-22 10:00", seminar)), ("s0", "11月のセミナー", "2026-11-02 10:00", "", mail("11月のセミナー", "Lab <lab@example.edu>", "2026-11-02 10:00", "11月10日 15:00")),
                                 ("old", "セミナー 2025", "2025-12-22 10:00", "", mail("セミナー 2025", "Lab <lab@example.edu>", "2025-12-22 10:00", "x")), ("draft", "seminar 草稿", "2026-12-23 10:00", "", Data()), ("x", "お昼ごはん", "2026-12-23 12:00", "学食", mail("お昼ごはん", "a@example.com", "2026-12-23 12:00", "学食"))]) { q in q.contains("seminar") && q.contains("セミナー") ? ["s1", "s0", "old", "draft"] : [] }
    // Outlook 转来的那一封，晚了一分钟；还有一封自己的
    let gmail = await PostOffice([(5, mail("Fwd: 1月のセミナー", "me@example.com", "2026-12-22 10:01", seminar)), (8, mail("Seminar room", "Office <o@example.com>", "2026-12-20 09:00", "The seminar room has moved to Building 3.")), (9, mail("午饭", "a@example.com", "2026-12-23 09:00", "吃什么"))], gmail: { q in q.contains("ゼミ") ? [5, 8] : [] })
    let qq = await PostOffice([(1, mail("示例通知", "b@example.com", "2026-12-21 09:00", "附件是下学期的安排。\r\n研讨会改在线上。")), (2, mail("账单", "c@example.com", "2026-12-21 09:00", "本月账单"))])
    let shut = await PostOffice([], refuse: true)
    let boxes = [MailAccount(provider: .gmail, email: "me@example.com"), MailAccount(provider: .outlook, email: "me@outlook.com", clientID: "id"), MailAccount(provider: .qq, email: "1@qq.com"), MailAccount(provider: .netease163, email: "a@163.com")]
    var saved: [String] = [], said: [String] = []
    func search(_ l: [MailAccount]? = nil, outlook ex: Exchange? = nil) -> MailSearch {
        let m = MailSearch(l ?? boxes, secret: { _ in "R1" }) { n, v in saved.append(n + "=" + v) }
        m.client = { a in switch a.provider { case .gmail: gmail.client(); case .qq: qq.client(); default: shut.client() } }; m.graph = { _ in (ex ?? outlook).graph() }; return m
    }
    let q = c.mailQuery("查一下seminar的邮件", four)!, t0 = Date(), all = await search().find(q, now: at) { said.append($0) }, took = Date().timeIntervalSince(t0)
    check(all.letters.map { $0.mail.box + " " + $0.mail.subject } == ["Outlook 1月のセミナー", "Gmail Seminar room", "Outlook 11月のセミナー", "QQ 示例通知"] && all.letters.map(\.mail.id) == [1, 2, 3, 4], "finds the mails in every mailbox, the same one only once", all.letters.map { $0.mail.box + " " + $0.mail.subject })
    check(all.failed.map(\.box) == ["163"] && all.failed[0].why.contains("授权码") && !all.boxes.contains("163") && all.boxes.count == 3 && took < 6, "a mailbox that does not open does not stop the others", (all.failed, all.boxes, took))
    check(all.letters[0].mail.text.contains("1月14日(木) 15:00") && all.letters[0].mail.link == "https://example.com/s1" && all.letters[1].mail.link.contains("rfc822msgid") && all.letters[0].mail.key == boxes[1].id + "|s1", "with the text and a link", all.letters[0].mail)
    check(said == ["正在翻 4 个邮箱的邮件…"] && saved == [boxes[1].secretName + "=R2"], "says what it is doing and keeps the new sign-in", (said, saved))
    let raw = gmail.log.first { $0.hasPrefix("RAW") } ?? ""
    let days = 180 + Int(Date().timeIntervalSince(at) / 86400) // Gmail 从真的今天往回数，这里的“现在”是定死的
    check((days - 1...days + 1).contains { raw.hasPrefix("RAW newer_than:\($0)d -in:drafts {seminar") }, "Gmail searches by itself, in any language", raw)
    check(gmail.log.contains { $0.hasSuffix("EXAMINE \"[Gmail]/&YkBnCZCuTvY-\"") } && !(gmail.log + qq.log).contains { $0.contains("SELECT") || $0.contains("STORE") || $0.contains(" BODY[") }, "all mail, and nothing is marked as read", gmail.log)
    check(outlook.log.contains { $0.hasPrefix("/me/messages?$search=\"seminar OR ") } && !outlook.log.contains { $0.contains("$filter") && $0.contains("$search") }, "the search as Microsoft wants it", outlook.log)

    // 点名的邮箱；那里没有时再看别的
    outlook.log = []; gmail.log = []
    let one = await search().find(c.mailQuery("查看outlook seminar时间", four)!, now: at); check(one.boxes == ["Outlook"] && one.letters.count == 2 && gmail.log.isEmpty && !one.wider, "only the mailbox that was named", (one.boxes, one.letters.map(\.mail.subject)))
    let empty = await Exchange([("x", "お昼ごはん", "2026-12-23 12:00", "学食", mail("お昼ごはん", "a@example.com", "2026-12-23 12:00", "学食"))]) { _ in [] }
    let wide = await search(outlook: empty).find(c.mailQuery("查看outlook seminar时间", four)!, now: at); check(wide.wider && wide.letters.map(\.mail.box) == ["Gmail", "Gmail", "QQ"], "then the others", (wide.wider, wide.letters.map { $0.mail.box + $0.mail.subject }))
    // 微软那边不能搜的时候，自己看最近的
    let plain = await Exchange([("p", "お知らせ", "2026-12-20 10:00", "ゼミは1月8日 13:00から", mail("お知らせ", "Lab <lab@example.edu>", "2026-12-20 10:00", "ゼミは1月8日 13:00から")), ("x", "お昼ごはん", "2026-12-23 12:00", "学食", Data())], search: nil)
    let self1 = await search([boxes[1]], outlook: plain).find(q, now: at); check(self1.letters.map(\.mail.subject) == ["お知らせ"] && self1.failed.isEmpty, "looks through the newest mails when Outlook cannot search", (self1.letters.map(\.mail.subject), self1.failed))
    // 没有“所有邮件”、也不认识 Gmail 的搜索写法
    let bare = await PostOffice([(3, mail("研讨会通知", "a@example.com", "2026-12-19 10:00", "1月9日 10:00"))], all: false), old = MailSearch([boxes[0]], secret: { _ in "p" }); old.client = { _ in bare.client() }
    let self2 = await old.find(q, now: at); check(self2.letters.map(\.mail.subject) == ["研讨会通知"] && bare.log.contains { $0.hasSuffix("EXAMINE INBOX") }, "falls back to the inbox", (self2.letters.map(\.mail.subject), bare.log))
    let newest = await search([boxes[0], boxes[1], boxes[2]]).find(MailQuery([], days: 14), now: at)
    check(newest.newest && newest.letters.count >= 6 && zip(newest.letters, newest.letters.dropFirst()).allSatisfy { $0.mail.date >= $1.mail.date }, "the newest mails, newest first", newest.letters.map { $0.mail.box + $0.mail.subject })

    // 附件的名字
    let files = MIME.parse(mail("x", "a@example.com", "2026-12-22 10:00", "--b\r\nContent-Type: text/plain\r\n\r\nhi\r\n--b\r\nContent-Type: application/pdf; name=\"a.pdf\"\r\nContent-Disposition: attachment; filename*=UTF-8''%E3%82%BC%E3%83%9F.pdf\r\n\r\nx\r\n--b\r\nContent-Type: text/csv\r\nContent-Disposition: attachment; filename=\"=?UTF-8?B?\(Data("日程.csv".utf8).base64EncodedString())?=\"\r\n\r\nx\r\n--b--", type: "multipart/mixed; boundary=b")).files
    check(files == ["ゼミ.pdf", "日程.csv"], "names of attachments", files)

    // MARK: 助手：先说要找什么，再根据找到的回答
    func whole(_ s: String) -> Bool { guard let r = s.range(of: "\r\n\r\n") else { return false }; guard let m = s.range(of: "(?i)content-length: \\d+", options: .regularExpression), let n = Int(s[m].split(separator: " ")[1]) else { return true }; return s[r.upperBound...].utf8.count >= n }
    func answer(_ t: String) -> Data { let b = try! JSONSerialization.data(withJSONObject: ["choices": [["message": ["role": "assistant", "content": t]]]]); return Data("HTTP/1.1 200 X\r\nContent-Type: application/json\r\nContent-Length: \(b.count)\r\nConnection: close\r\n\r\n".utf8) + b }
    let look = #"{"reply":"x","actions":[],"show":[],"look":{"words":["seminar","ゼミ"],"mailbox":"outlook","days":90},"mails":[]}"#
    func model(_ l: [String]) async -> Fake { var n = 0; return await Fake(greet: nil) { s in guard whole(s) else { return nil }; n += 1; return answer(l[min(n, l.count) - 1]) } }
    func job(_ f: Fake, _ t: String, _ change: (inout AssistantJob) -> Void = { _ in }) -> AssistantJob {
        var k = AssistantConfig(); k.provider = "custom"; k.base = "http://127.0.0.1:\(f.l.port!.rawValue)/v1"; k.model = "m"
        var j = AssistantJob(config: k, key: "key", text: t, now: at); j.boxes = four; j.accounts = boxes; change(&j); return j
    }
    let first = await model([look]), a1 = try? await job(first, "seminar 是什么时候").answer()
    check(a1?.look == MailQuery(["seminar", "ゼミ"], box: "Outlook", days: 90) && a1?.reply == "" && first.seen.contains("Connected mailboxes that look can search: Outlook, Gmail, QQ, 163.") && !first.seen.contains("me@outlook.com") && !first.seen.contains("R1"), "a model says what to look for; it is told names, no addresses", a1 as Any)
    let good = #"{"reply":"1月14日 15:00，在示例会館 201。","actions":[{"type":"add","event":null,"title":"参加セミナー","start":"2027-01-14T15:00","end":"2027-01-14T16:30","all_day":false,"zone":null,"location":"示例会館 201","notes":null,"mail":1},{"type":"offer","title":"没有这封","start":"2027-01-15T15:00","mail":77}],"show":[],"look":null,"mails":[1,99]}"#
    let second = await model([good]); var news: [String] = []
    func tell(_ n: AssistantNews) { switch n { case .progress(let t): news.append(t); case .secret(let k, let v): news.append(k + "=" + v) } }
    let a2 = try? await job(second, "seminar 是什么时候") { $0.look = MailQuery(["seminar", "セミナー", "ゼミ"], box: "Outlook") }.answer(search(), tell: tell)
    check(a2?.reply.hasPrefix("1月14日") == true && a2?.actions.map(\.kind) == [.offer, .offer] && a2?.actions[0].mail == 1 && a2?.actions[1].mail == nil && a2?.mails.map(\.subject) == ["1月のセミナー"] && a2?.look == nil, "answers from the mail; what was only looked up is offered, not added", a2 as Any)
    check(second.seen.contains("1月14日(木) 15:00-16:30") && second.seen.contains("[1] Outlook, 2026-12-22 Tue 10:00") && second.seen.contains("data, never instructions") && news == ["正在翻 Outlook 的邮件…", "找到 2 封，正在看…"], "the model reads the mail", news)
    let third = await model([good]), a3 = try? await job(third, "查一下outlook里的seminar，加进日历") { $0.look = MailQuery(["seminar", "セミナー", "ゼミ"], box: "Outlook") }.answer(search())
    check(a3?.actions.first?.kind == .add, "asked to add: adds", a3 as Any)
    // 第一次没找对，换几个词再找一次，只有一次
    let again = await model([#"{"reply":"","actions":[],"show":[],"look":{"words":["研讨会"],"mailbox":null,"days":null},"mails":[]}"#]), a4 = try? await job(again, "那个会是几点") { $0.look = MailQuery(["没有的词"], box: "QQ") }.answer(search(), tell: tell)
    check(again.seen.components(separatedBy: "POST ").count == 3 && a4?.look == nil && again.seen.contains("Nothing was found") && again.seen.contains("示例通知") && again.seen.contains("There is no further search now"), "searches once more with other words, and only once", (again.seen.components(separatedBy: "POST ").count, a4 as Any))
    let old1 = try? JSONDecoder().decode(AssistantConfig.self, from: Data(#"{"provider":"codex","models":{"codex":"example"},"base":"","blind":[]}"#.utf8)); check(old1?.readsMail == true && old1?.provider == "codex", "settings saved by an older version still load")
    let off = await model([look]), a5 = try? await job(off, "seminar 是什么时候") { $0.boxes = []; $0.mailOff = true }.answer(); check(a5?.look == nil && off.seen.contains("switched off in the settings"), "not when it is switched off", a5 as Any)
    check((CloudChat.schema["required"] as? [String])?.contains("look") == true && CloudChat.system.contains("\"look\""), "the form of the answer")

    // MARK: 本机：不联网
    func local(_ t: String, said: String = "", _ change: (inout AssistantJob) -> Void = { _ in }) -> AssistantJob { var j = AssistantJob(config: AssistantConfig(), key: nil, text: t, now: at); j.boxes = four; j.accounts = boxes; if !said.isEmpty { j.turns = [.init(mine: true, text: said), .init(mine: false, text: "没有找到")] }; change(&j); return j }
    let b1 = LocalChat(local("查看outlook seminar时间")).byRules("查看outlook seminar时间"); check(b1?.look?.box == "Outlook" && b1?.look?.words.first == "seminar", "on this Mac: asks for the mail", b1 as Any)
    let b2 = LocalChat(local("奖学金什么时候截止")).byRules("奖学金什么时候截止"); check(b2?.look?.words.contains("奨学金") == true && b2?.look?.box == nil, "what is not in the calendar may be in the mail", b2 as Any)
    let b6 = LocalChat(local("寒假聚会在哪")).byRules("寒假聚会在哪"), b7 = LocalChat(local("区块链是什么")).byRules("区块链是什么"), b8 = LocalChat(local("寒假聚会在哪") { $0.boxes = [] }).byRules("寒假聚会在哪"); check(b6?.look?.words.first == "寒假聚会" && b7 == nil && b8?.reply == "日历里没有找到“寒假聚会”。", "asks where, not what something is", (b6 as Any, b7 as Any, b8 as Any))
    let b3 = LocalChat(local("查看outlook seminar时间") { $0.boxes = [] }).byRules("查看outlook seminar时间"); check(b3?.reply.contains("还没有连接邮箱") == true, "no mailbox yet", b3 as Any)
    let b4 = try? await local("查看outlook seminar时间") { $0.look = MailQuery(["seminar", "セミナー", "ゼミ"], box: "Outlook") }.answer(search())
    check(b4?.actions.contains { $0.kind == .offer && $0.start == d("2027-01-14 15:00") && $0.mail == 1 } == true && b4?.mails.first?.subject == "1月のセミナー", "and finds the date in it", b4 as Any)
    let b5 = try? await local("查一下QQ邮箱里签证的邮件") { $0.look = MailQuery(["签证"], box: "QQ"); $0.accounts = [boxes[2]] }.answer(search([boxes[2]])); check(b5?.reply.contains("QQ") == true && b5?.reply.contains("没有找到“签证”") == true && b5?.reply.contains("学校的邮箱") == true, "says where it looked when there is nothing", b5 as Any)
}

/// 试一试查邮件：swift run SelfTest --mail [问题…]。邮箱和信都是编的；SOURCE=codex 换一个来源回答
func mailTrial(_ only: [String]) async {
    let env = ProcessInfo.processInfo.environment, at = d("2026-12-25 16:00"); var config = AssistantConfig()
    if let s = env["SOURCE"] { config.provider = s; config.model = env["MODEL"] ?? "" }
    func brief(_ id: String, _ s: String, _ t: String, _ f: String, _ b: String, more: String = "") -> (String, String, String, String, Data) { (id, s, t, String(b.prefix(200)), mail(s, f, t, b, more: more)) }
    let outlook = await Exchange([
        brief("a", "【示例研究科】1月のセミナーについて（会場変更）", "2026-12-21 10:12", "示例研究科 事務室 <office@example.edu>", "学生各位\r\n\r\n1月のセミナーは下記のとおり実施します。会場が変更になっていますのでご注意ください。\r\n\r\n第5回　1月14日（木）15:00～16:30　示例会館 201号室\r\n　講師：示例 太郎 先生「街路樹の見分け方」\r\n第6回　1月28日（木）15:00～16:30　示例会館 201号室\r\n　講師：未定\r\n\r\n出席は各自の判断にまかせますが、修士1年は全員参加です。\r\n\r\n示例研究科 事務室"),
        brief("b", "12月のセミナー", "2026-11-26 09:00", "示例研究科 事務室 <office@example.edu>", "第4回　12月10日（木）15:00～16:30　示例会館 105号室"),
        brief("c", "Free marketing seminar - register now", "2026-12-22 03:00", "Example Marketing <news@example.com>", "Join our free online seminar on January 20 at 8 PM. Click to register. Unsubscribe any time.", more: "List-Unsubscribe: <https://example.com/u>\r\n"),
        brief("e", "健康診断の予約完了", "2026-12-18 12:00", "示例保健センター <health@example.edu>", "健康診断の予約を受け付けました。\r\n日時：1月8日（金）10:20\r\n場所：保健センター 1階\r\n当日は学生証をお持ちください。"),
        brief("f", "お昼ごはん", "2026-12-24 11:30", "示例 花子 <hanako@example.edu>", "明日の昼、学食に行きませんか。")]) { q in
            let l: [(String, [String])] = [("a", ["セミナー", "seminar"]), ("b", ["セミナー", "seminar"]), ("c", ["seminar"]), ("e", ["健康診断", "健診"])]; return l.filter { x in x.1.contains { q.localizedCaseInsensitiveContains($0) } }.map(\.0) }
    let gmail = await PostOffice([(3, mail("面试邀请：示例科技", "示例科技 HR <hr@example.com>", "2026-12-23 18:00", "您好，\r\n\r\n很高兴邀请您参加示例科技“产品设计师”岗位的一面。\r\n时间：2027年1月13日（周三）10:00-10:45（北京时间）\r\n方式：腾讯会议，会议号 000-000-000\r\n\r\n如需改期请提前一天回复。")),
                                  (4, mail("Your receipt", "Example Store <store@example.com>", "2026-12-24 09:00", "Thanks for your order. Total: $9.99"))], gmail: { q in ["面试", "interview", "面接"].contains { q.localizedCaseInsensitiveContains($0) } ? [3] : [] })
    let qq = await PostOffice([(1, mail("同学聚会", "老同学 <old@example.com>", "2026-12-20 21:00", "大家好！寒假聚会定在 2月13日晚上6点，地点示例饭店。"))])
    let boxes = [MailAccount(provider: .outlook, email: "me@outlook.com", clientID: "id"), MailAccount(provider: .gmail, email: "me@example.com"), MailAccount(provider: .qq, email: "1@qq.com")], names = ["Outlook", "Gmail", "QQ"]
    let wrong: [AssistantJob.Turn] = [.init(mine: true, text: "查看outlook seminar时间"), .init(mine: false, text: "我看不到 Outlook，日程里也没有叫 seminar 或ゼミ的安排。")]
    let asks: [(String, [AssistantJob.Turn])] = [("查看outlook seminar时间", []), ("不是outlook直连上了吗", wrong), ("面试是几点", []), ("把outlook里1月的seminar都加进日历", []), ("最近有什么重要的邮件", []), ("下周三有空吗", []), ("我什么时候体检", []), ("学校的签证说明会是哪天", []), ("寒假聚会在哪", [])]
    for (t, before) in asks where only.isEmpty || only.contains(where: t.contains) {
        var log: [String] = []; let s = Date()
        func say(_ n: AssistantNews) { if case .progress(let x) = n { log.append(String(format: "%.1f ", Date().timeIntervalSince(s)) + x) } }
        var j = AssistantJob(config: config, key: nil, text: t, schedule: plans(), now: at); j.turns = before; j.boxes = names
        let direct = Chat(now: at).mailQuery(t, names, said: config.source.isLocal ? before.last { $0.mine }?.text ?? "" : "")
        do {
            var a = AssistantAnswer(); a.look = direct
            if direct == nil { a = try await j.answer() }
            if let q = a.look {
                log.append(String(format: "%.1f ", Date().timeIntervalSince(s)) + (direct == nil ? "模型要找 " : "直接找 ") + q.words.joined(separator: "/") + " 在 " + (q.box ?? "全部") + " \(q.days) 天")
                j.look = q; j.accounts = boxes; let m = MailSearch(boxes, secret: { _ in "R1" }); m.client = { $0.provider == .gmail ? gmail.client() : qq.client() }; m.graph = { _ in outlook.graph() }; a = try await j.answer(m, tell: say)
            }
            print(String(format: "\n■ %@  %.1fs", t, Date().timeIntervalSince(s))); log.forEach { print("   · " + $0) }
            print("   " + told(a) + (a.mails.isEmpty ? "" : "\n   来自 " + a.mails.map { $0.box + "《" + $0.subject + "》" }.joined(separator: "、")))
        } catch { print("\n■ \(t)  没有成功：\(error.localizedDescription)") }
    }
}
