import AppKit
import Core
import SwiftUI

extension UInt64 {
    /// 12.5 GB、820 MB
    var size: String { let g = Double(self) / 1_073_741_824; return g >= 0.995 ? String(format: "%.1f GB", g) : "\(Int((g * 1024).rounded())) MB" }
    fileprivate var gb: String { String(format: "%.1f", Double(self) / 1_073_741_824) }
}

/// 内存用在哪里，和关掉一个程序。看得见桌面时每分钟量一次，面板开着时每 3 秒一次；一次约 10 毫秒，在后台做
@MainActor final class MemoryStatus: ObservableObject {
    @Published private(set) var use: MemoryUse?
    /// 关一个程序时到了哪一步：先问一句；等它自己退出；没反应；直接停掉
    enum Step: Equatable { case ask, closing, stuck, forcing }
    @Published private(set) var steps: [String: Step] = [:]
    let demo: Bool
    private var visible = false, looking = false
    private var watching: Task<Void, Never>?
    /// 关一个程序。自测时换成假的
    var quit: @MainActor (MemoryApp, _ force: Bool) -> Void = Quit.send
    /// 等多久还没退出就说一声
    var patience = 6.0

    init(demo: Bool) { self.demo = demo; if demo { sample() } }
    static var wanted: Bool { UserDefaults.standard.object(forKey: "wpMem") as? Bool ?? true }

    /// 看得见桌面吗
    func run(_ on: Bool) { visible = on; tick() }
    func tick() { if visible, Self.wanted, !demo { Task { await measure() } } }
    /// 面板开着的时候看得勤一些
    func watch(_ on: Bool) {
        guard on || watching != nil else { return }
        watching?.cancel(); watching = nil
        if !pinned { steps = steps.filter { $0.value == .closing || $0.value == .forcing } } // 问到一半的、上次没关掉的都不留
        guard on else { return }
        watching = Task { [weak self] in while !Task.isCancelled { await self?.measure(); try? await Task.sleep(for: .seconds(3)) } }
    }
    private func measure() async {
        guard !demo, !looking else { return }
        looking = true; defer { looking = false }
        let open = Dictionary(NSWorkspace.shared.runningApplications.compactMap { a in a.bundleURL.map { (a.processIdentifier, $0.path) } }) { a, _ in a }
        guard let new = await Task.detached(priority: .utility, operation: { MemoryUse.now(open: open) }).value else { return }
        if watching != nil || use.map({ Self.face($0) != Self.face(new) }) ?? true { use = new }
    }
    /// 桌面上那张小卡片写了什么。没有变就不重画
    private static func face(_ u: MemoryUse) -> [String] { [u.used.gb, "\(u.mood)"] + top(u).flatMap { [$0.name, $0.size] } }
    /// 占得最多的三个
    static func top(_ u: MemoryUse) -> [(name: String, size: String)] { u.apps.prefix(3).map { ($0.brief, $0.bytes.gb) } }

    // MARK: 关掉

    func step(_ a: MemoryApp) -> Step? { steps[a.id] }
    /// 同一时间只问一个
    func ask(_ a: MemoryApp) { steps = steps.filter { $0.value != .ask }; steps[a.id] = .ask }
    func cancel(_ a: MemoryApp) { steps[a.id] = nil }
    func close(_ a: MemoryApp, force: Bool = false) {
        guard !a.isMe else { return }
        steps[a.id] = force ? .forcing : .closing; quit(a, force)
        Task {
            let end = Date().addingTimeInterval(force ? 3 : patience)
            while Date() < end { try? await Task.sleep(for: .milliseconds(300)); if !a.isOpen { break } }
            if demo { return }
            await measure(); steps[a.id] = a.isOpen ? .stuck : nil
        }
    }

    // MARK: 示例

    private func sample() {
        func g(_ v: Double) -> UInt64 { UInt64(v * 1_073_741_824) }
        var n: Int32 = 90_000
        func app(_ path: String?, _ v: Double, _ days: Double = 0) -> MemoryApp { n += 1; return MemoryApp(id: path ?? "\(n)", bundle: path, procs: [MemoryProc(pid: n, parent: 1, path: (path ?? "/demo/bin/server") + (path == nil ? "" : "/Contents/MacOS/x"), bytes: g(v), start: Date().addingTimeInterval(-days * 86400))]) }
        use = MemoryUse(total: g(24), used: g(15.6), swapped: g(3.2), apps: [app("/System/Applications/Photos.app", 5.4), app("/System/Applications/Music.app", 2.6), app("/System/Applications/Mail.app", 1.3), app("/System/Applications/Notes.app", 0.7), app("/System/Applications/Maps.app", 0.41), app(nil, 0.16, 3), app("/System/Applications/Reminders.app", 0.09)])
        quit = { [weak self] a, force in // 示例：邮件不肯自己退出，别的都很快退出
            guard let self else { return }
            if a.id.hasSuffix("/Mail.app"), !force { self.steps[a.id] = .stuck; return }
            self.use?.apps.removeAll { $0.id == a.id }; self.steps[a.id] = nil
        }
    }
    /// 画图用：打开面板时，步骤也留着
    private var pinned = false
    #if DEBUG
    /// 自测用：换成别的数据
    func show(_ u: MemoryUse, _ s: [String: Step] = [:]) { use = u; steps = s; pinned = !s.isEmpty }
    #endif
}

/// 关掉一个程序。先像平时退出一样请它自己关，它可以先问要不要保存；force 才直接停掉
enum Quit {
    @MainActor static func send(_ a: MemoryApp, force: Bool) {
        guard !a.isMe else { return }
        let open = a.running
        if !force, !open.isEmpty { for r in open { r.terminate() }; return }
        // 不是 app，或者只有后台的部分：让进程自己结束。编号可能已经换了主人，所以先对一下开始的时间。
        // 强制时也走这里：系统的 forceTerminate 遇到不理会结束信号的程序，停不掉
        let ids = Set(open.map(\.processIdentifier))
        for p in a.procs where p.isRunning && (ids.isEmpty ? a.bundle.map { p.path.hasPrefix($0 + "/") } ?? true : ids.contains(p.pid)) { kill(p.pid, force ? SIGKILL : SIGTERM) }
    }
}

extension MemoryApp {
    /// 就是桌面日程自己
    var isMe: Bool { procs.contains { $0.pid == getpid() } || bundle == Bundle.main.bundlePath }
    /// 这个程序在系统里登记的 app，可以请它退出
    @MainActor var running: [NSRunningApplication] {
        guard let b = bundle else { return [] }
        let ids = Set(procs.map(\.pid)); return NSWorkspace.shared.runningApplications.filter { r in ids.contains(r.processIdentifier) && r.bundleURL.map { $0.path == b || $0.path.hasPrefix(b + "/") } ?? false }
    }
    /// 还开着吗。只看主要的那个：app 退出以后，附带的小程序可能还会留一会儿
    @MainActor var isOpen: Bool { let r = running; return r.isEmpty ? procs[0].isRunning : r.contains { !$0.isTerminated } }

    private static var names: [String: String] = [:], notes: [String: MemoryNote] = [:]
    var note: MemoryNote? {
        guard bundle == nil else { return nil }
        let k = id + "\(procs[0].start.timeIntervalSince1970)"; if let n = Self.notes[k] { return n }
        let n = MemoryNote.of(self); Self.notes[k] = n; return n
    }
    var name: String {
        guard let b = bundle else { return note!.name }
        if let n = Self.names[b] { return n }
        var n = FileManager.default.displayName(atPath: b); if n.hasSuffix(".app") { n.removeLast(4) }
        Self.names[b] = n; return n
    }
    /// 桌面上地方小，去掉公司的名字
    var brief: String {
        if name == "Visual Studio Code" { return "VS Code" }
        for p in ["Microsoft ", "Google ", "Adobe ", "Apple "] where name.hasPrefix(p) && name.count > p.count + 2 { return String(name.dropFirst(p.count)) }
        return name
    }
}

/// 用了多少：平时是主题色，偏紧是橙色，很紧是红色
private struct Meter: View {
    let use: MemoryUse, height: CGFloat
    @Environment(\.skin) private var skin
    var body: some View {
        let f = min(1, Double(use.used) / Double(max(1, use.total)))
        GeometryReader { g in
            Capsule().fill(Ink.line).overlay(alignment: .leading) { Capsule().fill(use.mood == .fine ? skin.bar : use.mood == .tight ? Ink.warn : Ink.red).frame(width: max(height, g.size.width * f)) }
        }.frame(height: height).accessibilityLabel(L("已用内存 \(Int(f * 100))%"))
    }
}
private extension MemoryUse.Mood { var word: String? { self == .fine ? nil : self == .tight ? L("偏紧") : L("很紧") } }

/// 桌面左侧的小卡片：用了多少内存，占得最多的三个程序。点一下看全部
struct MemoryStrip: View {
    @ObservedObject var memory: MemoryStatus
    let k: CGFloat
    @Environment(\.skin) private var skin
    let act: () -> Void
    static let height: CGFloat = 82
    var body: some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: 8 * k) {
                HStack(spacing: 6 * k) {
                    Text(L("内存")).font(13 * k, .semibold)
                    if let u = memory.use, let w = u.mood.word { Text(w).font(11.5 * k, .semibold).foregroundStyle(u.mood == .tight ? skin.warn.style : skin.red.style) }
                    Spacer(minLength: 0)
                    if let u = memory.use { Text("\(u.used.gb) / \(Int((Double(u.total) / 1_073_741_824).rounded())) GB").font(12 * k).monospacedDigit().foregroundStyle(skin.soft) }
                    Image(systemName: "chevron.right").font(10 * k, .semibold).foregroundStyle(skin.faint)
                }.frame(height: 18 * k)
                if let u = memory.use {
                    Meter(use: u, height: 6 * k)
                    HStack(spacing: 10 * k) {
                        ForEach(Array(MemoryStatus.top(u).enumerated()), id: \.offset) { i, a in
                            if i > 0 { Spacer(minLength: 0) }
                            HStack(spacing: 4 * k) { Text(a.name).foregroundStyle(skin.soft).lineLimit(1); Text(a.size).monospacedDigit().fixedSize() }.font(12 * k)
                        }
                    }.frame(height: 16 * k)
                } else { Spacer(minLength: 0) }
            }.padding(.horizontal, 24 * k).padding(.vertical, 13 * k).frame(maxWidth: .infinity, alignment: .topLeading).contentShape(Rectangle())
        }.buttonStyle(.plain).help(L("看每个程序占多少内存，可以关掉不用的")).accessibilityLabel(L("内存")).frame(height: Self.height * k)
    }
}

/// 从桌面上弹出：每个正在运行的程序占多少内存，可以关掉
struct MemoryCard: View {
    @ObservedObject var memory: MemoryStatus
    @ObservedObject var ai: AIStatus
    let close: () -> Void
    /// 这么高以内不用滚动
    var most: CGFloat = 400
    static let width: CGFloat = 384
    @Environment(\.skin) private var skin
    /// 打开时的先后。数字一直在变，但位置不动，免得要点的时候换成了别的程序
    @State private var order: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("内存")).font(16, .semibold)
                if let m = memory.use?.mood { Text(m == .fine ? L("够用") : m == .tight ? L("偏紧，电脑可能会变慢") : L("很紧，关掉几个大的会好一些")).font(12, m == .fine ? .regular : .semibold).foregroundStyle(m == .fine ? Ink.soft : m == .tight ? Ink.orange : Ink.red) }
                Spacer(minLength: 0); CloseButton(act: close)
            }
            if let u = memory.use {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(L("已用 \(u.used.size) / \(Int((Double(u.total) / 1_073_741_824).rounded())) GB")).font(13, .medium); Spacer(minLength: 0)
                        if u.swapped > 1 << 29 { Text(L("另有 \(u.swapped.size) 挪到了硬盘")).font(12).foregroundStyle(Ink.soft).help(L("内存放不下时，系统把不常用的内容挪到硬盘上，切换程序时就会慢")) }
                    }.monospacedDigit()
                    Meter(use: u, height: 8)
                }
                Tall(most: most) { list(shown(u)) }
                Text(L("没有列出系统自己用的。程序的数字包含压缩和挪到硬盘的部分，所以加起来会超过已用内存。")).font(11.5).foregroundStyle(Ink.faint).fixedSize(horizontal: false, vertical: true)
            } else { Text(L("正在读取…")).font(13).foregroundStyle(Ink.soft) }
        }
        .foregroundStyle(Ink.text).padding(18).frame(width: Self.width)
        .onAppear { memory.watch(true) } // 卡片关掉时由 AppDelegate 停下：窗口收起以后，界面不一定会说一声
        .onChange(of: memory.use?.apps.map(\.id), initial: true) { _, l in let l = l ?? []; order = order.filter(l.contains) + l.filter { !order.contains($0) } }
    }

    /// 太小的后台程序不列
    private func shown(_ u: MemoryUse) -> [MemoryApp] {
        let place = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return u.apps.filter { $0.bundle != nil ? $0.bytes > 30 << 20 || !$0.running.isEmpty : $0.bytes > 20 << 20 }.sorted { (place[$0.id] ?? .max) < (place[$1.id] ?? .max) }
    }
    private func list(_ all: [MemoryApp]) -> some View {
        let apps = all.filter { $0.bundle != nil }, back = all.filter { $0.bundle == nil }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(apps) { row($0) }
            if !back.isEmpty {
                Text(L("后台运行的程序")).font(12, .medium).foregroundStyle(Ink.soft).padding(.top, 14).padding(.bottom, 4)
                ForEach(back) { row($0) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ a: MemoryApp) -> some View {
        let step = memory.step(a), (sub, loud) = below(a, step)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                icon(a)
                VStack(alignment: .leading, spacing: 1) {
                    Text(a.name).font(13.5, .medium).lineLimit(1).truncationMode(.middle)
                    if let sub, !loud { Text(sub).font(11.5).foregroundStyle(Ink.soft).lineLimit(1) }
                }
                Spacer(minLength: 6)
                Text(a.bytes.size).font(13).monospacedDigit().foregroundStyle(Ink.soft).fixedSize()
                buttons(a, step).frame(minWidth: 52, alignment: .trailing)
            }
            if let sub, loud { Text(sub).font(12).foregroundStyle(Ink.orange).fixedSize(horizontal: false, vertical: true).padding(.leading, 36) }
        }.padding(.vertical, 5).frame(minHeight: 36)
    }
    private func icon(_ a: MemoryApp) -> some View {
        Group {
            if let b = a.bundle { Image(nsImage: NSWorkspace.shared.icon(forFile: b)).resizable() }
            else { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Ink.fill).overlay { Image(systemName: "terminal").font(11, .medium).foregroundStyle(Ink.soft) }.padding(1.5) }
        }.frame(width: 26, height: 26).accessibilityHidden(true)
    }
    @ViewBuilder private func buttons(_ a: MemoryApp, _ step: MemoryStatus.Step?) -> some View {
        switch step {
        case nil: if a.isMe { Text(L("本 app")).font(12).foregroundStyle(Ink.faint) } else { Button(L("关闭")) { memory.ask(a) }.buttonStyle(Pill()).accessibilityLabel(L("关闭\(a.name)")) }
        case .ask: HStack(spacing: 4) { Button(L("取消")) { memory.cancel(a) }.buttonStyle(Ghost()); Button(L("确定关闭")) { memory.close(a) }.buttonStyle(Pill(main: true)) }
        case .closing, .forcing: Text(L("正在关闭…")).font(12).foregroundStyle(Ink.soft).fixedSize()
        case .stuck: HStack(spacing: 4) { Button(L("算了")) { memory.cancel(a) }.buttonStyle(Ghost()); Button(L("强制关闭")) { memory.close(a, force: true) }.buttonStyle(Pill()) }
        }
    }
    /// 名字下面的一行小字。loud：要留意的
    private func below(_ a: MemoryApp, _ step: MemoryStatus.Step?) -> (String?, Bool) {
        let ids = Set(a.procs.map(\.pid)), ses = ai.spaces.flatMap(\.sessions).filter { $0.pid.map(ids.contains) ?? false }, busy = ses.filter { $0.state == .working }.count
        switch step {
        case .ask where !ses.isEmpty: return (L("里面有 \(ses.count) 个 AI 会话\(busy > 0 ? L("，\(busy) 个正在运行") : "")，会一起停掉"), true)
        case .stuck: return (L("还没关掉，可能在等你保存。强制关闭会丢掉没保存的内容"), true)
        default: break
        }
        if let n = a.note {
            let age = Date().timeIntervalSince(a.procs[0].start)
            return ([n.folder, n.port.map { L("端口 \($0)") }, L("开了 \(AISpace.ago(age))")].compactMap { $0 }.joined(separator: " · "), false)
        }
        if !ses.isEmpty { return (L("含 \(ses.count) 个 AI 会话，占 \(a.under(Set(ses.compactMap(\.pid))).size)"), false) }
        return (!memory.demo && a.running.isEmpty ? L("只有后台部分在运行") : nil, false)
    }
}
