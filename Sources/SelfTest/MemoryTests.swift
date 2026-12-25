import AppKit
@testable import Core

/// 把进程归到各个程序名下，用编出来的进程
func memoryTests() {
    let app = "/Applications/编辑器.app", inside = app + "/Contents/Frameworks/编辑器 Helper.app/Contents/MacOS/编辑器 Helper"
    check(MemoryUse.bundle(app + "/Contents/MacOS/x") == app && MemoryUse.bundle(inside) == app, "the outermost app")
    check(MemoryUse.bundle("/opt/homebrew/Frameworks/Python.framework/Versions/3.12/Resources/Python.app/Contents/MacOS/Python") == nil && MemoryUse.bundle("/opt/homebrew/bin/node") == nil && MemoryUse.bundle("") == nil, "an app inside a framework is not an app")
    check(["", "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", "/usr/bin/python3", "/bin/zsh", "/Library/Apple/System/x"].allSatisfy(MemoryUse.isSystem), "what belongs to the system")
    check(!["/System/Applications/Notes.app/Contents/MacOS/Notes", "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari", "/usr/local/bin/node", "/Users/x/server"].contains(where: MemoryUse.isSystem), "and what does not")

    let t = Date(timeIntervalSince1970: 1000); func p(_ pid: Int32, _ parent: Int32, _ path: String, _ mb: UInt64, _ age: Double = 0, serves: Int32? = nil) -> MemoryProc { MemoryProc(pid: pid, parent: parent, path: path, bytes: mb, start: t.addingTimeInterval(age), serves: serves) }
    let web = "/System/Library/Frameworks/WebKit.framework/WebContent", python = "/opt/homebrew/Frameworks/Python.framework/Resources/Python.app/Contents/MacOS/Python"
    let all = [p(12, 11, "/opt/homebrew/bin/node", 5, 3), p(11, 10, inside, 30, 1), p(10, 1, app + "/Contents/MacOS/x", 100), p(13, 12, "/bin/zsh", 1, 4), p(14, 13, python, 9, 5), // 编辑器带起来的，隔几层也算它的
               p(21, 20, python, 7, 1), p(20, 1, python, 40), // 单独在后台的
               p(30, 1, "/usr/libexec/x", 900), p(31, 30, "/Users/x/tool", 3), // 系统带起来的别的程序
               p(41, 1, "/System/Applications/浏览器.app/Contents/MacOS/x", 60), p(40, 1, web, 500, serves: 41), // 网页内容的上一级是系统
               p(50, 1, "/private/var/clone/轻.app/Contents/MacOS/轻", 20), p(60, 999, "/Users/x/lost", 2)] // 从副本里运行的；上一级已经不在的
    let g = MemoryUse.group(all, open: [50: "/Applications/轻.app"])
    check(g.map(\.id) == ["/System/Applications/浏览器.app", app, "20", "/Applications/轻.app", "31", "60"] && g.map(\.bytes) == [560, 145, 47, 20, 3, 2], "one row per program, the largest first", g.map { ($0.id, $0.bytes) })
    check(g[1].procs.map(\.pid) == [10, 11, 12, 13, 14] && g[2].procs.map(\.pid) == [20, 21] && g[2].bundle == nil && g[0].procs[0].pid == 41, "the program itself comes first", g.map { $0.procs.map(\.pid) })
    check(g[1].under([12]) == 15 && g[1].under([11]) == 45 && g[1].under([12, 14]) == 15 && g[1].under([]) == 0 && g[1].under([99]) == 0, "what a part of it takes", g[1].under([12]))
    check(MemoryUse.group([]).isEmpty && MemoryUse.group([p(1, 1, "/Users/x/a", 1), p(3, 4, "/Users/x/b", 1), p(4, 3, "/Users/x/c", 1)]).reduce(0) { $0 + $1.bytes } == 3, "odd parents do not hang it")

    // 后台程序写什么名字
    func n(_ path: String, _ a: String...) -> String { MemoryNote.name(path, a) }
    check(n(python, "python3", "-u", "/w/server.py", "--key", "secret") == "server.py" && n("/usr/local/bin/node", "node", "/w/dist/main.js") == "main.js" && n("/opt/x/python3.12", "python3.12", "-m", "http.server", "80") == "http.server", "the script, never its arguments")
    check(n(python, "python3", "-c", "import x; key = 1") == "Python" && n("/bin/zsh", "zsh") == "zsh" && n("/Users/x/tool", "tool", "--token", "secret") == "tool", "code is not a name")
    check(n("/usr/local/bin/node", "npm exec 工具@1.2 --port 3", "", "") == "工具" && n("/usr/local/bin/node", "npm exec @组/工具@1.2 x") == "@组/工具" && n("/usr/local/bin/node", "npm exec @组/工具 x") == "@组/工具", "programs started by npm", n("/usr/local/bin/node", "npm exec @组/工具 x"))

    // 量这台电脑一次
    guard let u = MemoryUse.now(), let me = u.apps.flatMap(\.procs).first(where: { $0.pid == getpid() }) else { check(false, "this Mac's memory cannot be read"); return }
    check(u.used > 1 << 30 && u.used < u.total && u.total == ProcessInfo.processInfo.physicalMemory && me.bytes > 1 << 20 && !u.apps.contains { $0.bundle?.hasSuffix("/Finder.app") == true }, "this Mac", (u.used, u.total, me.bytes))
    var old = me; old.start = me.start.addingTimeInterval(-5); var none = me; none.pid = 999_999
    check(me.isRunning && !old.isRunning && !none.isRunning, "still the same process")
}

/// --memory：量一次这台电脑的内存，看看归得对不对、要多久
func memoryTrial() {
    var t = Date(); func took() -> String { let s = Date().timeIntervalSince(t); t = Date(); return String(format: "%.1f ms", s * 1000) }
    let g = { (b: UInt64) in String(format: "%.2f", Double(b) / 1073741824) }
    let open = Dictionary(NSWorkspace.shared.runningApplications.compactMap { a in a.bundleURL.map { (a.processIdentifier, $0.path) } }) { a, _ in a }; print("open", took(), open.count)
    _ = MemoryUse.now(open: open); print("first", took()); let u = MemoryUse.now(open: open)!; print("again", took())
    print("used", g(u.used), "of", g(u.total), "on disk", g(u.swapped), "programs", g(u.apps.reduce(0) { $0 + $1.bytes }), u.mood, u.apps.count)
    for a in u.apps.prefix(24) { let n = a.bundle == nil ? MemoryNote.of(a) : nil; print("  ", g(a.bytes), a.bundle.map { ($0 as NSString).lastPathComponent } ?? "[\(n!.name)] \(n!.folder ?? "-") \(n!.port.map(String.init) ?? "-")", a.procs.count) }
    print("notes", took())
}
