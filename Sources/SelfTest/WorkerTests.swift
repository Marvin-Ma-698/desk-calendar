import Core
import Foundation

/// 真的启动另一个进程来扫描
@MainActor func workerTests(_ check: (Bool, String, Any) -> Void) async {
    let me = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("deskcal-worker-" + UUID().uuidString)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let soon = Calendar.current.date(byAdding: .day, value: 9, to: Date())!, f = DateFormatter(); f.dateFormat = "yyyy年M月d日"
    // 名字里带换行符和特殊分隔符，确认消息不会被拆断
    let odd = "组会\u{2028}安排.txt"
    try! "组会 \(f.string(from: soon)) 14:00".write(to: dir.appendingPathComponent(odd), atomically: true, encoding: .utf8)
    try! String(repeating: "没有日程\n", count: 9000).write(to: dir.appendingPathComponent("空.md"), atomically: true, encoding: .utf8)
    var cfg = ScanConfig(); cfg.folders = [dir.path]; cfg.useClaude = false
    let a = MailAccount(provider: .gmail, email: "me@gmail.com"); cfg.accounts = [a]
    let job = ScanJob(config: cfg, processed: Set((0..<3000).map { "已经读过的很长的一个编号 \($0)" }), secrets: [:], claudeKey: nil) // 比管道一次能装下的大
    var seen: [String] = []
    func note(_ m: ScanMessage) {
        switch m { case .progress: seen.append("progress"); case .mail(let id, let e): seen.append((id == a.id ? "mail " : "?") + { if case .failed(let m) = e { return m }; return "\(e)" }()); default: seen.append("other") }
    }
    let r = try? await ScanWorker.run(job, me, background: false, on: note)
    check(r?.found.map(\.title) == ["组会"] && r?.files == 2 && r?.processed.count == 2 && r?.problems.isEmpty == true && r?.found.first?.sourceTitle == odd, "scans in a separate process", r as Any)
    check(seen.contains("mail reading") && seen.contains("mail 没有保存授权码") && seen.contains("progress") && !seen.contains("other"), "progress comes back", seen)

    // 扫描进程中途死掉：知道当时在读哪个文件。这里用一小段脚本代替它
    func dying(_ messages: String..., then end: String = "kill -9 $$") async -> Any {
        let script = messages.map { m in let n = m.utf8.count; return "printf '\\\(String(n & 255, radix: 8))\\\(String(n >> 8, radix: 8))\\000\\000'; printf '%s' '\(m)'; " }.joined() + "exec 0<&-; " + end
        do { _ = try await ScanWorker.run(job, URL(fileURLWithPath: "/bin/sh"), ["-c", script], background: true, patience: 1, on: note); return "finished" }
        catch let e as ScanStopped { return e.file ?? "none" } catch { return error }
    }
    let one = await dying("{\"file\":{\"_0\":\"file|/x/bad.pdf|1|2\"}}"), none = await dying("{\"progress\":{\"_0\":\"x\"}}")
    check(one as? String == "file|/x/bad.pdf|1|2" && none as? String == "none", "knows which file stopped it", (one, none))
    let begun = Date(), after = await dying("{\"file\":{\"_0\":\"file|/x/good.pdf|1|2\"}}", "{\"file\":{\"_0\":\"\"}}"), hung = await dying("{\"file\":{\"_0\":\"file|/x/loop.pdf|1|2\"}}", then: "exec sleep 30")
    check(after as? String == "none" && hung as? String == "file|/x/loop.pdf|1|2" && Date().timeIntervalSince(begun) < 10, "a file that never ends is given up, a finished one is not blamed", (after, hung, Date().timeIntervalSince(begun)))
    do { _ = try await ScanWorker.run(job, dir.appendingPathComponent("missing"), background: true, on: note); check(false, "missing program", "") } catch { check(!(error is ScanStopped), "missing program is an error", error) }

    // 主程序没了，扫描进程自己结束
    let p = Process(), i = Pipe(); p.executableURL = me; p.arguments = [ScanWorker.flag]; p.standardInput = i; p.standardOutput = FileHandle.nullDevice
    try! p.run(); try! i.fileHandleForWriting.close()
    for _ in 0..<50 where p.isRunning { try? await Task.sleep(nanoseconds: 50_000_000) }
    check(!p.isRunning, "ends with the main program", p.isRunning); if p.isRunning { p.terminate() }

    let t = Date()
    check(!scanDue(last: nil, minutes: 60, now: t) && !scanDue(last: t.addingTimeInterval(-9000), minutes: 0, now: t) && !scanDue(last: t.addingTimeInterval(-1800), minutes: 60, now: t)
        && scanDue(last: t.addingTimeInterval(-2800), minutes: 60, now: t) && scanDue(last: .distantPast, minutes: 1440, now: t), "automatic scan is due", "")
}
