import Foundation

/// 一项额度，像一格电池：还剩多少、什么时候恢复
public struct AIMeter: Codable, Equatable, Identifiable {
    /// Claude、Codex
    public var app: String
    /// 多长时间算一次，单位是分钟：300 是五小时，10080 是一周
    public var minutes: Int
    /// 只算某一个模型的额度时，那个模型的名字
    public var scope: String?
    /// 已经用掉百分之几
    public var used: Int
    public var resets: Date?
    /// 这个数字是什么时候的
    public var read: Date
    public init(app: String, minutes: Int, scope: String? = nil, used: Int, resets: Date?, read: Date) {
        self.app = app; self.minutes = minutes; self.scope = scope; self.used = used; self.resets = resets; self.read = read
    }
    public var id: String { "\(app) \(minutes) \(scope ?? "")" }
    /// 还剩百分之几。过了恢复时间就是满的
    public func left(_ now: Date) -> Int { resets.map { $0 <= now } == true ? 100 : max(0, min(100, 100 - used)) }
    /// 5 小时、每周、30 天
    public var span: String { minutes == 10080 ? L("每周") : minutes == 1440 ? L("每天") : minutes % 1440 == 0 ? L("\(minutes / 1440) 天") : minutes % 60 == 0 ? L("\(minutes / 60) 小时") : L("\(minutes) 分钟") }
    /// 写在圆环中间的
    public var short: String { minutes == 10080 ? L("周", en: "wk") : minutes == 1440 ? L("天", en: "day") : minutes % 1440 == 0 ? L("\(minutes / 1440)天", en: "\(minutes / 1440)d") : "\(max(1, minutes / 60))h" }
}

/// AI 编程工具的一个会话：在哪个文件夹、是不是在干活
public struct AISession: Equatable, Identifiable {
    /// 越靠前越需要留意
    public enum State: Int { case waiting, working, idle }
    public var id: String, app: String, folder: String
    /// 它在做的事。还没起名字的是 nil
    public var name: String?
    public var state: State
    /// 等你做什么
    public var reason: String?
    /// 从什么时候开始是现在这个状态
    public var since: Date?
    public var pid: Int32?
    /// 从哪里打开的：claude-vscode、cli……
    public var host: String
    public init(id: String, app: String, folder: String, name: String?, state: State, reason: String? = nil, since: Date?, pid: Int32? = nil, host: String = "") {
        self.id = id; self.app = app; self.folder = folder; self.name = name; self.state = state; self.reason = reason; self.since = since; self.pid = pid; self.host = host
    }
}

/// 一个工作区：同一个编辑器窗口、同一个文件夹里的会话合成一行
public struct AISpace: Equatable, Identifiable {
    public var folder: String
    /// 最需要留意的排在前面
    public var sessions: [AISession]
    /// 在哪个编辑器窗口里
    public var window: EditorWindow?
    public init(folder: String, sessions: [AISession], window: EditorWindow? = nil) { self.folder = folder; self.sessions = sessions; self.window = window }
    public var id: String { window?.target.path ?? folder }
    /// 编辑器窗口的标题里写的名字；不在编辑器里的，用文件夹的名字
    public var name: String { window?.name ?? (folder as NSString).lastPathComponent }
    public var top: AISession { sessions[0] }
    /// 有几个会话正在运行
    public var working: Int { sessions.filter { $0.state == .working }.count }

    public static func group(_ all: [AISession], _ windows: [EditorWindow] = []) -> [AISpace] {
        func first(_ a: AISession, _ b: AISession) -> Bool {
            (a.state.rawValue, a.name == nil ? 1 : 0, -(a.since ?? .distantPast).timeIntervalSince1970, a.id) < (b.state.rawValue, b.name == nil ? 1 : 0, -(b.since ?? .distantPast).timeIntervalSince1970, b.id)
        }
        let found = Dictionary(all.map { ($0.folder, Editors.find($0.folder, windows)) }) { a, _ in a }
        return Dictionary(grouping: all) { found[$0.folder]??.target.path ?? $0.folder }.values.map { l in
            let s = l.sorted(by: first); return AISpace(folder: s[0].folder, sessions: s, window: found[s[0].folder] ?? nil)
        }.sorted { first($0.top, $1.top) }
    }
}

/// AI 工具的额度和会话。只读它们自己留在这台电脑上的数字和状态，不读对话内容，也不碰登录凭证。
public enum AIUsage {
    static let home = FileManager.default.homeDirectoryForCurrentUser
    /// 出问题时能不能看，取决于文件在不在
    public static let claudeFile = home.appendingPathComponent(".claude.json"), claudeSessions = home.appendingPathComponent(".claude/sessions"), codexSessions = home.appendingPathComponent(".codex/sessions")

    // MARK: Claude 的额度

    /// Claude Code 每次查过额度，都会在自己的设置文件里留一份
    public static func cached(_ file: URL = claudeFile) -> [AIMeter] {
        guard let d = try? Data(contentsOf: file, options: .mappedIfSafe), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let c = o["cachedUsageUtilization"] as? [String: Any], let at = c["fetchedAtMs"] as? Double, let u = c["utilization"] as? [String: Any] else { return [] }
        return claude(u, Date(timeIntervalSince1970: at / 1000))
    }
    /// 本机那份和 /usage 的报告里，limits 的格式是一样的
    static func claude(_ u: [String: Any], _ read: Date) -> [AIMeter] {
        guard let l = u["limits"] as? [[String: Any]], !l.isEmpty else {
            return [("five_hour", 300), ("seven_day", 10080)].compactMap { k, n in
                guard let w = u[k] as? [String: Any], let p = w["utilization"] as? Double else { return nil }
                return AIMeter(app: "Claude", minutes: n, used: Int(p.rounded(.up)), resets: date(w["resets_at"]), read: read)
            }
        }
        return l.compactMap { r in
            guard let g = r["group"] as? String, let n = ["session": 300, "weekly": 10080][g], let p = r["percent"] as? Double else { return nil }
            let s = r["scope"] as? [String: Any], scope = ((s?["model"] ?? s?["surface"]) as? [String: Any])?["display_name"] as? String
            // 只算某个模型的，没用过就不占地方
            if (s != nil && (scope == nil || p == 0)) { return nil }
            return AIMeter(app: "Claude", minutes: n, scope: scope, used: Int(p.rounded(.up)), resets: date(r["resets_at"]), read: read)
        }
    }
    private static func date(_ v: Any?) -> Date? {
        guard let s = v as? String else { return nil }
        let f = ISO8601DateFormatter(); if let d = f.date(from: s) { return d }
        f.formatOptions.insert(.withFractionalSeconds); return f.date(from: s)
    }

    /// 装着的 Claude Code：命令行版，或者编辑器扩展里自带的
    public static var program: URL? {
        let fm = FileManager.default
        for p in [home.path + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude", home.path + "/.claude/local/claude"] where fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        for editor in [".vscode", ".cursor"] {
            let dir = home.appendingPathComponent(editor + "/extensions"), all = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix("anthropic.claude-code-") }
            for n in all.sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }) {
                let u = dir.appendingPathComponent(n + "/resources/native-binary/claude"); if fm.isExecutableFile(atPath: u.path) { return u }
            }
        }
        return nil
    }
    /// 让 Claude Code 自己执行 /usage：不发起对话，不花额度，登录凭证只有它自己用。
    /// 在 folder 里运行，不带用户的设置、插件和 MCP，也不留下会话记录
    public static func fetch(_ program: URL, in folder: URL, background: Bool, patience: Double = 45) async throws -> [AIMeter] {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let out = try await run(program, ["-p", "/usage", "--output-format", "stream-json", "--verbose", "--no-session-persistence", "--strict-mcp-config", "--setting-sources", "project"], in: folder, background: background, patience: patience)
        guard let m = report(out, Date()) else { throw AppError(L("Claude Code 没有给出额度")) }
        return m
    }
    /// 从 stream-json 的输出里找 usage_report。没有这一项返回 nil
    static func report(_ d: Data, _ now: Date) -> [AIMeter]? {
        for line in d.split(separator: 10) {
            guard let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let r = o["usage_report"] as? [String: Any], let u = r["rate_limits"] as? [String: Any] else { continue }
            return claude(u, now)
        }
        return nil
    }
    /// 运行一个程序，返回它输出的内容。环境变量只给必需的几个，免得带进别的登录方式
    static func run(_ program: URL, _ arguments: [String], in folder: URL, background: Bool, patience: Double, input: Data? = nil, errors: Bool = false) async throws -> Data {
        let p = Process(), o = Pipe(), e = ProcessInfo.processInfo.environment
        p.executableURL = program; p.arguments = arguments; p.currentDirectoryURL = folder; p.qualityOfService = background ? .background : .utility
        p.environment = ["HOME", "USER", "LOGNAME", "PATH", "TMPDIR", "LANG", "SHELL"].reduce(into: ["DISABLE_AUTOUPDATER": "1"]) { $0[$1] = e[$1] }
        let i = input.map { _ in Pipe() }
        if let i { p.standardInput = i } else { p.standardInput = FileHandle.nullDevice }
        p.standardOutput = o; if errors { p.standardError = o } else { p.standardError = FileHandle.nullDevice }
        try p.run(); Helpers.add(p)
        // 图片可能比管道装得下的多，放在另一个线程里慢慢写；对方提前退出时写不进去，不管它
        if let i, let input { Thread.detachNewThread { _ = fcntl(i.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1); try? i.fileHandleForWriting.write(contentsOf: input); try? i.fileHandleForWriting.close() } }
        let stop = DispatchWorkItem { p.terminate() }
        DispatchQueue.global().asyncAfter(deadline: .now() + patience, execute: stop); defer { stop.cancel() }
        return await withCheckedContinuation { c in
            Thread.detachNewThread { let d = (try? o.fileHandleForReading.readToEnd()) ?? Data(); p.waitUntilExit(); Helpers.done(p); c.resume(returning: d) }
        }
    }

    // MARK: Claude 的会话

    /// Claude Code 给每个开着的会话留一个小文件，写着文件夹、名字和状态。返回 nil：有文件，但是一份也看不懂
    public static func sessions(_ dir: URL = claudeSessions, alive: (Int32, Date) -> Bool = isRunning) -> [AISession]? {
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") } // 旁边的 .key 不读
        let all = files.compactMap { f in (try? Data(contentsOf: dir.appendingPathComponent(f))).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        return all.contains { $0["status"] is String } || files.isEmpty ? all.compactMap { session($0, alive) } : nil
    }
    /// 正式的命令 claude agents --json。每次要 0.1 秒、一百多 MB 内存，只在文件里读不出状态时才用
    public static func agents(_ program: URL, in folder: URL) async -> [AISession] {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let d = try? await run(program, ["agents", "--json"], in: folder, background: true, patience: 20), let l = (try? JSONSerialization.jsonObject(with: d)) as? [[String: Any]] else { return [] }
        return l.compactMap { session($0) { _, _ in true } }
    }
    static func session(_ o: [String: Any], _ alive: (Int32, Date) -> Bool) -> AISession? {
        guard let cwd = o["cwd"] as? String, let s = o["status"] as? String, let state = ["busy": AISession.State.working, "waiting": .waiting, "idle": .idle][s],
              ["interactive", "background"].contains(o["kind"] as? String ?? "interactive"), let pid = o["pid"] as? Int32, let at = o["startedAt"] as? Double, alive(pid, Date(timeIntervalSince1970: at / 1000)) else { return nil }
        let name = (o["name"] as? String).flatMap { n in o["nameSource"] as? String == "derived" || n.range(of: "^claude-[0-9a-f]{2,4}$", options: .regularExpression) != nil ? nil : n }
        // 从来没用过的，从打开时算起
        let since = (o["statusUpdatedAt"] as? Double ?? (state == .idle ? nil : at)).map { Date(timeIntervalSince1970: $0 / 1000) }
        return AISession(id: o["sessionId"] as? String ?? "\(pid)", app: "Claude", folder: cwd, name: name, state: state, reason: state == .waiting ? waiting(o["waitingFor"] as? String) : nil, since: since, pid: pid, host: o["entrypoint"] as? String ?? "")
    }
    private static func waiting(_ w: String?) -> String { ["permission prompt": L("等你批准"), "sandbox request": L("等你批准"), "input needed": L("等你回答")][w ?? ""] ?? L("等你处理") }

    /// 这个进程还在，而且就是当时那一个（编号会被重复使用）
    public static func isRunning(_ pid: Int32, _ started: Date) -> Bool {
        var i = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &i, &n, nil, 0) == 0, n > 0 else { return false }
        return abs(Double(i.kp_proc.p_starttime.tv_sec) - started.timeIntervalSince1970) < 300
    }

    // MARK: Codex

    /// Codex 把额度和进展写在会话记录的末尾。只看最近的几份，只取这几项数字
    public static func codex(_ root: URL = codexSessions, now: Date) -> (meters: [AIMeter], sessions: [AISession]) {
        let fm = FileManager.default
        func sub(_ u: URL) -> [URL] { ((try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []).filter { !$0.lastPathComponent.hasPrefix(".") }.sorted { $0.lastPathComponent > $1.lastPathComponent } }
        // 年/月/日 三层文件夹，从最近的一天往前看
        let days = sub(root).lazy.flatMap(sub).flatMap(sub).prefix(12)
        let files = days.flatMap(sub).filter { $0.pathExtension == "jsonl" }.map { ($0, (try? $0.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast) }.sorted { $0.1 > $1.1 }.prefix(8)
        var meters: [AIMeter] = [], sessions: [AISession] = []
        for (f, at) in files {
            let recent = now.timeIntervalSince(at) < 86400; guard meters.isEmpty || recent, let h = try? FileHandle(forReadingFrom: f) else { continue }
            defer { try? h.close() }
            let size = (try? h.seekToEnd()) ?? 0; try? h.seek(toOffset: size > 300_000 ? size - 300_000 : 0)
            var state: String?, cwd: String?, limits: (Date, [String: Any])?
            for line in ((try? h.readToEnd()) ?? Data()).split(separator: 10).reversed() {
                if state != nil && cwd != nil && limits != nil { break }
                guard let o = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any], let p = o["payload"] as? [String: Any] else { continue }
                if cwd == nil, ["turn_context", "session_meta"].contains(o["type"] as? String), let c = p["cwd"] as? String { cwd = c }
                guard o["type"] as? String == "event_msg", let k = p["type"] as? String else { continue }
                if state == nil, ["task_started", "task_complete", "turn_aborted"].contains(k) { state = k }
                if limits == nil, k == "token_count", let r = p["rate_limits"] as? [String: Any], ["primary", "secondary"].contains(where: { r[$0] is [String: Any] }) { limits = (date(o["timestamp"]) ?? at, r) }
            }
            if meters.isEmpty, let (read, r) = limits {
                meters = ["primary", "secondary"].compactMap { k in
                    guard let w = r[k] as? [String: Any], let p = w["used_percent"] as? Double, let n = w["window_minutes"] as? Int, n > 0 else { return nil }
                    let resets = (w["resets_at"] as? Double).map(Date.init(timeIntervalSince1970:)) ?? (w["resets_in_seconds"] as? Double).map(read.addingTimeInterval)
                    // 很久没用、周期也早就过了的，不再列出来
                    guard resets.map({ $0 > now }) == true || now.timeIntervalSince(read) < 86400 else { return nil }
                    return AIMeter(app: "Codex", minutes: n, used: Int(p.rounded(.up)), resets: resets, read: read)
                }
            }
            guard recent, let cwd else { continue }
            // 写着“开始了”却很久没有动静的，多半是中途关掉了
            let on = state == "task_started" && now.timeIntervalSince(at) < 900
            sessions.append(AISession(id: f.lastPathComponent, app: "Codex", folder: cwd, name: nil, state: on ? .working : .idle, since: on ? nil : at, host: "codex"))
        }
        return (meters, sessions)
    }
}
