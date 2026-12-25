import Darwin
import Foundation

/// 一个进程
public struct MemoryProc: Equatable {
    public var pid: Int32, parent: Int32, path: String, bytes: UInt64, start: Date
    /// 系统认为它是替谁干活的。网页内容这类进程的上一级是系统，要靠它找到真正的主人
    public var serves: Int32
    public init(pid: Int32, parent: Int32, path: String, bytes: UInt64, start: Date = .distantPast, serves: Int32? = nil) { self.pid = pid; self.parent = parent; self.path = path; self.bytes = bytes; self.start = start; self.serves = serves ?? pid }
    /// 还在运行，而且还是原来那个：编号会被新的进程重新用
    public var isRunning: Bool {
        var i = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &i, &n, nil, 0) == 0, n > 0, i.kp_proc.p_stat != SZOMB else { return false }
        return abs(Self.date(i.kp_proc.p_starttime).timeIntervalSince(start)) < 0.01
    }
    static func date(_ t: timeval) -> Date { Date(timeIntervalSince1970: Double(t.tv_sec) + Double(t.tv_usec) / 1e6) }
}

/// 一个正在运行的程序：一个 app 和它带起来的所有进程，或者一个单独在后台运行的程序
public struct MemoryApp: Equatable, Identifiable {
    /// app 的位置；后台程序是进程的编号
    public var id: String
    /// nil 是后台程序
    public var bundle: String?
    /// 第一个是最上面的那个进程
    public var procs: [MemoryProc]
    public var bytes: UInt64 { procs.reduce(0) { $0 + $1.bytes } }
    public init(id: String, bundle: String?, procs: [MemoryProc]) { self.id = id; self.bundle = bundle; self.procs = procs }
    /// 这几个进程，连同它们带起来的，一共占多少
    public func under(_ pids: Set<Int32>) -> UInt64 {
        var seen: Set<Int32> = [], next = pids
        while !next.isEmpty { seen.formUnion(next); let n = next; next = Set(procs.filter { n.contains($0.parent) && !seen.contains($0.pid) }.map(\.pid)) }
        return procs.reduce(0) { $0 + (seen.contains($1.pid) ? $1.bytes : 0) }
    }
}

/// 这台电脑的内存用在哪里
public struct MemoryUse: Equatable {
    public enum Mood: Int { case fine = 1, tight = 2, full = 4 }
    /// 装了多少、用了多少，和“活动监视器”里的“已使用内存”是同一个数
    public var total: UInt64, used: UInt64
    /// 内存放不下、挪到硬盘上的
    public var swapped: UInt64
    /// 从多到少，不含系统自己的。每个程序的数字包含被压缩的和挪到硬盘的部分，所以加起来会超过 used
    public var apps: [MemoryApp]
    public var mood: Mood
    public init(total: UInt64, used: UInt64, swapped: UInt64 = 0, apps: [MemoryApp], mood: Mood = .fine) { self.total = total; self.used = used; self.swapped = swapped; self.apps = apps; self.mood = mood }

    /// 量一次，约 10 毫秒。open：系统登记的正在运行的 app，进程编号和它的位置
    public static func now(open: [Int32: String] = [:]) -> MemoryUse? {
        var v = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride), total: UInt64 = 0, size = MemoryLayout<UInt64>.size
        let host = mach_host_self(); defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &v) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(host, HOST_VM_INFO64, $0, &n) } } == KERN_SUCCESS
        guard ok, sysctlbyname("hw.memsize", &total, &size, nil, 0) == 0 else { return nil }
        let page = UInt64(vm_kernel_page_size), pages = UInt64(v.internal_page_count) - min(UInt64(v.internal_page_count), UInt64(v.purgeable_count)) + UInt64(v.wire_count) + UInt64(v.compressor_page_count)
        var s = xsw_usage(); size = MemoryLayout<xsw_usage>.size; if sysctlbyname("vm.swapusage", &s, &size, nil, 0) != 0 { s.xsu_used = 0 }
        return MemoryUse(total: total, used: pages * page, swapped: s.xsu_used, apps: group(procs(), open: open), mood: Mood(rawValue: Pressure.level) ?? .fine)
    }

    // MARK: 进程

    private typealias Serves = @convention(c) (pid_t) -> pid_t
    private static let serves = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: Serves.self) }
    /// 自己名下的进程
    static func procs() -> [MemoryProc] {
        var mib = [CTL_KERN, KERN_PROC, KERN_PROC_UID, Int32(bitPattern: getuid())], n = 0
        guard sysctl(&mib, 4, nil, &n, nil, 0) == 0, n > 0 else { return [] }
        let one = MemoryLayout<kinfo_proc>.stride; var all = [kinfo_proc](repeating: kinfo_proc(), count: n / one + 32); n = all.count * one
        guard sysctl(&mib, 4, &all, &n, nil, 0) == 0 else { return [] }
        var name = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return all.prefix(n / one).compactMap { k in
            let pid = k.kp_proc.p_pid; var r = rusage_info_v4()
            guard pid > 0, withUnsafeMutablePointer(to: &r, { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(pid, RUSAGE_INFO_V4, $0) } }) == 0 else { return nil }
            let path = proc_pidpath(pid, &name, UInt32(name.count)) > 0 ? String(cString: name) : ""
            return MemoryProc(pid: pid, parent: k.kp_eproc.e_ppid, path: path, bytes: r.ri_phys_footprint, start: MemoryProc.date(k.kp_proc.p_starttime), serves: serves.map { $0(pid) })
        }
    }
    /// 路径里最外面的那个 app。框架里自带的（例如 Python.app）不算
    static func bundle(_ path: String) -> String? {
        var out = ""
        for c in path.split(separator: "/") {
            if c.hasSuffix(".framework") { return nil }
            out += "/" + c
            if c.hasSuffix(".app") { return out }
        }
        return nil
    }
    /// 系统自带的、不该去关的。“应用程序”里的那些（备忘录、Safari……）不算
    static func isSystem(_ path: String) -> Bool {
        path.isEmpty || path.hasPrefix("/System/") && !path.contains("/Applications/") || ["/usr/", "/bin/", "/sbin/", "/Library/Apple/"].contains(where: path.hasPrefix) && !path.hasPrefix("/usr/local/")
    }
    /// 把进程归到各个程序名下：在某个 app 里面的归它；其他的跟着上一级；上一级已经不在的，自己单独算一个
    /// open：有些浏览器从自己的一份副本里运行，看路径认不出来，以系统登记的为准
    public static func group(_ procs: [MemoryProc], open: [Int32: String] = [:]) -> [MemoryApp] {
        enum Home: Hashable { case app(String), alone(Int32), system }
        let all = Dictionary(procs.map { ($0.pid, $0) }) { a, _ in a }
        var known: [Int32: Home] = [:], split: [String: String?] = [:]
        // 很多进程的路径是同一个，拆一次就够
        func bundle(_ path: String) -> String? { if let b = split[path] { return b }; let b = Self.bundle(path); split[path] = b; return b }
        func home(_ p: MemoryProc, _ depth: Int = 0) -> Home {
            if let h = known[p.pid] { return h }
            let path = open[p.pid] ?? p.path, own = isSystem(path); var h: Home
            if let b = bundle(path) { h = own ? .system : .app(b) }
            else if p.parent > 1, depth < 40, let q = all[p.parent] { h = home(q, depth + 1); if h == .system, !own { h = .alone(p.pid) } }
            else if !own { h = .alone(p.pid) }
            else if p.serves != p.pid, depth < 40, let q = all[p.serves], case .app(let a) = home(q, depth + 1) { h = .app(a) }
            else { h = .system }
            known[p.pid] = h; return h
        }
        return Dictionary(grouping: procs) { home($0) }.compactMap { h, l in
            // 最上面的那个排第一：是这个 app 自己的，上一级不在这一组里，而且最早打开
            var own: String?; if case .app(let b) = h { own = b }
            let ids = Set(l.map(\.pid)); func rank(_ p: MemoryProc) -> (Int, Date, Int32) { ((own == bundle(open[p.pid] ?? p.path) ? 0 : 2) + (ids.contains(p.parent) ? 1 : 0), p.start, p.pid) }
            let s = l.map { (rank($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
            switch h {
            case .app(let b): return MemoryApp(id: b, bundle: b, procs: s)
            case .alone(let p): return MemoryApp(id: "\(p)", bundle: nil, procs: s)
            case .system: return nil
            }
        }.sorted { ($0.bytes, $1.id) > ($1.bytes, $0.id) }
    }
}

/// 后台程序是什么：只取脚本的名字、在哪个文件夹、开着哪个网页端口。其他参数不留，里面可能有密码
public struct MemoryNote: Equatable {
    public var name: String, folder: String?, port: UInt16?
    public init(name: String, folder: String? = nil, port: UInt16? = nil) { self.name = name; self.folder = folder; self.port = port }

    public static func of(_ a: MemoryApp) -> MemoryNote {
        let p = a.procs[0], home = NSHomeDirectory(), dir = folder(p.pid).flatMap { $0 == "/" || $0 == home ? nil : ($0 as NSString).lastPathComponent }
        return MemoryNote(name: name(p.path, arguments(p.pid)), folder: dir, port: a.procs.lazy.compactMap { port($0.pid) }.first)
    }
    /// 用 Python、Node 这类运行的，写脚本的名字
    static func name(_ path: String, _ args: [String]) -> String {
        let own = (path as NSString).lastPathComponent, l = own.lowercased()
        guard ["python", "node", "ruby", "perl", "java", "bash", "zsh", "sh", "deno", "bun", "php", "rscript", "osascript"].contains(where: { l == $0 || l.hasPrefix($0) && l.dropFirst($0.count).allSatisfy { $0.isNumber || $0 == "." } }) else { return own }
        // npm 会把自己的名字改写成“npm exec 包名@版本 ……”，后面的参数是空的
        if let t = args.first?.split(separator: " "), t.count > 2, t[0] == "npm" { let n = t[2]; return String(n.lastIndex(of: "@").map { $0 > n.startIndex ? n[..<$0] : n } ?? n) }
        var rest = args.dropFirst().filter { !$0.isEmpty }[...]
        while let a = rest.first {
            rest = rest.dropFirst()
            if a == "-m" || a == "-jar" { return rest.first.map { ($0 as NSString).lastPathComponent } ?? own }
            if a == "-c" || a == "-e" { return own } // 后面是一段代码
            if !a.hasPrefix("-") { return (a as NSString).lastPathComponent }
        }
        return own
    }
    private static func arguments(_ pid: Int32) -> [String] {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], n = 0
        guard sysctl(&mib, 3, nil, &n, nil, 0) == 0, n > 4 else { return [] }
        var b = [UInt8](repeating: 0, count: n); guard sysctl(&mib, 3, &b, &n, nil, 0) == 0, n > 4 else { return [] }
        let count = b.withUnsafeBytes { Int($0.load(as: Int32.self)) }
        var i = 4; while i < n, b[i] != 0 { i += 1 }; while i < n, b[i] == 0 { i += 1 } // 先是程序的位置，后面是参数
        var out: [String] = []
        while i < n, out.count < min(count, 12) { let s = i; while i < n, b[i] != 0 { i += 1 }; out.append(String(decoding: b[s..<i], as: UTF8.self)); i += 1 }
        return out
    }
    private static func folder(_ pid: Int32) -> String? {
        var v = proc_vnodepathinfo(); let n = Int32(MemoryLayout<proc_vnodepathinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &v, n) == n else { return nil }
        let s = withUnsafeBytes(of: &v.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return s.isEmpty ? nil : s
    }
    /// 正在等别人连上来的端口
    private static func port(_ pid: Int32) -> UInt16? {
        let n = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0), one = MemoryLayout<proc_fdinfo>.stride; guard n > 0 else { return nil }
        var l = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(n) / one); let got = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &l, n); guard got > 0 else { return nil }
        for f in l.prefix(Int(got) / one) where f.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var s = socket_fdinfo(); let size = Int32(MemoryLayout<socket_fdinfo>.stride)
            guard proc_pidfdinfo(pid, f.proc_fd, PROC_PIDFDSOCKETINFO, &s, size) == size, s.psi.soi_kind == SOCKINFO_TCP, s.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN else { continue }
            return UInt16(truncatingIfNeeded: s.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport).byteSwapped
        }
        return nil
    }
}
