import Foundation
@testable import Core

/// AI 的额度和工作区：读本机留下的数字。用的都是编的数据
func aiTests() async {
    let fm = FileManager.default, dir = fm.temporaryDirectory.appendingPathComponent("ai-\(getpid())"); defer { try? fm.removeItem(at: dir) }
    try! fm.createDirectory(at: dir, withIntermediateDirectories: true)
    func write(_ name: String, _ t: String) -> URL { let u = dir.appendingPathComponent(name); try! fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true); try! Data(t.utf8).write(to: u); return u }
    let now = Date(), iso = ISO8601DateFormatter(); func at(_ h: Double) -> String { iso.string(from: now.addingTimeInterval(h * 3600)) }

    // Claude Code 自己留的一份
    let limits = """
    [{"kind":"session","group":"session","percent":31,"resets_at":"\(at(2))","scope":null,"is_active":true},
     {"kind":"weekly_all","group":"weekly","percent":88.2,"resets_at":"\(at(90))","scope":null},
     {"kind":"weekly_scoped","group":"weekly","percent":0,"resets_at":"\(at(90))","scope":{"model":{"display_name":"Fable"}}},
     {"kind":"weekly_scoped","group":"weekly","percent":12,"resets_at":"\(at(90))","scope":{"model":{"display_name":"Opus"}}},
     {"kind":"tangelo","group":"other","percent":5,"resets_at":null,"scope":null}]
    """
    let f = write("a.json", #"{"oauthAccount":{"emailAddress":"x"},"cachedUsageUtilization":{"fetchedAtMs":\#(Int(now.timeIntervalSince1970 * 1000)),"utilization":{"five_hour":{"utilization":31},"limits":\#(limits)}}}"#)
    let m = AIUsage.cached(f)
    check(m.map(\.minutes) == [300, 10080, 10080] && m.map(\.used) == [31, 89, 12] && m.map(\.scope) == [nil, nil, "Opus"] && m.allSatisfy { $0.app == "Claude" && abs($0.read.timeIntervalSince(now)) < 1 }, "claude's own copy of the limits", m)
    check(m[0].left(now) == 69 && m[0].left(now.addingTimeInterval(7300)) == 100 && m[1].left(now) == 11, "what is left, and full again after the reset", m.map { $0.left(now) })
    check(m[0].span == "5 小时" && m[0].short == "5h" && m[1].span == "每周" && m[1].short == "周", "names", m.map(\.span))
    let old = AIUsage.cached(write("b.json", #"{"cachedUsageUtilization":{"fetchedAtMs":1000,"utilization":{"five_hour":{"utilization":30.1,"resets_at":"2026-12-24T09:40:00.123+00:00"},"seven_day":null}}}"#))
    check(old.count == 1 && old[0].used == 31 && old[0].resets != nil && old[0].read == Date(timeIntervalSince1970: 1), "the older form", old)
    check(AIUsage.cached(write("c.json", "{}")).isEmpty && AIUsage.cached(write("d.json", "oops")).isEmpty && AIUsage.cached(dir.appendingPathComponent("none")).isEmpty, "nothing there")
    // /usage 的输出
    let out = #"{"type":"system","subtype":"init"}"# + "\nnoise\n" + #"{"type":"assistant","usage_report":{"rate_limits":{"limits":\#(limits.replacingOccurrences(of: "\n", with: ""))}}}"# + "\n" + #"{"type":"result"}"#
    check(AIUsage.report(Data(out.utf8), now) == m.map { var x = $0; x.read = now; return x }, "the usage report")
    check(AIUsage.report(Data(#"{"type":"assistant","usage_report":{"rate_limits":null}}"#.utf8), now) == nil, "a report without limits is an error")
    // 运行程序：能拿到输出，不带别的环境变量，太久就结束
    setenv("ANTHROPIC_API_KEY", "secret", 1); defer { unsetenv("ANTHROPIC_API_KEY") }
    let echo = write("fake.sh", "#!/bin/sh\necho \"$ANTHROPIC_API_KEY|$DISABLE_AUTOUPDATER|$PWD|$1\"\n[ \"$1\" = wait ] && exec sleep 20\n"); try! fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: echo.path)
    let said = (try? await AIUsage.run(echo, ["hi"], in: dir, background: false, patience: 20)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    check(said.hasPrefix("|1|") && said.contains("/ai-\(getpid())|hi"), "runs a program with a clean environment", said)
    let t0 = Date(); _ = try? await AIUsage.run(echo, ["wait"], in: dir, background: false, patience: 0.5); check(Date().timeIntervalSince(t0) < 5, "and gives up in time", Date().timeIntervalSince(t0))

    // 会话
    let ms = Int(now.timeIntervalSince1970 * 1000)
    func s(_ id: String, _ folder: String, _ status: String?, _ more: String = "") -> String { #"{"pid":\#(id),"sessionId":"s\#(id)","cwd":"/w/\#(folder)","startedAt":\#(ms - 7_200_000),"kind":"interactive","entrypoint":"claude-vscode"\#(status.map { #","status":"\#($0)""# } ?? "")\#(more)}"# }
    let folder = dir.appendingPathComponent("sessions")
    _ = write("sessions/1.json", s("1", "甲", "busy", #","name":"写报告","nameSource":"auto","statusUpdatedAt":\#(ms - 600_000)"#)); _ = write("sessions/2.json", s("2", "甲", "idle", #","name":"claude-8a","nameSource":"derived""#))
    _ = write("sessions/3.json", s("3", "乙", "waiting", #","name":"改网页","waitingFor":"permission prompt","statusUpdatedAt":\#(ms)"#)); _ = write("sessions/4.json", s("4", "丙", "idle", #","statusUpdatedAt":\#(ms - 60_000)"#))
    _ = write("sessions/5.json", s("5", "丁", "busy")); _ = write("sessions/6.json", s("6", "戊", "busy").replacingOccurrences(of: "interactive", with: "print")); _ = write("sessions/x.key", "never read"); _ = write("sessions/7.json", "{broken")
    let all = AIUsage.sessions(folder) { p, _ in p != 5 }!, g = AISpace.group(all)
    check(g.map(\.name) == ["乙", "甲", "丙"] && g.map(\.top.state) == [.waiting, .working, .idle], "one line per folder, the ones that need you first", g)
    check(g[0].top.reason == "等你批准" && g[1].sessions.count == 2 && g[1].top.name == "写报告" && g[1].sessions[1].name == nil && g[1].working == 1, "names and reasons", g)
    check(AIUsage.sessions(write("odd/1.json", #"{"pid":1,"cwd":"/x"}"#).deletingLastPathComponent()) { _, _ in true } == nil && AIUsage.sessions(dir.appendingPathComponent("none"))?.isEmpty == true, "an unknown format is not the same as no sessions")
    var i = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]; sysctl(&mib, 4, &i, &n, nil, 0)
    let born = Date(timeIntervalSince1970: Double(i.kp_proc.p_starttime.tv_sec))
    check(AIUsage.isRunning(getpid(), born) && !AIUsage.isRunning(getpid(), born.addingTimeInterval(-9000)) && !AIUsage.isRunning(999_999, born), "a reused process number is not the same session")

    // 编辑器开着哪些窗口：工作区文件、单个文件夹、没存成文件的工作区；刚用过的那个写了两遍，远程的不算
    let up = dir.path.precomposedStringWithCanonicalMapping
    func uri(_ p: String) -> String { URL(fileURLWithPath: p).absoluteString }
    let paper = write("工作区/论文.code-workspace", "{\n  // 可以写注释\n  \"folders\": [{\"path\": \"../甲\"}, {\"name\": \"x\", \"path\": \"\(up)/共用\"},],\n}")
    let twin = write("工作区/网站.code-workspace", #"{"folders":[{"path":"/w/乙"},{"path":"../甲"}]}"#), loose = write("w/123/workspace.json", #"{"folders":[{"uri":"file:///w/%E4%B8%99"}]}"#)
    func ws(_ u: URL) -> String { #"{"workspaceIdentifier":{"id":"i","configURIPath":"\#(u.absoluteString)"}}"# }
    let store = write("storage.json", #"{"windowsState":{"lastActiveWindow":\#(ws(paper)),"openedWindows":[\#(ws(twin)),\#(ws(paper)),\#(ws(loose)),{"folder":"\#(uri("/w/丁"))"},{"folder":"vscode-remote://ssh/x"},\#(ws(dir.appendingPathComponent("gone.code-workspace"))),{"backupPath":"x"}]}}"#)
    let win = Editors.windows(store)
    check(win.map(\.name) == ["论文", "网站", "丙", "丁"] && win[0].folders == [dir.appendingPathComponent("甲").standardizedFileURL.path, dir.appendingPathComponent("共用").standardizedFileURL.path] && win[0].target.path == paper.path, "the windows an editor has open", win)
    func home(_ p: String) -> String? { Editors.find(p, win)?.name }
    check(home(up + "/甲") == "论文" && home(up + "/共用") == "论文" && home("/w/乙") == "网站" && home("/w/丁/里面/更深") == "丁" && home("/w/丁x") == nil && home("/别处") == nil, "the window a folder belongs to: first in its list, then anywhere in it, then inside it", win.map(\.folders))
    check(home((up + "/甲").decomposedStringWithCanonicalMapping + "/") == "论文" && home("/W/丙") == "丙", "however the name is written")
    check(Editors.windows(write("odd.json", #"{"windowsState":3}"#)).isEmpty && Editors.windows(dir.appendingPathComponent("none")).isEmpty, "nothing open")
    func one(_ id: String, _ f: String, _ s: AISession.State) -> AISession { AISession(id: id, app: "Claude", folder: f, name: id, state: s, since: now, host: "cli") }
    let by = AISpace.group([one("a", up + "/甲", .idle), one("b", up + "/共用", .working), one("c", "/别处", .idle)], win)
    check(by.map(\.name) == ["论文", "别处"] && by[0].sessions.map(\.id) == ["b", "a"] && by[0].id == paper.path && by[1].window == nil, "sessions in one window are one workspace, with the name of that window", by)

    // Codex 的会话记录
    let epoch = now.timeIntervalSince1970, f1 = DateFormatter(); f1.locale = Locale(identifier: "en_US_POSIX"); f1.dateFormat = "yyyy/MM/dd"
    func roll(_ name: String, _ lines: [String], ago: Double) { let at = now.addingTimeInterval(-ago * 60), u = write("codex/" + f1.string(from: at) + "/" + name, lines.joined(separator: "\n")); try! fm.setAttributes([.modificationDate: at], ofItemAtPath: u.path) }
    func ev(_ p: String) -> String { #"{"timestamp":"\#(at(-0.1))","type":"event_msg","payload":\#(p)}"# }
    let meta = #"{"type":"session_meta","payload":{"cwd":"/w/己"}}"#
    roll("rollout-a.jsonl", [meta, ev(#"{"type":"task_started"}"#), ev(#"{"type":"token_count","rate_limits":{"primary":{"used_percent":40.0,"window_minutes":300,"resets_at":\#(Int(epoch) + 3600)},"secondary":{"used_percent":7.5,"window_minutes":10080,"resets_at":\#(Int(epoch) + 90000)}}}"#)], ago: 1)
    roll("rollout-b.jsonl", [#"{"type":"session_meta","payload":{"cwd":"/w/庚"}}"#, ev(#"{"type":"task_started"}"#), ev(#"{"type":"task_complete"}"#), ev(#"{"type":"token_count","rate_limits":{"primary":null,"secondary":null}}"#)], ago: 30)
    let x = AIUsage.codex(dir.appendingPathComponent("codex"), now: now)
    check(x.meters.map(\.minutes) == [300, 10080] && x.meters.map(\.used) == [40, 8] && x.meters.allSatisfy { $0.app == "Codex" }, "codex limits", x.meters)
    check(x.sessions.map(\.state) == [.working, .idle] && x.sessions.map(\.folder) == ["/w/己", "/w/庚"] && x.sessions[1].since != nil, "codex sessions", x.sessions)
    check(AIUsage.codex(dir.appendingPathComponent("codex"), now: now.addingTimeInterval(9 * 86400)).meters.isEmpty && AIUsage.codex(dir.appendingPathComponent("none"), now: now).meters.isEmpty, "old numbers are not shown")
    check(AIMeter(app: "Codex", minutes: 43200, used: 1, resets: nil, read: now).span == "30 天", "a thirty day window")
}

/// --ai：读这台电脑上真实的额度和工作区，只打印数字和状态，看看读得对不对、要多久
func aiTrial() async {
    let now = Date(); var t = Date(); func took() -> String { let s = Date().timeIntervalSince(t); t = Date(); return String(format: "%.1f ms", s * 1000) }
    func show(_ m: [AIMeter]) { for x in m { print("  ", x.app, x.span, x.scope ?? "", "剩", x.left(now), "% 恢复", x.resets.map { "\($0)" } ?? "-", "读于", Int(now.timeIntervalSince(x.read)), "秒前") } }
    let c = AIUsage.cached(); print("cached", took()); show(c)
    let x = AIUsage.codex(now: now); print("codex", took(), x.sessions.count, "sessions"); show(x.meters)
    let win = Editors.all(); print("windows", took(), win.count)
    let s = AIUsage.sessions(); print("sessions", took()); for g in AISpace.group(s ?? [], win) { print("  ", g.sessions.map { "\($0.state)" + ($0.reason ?? "") }, g.working, "window:", g.window.map { "\($0.target.pathExtension), \($0.folders.count) folders, first: \(Editors.find(g.folder, [$0]) != nil && $0.folders[0].lowercased() == g.folder.lowercased())" } ?? "none") }
    if let p = AIUsage.program { let a = await AIUsage.agents(p, in: FileManager.default.temporaryDirectory.appendingPathComponent("deskcal-usage")); print("agents", took(), a.count, "same states:", Set(a.map { $0.id + "\($0.state)" }) == Set((s ?? []).map { $0.id + "\($0.state)" })) }
}
