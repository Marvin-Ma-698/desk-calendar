import Core
import Foundation

/// Outlook 直连：用本机的假微软服务器走一遍登录、列邮件和读邮件，不接触真实账号
func graphTests(_ check: @escaping (Bool, String, Any) -> Void) async {
    func f(_ s: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)! }
    func mail(_ subject: String, _ body: String, more: String = "", type: String = "text/plain; charset=utf-8", tail: String = "") -> Data {
        Data("Subject: =?UTF-8?B?\(Data(subject.utf8).base64EncodedString())?=\r\nFrom: x@example.com\r\nTo: me@outlook.com\r\nDate: Thu, 24 Dec 2026 09:00:00 +0900\r\n\(more)Content-Type: \(type)\r\n\r\n\(body)\(tail)".utf8)
    }
    let invite = "BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:线上面谈\r\nDTSTART:20261230T010000Z\r\nDTEND:20261230T020000Z\r\nEND:VEVENT\r\nEND:VCALENDAR"
    // 编号里带着网址中有特殊含义的字符；其中一封有很大的附件，还有一封列出来之后被删掉了
    let box: [(String, Data?)] = [("AQ/1+a==", mail("组会改期", "组会改到12月28日 14:00")), ("AQ-2", mail("年末大促", "12月28日 活动开始，全场8折", more: "List-Unsubscribe: <mailto:x@example.com>\r\n")), ("gone", nil),
                                  ("AQ_3", mail("面谈邀请", invite, type: "text/calendar; charset=utf-8")),
                                  ("big", mail("牙医预约", "--b\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n预约时间：12月29日 10:00\r\n--b\r\nContent-Type: application/pdf\r\nContent-Disposition: attachment\r\n\r\n", type: "multipart/mixed; boundary=b", tail: String(repeating: "QUJD", count: 1_500_000)))]
    var mode = "ok", polls = 0, busy = 2, asked: [String] = [], port: UInt16 = 0
    func reply(_ st: Int, _ d: Data, _ more: String = "") -> Data { Data("HTTP/1.1 \(st) X\r\nContent-Length: \(d.count)\r\n\(more)\r\n".utf8) + d }
    func json(_ st: Int, _ o: [String: Any]) -> Data { reply(st, try! JSONSerialization.data(withJSONObject: o), "Content-Type: application/json\r\n") }
    let who = Data(#"{"email":"Me@Outlook.com","n":"??>>"}"#.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    let srv = await Fake(greet: nil) { s in
        guard let r = s.range(of: "\r\n\r\n") else { return nil }
        let head = String(s[..<r.lowerBound]), body = String(s[r.upperBound...]).removingPercentEncoding!
        let n = head.range(of: "(?i)content-length: \\d+", options: .regularExpression).flatMap { Int(head[$0].split(separator: " ")[1]) } ?? 0
        guard s[r.upperBound...].utf8.count >= n else { return nil }
        let path = String(head.split(separator: " ")[1])
        asked.append(path)
        switch path {
        case "/auth/devicecode" where mode == "wrong id": return json(400, ["error": "invalid_request", "error_description": "AADSTS50059: No tenant-identifying information found. Trace ID: 1 Correlation ID: 2 Timestamp: 3"])
        case "/auth/devicecode" where mode == "other": return json(400, ["error": "invalid_request", "error_description": "AADSTS9: Something else. Trace ID: 1 Correlation ID: 2"])
        case "/auth/devicecode": return json(200, ["device_code": "D", "user_code": "ABCD1234", "verification_uri": "https://example.com/link", "interval": 0.02, "expires_in": mode == "slow" ? 0.05 : 900])
        case "/auth/token" where body.contains("device_code=D"):
            polls += 1
            if mode == "declined" { return json(400, ["error": "authorization_declined", "error_description": "x"]) }
            if mode == "private" { return json(401, ["error": "invalid_client", "error_description": "AADSTS7000218: The request body must contain the following parameter: 'client_assertion' or 'client_secret'.\r\nTrace ID: 1"]) }
            if mode == "slow" || polls < 3 { return json(400, ["error": "authorization_pending"]) }
            return json(200, ["access_token": "A0", "refresh_token": "R1", "id_token": "h.\(who).s"])
        case "/auth/token":
            if body.contains("refresh_token=old") { return json(400, ["error": "invalid_grant", "error_description": "AADSTS70000: x"]) }
            return json(200, ["access_token": "A1", "refresh_token": "R2"])
        case _ where !head.contains("Authorization: Bearer A1"): return json(401, ["error": ["message": "no token"]])
        case _ where path.hasPrefix("/me/mailFolders/inbox/messages?page=2"):
            return json(200, ["value": box[3...].map { ["id": $0.0] }, "@odata.nextLink": "http://localhost:\(port)/elsewhere"]) // 换了主机，不能把凭证发过去
        case _ where path.hasPrefix("/me/mailFolders/inbox/messages?"):
            if mode == "forbidden" { return json(403, ["error": ["message": "Access is denied."]]) }
            return json(200, ["value": box[..<3].map { ["id": $0.0, "webLink": "https://example.com/" + $0.0] }, "@odata.nextLink": "http://127.0.0.1:\(port)/me/mailFolders/inbox/messages?page=2"])
        case _ where path.hasPrefix("/me/messages/"):
            busy -= 1; if busy > 0 { return reply(429, Data(), "Retry-After: 0\r\n") }
            let id = path.dropFirst("/me/messages/".count).dropLast("/$value".count).removingPercentEncoding
            guard path.hasSuffix("/$value"), let m = box.first(where: { $0.0 == id })?.1 else { return json(404, ["error": ["message": "gone"]]) }
            return reply(200, m, "Content-Type: text/plain\r\n")
        default: return json(500, [:])
        }
    }
    port = srv.l.port!.rawValue
    let g = GraphMail(clientID: "id&1", auth: "http://127.0.0.1:\(port)/auth/", api: "http://127.0.0.1:\(port)/me/")

    // 登录
    func signIn(_ m: String, _ address: String = "me@outlook.com") async -> String {
        mode = m; polls = 0; var shown = ""
        do { let r = try await g.signIn(address, days: 30) { shown = $0 + " " + $1 }; return "\(shown) \(r.token) \(r.count) polls \(polls)" } catch { return error.localizedDescription }
    }
    let ok = await signIn("ok")
    check(ok == "ABCD1234 https://example.com/link R2 5 polls 3", "Outlook: signs in, waits for the user, then really reads the inbox", ok)
    check(srv.seen.contains("client_id=id%261") && srv.seen.contains("Mail.Read") && !srv.seen.contains("ReadWrite") && !srv.seen.contains("Mail.Send"), "Outlook: only asks to read", "")
    check(srv.seen.contains("select=id,webLink") && !asked.contains { $0.contains("elsewhere") }, "Outlook: lists ids only, and the token stays with one server", asked)
    for (m, a, want) in [("ok", "other@outlook.com", "登录的是 Me@Outlook.com"), ("declined", "me@outlook.com", "拒绝"), ("private", "me@outlook.com", "允许公共客户端流"), ("wrong id", "me@outlook.com", "找不到这个应用 ID"), ("other", "me@outlook.com", "Something else."), ("slow", "me@outlook.com", "过期"), ("forbidden", "me@outlook.com", "没有读取邮件的权限")] {
        let r = await signIn(m, a); check(r.contains(want) && !r.contains("Trace"), "Outlook sign-in: " + (a.hasPrefix("other") ? "another account" : m), r)
    }

    // 扫描
    mode = "ok"
    var cfg = ScanConfig(); cfg.scanFiles = false; cfg.forwards = [Forward(email: "ME@outlook.com", to: "me@gmail.com"), Forward(email: "b@outlook.com", to: "me@gmail.com")]
    let a = cfg.connect(MailAccount(provider: .outlook, email: "me@outlook.com", clientID: "id&1"))
    check(cfg.forwards?.map(\.id) == ["b@outlook.com"], "reading it directly replaces the forwarding", cfg.forwards as Any)
    var saved = "", events: [String] = []
    func scan(_ done: Set<String>, token: String = "R1", most: Int = 300) async -> ScanReport {
        events = []; asked = []; busy = 2
        let s = Scanner(config: cfg, processed: done, claude: nil, secret: { $0 == a.secretName ? token : nil }, saveSecret: { saved = $0 + "=" + $1 }, progress: { _ in },
                        onMail: { _, e in switch e { case .reading: break; case .done(let n): events.append("done \(n)"); case .failed(let m): events.append(m) } })
        s.graph = { _ in g }; s.most = most
        return await s.run(now: f("2026-12-24 12:00"))
    }
    let t0 = Date(), r = await scan([]), took = Date().timeIntervalSince(t0)
    check(events == ["done 5"] && r.mails == 4 && r.processed.count == 5 && r.problems.isEmpty && saved == a.secretName + "=R2", "Outlook scan: reads every new mail and keeps the new token", (events, r.mails, r.processed.count, saved))
    check(Set(r.found.map(\.title)) == ["组会改期", "线上面谈", "牙医预约"] && r.found.first { $0.title == "组会改期" }?.start == f("2026-12-28 14:00") && r.found.first { $0.title == "组会改期" }?.sourceLink == "https://example.com/AQ/1+a==",
          "Outlook scan: events, invitations, no advertising", r.found.map { ($0.title, $0.start, $0.sourceLink) })
    check(took < 5, "Outlook scan: does not wait for big attachments", took)
    let again = await scan(r.processed)
    check(events == ["done 5"] && again.mails == 0 && !asked.contains { $0.contains("$value") }, "Outlook scan: known mails are not fetched again, the count stays right", (events, asked))
    let some = await scan([], most: 2), more = await scan(some.processed, most: 2), last = await scan(some.processed.union(more.processed), most: 2)
    check([some.left, more.left, last.left] == [3, 1, nil] && some.processed.count == 2 && some.deferred == 3 && more.processed.count == 2 && last.processed.count == 1 && some.processed.union(more.processed).union(last.processed) == r.processed,
          "Outlook scan: a full mailbox is read in several rounds", [some.left, more.left, last.left])
    let lost = await scan([], token: "old")
    check(events == ["微软登录已经失效，请重新连接"] && lost.processed.isEmpty, "Outlook scan: says when to sign in again", events)
}
