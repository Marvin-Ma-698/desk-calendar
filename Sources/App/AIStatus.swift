import AppKit
import Core
import CoreServices
import SwiftUI

/// AI 的额度，和各个工作区在做什么。看得见桌面时才留意；那几个文件没有变化，就什么也不做。
@MainActor final class AIStatus: ObservableObject {
    @Published private(set) var meters: [AIMeter] = []
    @Published private(set) var spaces: [AISpace] = []
    /// 正在请 Claude Code 核对额度
    @Published private(set) var checking = false
    @Published private(set) var problem: String?
    let demo: Bool
    /// 核对时用的空文件夹
    private let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DeskCalendar/usage")
    private var stream: FSEventStreamRef?
    private var looking = false, again = false
    /// Codex 的记录又大又多，变了才重新读
    private var codex: (meters: [AIMeter], sessions: [AISession], read: Date)?
    /// 上次读过的那份额度文件的修改时间
    private var stamp: Date?
    /// 上次核对的时间；上次看到有会话在运行的时间
    private var asked = Date.distantPast, active = Date.distantPast, listed = Date.distantPast

    init(demo: Bool) { self.demo = demo; if demo { sample() } }
    /// 用过 Claude Code 或 Codex 的电脑才显示
    static var installed: Bool { [AIUsage.claudeFile, AIUsage.codexSessions].contains { FileManager.default.fileExists(atPath: $0.path) } }
    static var wanted: Bool { UserDefaults.standard.object(forKey: "wpAI") as? Bool ?? true }

    /// 看得见桌面吗
    func run(_ on: Bool) {
        if let s = stream { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s); stream = nil }
        guard on, !demo, Self.wanted, Self.installed else { return }
        look()
        let paths = [AIUsage.claudeSessions, AIUsage.codexSessions].map(\.path).filter { FileManager.default.fileExists(atPath: $0) }
        var c = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        guard !paths.isEmpty, let s = FSEventStreamCreate(nil, { _, me, n, p, _, _ in
            let m = Unmanaged<AIStatus>.fromOpaque(me!).takeUnretainedValue(), p = p.assumingMemoryBound(to: UnsafePointer<CChar>.self)
            let codex = (0..<n).contains { strstr(p[$0], "/.codex/") != nil }
            MainActor.assumeIsolated { if codex { m.codex = nil }; m.look() }
        }, &c, paths as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.5, FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents)) else { return }
        FSEventStreamSetDispatchQueue(s, .main); FSEventStreamStart(s); stream = s
    }

    /// 每分钟一次：文件变了就读一下；隔得够久了就核对
    func tick(_ now: Date = Date()) {
        guard !demo, Self.wanted, stream != nil else { return }
        // 写着“正在运行”的，太久没有动静就不算了；额度也会到点恢复
        if let c = codex, now.timeIntervalSince(c.read) > (c.sessions.contains { $0.state == .working } ? 300 : 3600) { codex = nil }
        if codex == nil || Self.changed(AIUsage.claudeFile) != stamp { look() }
        if spaces.contains(where: { $0.working > 0 }) { active = now }
        if due(now), !Pressure.tight { ask(background: true) } // 电脑内存紧张时不去添乱
    }
    /// 有会话在用的时候每 15 分钟核对一次；没有人用，数字也不会变，一小时一次就够了
    func due(_ now: Date) -> Bool {
        let read = meters.filter { $0.app == "Claude" }.map(\.read).max() ?? .distantPast
        guard now.timeIntervalSince(asked) >= (problem == nil ? 900 : 1800) else { return false }
        return now.timeIntervalSince(read) >= (active > read ? 900 : 3600)
    }
    /// 点一下：马上核对
    func refresh() { if Date().timeIntervalSince(asked) > 5 { ask(background: false) } }

    private nonisolated static func changed(_ u: URL) -> Date? { (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date }
    private func look() {
        guard !looking else { again = true; return }
        looking = true
        let last = stamp, folder = folder, known = codex, retry = Date().timeIntervalSince(listed) > 300
        Task.detached(priority: .utility) { [weak self] in
            let now = Date(), at = Self.changed(AIUsage.claudeFile), claude = at == last ? [] : AIUsage.cached(), codex = known ?? { let r = AIUsage.codex(now: now); return (r.meters, r.sessions, now) }()
            var list = AIUsage.sessions(), asked = false
            // 文件的格式换了、读不出状态：改用正式的命令
            if list == nil, retry, let p = AIUsage.program { list = await AIUsage.agents(p, in: folder); asked = true }
            await self?.take(list ?? [], claude, codex, at, asked, Editors.all())
        }
    }
    private func take(_ sessions: [AISession], _ m: [AIMeter], _ c: (meters: [AIMeter], sessions: [AISession], read: Date), _ at: Date?, _ asked: Bool, _ windows: [EditorWindow]) {
        looking = false; stamp = at; if asked { listed = Date() }
        if !again { codex = c } // 读的时候又变了的话，下面会再读一次
        let new = AISpace.group((sessions + c.sessions).filter { $0.folder != folder.path }, windows); if new != spaces { spaces = new }
        merge(m + c.meters)
        if again { again = false; look() }
    }
    /// 同一家的数字，以后读到的为准
    func merge(_ new: [AIMeter]) {
        let out = ["Claude", "Codex"].flatMap { app in
            let a = meters.filter { $0.app == app }, b = new.filter { $0.app == app }
            return (b.map(\.read).max() ?? .distantPast) >= (a.map(\.read).max() ?? .distantPast) && !b.isEmpty ? b : a
        }
        if out != meters { meters = out }
    }
    private func ask(background: Bool) {
        guard !demo, !checking else { return }
        guard let p = AIUsage.program else { problem = L("没有找到 Claude Code"); asked = Date(); return }
        checking = true; asked = Date()
        Task {
            do { let m = try await AIUsage.fetch(p, in: folder, background: background); merge(m); if problem != nil { problem = nil } }
            catch { problem = L("这次没有读到新的额度：") + error.localizedDescription }
            checking = false
        }
    }

    private func sample() {
        let now = Date(), h = 3600.0
        meters = [AIMeter(app: "Claude", minutes: 300, used: 42, resets: now.addingTimeInterval(1.2 * h), read: now), AIMeter(app: "Claude", minutes: 10080, used: 25, resets: now.addingTimeInterval(110 * h), read: now)]
        func s(_ f: String, _ n: String?, _ st: AISession.State, _ ago: Double, _ why: String? = nil) -> AISession { AISession(id: f + (n ?? "-"), app: "Claude", folder: "/demo/" + f, name: n, state: st, reason: why, since: now.addingTimeInterval(-ago * 60), host: "claude-vscode") }
        spaces = AISpace.group([s(L("天气 app"), L("加上夜间模式"), .working, 26), s(L("网站"), L("修首页排版"), .waiting, 2, L("等你批准")), s(L("网站"), nil, .idle, 900), s(L("数据看板"), L("统计脚本"), .idle, 6), s(L("记账本"), L("导出表格"), .working, 190), s(L("博客"), L("整理旧文章"), .idle, 3100)])
    }
    #if DEBUG
    /// 自测用：换成别的数据
    func show(_ m: [AIMeter], _ s: [AISession]) { meters = m; spaces = AISpace.group(s) }
    #endif
}

extension AIMeter {
    /// 23:40 恢复、周二 13:00 恢复、1月17日 恢复
    func back(_ now: Date) -> String {
        guard let r = resets else { return "" }
        if r <= now { return L("已恢复") }
        let c = Calendar.current, days = c.dateComponents([.day], from: c.startOfDay(for: now), to: c.startOfDay(for: r)).day!
        return L("\((days == 0 ? "" : days == 1 ? L("明天 ", en: "tomorrow ") : days < 7 ? Fmt.weekday.string(from: r) + " " : Fmt.md.string(from: r)) + (days < 7 ? Fmt.time.string(from: r) : "")) 恢复")
    }
    func color(_ now: Date) -> Color { let l = left(now); return l <= 10 ? Ink.red : l <= 25 ? Ink.warn : Ink.green }
}
extension AISpace {
    /// 一句话：几个在等你、几个在运行。地方小时只写更要紧的那一样。wait：有没有在等你的
    static func sum(_ l: [AISpace], both: Bool = false) -> (text: String, wait: Bool) {
        let on = l.reduce(0) { $0 + $1.working }, wait = l.filter { $0.top.state == .waiting }.count, a = wait > 0 ? L("\(wait) 个在等你") : "", b = on > 0 ? L("\(on) 个在运行") : ""
        return (both && wait > 0 && on > 0 ? a + L("，") + b : a.isEmpty ? b : a, wait > 0)
    }
    static func ago(_ s: TimeInterval) -> String { let m = max(0, Int(s / 60)); return m < 60 ? L("\(m) 分") : m < 1440 ? L("\(m / 60) 小时") : L("\(m / 1440) 天") }
    /// 运行 26 分、等你批准、刚做完、空闲 3 小时
    func status(_ now: Date) -> String {
        let t = top, gone = t.since.map { now.timeIntervalSince($0) }
        switch t.state {
        case .waiting: return t.reason ?? L("等你处理")
        case .working: return gone.map { $0 < 60 ? L("运行中") : L("运行 \(Self.ago($0))") } ?? L("运行中")
        case .idle: return gone.map { $0 < 600 ? L("刚做完") : L("空闲 \(Self.ago($0))") } ?? L("空闲")
        }
    }
    func tip(_ now: Date) -> String {
        let l = sessions.prefix(6).map { s in ["· " + (s.name ?? L("还没开始的会话")), AISpace(folder: folder, sessions: [s]).status(now)].joined(separator: "  ") }
        return ([name] + l + (sessions.count > 6 ? ["…"] : []) + [L("点一下切到这个工作区")]).joined(separator: "\n")
    }
}

/// 像电池一样的圆环，中间写着是哪一种额度
struct Ring: View {
    let left: Int, label: String, color: Color, size: CGFloat
    @Environment(\.skin) private var skin
    var body: some View {
        let w = size * 0.125
        ZStack {
            Circle().stroke(Ink.line, lineWidth: w)
            if left > 0 { Circle().trim(from: 0, to: CGFloat(left) / 100).stroke(color, style: StrokeStyle(lineWidth: w, lineCap: .round)).rotationEffect(.degrees(-90)) }
            Text(label).font(.system(size: size * (label.count > 2 ? 0.2 : 0.25), weight: .semibold, design: .rounded)).foregroundStyle(skin.text)
        }.padding(w / 2).frame(width: size, height: size)
    }
}

/// 日历下面的两张卡片：左边是额度，右边是各个工作区
struct AIStrip: View {
    @ObservedObject var ai: AIStatus
    let clock: Clock
    var k: CGFloat = 1
    @State private var now = Date()
    @Environment(\.skin) private var skin
    let act: (WallAction) -> Void
    static let height: CGFloat = 118

    var body: some View {
        HStack(spacing: WallLayout.gap * k) {
            if !ai.meters.isEmpty { quota.lit(skin).padding(.horizontal, 22 * k).padding(.vertical, 12 * k).frame(maxHeight: .infinity, alignment: .top).fixedSize(horizontal: true, vertical: false).card(20 * k) }
            work.lit(skin).padding(.horizontal, 22 * k).padding(.vertical, 12 * k).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).card(20 * k)
        }
        .foregroundStyle(skin.text).onReceive(clock.$now) { now = $0 }
    }
    private func head(_ t: String, _ right: some View) -> some View {
        HStack(spacing: 6 * k) { Text(t).font(13 * k, .semibold); Spacer(minLength: 12 * k); right }.frame(height: 20 * k)
    }

    // MARK: 额度

    private var quota: some View {
        let list = Array(ai.meters.prefix(4)), apps = Set(list.map(\.app)), read = list.map(\.read).max()!
        return VStack(alignment: .leading, spacing: 10 * k) {
            head(apps.count == 1 ? list[0].app + L(" 额度") : L("AI 额度"), Button { ai.refresh() } label: {
                HStack(spacing: 4 * k) {
                    Text(ai.checking ? L("正在更新") : L("\((Calendar.current.isDate(read, inSameDayAs: now) ? Fmt.time : Fmt.md).string(from: read)) 更新")).font(11.5 * k).monospacedDigit()
                    Image(systemName: "arrow.clockwise").font(9.5 * k, .semibold)
                }.foregroundStyle(ai.problem == nil ? skin.faint : skin.warn.style)
            }.buttonStyle(Ghost(k: k)).padding(.trailing, -6 * k).disabled(ai.checking).help((ai.problem.map { $0 + "\n" } ?? "") + L("点一下马上更新")))
            HStack(spacing: 22 * k) {
                ForEach(list) { m in
                    HStack(spacing: 11 * k) {
                        Ring(left: m.left(now), label: m.short, color: m.color(now), size: 56 * k)
                        VStack(alignment: .leading, spacing: 1 * k) {
                            if apps.count > 1 || m.scope != nil { Text(m.scope ?? m.app).font(11 * k, .medium).foregroundStyle(skin.soft) }
                            HStack(alignment: .firstTextBaseline, spacing: 1 * k) {
                                Text("\(m.left(now))").font(.system(size: 23 * k, weight: .semibold, design: .rounded)).monospacedDigit()
                                Text("%").font(.system(size: 13 * k, weight: .semibold, design: .rounded)).foregroundStyle(skin.soft)
                            }
                            Text(m.back(now)).font(11.5 * k).monospacedDigit().foregroundStyle(skin.soft)
                        }.fixedSize()
                    }
                    .help(L("\(m.app) \(m.span)\(m.scope.map { L("（\($0)）") } ?? "")额度：还剩 \(m.left(now))%\n") + (m.resets.map { L("\(Fmt.when($0)) 恢复\n") } ?? "") + L("\(Fmt.when(m.read)) 读到"))
                }
            }
        }
    }

    // MARK: 工作区

    private var work: some View {
        let (sum, wait) = AISpace.sum(ai.spaces)
        return VStack(alignment: .leading, spacing: 5 * k) {
            head(L("AI 工作区"), Button { act(.spaces) } label: {
                HStack(spacing: 7 * k) {
                    Text(sum).font(11.5 * k, wait ? .semibold : .regular).foregroundStyle(wait ? skin.warn.style : skin.faint)
                    HStack(spacing: 3 * k) { Text(L("全部")).font(11.5 * k, .medium); Image(systemName: "chevron.right").font(9 * k, .semibold) }
                }
            }.buttonStyle(Ghost(k: k)).padding(.trailing, -6 * k).help(L("查看全部工作区")))
            if ai.spaces.isEmpty { Text(L("没有开着的 AI 会话")).font(13 * k).foregroundStyle(skin.soft).frame(height: 24 * k) } else {
                GeometryReader { g in
                    let cols = max(1, Int((g.size.width + 28 * k) / (228 * k))), w = (g.size.width - CGFloat(cols - 1) * 28 * k) / CGFloat(cols)
                    let (rows, n) = Self.fit(ai.spaces.count, cols), high: CGFloat = 72 / CGFloat(rows), shown = Array(ai.spaces.prefix(n)), rest = Array(ai.spaces.dropFirst(n))
                    HStack(alignment: .top, spacing: 28 * k) {
                        ForEach(0..<cols, id: \.self) { c in
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(Array(shown.dropFirst(c * rows).prefix(rows))) { s in Button { act(.space(s)) } label: { line(s) }.buttonStyle(Row(k: k, pad: (high - 16) / 2)).help(s.tip(now)) }
                                if c == cols - 1, !rest.isEmpty {
                                    Button { act(.spaces) } label: { Text(Self.more(rest) + " ›").font(12 * k).foregroundStyle(skin.soft).frame(height: 16 * k) }.buttonStyle(Row(k: k, pad: (high - 16) / 2)).help(rest.map { $0.name + "  " + $0.status(now) }.joined(separator: "\n") + L("\n点一下查看全部"))
                                }
                            }.frame(width: w, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
    /// 每列三行，放不下就排四行；还放不下，最后一格写剩下的有几个。返回行数和直接列出来的个数
    static func fit(_ n: Int, _ cols: Int) -> (rows: Int, shown: Int) {
        let rows = n > cols * 3 ? 4 : 3
        return (rows, n > cols * rows ? cols * rows - 1 : n)
    }
    /// 没列出来的里面有还在运行的，要说清楚
    static func more(_ rest: [AISpace]) -> String {
        let wait = rest.filter { $0.top.state == .waiting }.count, on = rest.filter { $0.top.state == .working }.count
        return L("另外 \(rest.count) 个") + (wait + on == 0 ? L("空闲") : (wait > 0 ? L("，\(wait) 个在等你") : "") + (on > 0 ? L("，\(on) 个在运行") : ""))
    }
    private func line(_ s: AISpace) -> some View {
        let t = s.top, more = s.working > 1 ? L("\(s.working) 个在运行") : nil
        return HStack(spacing: 8 * k) {
            StateDot(state: t.state, size: 7 * k)
            Text(s.name).font(13 * k, .medium).lineLimit(1).layoutPriority(1)
            if let n = t.name, n != s.name { Text(n).font(12 * k).foregroundStyle(skin.faint).lineLimit(1) }
            Spacer(minLength: 4 * k)
            Text(more ?? s.status(now)).font(12 * k, t.state == .waiting ? .semibold : .regular).monospacedDigit().foregroundStyle(t.state == .waiting ? skin.warn.style : skin.soft).fixedSize()
        }.frame(height: 16 * k)
    }
}
