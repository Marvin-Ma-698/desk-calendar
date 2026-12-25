import AppKit
import Core
import SwiftUI

/// 会话的状态：在运行是绿点，等你处理是橙点，空闲是空心圈
struct StateDot: View {
    let state: AISession.State, size: CGFloat
    @Environment(\.skin) private var skin
    var body: some View {
        Circle().fill(state == .idle ? Color.clear : state == .waiting ? Ink.warn : Ink.green).overlay { if state == .idle { Circle().strokeBorder(skin.faint, lineWidth: size * 0.19) } }.frame(width: size, height: size)
    }
}

/// 从桌面上弹出：全部 AI 工作区和每个会话在做什么，还有没开 AI 的编辑器窗口。点一下切过去
struct SpacesCard: View {
    @ObservedObject var ai: AIStatus
    /// 编辑器里开着、但没有 AI 会话的窗口
    let others: [Desk.Place]
    let open: (AISpace) -> Void, jump: (Desk.Place) -> Void, close: () -> Void
    /// 这么高以内不用滚动
    var most: CGFloat = 520
    static let width: CGFloat = 372
    private var now: Date { Date() }

    var body: some View {
        let (sum, wait) = AISpace.sum(ai.spaces, both: true)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("AI 工作区")).font(16, .semibold)
                Text(sum).font(12, wait ? .semibold : .regular).foregroundStyle(wait ? Ink.orange : Ink.soft)
                Spacer(minLength: 0); CloseButton(act: close)
            }
            Tall(most: most) { list }
        }.foregroundStyle(Ink.text).padding(18).frame(width: Self.width)
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: 2) {
            if ai.spaces.isEmpty { Text(L("没有开着的 AI 会话")).font(13).foregroundStyle(Ink.soft).padding(.vertical, 6) }
            ForEach(ai.spaces) { s in Button { open(s) } label: { row(s) }.buttonStyle(Row(pad: 6)).help(L("切到这个工作区")) }
            if !others.isEmpty {
                Text(L("其他打开的窗口")).font(12, .medium).foregroundStyle(Ink.soft).padding(.top, 12).padding(.bottom, 2)
                ForEach(others) { p in
                    Button { jump(p) } label: {
                        HStack(spacing: 9) { Image(systemName: "macwindow").font(11).foregroundStyle(Ink.faint).frame(width: 8); Text(p.name).font(13.5).lineLimit(1); Spacer(minLength: 0) }
                    }.buttonStyle(Row(pad: 5)).help(L("切到这个窗口"))
                }
            }
        }.padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
    }
    private func row(_ s: AISpace) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 9) {
                StateDot(state: s.top.state, size: 8)
                Text(s.name).font(13.5, .semibold).lineLimit(1)
                Spacer(minLength: 6)
                if s.sessions.count > 1 { Text(s.working > 1 ? L("\(s.working) 个在运行") : L("\(s.sessions.count) 个会话")).font(12).foregroundStyle(Ink.soft).fixedSize() } else { state(s, s.top) }
            }
            // 只有一个会话时，名字和工作区一样就不再写一遍
            if s.sessions.count > 1 || s.top.name.map({ $0 != s.name }) ?? false {
                ForEach(s.sessions) { x in
                    HStack(spacing: 7) {
                        if s.sessions.count > 1 { StateDot(state: x.state, size: 5.5) }
                        Text(x.name ?? L("还没开始的会话")).font(12.5).foregroundStyle(Ink.soft).lineLimit(1)
                        Spacer(minLength: 6)
                        if s.sessions.count > 1 { state(s, x) }
                    }.padding(.leading, 17)
                }
            }
        }
    }
    private func state(_ s: AISpace, _ x: AISession) -> some View {
        Text(AISpace(folder: s.folder, sessions: [x]).status(now)).font(12, x.state == .waiting ? .semibold : .regular).monospacedDigit().foregroundStyle(x.state == .waiting ? Ink.orange : x.state == .working ? Ink.soft : Ink.faint).fixedSize()
    }
}

/// 切到别的 app 的窗口
enum Desk {
    /// 一个编辑器里开着的一个窗口
    struct Place: Identifiable, Equatable { let app: URL, window: EditorWindow; var id: String { window.target.path }; var name: String { window.name } }
    /// 正在运行的编辑器现在开着的窗口
    static func places() -> [Place] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleURL).flatMap { u in (Editors.store(u).map(Editors.windows) ?? []).map { Place(app: u, window: $0) } }
    }
    /// 点一个工作区以后去哪里
    enum Way: Equatable { case window(app: URL, target: URL), app(URL), folder(URL) }
    /// owner：会话在哪个 app 里；codex：Codex 装在哪里。编辑器里找得到窗口就切到那个窗口，找不到就只切到那个 app，不会新开一个
    static func way(_ s: AISpace, owner: URL?, codex: URL?, _ all: [Place]) -> Way {
        let mine = owner.map { o in all.filter { $0.app.standardizedFileURL == o.standardizedFileURL } } ?? all
        if s.top.app == "Codex", let codex { return .app(codex) }
        if owner == nil || !mine.isEmpty, let w = Editors.find(s.folder, mine.map(\.window)), let p = mine.first(where: { $0.window == w }) { return .window(app: p.app, target: w.target) }
        return owner.map(Way.app) ?? .folder(URL(fileURLWithPath: s.folder))
    }
    @MainActor static func go(_ w: Way) {
        let n = NSWorkspace.shared, c = NSWorkspace.OpenConfiguration()
        switch w {
        case .window(let app, let target): n.open([target], withApplicationAt: app, configuration: c) // 编辑器看到这个工作区已经开着，会切过去
        case .app(let u): n.openApplication(at: u, configuration: c)
        case .folder(let u): n.open(u)
        }
    }
    /// 这个进程是在哪个 app 里打开的：一层层往上找，直到有窗口的 app
    static func owner(_ pid: Int32) -> NSRunningApplication? {
        var p = pid
        for _ in 0..<12 where p > 1 {
            if let a = NSRunningApplication(processIdentifier: p), a.activationPolicy == .regular { return a }
            var i = kinfo_proc(), n = MemoryLayout<kinfo_proc>.stride, mib = [CTL_KERN, KERN_PROC, KERN_PROC_PID, p]
            guard sysctl(&mib, 4, &i, &n, nil, 0) == 0, n > 0 else { return nil }
            p = i.kp_eproc.e_ppid
        }
        return nil
    }
}
