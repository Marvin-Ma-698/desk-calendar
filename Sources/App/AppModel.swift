import AppKit
import Core
import Network
import SwiftUI

/// 从壁纸点进大窗口时要显示哪一天
struct Jump: Equatable { let id = UUID(); var date: Date; var mode: ViewMode }

@MainActor final class AppModel: ObservableObject {
    let calendar: CalendarStore
    let ai: AIStatus
    let memory: MemoryStatus
    /// AI 助手。用到时才建
    private(set) lazy var chat = Assistant(self)
    let demo: Bool
    @Published var config: ScanConfig { didSet { if !demo, let d = try? JSONEncoder().encode(config) { UserDefaults.standard.set(d, forKey: "scanConfig") }
        if config.intervalMinutes != oldValue.intervalMinutes { schedule() } } }
    @Published private(set) var state = ScanState()
    /// 正在读取的邮箱
    @Published private(set) var reading: String?
    @Published private(set) var scanning = false
    @Published private(set) var progress = ""
    @Published private(set) var problems: [String] = []
    @Published private(set) var summary = ""
    @Published var hasClaudeKey = false
    @Published var jump: Jump?
    private var task: Task<Void, Never>?
    private var stateBroken = false
    /// 扫完以后马上再来一次
    private(set) var again = false
    private var scheduler: NSBackgroundActivityScheduler?, settled = false
    /// 上次扫描结束的时间，没扫成也算：否则每次露出桌面都会从头再试一遍
    private var tried = Date.distantPast, told = Date.distantPast
    /// 让系统的解析器崩溃、已经跳过的文件
    private var skipped: [String] = []
    private let network = NWPathMonitor()
    private let stateURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DeskCalendar/state.json")

    init(demo: Bool) {
        self.demo = demo
        calendar = CalendarStore(demo: demo); ai = AIStatus(demo: demo); memory = MemoryStatus(demo: demo)
        config = ScanConfig()
        if demo { loadDemo(); return }
        config = Self.savedConfig()
        if config.homeZone == nil { config.homeZone = TimeZone.current.identifier }
        do { state = try ScanState.load(stateURL) } catch {
            // 不覆盖读不出来的旧文件，改名留作备份
            let bak = stateURL.deletingPathExtension().appendingPathExtension("broken-\(Int(Date().timeIntervalSince1970)).json")
            do { try FileManager.default.moveItem(at: stateURL, to: bak); problems = [L("待确认列表读取失败，旧文件已备份为 \(bak.lastPathComponent)")] }
            catch { stateBroken = true; problems = [L("待确认列表读取失败，这次运行的结果不会保存")] }
        }
        rezone()
        network.start(queue: .global(qos: .utility))
        hasClaudeKey = UserDefaults.standard.bool(forKey: "hasClaudeKey") // 启动时不去读钥匙串，免得一登录就弹窗
        // 识别规则更新过：稍后自动重新识别。用 Claude 识别的不重来，那要花钱
        if !(config.useClaude && hasClaudeKey), state.renew() { state.lastScan = .distantPast; persist() }
        schedule()
        // 开机时已经过了时间的，等别的程序都启动完了再扫
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in MainActor.assumeIsolated { self?.settled = true; self?.autoScan() } }
    }

    // MARK: 没存的内容

    /// 编辑窗口点别处就会关，填了一半的先记在这里，下次打开同一条、同一天接着填。退出 app 就没有了
    private var typed: [String: (first: CalEvent, now: CalEvent)] = [:]
    func keep(_ d: Draft) { typed[d.key] = d.event == d.first ? nil : (d.first, d.event) }
    func forget(_ d: Draft) { typed[d.key] = nil }
    func resume(_ d: Draft) -> Draft {
        guard let t = typed[d.key] else { return d }
        // 已有的日程后来在别处改过，就不用旧的
        guard d.first.id.isEmpty || t.first == d.first else { typed[d.key] = nil; return d }
        var x = d; x.event = t.now; x.kept = true; return x
    }

    static func savedConfig() -> ScanConfig {
        UserDefaults.standard.data(forKey: "scanConfig").flatMap { try? JSONDecoder().decode(ScanConfig.self, from: $0) } ?? ScanConfig()
    }

    var pending: [Candidate] {
        let t = Calendar.current.startOfDay(for: Date())
        let ex = existing
        return state.candidates.filter {
            guard $0.status == .pending && $0.end >= t else { return false }
            if case .same = Cleanup.match($0, in: ex) { return false } // 日历里已经有了，例如邮箱自动加入的邀请
            return true
        }.sorted { $0.start < $1.start }
    }
    var existing: [Cleanup.Existing] { calendar.events.map { .init(id: $0.id, title: EventNames.canonical($0.title), notes: $0.notes, start: $0.start, end: $0.end, allDay: $0.allDay, calendar: $0.source) } }
    /// 这一周里自动加入、还在日历上、还没过去的，新加的在前
    var added: [Candidate] {
        let t = Calendar.current.startOfDay(for: Date()), week = Date().addingTimeInterval(-7 * 86400)
        return state.candidates.filter { c in c.status == .accepted && (c.added ?? .distantPast) > week && c.end >= t && calendar.find(c.eventID, title: c.title, start: c.start) != nil }
            .sorted { ($1.added!, $0.start) < ($0.added!, $1.start) }
    }
    /// 一天之内自动加入的有几条，显示在桌面上
    var fresh: Int { let t = Date().addingTimeInterval(-86400); return added.filter { $0.added! > t }.count }
    /// 日历里的这条是从哪封邮件来的
    func source(of e: CalEvent) -> Candidate? {
        guard !e.id.isEmpty else { return nil }
        return state.candidates.first { c in c.status == .accepted && (c.eventID.map { e.id == $0 || e.id.hasPrefix($0 + "|") } ?? false || (abs(c.start.timeIntervalSince(e.start)) < 60 && EventNames.canonical(c.title) == EventNames.canonical(e.title))) }
    }
    /// 电脑换了时区
    func rezone() { for i in state.candidates.indices { state.candidates[i].anchor(to: .current) } }
    var cost: Double {
        state.usage.reduce(0) { s, u in
            guard let m = ClaudeExtractor.models.first(where: { $0.id == u.key }) else { return s }
            return s + Double(u.value.input) / 1e6 * m.input + Double(u.value.output) / 1e6 * m.output
        }
    }
    private func persist() {
        guard !demo, !stateBroken else { return }
        do { try state.save(stateURL) } catch { problems.append(L("无法保存待确认列表：\(error.localizedDescription)")) }
    }

    func setStatus(_ c: Candidate, _ s: Candidate.Status) {
        guard let i = state.candidates.firstIndex(where: { $0.id == c.id }) else { return }
        state.candidates[i].status = s; persist()
    }
    /// l：用哪种语言写
    func event(from c: Candidate, _ l: Language = .now) -> CalEvent {
        var e = calendar.blank(at: c.start, allDay: c.allDay)
        e.title = EventNames.shown(c.title, l); e.end = c.end; e.location = c.location
        e.notes = [c.notes, Self.source(c.sourceTitle, l)].filter { !$0.isEmpty }.joined(separator: "\n")
        return e
    }
    /// 备注最后一行写着是从哪里来的
    static func source(_ title: String, _ l: Language = .now) -> String { ("来源：\(title)" as Said).text(l) }
    static func isSource(_ line: String) -> Bool { Language.allCases.contains { line.hasPrefix(source("", $0)) } }
    /// 同一班机票的时间改了：日历里原来的那一条
    func moved(_ c: Candidate) -> CalEvent? {
        guard case .moved(let id) = Cleanup.match(c, in: existing) else { return nil }
        return calendar.events.first { $0.id == id }
    }
    /// 同一时刻日历里已经有的别的安排
    func clash(_ c: Candidate) -> CalEvent? {
        guard case .busy(let id) = Cleanup.match(c, in: existing) else { return nil }
        return calendar.events.first { $0.id == id }
    }
    @discardableResult func accept(_ c: Candidate) -> Bool {
        var e = event(from: c)
        if let old = moved(c), old.editable { e.id = old.id; e.calendarID = old.calendarID } // 改原来的那一条，不再加一条
        guard calendar.save(e) else { return false }
        accepted(c); return true
    }
    func accepted(_ c: Candidate) {
        guard let i = state.candidates.firstIndex(where: { $0.id == c.id }) else { return }
        state.candidates[i].status = .accepted; state.candidates[i].eventID = calendar.savedID; persist()
    }
    /// 助手从一封信里加进日历的：和扫描找到的记在一起。编辑窗口里能看原文，扫描时也不会再加一条
    func remember(_ m: FoundMail, _ e: CalEvent) {
        var c = Candidate(title: e.title, start: e.start, end: e.end, allDay: e.allDay, location: e.location, notes: "", kind: .mail, sourceKey: m.key, sourceTitle: m.subject, sourceLink: m.link, snippet: "", lowConfidence: false)
        c.mail = MailText(from: m.from, date: m.date, text: m.text); c.zone = TimeZone.current.identifier
        let i = state.candidates.firstIndex { $0.isSame(as: c) } ?? { state.candidates.append(c); return state.candidates.count - 1 }()
        state.candidates[i].status = .accepted; state.candidates[i].eventID = calendar.savedID; persist()
    }
    /// 撤销自动加入：从日历里删掉，以后也不再提示
    func undoAdd(_ c: Candidate) {
        if let e = calendar.find(c.eventID, title: c.title, start: c.start), !calendar.delete(e) { return }
        setStatus(c, .dismissed)
    }
    /// 把确定的都加进日历，返回加了几条
    private func autoAdd() -> Int {
        guard config.autoAdd ?? true, calendar.access == .granted else { return 0 }
        var n = 0
        for c in state.ready(Date()) {
            // 同一份通知里的几件事，各是各的，不互相比
            let own = Set(state.candidates.filter { $0.status == .accepted && $0.sourceKey == c.sourceKey && $0.id != c.id }.compactMap(\.eventID))
            let others = existing.filter { e in !own.contains { e.id == $0 || e.id.hasPrefix($0 + "|") } }
            guard !c.tooFresh(Date()), Cleanup.match(c, in: others) == .none, calendar.save(event(from: c)), let i = state.candidates.firstIndex(where: { $0.id == c.id }) else { continue }
            state.candidates[i].status = .accepted; state.candidates[i].eventID = calendar.savedID; state.candidates[i].added = Date(); n += 1
        }
        return n
    }
    /// 加进日历之后你没有改过的，返回日历里的那一条
    private func untouched(_ c: Candidate) -> CalEvent? {
        guard let e = calendar.find(c.eventID, title: c.title, start: c.start), e.editable else { return nil }
        // 加进去以后可能换过界面的语言
        return Language.allCases.contains { l in
            let was = event(from: c, l); return e.title == was.title && abs(e.start.timeIntervalSince(was.start)) < 60 && e.end == was.end && e.notes == was.notes && e.location == was.location
        } ? e : nil
    }
    /// 规则改好以后，把以前自动加错的从日历里撤掉：现在看得出是随你去不去的。每一版规则只查一次，返回撤了几条
    private func withdraw() -> Int {
        guard state.checked != Scanner.rules, calendar.access == .granted else { return 0 }
        state.checked = Scanner.rules
        return state.candidates.filter { $0.status == .accepted && $0.added != nil && Composer.isOptional($0) }.reduce(0) { n, c in
            guard let e = untouched(c), calendar.delete(e) else { return n }
            setStatus(c, .dismissed); return n + 1
        }
    }
    /// 以前加入日历的，现在读得更准了：你没改过的，换成新的名字、结束时间和备注
    private func improve(_ found: [Candidate]) -> Int {
        var n = 0
        for f in found where f.sure == true {
            guard let i = state.candidates.firstIndex(where: { $0.status == .accepted && $0.kind == f.kind && (f.kind == .file ? $0.sourceLink == f.sourceLink : $0.sourceKey == f.sourceKey) && $0.isSame(as: f) }) else { continue }
            let o = state.candidates[i], new = event(from: f)
            guard o.title != f.title || o.end != f.end, !(o.end == f.end && Cleanup.clipped(f.title, o.title)), var e = untouched(o) else { continue }
            e.title = new.title; e.end = new.end; e.notes = new.notes; e.location = new.location
            guard calendar.save(e) else { continue }
            var c = f; c.id = o.id; c.status = .accepted; c.added = o.added; c.eventID = calendar.savedID
            state.candidates[i] = c; n += 1
        }
        return n
    }

    func setClaudeKey(_ k: String) throws {
        let k = k.trimmingCharacters(in: .whitespacesAndNewlines)
        try Keychain.set("claude", k.isEmpty ? nil : k)
        hasClaudeKey = !k.isEmpty; UserDefaults.standard.set(hasClaudeKey, forKey: "hasClaudeKey")
    }
    /// 保存连接好的邮箱，并马上读一次
    func connect(_ a: MailAccount, secret: String) throws {
        var c = config; let a = c.connect(a)
        if !demo { try Keychain.set(a.secretName, secret) }
        config = c; scan()
    }
    /// id 是邮箱账号的编号，或者转发邮箱的地址
    func removeMail(_ id: String) {
        if let a = config.accounts.first(where: { $0.id == id }) { if !demo { try? Keychain.set(a.secretName, nil) }; config.accounts.removeAll { $0.id == id } }
        else { config.forwards?.removeAll { $0.id == id } }
        state.mail?[id] = nil; persist()
    }
    /// 记下用户在网页上设好的自动转发
    func addForward(_ email: String, to: String) { config.addForward(email, to: to) }
    /// 用命令行连接了邮箱之后
    func reloadConfig() {
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication); Keychain.reload()
        config = Self.savedConfig(); scan()
    }

    /// 定时扫描交给系统安排，它会挑省电的时候。自己每分钟醒来看一次的话，处理器一直睡不踏实
    private func schedule() {
        scheduler?.invalidate(); scheduler = nil
        guard !demo, config.intervalMinutes > 0 else { return }
        let s = NSBackgroundActivityScheduler(identifier: "local.deskcalendar.app.scan")
        s.repeats = true; s.interval = Double(config.intervalMinutes) * 60; s.tolerance = s.interval / 4; s.qualityOfService = .utility
        s.schedule { [weak self] done in
            Task { @MainActor in
                let ok = self?.autoScan() ?? true
                await self?.task?.value
                done(ok ? .finished : .deferred)
            }
        }
        scheduler = s
    }
    /// 连接过邮箱或点过“扫描”之后才会自动进行。还没联网时返回 false，让系统过一会儿再问；省电模式下不自动扫描
    @discardableResult func autoScan() -> Bool {
        guard settled, !scanning, scanDue(last: state.lastScan.map { max($0, tried) }, minutes: config.intervalMinutes), !ProcessInfo.processInfo.isLowPowerModeEnabled else { return true }
        guard network.currentPath.status == .satisfied else { return false }
        scan(quietly: true)
        return true
    }
    /// quietly：自动扫描，慢慢来，不和别的程序抢
    func scan(everything: Bool = false, quietly: Bool = false) {
        #if DEBUG
        if demo { tries += 1 }
        #endif
        guard !demo else { return }
        if scanning { again = true; return } // 正在扫描时又连接了邮箱：扫完再来一次
        if everything { state.processed = []; for f in config.forwards ?? [] { state.mail?[f.id] = nil } }
        scanning = true; problems = []; summary = ""; progress = L("准备扫描")
        let cfg = config, done = state.processed, wantClaude = cfg.useClaude && hasClaudeKey
        let understand = Date().timeIntervalSince(state.busySince ?? Date()) < 86400 // 忙了一整天的话，先按规则找，免得一直没有结果
        task = Task {
            do {
                let job = try await Task.detached(priority: .utility) { () -> ScanJob in // 读钥匙串可能要等用户点“允许”，不能卡住界面
                    guard wantClaude || !cfg.accounts.isEmpty else { return ScanJob(config: cfg, processed: done, secrets: [:], claudeKey: nil, understand: understand) }
                    guard let all = try? Keychain.all() else { throw AppError(L("没有读取钥匙串的权限，这次没有扫描。系统询问时请点“始终允许”。")) }
                    // 不改用本机识别：那样这些内容会被记成“处理过”，以后不再交给 Claude
                    if wantClaude && all["claude"] == nil { throw AppError(L("钥匙串里没有 Claude API key，请在设置里重新填写。")) }
                    return ScanJob(config: cfg, processed: done, secrets: all.filter { k, _ in cfg.accounts.contains { $0.secretName == k } }, claudeKey: wantClaude ? all["claude"] : nil, understand: understand)
                }.value
                finish(try await ScanWorker.run(job, Bundle.main.executableURL!, background: quietly, on: hear), cfg.model)
            } catch let e as ScanStopped {
                if let f = e.file { // 这个文件让系统的解析器崩溃了：跳过它，接着扫别的
                    state.processed.insert(f); persist(); again = true
                    skipped.append(URL(fileURLWithPath: f.split(separator: "|").dropFirst().dropLast(2).joined(separator: "|")).lastPathComponent)
                } else { problems = [L("扫描意外中断，下次会重新扫描")] }
            } catch { problems = [error.localizedDescription] }
            scanning = false; reading = nil; progress = ""; tried = Date(); Self.tidy()
            if again { again = false; scan(quietly: quietly) }
        }
    }
    /// 有几封因为电脑忙没读：过十分钟，等内存不紧张了就补读，不用等到下一次定时扫描
    private func retry() {
        guard !waiting else { return }
        waiting = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pause) { [weak self] in MainActor.assumeIsolated {
            guard let self else { return }
            self.waiting = false
            guard self.state.busySince != nil, !self.scanning else { return }
            if Self.tight() || ProcessInfo.processInfo.isLowPowerModeEnabled { self.retry() } else { self.scan(quietly: true) }
        } }
    }
    private var waiting = false
    static var pause = 600.0, tight: () -> Bool = { Pressure.tight }
    /// 扫描完、关掉窗口以后，把空出来的内存还给系统
    static func tidy() { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { malloc_zone_pressure_relief(nil, 0) } }
    #if DEBUG
    /// 自测用：示例数据不会真的扫描，只数一数想扫几次
    private(set) var tries = 0
    /// 自测用：假装刚换了新的规则
    func forgetRules() { state.checked = nil }
    /// 量内存用：假装正在扫描
    func rehearse(_ t: String?) { scanning = t != nil; if let t { hear(.progress(t)) } }
    #endif
    private func hear(_ m: ScanMessage) {
        switch m {
        case .progress(let t): if Date().timeIntervalSince(told) >= 1 { told = Date(); progress = t } // 每变一次，桌面就要重画一次
        case .mail(let id, let e): note(id, e)
        case .secret(let n, let v): Task.detached { try? Keychain.set(n, v) }
        default: break
        }
    }
    /// 读完一个邮箱就更新它的状态，不等全部扫描结束
    private func note(_ id: String, _ e: MailEvent) {
        var s = state.mail?[id] ?? MailStatus()
        switch e {
        case .reading: if scanning { reading = id }; return
        case .done(let n): s = MailStatus(checked: Date(), count: n)
        case .failed(let m): s.error = m
        }
        if reading == id { reading = nil }
        state.mail = (state.mail ?? [:]).merging([id: s]) { $1 }
    }
    /// 扫描完了：更新待确认列表，把确定的加进日历
    func finish(_ r: ScanReport, _ model: String) {
        calendar.reload() // 藏在别的窗口后面时，日历可能还没有更新
        let back = withdraw(), better = improve(r.found), before = Set(state.candidates.map(\.id))
        state.take(r)
        rezone() // 扫描的时候可能正好换了时区
        let auto = autoAdd(), added = state.candidates.filter { !before.contains($0.id) && $0.status == .pending }.count
        state.busySince = r.busy ? state.busySince ?? Date() : nil
        // 过去很久的不用再留着；读过的邮件不会再读，所以它们也不会再出现
        state.candidates.removeAll { $0.end < Date().addingTimeInterval(-60 * 86400) }
        for (id, f) in r.forwarded {
            let o = state.mail?[id] ?? MailStatus()
            state.mail = (state.mail ?? [:]).merging([id: MailStatus(checked: [o.checked, f.checked].compactMap { $0 }.max(), count: o.count + f.count)]) { $1 }
        }
        // 已经移除，或者从转发改成直连的，不再留着旧的状态
        let ids = Set(config.accounts.map(\.id) + (config.forwards ?? []).map(\.id)); state.mail = state.mail?.filter { ids.contains($0.key) }
        state.processed.formUnion(r.processed)
        state.usage[model, default: ClaudeUsage()].input += r.usage.input
        state.usage[model, default: ClaudeUsage()].output += r.usage.output
        state.lastScan = Date()
        persist()
        if r.busy { retry() }
        problems = skipped.map { L("“\($0)”没能读取，已经跳过") } + r.problems; skipped = []
        // 邮件很多，一次没读完：接着读。用 Claude 时等下一次，每次最多花多少钱是你定的
        if (r.left ?? 0) > 0 && !r.busy && !r.processed.isEmpty && !(config.useClaude && hasClaudeKey) { again = true }
        summary = L("读了 \(r.mails) 封新邮件、\(r.files) 个文件") + (auto > 0 ? L("，自动加入 \(auto) 条") : "") + (better > 0 ? L("，改好 \(better) 条的名字") : "") + (back > 0 ? L("，撤回 \(back) 条随你去不去的") : "") + (added > 0 || auto + better == 0 ? L("，新增 \(added) 条待确认") : "") + (r.deferred > 0 ? L("；还有 \(r.deferred) 份留到下次") : "")
            + (r.clipped > 0 ? L("；\(r.clipped) 份内容日期太多，只看了前面一部分") : "")
    }

    func openSource(_ c: Candidate) {
        if c.kind == .file { NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: c.sourceLink)]) }
        else if let u = URL(string: c.sourceLink), u.scheme == "https" { NSWorkspace.shared.open(u) }
    }

    private func loadDemo() {
        hasClaudeKey = true
        config.accounts = [MailAccount(provider: .gmail, email: "you@gmail.com"), MailAccount(provider: .netease163, email: "you@163.com"), MailAccount(provider: .qq, email: "you@qq.com")]
        config.forwards = [Forward(email: "you@outlook.com", to: "you@gmail.com")]
        state.mail = Dictionary(uniqueKeysWithValues: zip(config.accounts.map(\.id), [160, 40, 83].map { MailStatus(checked: Date().addingTimeInterval(-900), count: $0) }))
        state.mail?["you@outlook.com"] = MailStatus(checked: Date().addingTimeInterval(-7200), count: 3)
        let c = Calendar.current, t = c.startOfDay(for: Date())
        func add(_ day: Int, _ h: Double, _ title: String, _ k: SourceKind, _ src: String, low: Bool = false) {
            let s = c.date(byAdding: .day, value: day, to: t)!.addingTimeInterval(h * 3600)
            state.candidates.append(Candidate(title: title, start: s, end: s.addingTimeInterval(3600), allDay: h == 0, location: "", notes: "", kind: k, sourceKey: title,
                                              sourceTitle: src, sourceLink: "", snippet: L("……请于当天准时参加，具体安排如下……"), lowConfidence: low))
            if k == .mail { state.candidates[state.candidates.count - 1].mail = MailText(from: L("活动组 <events@example.org>"), date: Date().addingTimeInterval(-86400), text: L("各位好：\n\n兹定于\(Fmt.md.string(from: s)) \(Fmt.time.string(from: s)) 召开线上说明会，请准时参加。\n\n会议链接会在当天上午发到各位的邮箱。")) }
        }
        add(5, 14, L("线上说明会"), .mail, L("【通知】线上说明会安排")); add(8, 0, L("截止：报销材料提交"), .file, L("报销说明.pdf"), low: true)
        // 自动加入的机票
        let t0 = c.date(byAdding: .day, value: 4, to: t)!.addingTimeInterval(19.5 * 3600)
        var f = Candidate(title: L("坐飞机去巴黎"), start: t0, end: t0.addingTimeInterval(170 * 60), allDay: false, location: L("伦敦希思罗机场 T5"), notes: L("XX0123  19:30 伦敦希思罗机场 T5 → 22:20 巴黎戴高乐机场 T2（都是当地时间）"), kind: .mail,
                          sourceKey: "ticket", sourceTitle: L("机票订单确认（附件：行程单）"), sourceLink: "", snippet: "", lowConfidence: true)
        f.sure = true; f.mail = MailText(from: L("示例旅行网 <noreply@example.com>"), date: Date().addingTimeInterval(-7200), text: L("您的机票已经订好！\n\n1: 伦敦 - 巴黎 | \(Fmt.md.string(from: t0))\n19:30 LHR 希思罗机场 T5\n示例航空 XX0123 | 经济舱\n22:20 CDG 戴高乐机场 T2"))
        state.candidates.append(f); _ = autoAdd()
        summary = L("读了 12 封新邮件、34 个文件，自动加入 1 条，新增 2 条待确认")
    }
    /// 预览用：一个邮箱连不上，一个正在读，一个还没读过
    func demoTrouble() {
        let a = config.accounts.map(\.id)
        state.mail?[a[1]] = MailStatus(checked: Date().addingTimeInterval(-86400), error: L("登录失败：授权码不对，或者已经在网页上删掉了"), count: 40)
        state.mail?[a[2]] = nil; state.mail?["you@outlook.com"] = nil; reading = a[0]; problems = [L("无法读取文件夹：Documents")]
    }
}
