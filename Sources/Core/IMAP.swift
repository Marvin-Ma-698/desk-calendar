import Foundation
import Network

/// 最小的只读 IMAP 客户端：用 EXAMINE 打开收件箱、用 BODY.PEEK 读取，不会改变已读状态。
public final class IMAPClient {
    /// 连接状态会变化多次，只回应第一次。只在 imap 队列上访问。
    private final class Once: @unchecked Sendable { var done = false }
    private let conn: NWConnection
    private var buf = Data()
    private var tag = 0
    private let timeout: TimeInterval

    public init(host: String, port: UInt16 = 993, tls: Bool = true, timeout: TimeInterval = 30) {
        conn = NWConnection(host: .init(host), port: .init(rawValue: port)!, using: tls ? .tls : .tcp)
        self.timeout = timeout
    }
    deinit { conn.cancel() }
    public func close() { conn.cancel() }

    private func timed<T>(_ op: () async throws -> T) async throws -> T {
        let c = conn
        let timer = Task { [timeout] in
            try await Task.sleep(nanoseconds: UInt64(timeout * 1e9)); c.cancel()
        }
        defer { timer.cancel() }
        do { return try await op() } catch let e as AppError { throw e } catch { throw AppError(L("连接邮箱服务器失败或超时")) }
    }

    public func connect() async throws {
        try await timed {
            try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
                let once = Once()
                conn.stateUpdateHandler = { st in
                    guard !once.done else { return }
                    switch st {
                    case .ready: once.done = true; k.resume()
                    case .failed(let e), .waiting(let e): once.done = true; k.resume(throwing: e)
                    case .cancelled: once.done = true; k.resume(throwing: AppError(L("连接邮箱服务器超时")))
                    default: break
                    }
                }
                conn.start(queue: DispatchQueue(label: "imap"))
            }
            _ = try await line()
        }
    }

    private func more() async throws {
        let d: Data = try await withCheckedThrowingContinuation { k in
            conn.receive(minimumIncompleteLength: 1, maximumLength: 1 << 16) { d, _, _, e in
                if let d, !d.isEmpty { k.resume(returning: d) } else { k.resume(throwing: e ?? AppError(L("邮箱服务器断开了连接"))) }
            }
        }
        buf.append(d)
    }

    private func line() async throws -> Data {
        var from = 0
        while true {
            if let r = buf.range(of: Data([13, 10]), in: buf.index(buf.startIndex, offsetBy: from)..<buf.endIndex) {
                let l = Data(buf[buf.startIndex..<r.lowerBound]); buf = Data(buf[r.upperBound...]); return l
            }
            from = max(0, buf.count - 1)
            try await more()
        }
    }
    private func bytes(_ n: Int) async throws -> Data {
        while buf.count < n { try await more() }
        let d = Data(buf.prefix(n)); buf = Data(buf.dropFirst(n)); return d
    }

    public struct Reply { var text: String; var literals: [Data] }

    @discardableResult
    private func cmd(_ c: String, literal: Data? = nil, failure: String) async throws -> [Reply] {
        tag += 1
        let t = "a\(tag)"
        func put(_ d: Data) async throws {
            try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
                conn.send(content: d, completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } })
            }
        }
        return try await timed {
            // 不是英文的字：先报有多长，等对方说可以，再送过去
            try await put(Data((t + " " + c + (literal.map { " {\($0.count)}" } ?? "") + "\r\n").utf8))
            var out: [Reply] = [], rest = literal
            while true {
                var r = Reply(text: "", literals: [])
                while true {
                    let l = String(decoding: try await line(), as: UTF8.self)
                    r.text += l
                    guard let m = l.range(of: "\\{\\d+\\}$", options: .regularExpression), let n = Int(l[m].dropFirst().dropLast()) else { break }
                    guard n < 50_000_000 else { throw AppError(L("邮箱服务器返回的数据过大")) }
                    r.literals.append(try await bytes(n))
                }
                if r.text.hasPrefix("+"), let d = rest { rest = nil; try await put(d + Data("\r\n".utf8)); continue }
                if r.text.hasPrefix(t + " ") {
                    let rest = r.text.dropFirst(t.count + 1)
                    guard rest.uppercased().hasPrefix("OK") else { throw AppError(L("\(failure)：\(rest)")) }
                    return out
                }
                out.append(r)
            }
        }
    }

    private func quote(_ s: String) throws -> String {
        guard !s.contains(where: { $0.isNewline || $0 == "\0" }) else { throw AppError(L("账号或密码里有不允许的字符")) }
        return "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    public func login(user: String, password: String) async throws {
        try await cmd("LOGIN \(quote(user)) \(quote(password))", failure: L("登录失败，请检查授权码"))
        // 163/126 要求客户端先表明名称，否则拒绝打开收件箱
        _ = try? await cmd("ID (\"name\" \"DeskCalendar\" \"version\" \"1.0\" \"vendor\" \"DeskCalendar\")", failure: "ID")
    }

    /// 只读打开收件箱，返回 UIDVALIDITY
    public func openInbox() async throws -> String {
        let r = try await cmd("EXAMINE INBOX", failure: L("无法打开收件箱"))
        for l in r { if let m = l.text.range(of: "UIDVALIDITY \\d+", options: .regularExpression) { return String(l.text[m].dropFirst(12)) } }
        return "0"
    }

    public func search(since: Date) async throws -> [Int] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "d-MMM-yyyy"
        return Self.numbers(try await cmd("UID SEARCH SINCE \(f.string(from: since))", failure: L("搜索邮件失败")))
    }
    private static func numbers(_ r: [Reply]) -> [Int] {
        r.filter { $0.text.uppercased().hasPrefix("* SEARCH") }.flatMap { $0.text.split(separator: " ").compactMap { Int($0) } }.sorted(by: >)
    }

    // MARK: 替助手找信

    /// Gmail 的“所有邮件”，归档过的也在里面。用只读方式打开；没有的话打开收件箱
    func openAll() async throws {
        let l = (try? await cmd("LIST \"\" \"*\"", failure: "")) ?? []
        for r in l { // * LIST (\HasNoChildren \All) "/" "[Gmail]/All Mail"
            guard let m = r.text.range(of: "^\\* LIST \\([^)]*\\\\All\\b[^)]*\\) (?:\"[^\"]*\"|NIL) ", options: [.regularExpression, .caseInsensitive]) else { continue }
            let name = String(r.text[m.upperBound...]); if !name.hasSuffix("}"), (try? await cmd("EXAMINE " + name, failure: "")) != nil { return }
        }
        _ = try await openInbox()
    }
    /// 照 Gmail 网页上搜索框的写法找，由 Gmail 自己来搜
    func gmail(_ q: String) async throws -> [Int] {
        Self.numbers(try await cmd("UID SEARCH CHARSET UTF-8 X-GM-RAW", literal: Data(q.utf8), failure: L("搜索邮件失败")))
    }
    /// 一次取很多封里的同一部分，不改变已读状态。part 例如 BODY.PEEK[HEADER.FIELDS (SUBJECT FROM DATE)]
    func fetch(_ uids: [Int], _ part: String) async throws -> [Int: Data] {
        var out: [Int: Data] = [:]
        for i in stride(from: 0, to: uids.count, by: 100) {
            let l = uids[i..<min(i + 100, uids.count)]
            for r in try await cmd("UID FETCH \(l.map(String.init).joined(separator: ",")) (UID \(part))", failure: L("读取邮件失败")) {
                guard let m = r.text.range(of: "\\bUID \\d+", options: .regularExpression), let n = Int(r.text[m].dropFirst(4)), let d = r.literals.first else { continue }
                out[n] = d
            }
        }
        return out
    }

    /// 只取前 300 KB：正文在前面，大附件不下载
    public func fetch(uid: Int) async throws -> Data? {
        try await cmd("UID FETCH \(uid) (BODY.PEEK[]<0.300000>)", failure: L("读取邮件失败")).compactMap { $0.literals.first }.first
    }

    public func logout() async { _ = try? await cmd("LOGOUT", failure: ""); close() }
}
