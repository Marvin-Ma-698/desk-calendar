import Foundation

/// 用订阅的额度回答，不用 API key：替用户运行这台电脑上官方的命令行工具。
/// 登录在官方工具里完成，登录信息只有它自己用，这里不读。要多接几个工具，见 Extra
public struct Plan: Identifiable, Equatable {
    /// 存在设置里，不要改
    public let id: String
    /// 官方工具叫什么，用的是哪家的账号
    public let tool: String, account: String
    /// 说的话会发给哪家公司
    public let company: String
    /// 没装的话，去哪里装
    public let site: String
    /// 问它登录了没有、让它开始登录的命令。errors：它的回答写在 stderr 里
    let status: [String], login: String
    var errors = false
    /// 装在哪里；status 的回答是什么意思
    let find: () -> URL?, read: (Data) -> State
    /// 能选的模型，第一个是默认的
    public let models: () -> [(id: String, label: String)]
    /// 账号还能用哪些模型，要问过才知道
    var list: (() async throws -> [String])?
    /// 说的话、图片、模型、规则、回答的格式
    let ask: (String, [Data], String, String, [String: Any]) async throws -> String
    /// 写在设置里的一句说明
    public let remark: () -> String?

    static let chatgpt = Plan(id: "codex", tool: "Codex", account: "ChatGPT", company: "OpenAI", site: "https://chatgpt.com/download", status: ["login", "status"], login: "login", errors: true,
                              find: { Codex.program }, read: Codex.state, models: { [("default", L("默认（推荐）"))] }, list: { try await Codex.models() },
                              ask: { try await Codex.ask($0, $1, model: $2, system: $3, schema: $4) }, remark: { nil })
    public static let all = Extra.plans + [chatgpt]
    public static func == (a: Plan, b: Plan) -> Bool { a.id == b.id }
    public var program: URL? { find() }

    // MARK: 登录

    /// on：登录着，写的是哪种账号
    public enum State: Equatable, Sendable { case missing, out, on(String) }
    static var metered: State { .on(L("API key，按用量另外计费")) }
    /// 问官方工具有没有登录
    public func state() async -> State {
        guard let p = program else { return .missing }
        try? FileManager.default.createDirectory(at: Helpers.folder, withIntermediateDirectories: true)
        guard let d = try? await AIUsage.run(p, status, in: Helpers.folder, background: false, patience: 20, errors: errors) else { return .out }
        return read(d)
    }
    /// 写一个小文件，打开它就会在“终端”里开始官方工具自己的登录
    public func signIn(in folder: URL? = nil) throws -> URL {
        guard let p = program else { throw AppError(L("没有找到 \(tool)")) }
        let dir = folder ?? Helpers.folder, u = dir.appendingPathComponent(L("登录 \(account)") + ".command"), path = "'" + p.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("""
        #!/bin/zsh
        # DeskCalendar: opens the sign-in of \(tool). Only \(tool) keeps the sign-in
        clear
        \(path) \(login)
        echo; echo "\(L("登录好以后，关掉这个窗口，回到“桌面日程”就行。"))"

        """.utf8).write(to: u, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: u.path)
        return u
    }

    /// 没有回答的原因，说成人话
    func trouble(_ said: String) -> String {
        let t = said.trimmingCharacters(in: .whitespacesAndNewlines)
        func has(_ p: String) -> Bool { t.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        if has("usage limit|hit your .{0,20}limit|limit reached|out of .{0,12}usage|quota") { return L("\(account) 订阅的额度用完了。等它恢复，或者先换成“本机”。（\(t.prefix(160))）") }
        if t.isEmpty || has("log(ged)? ?in|logged out|unauthori[sz]ed|authenticat|\\b401\\b") { return L("\(tool) 还没有登录，或者登录过期了。在设置的“AI 助手”里点“登录”。") }
        return L("\(tool) 没有回答：\(t.prefix(300))")
    }
}

/// Codex 是 ChatGPT 账号能用的官方工具。装在 ChatGPT、编辑器插件里，或者自己装的都行
enum Codex {
    static var program: URL? {
        let fm = FileManager.default, home = AIUsage.home
        for p in [home.path + "/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex", "/Applications/Codex.app/Contents/Resources/codex"] where fm.isExecutableFile(atPath: p) { return URL(fileURLWithPath: p) }
        for editor in [".vscode", ".cursor"] {
            let dir = home.appendingPathComponent(editor + "/extensions"), all = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasPrefix("openai.chatgpt-") }
            for n in all.sorted(by: { $0.compare($1, options: .numeric) == .orderedDescending }) {
                for chip in ["macos-aarch64", "macos-x86_64"] { let u = dir.appendingPathComponent(n + "/bin/\(chip)/codex"); if fm.isExecutableFile(atPath: u.path) { return u } }
            }
        }
        return nil
    }
    /// 登录了没有、是哪种账号
    static func state(_ d: Data) -> Plan.State {
        let t = String(decoding: d, as: UTF8.self); return t.contains("Logged in using ChatGPT") ? .on(L("ChatGPT 账号")) : t.contains("Logged in using") ? Plan.metered : .out
    }
    /// 它本来会读文件、跑命令、开浏览器，这里只要它回答，能关的都关掉。must 里的关不掉就不用它
    static let must = ["shell_tool", "unified_exec"]
    static let off = must + ["code_mode_host", "apps", "plugins", "remote_plugin", "hooks", "memories", "browser_use", "browser_use_external", "in_app_browser", "computer_use", "image_generation", "goals", "sleep_tool", "tool_suggest",
                             "multi_agent", "multi_agent_v2", "skill_mcp_dependency_install", "workspace_dependencies"]
    static func arguments(_ model: String, schema: URL, pictures: [URL], off: [String]) -> [String] {
        var a = ["exec"]
        for p in pictures { a += ["-i", p.path] }
        a += ["--ephemeral", "--ignore-user-config", "--ignore-rules", "--skip-git-repo-check", "--sandbox", "read-only", "--web-search", "disabled"]
        a += ["--effort", "low", "--color", "never", "--json", "--output-schema", schema.path, "-c", "approval_policy=\"never\""]
        for f in off { a += ["-c", "features.\(f)=false"] }
        if model != "default", !model.isEmpty { a += ["-m", model] }
        return a + ["-"]
    }
    private static func objects(_ out: Data) -> [[String: Any]] { out.split(separator: 10).compactMap { (try? JSONSerialization.jsonObject(with: Data($0))) as? [String: Any] } }
    /// 这个版本不认识的开关
    static func unknown(_ out: Data) -> String? {
        let t = String(decoding: out, as: UTF8.self); guard let r = t.range(of: "unknown configuration field `features\\.[a-z0-9_]+`", options: .regularExpression) else { return nil }
        return t[r].split(separator: "`").last?.split(separator: ".").last.map(String.init)
    }
    /// 输出一行一件事，回答在最后一条 agent_message 里
    static func reply(_ out: Data) throws -> String {
        let all = objects(out)
        for o in all.reversed() where o["type"] as? String == "item.completed" {
            if let i = o["item"] as? [String: Any], i["type"] as? String == "agent_message", let t = i["text"] as? String, !t.isEmpty { return t }
        }
        var said: String?
        for o in all { // 最后一个错误
            if let m = (o["error"] as? [String: Any])?["message"] as? String { said = m } else if o["type"] as? String == "error", let m = o["message"] as? String { said = m }
        }
        let plain = String(decoding: out, as: UTF8.self).split(separator: "\n").last { !$0.hasPrefix("{") }
        throw AppError(Plan.chatgpt.trouble(said ?? plain.map(String.init) ?? ""))
    }
    /// 说的话从管道送进去，不写在命令行里。图片只能给它文件，写在临时文件夹里，答完就删
    static func ask(_ text: String, _ pictures: [Data], model: String, system: String, schema: [String: Any], with tool: URL? = nil) async throws -> String {
        guard let p = tool ?? program else { throw AppError(L("这台电脑上没有找到 Codex。装上 ChatGPT 或者 Codex，用你的 ChatGPT 账号登录一次就能用")) }
        try FileManager.default.createDirectory(at: Helpers.folder, withIntermediateDirectories: true)
        let dir = try Helpers.scratch(); defer { Helpers.drop(dir) }
        let rules = dir.appendingPathComponent("schema.json"); try JSONSerialization.data(withJSONObject: schema).write(to: rules)
        let shots = try pictures.enumerated().map { i, d in let u = dir.appendingPathComponent("\(i + 1).jpg"); try d.write(to: u); return u }
        var off = off
        while true {
            let out = try await AIUsage.run(p, arguments(model, schema: rules, pictures: shots, off: off), in: Helpers.folder, background: false, patience: 120, input: Data((system + "\nYou have no tools here. Do not try to run anything; just answer.\n\n" + text).utf8), errors: true)
            guard let x = unknown(out), off.contains(x) else { return try reply(out) }
            if must.contains(x) { throw AppError(L("还不认识这个版本的 Codex，先换别的来源")) }
            off.removeAll { $0 == x }
        }
    }
    /// 账号能用哪些模型
    static func models(with tool: URL? = nil) async throws -> [String] {
        guard let p = tool ?? program else { return [] }
        return list(try await AIUsage.run(p, ["debug", "models"], in: Helpers.folder, background: false, patience: 20))
    }
    static func list(_ d: Data) -> [String] {
        let o = try? JSONSerialization.jsonObject(with: d), l = (o as? [String: Any])?["models"] as? [[String: Any]] ?? o as? [[String: Any]] ?? []
        return l.filter { $0["visibility"] as? String == "list" }.compactMap { $0["slug"] as? String }
    }
}

/// 助手进程自己开的程序和临时文件。被叫停的时候一起收掉，不留在后台，也不留下图片
enum Helpers {
    /// 官方工具都在这个空文件夹里运行，和查额度时一样：AI 工作区里不会把它列出来
    static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DeskCalendar/usage") }
    private static let lock = NSLock()
    private static var running: [ObjectIdentifier: Process] = [:], folders: Set<URL> = []
    static func add(_ p: Process) { lock.withLock { running[ObjectIdentifier(p)] = p } }
    static func done(_ p: Process) { lock.withLock { running[ObjectIdentifier(p)] = nil } }
    /// 只有自己能看的临时文件夹
    static func scratch() throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("DeskCalendar-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); lock.withLock { _ = folders.insert(u) }
        return u
    }
    static func drop(_ u: URL) { try? FileManager.default.removeItem(at: u); lock.withLock { _ = folders.remove(u) } }
    static func stopAll() { lock.withLock { running.values.forEach { if $0.isRunning { $0.terminate() } }; folders.forEach { try? FileManager.default.removeItem(at: $0) } } }
}
