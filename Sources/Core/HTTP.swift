import Foundation

enum HTTP {
    private static func session(_ timeout: TimeInterval) -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = timeout
        return URLSession(configuration: c)
    }
    static let normal = session(60)
    /// Claude 会等全部生成完才返回，需要更长的等待时间
    static let slow = session(600)
    /// 助手用：不跟着跳转，免得把 API key 带到别的服务器
    static let strict: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 240; return URLSession(configuration: c, delegate: Stay(), delegateQueue: nil) }()
    private final class Stay: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler f: @escaping (URLRequest?) -> Void) { f(nil) }
    }
    static func send(_ r: URLRequest, on session: URLSession = normal) async throws -> (Int, [String: Any], HTTPURLResponse) {
        let (d, resp) = try await session.data(for: r)
        let h = resp as! HTTPURLResponse
        return (h.statusCode, (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] ?? [:], h)
    }
    static func form(_ url: String, _ p: [String: String]) -> URLRequest {
        var r = URLRequest(url: URL(string: url)!); r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var ok = CharacterSet.alphanumerics; ok.insert(charactersIn: "-._~")
        r.httpBody = Data(p.map { "\($0)=\($1.addingPercentEncoding(withAllowedCharacters: ok)!)" }.joined(separator: "&").utf8)
        return r
    }
}

/// Outlook / 微软账号：官方设备代码登录，只申请读取邮件的权限（Mail.Read），加上邮箱地址，用来确认登录的是不是用户填的那个账号。
public struct GraphMail {
    static let scope = "openid email offline_access https://graph.microsoft.com/Mail.Read"
    let clientID: String
    /// 自测时换成本机的假服务器
    let auth: String, api: String
    public init(clientID: String, auth: String = "https://login.microsoftonline.com/common/oauth2/v2.0/", api: String = "https://graph.microsoft.com/v1.0/me/") {
        self.clientID = clientID; self.auth = auth; self.api = api
    }

    // MARK: 登录

    /// 完整的登录：先给出代码和网址，等用户在网页上输入代码、登录并同意，确认登录的就是这个邮箱，再真的读一次收件箱。
    /// 返回要保存的登录凭证，以及收件箱里最近这些天有几封
    public func signIn(_ address: String, days: Int, show: @MainActor (_ code: String, _ url: String) -> Void) async throws -> (token: String, count: Int) {
        let dc = try await begin()
        await show(dc.userCode, dc.url)
        let r = try await finish(dc)
        if let who = r.email, who.lowercased() != address.lowercased() { throw AppError(L("网页上登录的是 \(who)，和填的地址不一样。要连接的就是它的话，把地址改成它；不是的话，换个账号再登录一次。")) }
        let (access, fresh) = try await refresh(r.token), all = try await inbox(access, since: Date().addingTimeInterval(-Double(days) * 86400))
        if let m = all.first { _ = try await message(m.id, access) }
        return (fresh, all.count)
    }

    struct DeviceCode { var userCode: String, url: String, code: String, interval: Double, expires: Date }

    private func fail(_ j: [String: Any]) -> AppError {
        // 说明后面跟着一长串追踪编号，不给用户看
        let why = (j["error_description"] as? String ?? "").replacingOccurrences(of: "(?s)\\s*Trace ID:.*", with: "", options: .regularExpression), code = j["error"] as? String ?? ""
        let number = why.range(of: "AADSTS\\d+", options: .regularExpression).map { String(why[$0]) } ?? ""
        switch (code, number) {
        case (_, "AADSTS7000218"), (_, "AADSTS70002"): return AppError(L("这个微软应用没有打开“允许公共客户端流”，请在 Azure 的“身份验证”里打开"))
        case (_, "AADSTS50059"), (_, "AADSTS700016"): return AppError(L("微软找不到这个应用 ID，请检查有没有填错"))
        case ("invalid_grant", _): return AppError(L("微软登录已经失效，请重新连接"))
        case ("authorization_declined", _), ("access_denied", _): return AppError(L("网页上选了拒绝，没有连接"))
        case ("expired_token", _): return AppError(L("登录代码过期了，请再点一次“连接”"))
        default: let x = why.isEmpty ? (code.isEmpty ? L("没有收到有效的回答") : code) : why; return AppError(L("微软登录失败：\(x)"))
        }
    }
    private func begin() async throws -> DeviceCode {
        let (_, j, _) = try await HTTP.send(HTTP.form(auth + "devicecode", ["client_id": clientID, "scope": Self.scope]))
        guard let c = j["device_code"] as? String, let u = j["user_code"] as? String, let v = j["verification_uri"] as? String else { throw fail(j) }
        return DeviceCode(userCode: u, url: v, code: c, interval: j["interval"] as? Double ?? 5, expires: Date().addingTimeInterval(j["expires_in"] as? Double ?? 900))
    }
    /// 等用户在网页上登录完成，返回 refresh token，以及登录的是哪个邮箱（微软不一定会说）
    private func finish(_ dc: DeviceCode) async throws -> (token: String, email: String?) {
        var wait = dc.interval
        while Date() < dc.expires {
            try await Task.sleep(nanoseconds: UInt64(wait * 1e9))
            let (_, j, _) = try await HTTP.send(HTTP.form(auth + "token", ["grant_type": "urn:ietf:params:oauth:grant-type:device_code", "client_id": clientID, "device_code": dc.code]))
            if let t = j["refresh_token"] as? String { return (t, (j["id_token"] as? String).flatMap(Self.email)) }
            switch j["error"] as? String {
            case "authorization_pending": continue
            case "slow_down": wait += 5
            default: throw fail(j)
            }
        }
        throw fail(["error": "expired_token"])
    }
    /// 身份凭证是三段用点隔开的 base64url，中间一段是内容。它直接从微软的服务器拿到，不用再验证签名
    private static func email(_ idToken: String) -> String? {
        let p = idToken.split(separator: "."); guard p.count == 3 else { return nil }
        var s = p[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while s.count % 4 != 0 { s += "=" }
        return Data(base64Encoded: s).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["email"] as? String
    }
    /// 返回 (access token, 新的 refresh token)
    func refresh(_ token: String) async throws -> (String, String) {
        let (_, j, _) = try await HTTP.send(HTTP.form(auth + "token", ["grant_type": "refresh_token", "client_id": clientID, "refresh_token": token, "scope": Self.scope]))
        guard let a = j["access_token"] as? String else { throw fail(j) }
        return (a, j["refresh_token"] as? String ?? token)
    }

    // MARK: 读取

    /// 收件箱里 since 之后的邮件，新的在前。只取编号和网页链接，不取内容
    func inbox(_ access: String, since: Date) async throws -> [(id: String, link: String)] {
        var c = URLComponents(string: api + "mailFolders/inbox/messages")!
        c.queryItems = [.init(name: "$filter", value: "receivedDateTime ge \(ISO8601DateFormatter().string(from: since))"), .init(name: "$orderby", value: "receivedDateTime desc"),
                        .init(name: "$top", value: "500"), .init(name: "$select", value: "id,webLink")]
        var next = c.url, out: [(id: String, link: String)] = []
        // 登录凭证只发给同一台服务器
        while let u = next, u.scheme == c.scheme, u.host == c.host, u.port == c.port, out.count < 5000 {
            let d = try await get(u, access) ?? Data()
            guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let page = j["value"] as? [[String: Any]] else { throw AppError(L("读取 Outlook 邮件失败：没有收到邮件列表")) }
            out += page.compactMap { m in (m["id"] as? String).map { ($0, m["webLink"] as? String ?? "") } }
            next = (j["@odata.nextLink"] as? String).flatMap(URL.init)
        }
        return out
    }
    // MARK: 替助手找信

    struct Brief { var id: String, subject: String, from: String, date: Date, preview: String, link: String }
    /// 全部邮件里有这些词的，新的在前。由微软的服务器来搜；有一个词对上就算
    func search(_ access: String, _ words: [String], most: Int = 40) async throws -> [Brief] {
        // 这些符号在它的搜索写法里有别的意思；几个词连在一起的要加引号
        let l = words.map { w in w.lowercased().components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".@-_")).inverted).filter { !$0.isEmpty }.joined(separator: " ") }.filter { !$0.isEmpty }
        guard !l.isEmpty else { return [] }
        func ask(_ q: String) async throws -> [Brief] { try await briefs(access, [.init(name: "$search", value: "\"" + q + "\""), .init(name: "$top", value: String(most))], most) }
        do { return try await ask(l.map { $0.contains(" ") ? "\\\"" + $0 + "\\\"" : $0 }.joined(separator: " OR ")) }
        catch { let one = l.filter { !$0.contains(" ") }; if one.isEmpty || one.count == l.count { throw error }; return try await ask(one.joined(separator: " OR ")) }
    }
    /// 最近的邮件：谁发的、主题、开头一小段
    func recent(_ access: String, since: Date, most: Int) async throws -> [Brief] {
        try await briefs(access, [.init(name: "$filter", value: "receivedDateTime ge \(ISO8601DateFormatter().string(from: since))"), .init(name: "$orderby", value: "receivedDateTime desc"), .init(name: "$top", value: String(most))], most)
    }
    private func briefs(_ access: String, _ q: [URLQueryItem], _ most: Int) async throws -> [Brief] {
        var c = URLComponents(string: api + "messages")!
        c.queryItems = q + [.init(name: "$select", value: "id,subject,from,receivedDateTime,bodyPreview,webLink,isDraft")]
        guard let u = c.url, let d = try await get(u, access), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let l = j["value"] as? [[String: Any]] else { throw AppError(L("读取 Outlook 邮件失败：没有收到邮件列表")) }
        let iso = ISO8601DateFormatter()
        return l.prefix(most).compactMap { m in
            guard let id = m["id"] as? String, m["isDraft"] as? Bool != true else { return nil }
            let f = (m["from"] as? [String: Any])?["emailAddress"] as? [String: Any], a = f?["address"] as? String ?? "", n = f?["name"] as? String ?? ""
            return Brief(id: id, subject: m["subject"] as? String ?? "", from: n.isEmpty || n == a ? a : "\(n) <\(a)>", date: (m["receivedDateTime"] as? String).flatMap(iso.date) ?? .distantPast, preview: m["bodyPreview"] as? String ?? "", link: m["webLink"] as? String ?? "")
        }
    }
    /// 一封邮件的原文，格式和 IMAP 读到的一样。只读开头 300 KB，不下载大附件。已经不在了返回 nil
    func message(_ id: String, _ access: String) async throws -> Data? {
        guard let i = id.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let u = URL(string: api + "messages/\(i)/$value") else { return nil }
        return try await get(u, access, limit: 300_000)
    }
    private func get(_ u: URL, _ access: String, limit: Int = .max) async throws -> Data? {
        var r = URLRequest(url: u); r.setValue("Bearer " + access, forHTTPHeaderField: "Authorization")
        for n in 0... {
            let (bytes, resp) = try await HTTP.normal.bytes(for: r), h = resp as! HTTPURLResponse
            defer { bytes.task.cancel() } // 读够了就不再往下传
            if [429, 503, 504].contains(h.statusCode), n < 3 { // 太忙：微软会说要等几秒
                try await Task.sleep(nanoseconds: UInt64(min(60, h.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 5) * 1e9)); continue
            }
            var d = Data()
            for try await b in bytes { d.append(b); if d.count >= limit { break } }
            switch h.statusCode {
            case 200: return d
            case 404: return nil
            default:
                let e = ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any])?["error"] as? [String: Any]
                let why = h.statusCode == 403 ? L("没有读取邮件的权限") : (e?["message"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? L("错误 \(h.statusCode)")
                throw AppError(L("读取 Outlook 邮件失败：\(why)"))
            }
        }
        return nil
    }
}
