import AppKit
import Core
import SwiftUI
import UniformTypeIdentifiers

/// 和 AI 助手的对话，以及它对日历做的事。对话只在内存里，不写到硬盘上
@MainActor final class Assistant: ObservableObject {
    /// 对日历做的一件事
    struct Card: Identifiable, Equatable {
        enum Kind { case add, change, delete }
        /// asking：等你点头；done：做好了；undone：又撤销了；skipped：不用做；had：日历里本来就有
        enum State { case asking, done, undone, skipped, had }
        let id = UUID()
        var kind: Kind, state = State.asking
        /// 动手之前的样子（改和删）；动手之后的样子（加和改）
        var old: CalEvent?, new: CalEvent?
        /// 要提醒的，例如和别的安排撞在一起；没有做成的原因
        var note: String?, failed: String?
        /// 从哪封信里来的
        var mail: FoundMail?
        var event: CalEvent { new ?? old! }
    }
    struct Line: Identifiable {
        /// note：换了模型这样的说明，不算对话
        enum Who { case me, answer, trouble, note }
        let id = UUID()
        var who: Who, text = "", pictures: [NSImage] = [], cards: [Card] = [], events: [CalEvent] = []
        /// 根据哪几封信回答的
        var mails: [FoundMail] = []
    }
    /// 准备发出去的一张图：缩小过的几页，和显示用的小图
    struct Picture: Identifiable { let id = UUID(); let pages: [Data], small: NSImage }
    static let most = 4

    @Published private(set) var lines: [Line] = []
    @Published var draft = ""
    @Published private(set) var pictures: [Picture] = []
    @Published private(set) var busy = false
    /// 正在做什么，例如“正在翻 Outlook 的邮件…”
    @Published private(set) var doing: String?
    @Published var config = AssistantConfig() { didSet { if config != oldValue, !model.demo, let d = try? JSONEncoder().encode(config) { UserDefaults.standard.set(d, forKey: "assistant") } } }
    /// 哪几家填过 API key。只记名字，不去读钥匙串，免得弹窗
    @Published private var keyed: Set<String> = []
    /// 每一家可以用哪些模型，问过才有
    @Published private(set) var models: [String: [String]] = [:]
    unowned let model: AppModel
    private var cal: CalendarStore { model.calendar }
    private var task: Task<Void, Never>?, loading = 0, hurry = false
    private var last: (text: String, pages: [Data], turns: [AssistantJob.Turn])?
    /// 这次对话里加进日历的
    private var mine: Set<String> = []
    /// 自测时换成假的
    lazy var run: @MainActor (AssistantJob) async throws -> AssistantAnswer = { [weak self] j in
        try await AssistantWorker.run(j, Bundle.main.executableURL!) { n in Task { @MainActor in self?.hear(n) } }
    }

    init(_ m: AppModel) {
        model = m; guard !m.demo else { return }
        let d = UserDefaults.standard
        if let c = d.data(forKey: "assistant").flatMap({ try? JSONDecoder().decode(AssistantConfig.self, from: $0) }) { config = c }
        keyed = Set(d.stringArray(forKey: "aiKeys") ?? [])
    }

    // MARK: 用哪个模型

    func hasKey(_ p: AIProvider) -> Bool { p.id == "claude" ? model.hasClaudeKey : keyed.contains(p.id) }
    var ready: Bool { config.source.isLocal || ((!config.source.needsKey || hasKey(config.source)) && !config.model.isEmpty) }
    /// 显示在窗口上面的名字
    var name: String {
        let s = config.source, m = config.model
        return s.isLocal || s.plan != nil || m.isEmpty ? s.name : s.id == "claude" ? "Claude " + (ClaudeExtractor.models.first { $0.id == m }?.label.split(whereSeparator: { "（(".contains($0) })[0].trimmingCharacters(in: .whitespaces) ?? m) : m
    }
    /// 这台电脑上装了哪些能用订阅回答的官方工具。打开对话窗口时看一次
    @Published private(set) var tools: [Plan] = []
    func findTools() { let l = model.demo ? Plan.all : Plan.all.filter { $0.program != nil }; if l != tools { tools = l } }
    /// 在对话窗口里可以直接换的：本机、装好的订阅工具、填过 API key 的
    var choices: [AIProvider] { AIProvider.all.filter { p in p.isLocal || p == config.source || p.plan.map(tools.contains) ?? hasKey(p) } }
    /// 说的话会发到哪里
    var whereTo: String {
        let s = config.source
        if s.isLocal || s.id == "ollama" { return L("说的话不离开这台电脑。") }
        return sentences(L("你说的话、图片和近两个月的日程会发给 \(s.plan?.company ?? (s.id == "custom" ? L("你填的地址") : s.name))。"), boxes.isEmpty ? "" : L("问到邮件时，找到的那几封也会发过去。"))
    }
    /// 能查的邮箱叫什么，例如 Outlook。设置里关掉了就是空的
    var boxes: [String] { config.readsMail ? connected : [] }
    var connected: [String] { let l = model.config.accounts, n = MailAccount.names(l); return l.compactMap { n[$0.id] } }
    func use(_ id: String) {
        guard id != config.provider else { return }
        config.provider = id
        if lines.last?.who == .note { lines.removeLast() }
        if !lines.isEmpty { lines.append(Line(who: .note, text: sentences(config.source.isLocal ? L("已换成本机。") : L("已换成 \(name) 。"), whereTo))) }
    }
    func setKey(_ k: String, _ p: AIProvider) throws {
        let k = k.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.id == "claude" { try model.setClaudeKey(k); return }
        if !model.demo { try Keychain.set(p.secret, k.isEmpty ? nil : k) }
        if k.isEmpty { keyed.remove(p.id); models[p.id] = nil } else { keyed.insert(p.id) }
        if !model.demo { UserDefaults.standard.set(keyed.sorted(), forKey: "aiKeys") }
    }
    private func key() async throws -> String? {
        let s = config.source; guard !s.isLocal, hasKey(s), !model.demo else { return nil }
        let secret = s.secret // 读钥匙串可能要等用户点“允许”，不能卡住界面
        guard let k = try await Task.detached(operation: { try Keychain.all()[secret] }).value else { throw AppError(L("钥匙串里没有找到 \(s.name) 的 API key，请在设置里重新填一次")) }
        return k
    }
    /// 邮箱的密码。只在要查邮件的时候读
    private func secrets() async throws -> [String: String] {
        guard !model.demo else { return [:] }
        guard let all = try? await Task.detached(operation: { try Keychain.all() }).value else { throw AppError(L("没有读取钥匙串的权限，打不开邮箱。系统询问时请点“始终允许”。")) }
        let l = Set(model.config.accounts.map(\.secretName)); return all.filter { l.contains($0.key) }
    }
    private func hear(_ n: AssistantNews) {
        switch n {
        case .progress(let t): if busy { doing = t }
        case .secret(let k, let v): Task.detached { try? Keychain.set(k, v) } // 微软登录会定期换
        }
    }
    func loadModels() async throws {
        let c = config; var j = AssistantJob(config: c, key: try await key(), text: ""); j.list = true
        let l = try await run(j).models; models[c.provider] = l
        if l.isEmpty { throw AppError(L("对方没有给出模型列表，请自己填模型名")) }
    }
    /// 试着说一句话。不带日程
    func test() async throws -> String {
        let a = try await run(AssistantJob(config: config, key: try await key(), text: L("你好")))
        return a.reply.isEmpty ? L("可以用") : a.reply
    }

    // MARK: 图片

    static func isPicture(_ u: URL) -> Bool { UTType(filenameExtension: u.pathExtension)?.conforms(to: .image) == true }
    private nonisolated static func read(_ u: URL) -> Data? {
        guard let n = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, n < 80_000_000 else { return nil }
        return try? Data(contentsOf: u)
    }
    /// 剪贴板里的图片。复制了文字的（例如表格，会附带一张图），还是当文字
    static func pictures(on b: NSPasteboard) -> [Data] {
        let files = b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !files.isEmpty { return files.filter(isPicture).compactMap(read) }
        let t = (b.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.isEmpty || t.range(of: "^https?://\\S+$", options: .regularExpression) != nil else { return [] }
        return [.png, .tiff, NSPasteboard.PasteboardType("public.jpeg")].lazy.compactMap { b.data(forType: $0) }.first.map { [$0] } ?? []
    }
    func attach(_ list: [Data]) {
        let list = Array(list.prefix(Self.most)); guard !list.isEmpty else { return }
        loading += 1
        Task {
            let got = await Task.detached(priority: .userInitiated) { list.map { d in (Pictures.prepare(d), Pictures.small(d)) } }.value
            for (pages, small) in got where pictures.count < Self.most { if !pages.isEmpty, let i = small.flatMap(NSImage.init(data:)) { pictures.append(Picture(pages: pages, small: i)) } }
            loading -= 1
            if hurry, loading == 0 { hurry = false; send() }
        }
    }
    func drop(_ p: Picture) { pictures.removeAll { $0.id == p.id } }
    /// 拖进来的图片文件或图片。都不是图片时返回 false
    @discardableResult func receive(_ l: [NSItemProvider]) -> Bool {
        let file = UTType.fileURL.identifier, image = UTType.image.identifier, l = l.filter { p in [file, image].contains(where: p.hasItemConformingToTypeIdentifier) }
        for p in l {
            if p.hasItemConformingToTypeIdentifier(file) {
                _ = p.loadObject(ofClass: URL.self) { u, _ in if let u { Task { @MainActor in
                    if Self.isPicture(u), let d = Self.read(u) { self.attach([d]) } else { self.lines.append(Line(who: .trouble, text: L("“\(u.lastPathComponent)”不是图片。截图和照片可以直接拖进来。"))) }
                } } }
            } else { _ = p.loadDataRepresentation(forTypeIdentifier: image) { d, _ in if let d { Task { @MainActor in self.attach([d]) } } } }
        }
        return !l.isEmpty
    }

    // MARK: 对话

    var canSend: Bool { !busy && (!pictures.isEmpty || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
    func send() {
        if loading > 0 { hurry = true; return } // 图片马上就准备好
        guard canSend else { return }
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines), sent = pictures, before = turns
        lines.append(Line(who: .me, text: t, pictures: sent.map(\.small))); draft = ""; pictures = []
        ask(t, sent.flatMap(\.pages), before)
    }
    /// 没有成功的那一句，再问一次
    func again() { if !busy, let l = last { if lines.last?.who == .trouble { lines.removeLast() }; ask(l.text, l.pages, l.turns) } }
    var canRetry: Bool { last != nil }
    func stop() { task?.cancel() }
    func clear() { stop(); lines = []; pictures = []; mine = []; last = nil }

    private func ask(_ t: String, _ pages: [Data], _ turns: [AssistantJob.Turn]) {
        busy = true; last = (t, pages, turns)
        let (events, entries) = plans(t), c = config, names = boxes
        // 明说了要查邮件的，直接去找，不用先问一遍模型
        let direct = pages.isEmpty ? Chat(now: Date()).mailQuery(t, names, said: c.source.isLocal ? turns.last { $0.mine }?.text ?? "" : "") : nil
        task = Task {
            do {
                var j = AssistantJob(config: c, key: try await key(), text: t, pictures: pages, schedule: entries); j.turns = turns; j.boxes = names; j.mailOff = names.isEmpty && !connected.isEmpty
                var a = AssistantAnswer(); a.look = direct
                if direct == nil { a = try await run(j) }
                if let q = a.look, !names.isEmpty { // 答案在邮件里：带上邮箱再来一次
                    try Task.checkCancellation(); doing = L("正在翻邮件…")
                    j.look = q; j.accounts = model.config.accounts; j.secrets = try await secrets(); a = try await run(j)
                }
                try Task.checkCancellation()
                take(a, events); last = nil
            } catch is CancellationError { if !lines.isEmpty { lines.append(Line(who: .trouble, text: L("已经停下。"))) } }
            catch { lines.append(Line(who: .trouble, text: error.localizedDescription)) }
            busy = false; doing = nil; task = nil
        }
    }
    /// 前面说过的话，包括对日历做了什么
    private var turns: [AssistantJob.Turn] {
        func said(_ c: Card) -> String {
            let e = c.event, what = when(e) + " " + e.title
            switch c.state {
            case .asking: return L("等用户确认") + (c.kind == .add ? L("要不要加：") : c.kind == .change ? L("要不要改成：") : L("要不要删：")) + what
            case .done: return (c.kind == .add ? L("已加入日历：") : c.kind == .change ? L("已改成：") : L("已删除：")) + what
            case .undone: return L("用户撤销了：") + what
            case .skipped: return L("没有改动：") + what
            case .had: return L("日历里已经有：") + what
            }
        }
        return lines.suffix(16).compactMap { l in
            switch l.who {
            case .me: return .init(mine: true, text: l.text + (l.pictures.isEmpty ? "" : L("（附了 \(l.pictures.count) 张图片）")))
            case .answer:
                let read = l.mails.isEmpty ? "" : L("（根据这些邮件：\(l.mails.map { "\($0.box) \(Fmt.md.string(from: $0.date))“\($0.subject)”" }.joined(separator: L("；")))）")
                let t = ([l.text] + l.cards.map(said) + [read]).filter { !$0.isEmpty }.joined(separator: "\n"); return t.isEmpty ? nil : .init(mine: false, text: t)
            case .trouble, .note: return nil
            }
        }
    }
    /// 交给助手看的日程。在本机跑就给前后一年；要发到网上的，只给两个月，再加上话里提到的
    private func plans(_ t: String) -> ([CalEvent], [Chat.Entry]) {
        let c = Calendar.current, today = c.startOfDay(for: Date()), local = config.source.isLocal, a = c.date(byAdding: .day, value: -7, to: today)!, b = c.date(byAdding: .day, value: local ? 400 : 60, to: today)!
        func entry(_ i: Int, _ e: CalEvent) -> Chat.Entry { .init(id: i, title: e.title, start: e.start, end: e.end, allDay: e.allDay, place: e.location, locked: !e.editable, fresh: mine.contains(Self.item(e.id))) }
        var l = cal.events.filter { $0.end >= a && $0.start < b }
        if !local {
            if l.count > 150 { l = Array(l.filter { !$0.isNote || $0.editable }.prefix(150)) } // 自己加的假期留着，还可能要改
            let far = cal.events.filter { $0.start >= b }
            l += Chat(now: Date()).named(t, in: far.enumerated().map { entry($0.offset, $0.element) }).prefix(20).map { far[$0.id] }
        }
        return (l, l.enumerated().map { entry($0.offset, $0.element) })
    }

    // MARK: 对日历做的事

    /// 编号里不随时间变的那一段
    private static func item(_ id: String) -> String { String(id.split(separator: "|").first ?? "") }
    /// 刚存好的这一条。重复的日程编号都一样，要连时间一起对
    private func stored(_ e: CalEvent) -> CalEvent { cal.events.first { $0.id == cal.savedID || $0.id == "\(cal.savedID)|\(e.start.timeIntervalSince1970)" } ?? cal.find(cal.savedID, title: e.title, start: e.start) ?? e }
    /// 日历里现在的这一条。可能已经在别处改过或删掉
    func current(_ e: CalEvent) -> CalEvent? { cal.events.first { $0.id == e.id } ?? (e.id.isEmpty ? nil : cal.events.first { Self.item($0.id) == Self.item(e.id) && !$0.recurring }) }

    private func take(_ a: AssistantAnswer, _ sent: [CalEvent]) {
        let tag = config.provider + "/" + config.model
        if a.blind, !config.blind.contains(tag) { config.blind.append(tag) }
        func find(_ i: Int?) -> CalEvent? { i.flatMap { sent.indices.contains($0) ? current(sent[$0]) : nil } }
        var l = Line(who: .answer, text: a.reply)
        l.events = a.show.compactMap(find); l.mails = a.mails
        for x in a.actions {
            switch x.kind {
            case .add, .offer: if let e = event(x) { l.cards.append(add(e, from: x.mail.flatMap { n in a.mails.first { $0.id == n } }, ask: x.kind == .offer)) }
            case .change:
                guard let old = find(x.event) else { continue }
                let n = changed(old, x); var m = n; m.title = old.title
                if n == old { l.text += (l.text.isEmpty ? "" : "\n") + L("“\(old.title)”已经是这样了。") }
                else if m == old, let h = old.holiday, h == n.holiday { // “日本元旦放假”和“日本假期：元旦”是一回事，不用改，也就没有要确认的
                    let t = L("“\(h.name)”已经标成公共假期了。"); l.text = a.actions.count == 1 || l.text.isEmpty ? t : l.text + "\n" + t
                }
                else { l.cards.append(old.editable ? Card(kind: .change, old: old, new: n, note: overlap(n) ?? (old.recurring ? L("这是重复的日程，只改这一次") : nil)) : Card(kind: .change, state: .skipped, old: old, note: L("这条在只读的日历里，改不了"))) }
            case .delete:
                guard let old = find(x.event) else { continue }
                l.cards.append(old.editable ? Card(kind: .delete, old: old, note: old.recurring ? L("这是重复的日程，只删这一次") : nil) : Card(kind: .delete, state: .skipped, old: old, note: L("这条在只读的日历里，删不了")))
            }
        }
        // 把一条日程换成假期时，有的模型会说“加一条，再删一条”：上面已经合成了改，不能再删掉它
        let turned = Set(l.cards.filter { $0.kind == .change }.map(\.old!.id)); l.cards.removeAll { $0.kind == .delete && turned.contains($0.old!.id) }
        if l.text.isEmpty && l.cards.isEmpty && l.events.isEmpty { l.text = l.mails.isEmpty ? L("没有看懂，换个说法试试？") : L("找到了这几封：") }
        lines.append(l)
    }
    private func event(_ x: AssistantAnswer.Action) -> CalEvent? {
        guard let s = x.start else { return nil }
        let c = Calendar.current, all = x.allDay ?? false
        var e = cal.blank(at: all ? c.startOfDay(for: s) : s, allDay: all)
        e.title = (x.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines); e.rule = x.rule; if e.title.isEmpty { return nil }
        if let b = x.end, b > e.start { e.end = all ? c.startOfDay(for: b) : b }
        e.location = x.place ?? ""; e.notes = x.notes ?? ""
        return e
    }
    private func changed(_ old: CalEvent, _ x: AssistantAnswer.Action) -> CalEvent {
        let c = Calendar.current; var n = old
        if let t = x.title, !t.isEmpty { n.title = t }
        if let p = x.place { n.location = p }
        if let t = x.notes, !t.isEmpty, !old.notes.contains(t) { n.notes = old.notes.isEmpty ? t : old.notes + "\n" + t }
        n.allDay = x.allDay ?? old.allDay
        let long = old.allDay == n.allDay ? old.end.timeIntervalSince(old.start) : n.allDay ? 0 : 3600
        if let s = x.start { n.start = s }
        if n.allDay { n.start = c.startOfDay(for: n.start) }
        n.end = x.end.flatMap { $0 > n.start || n.allDay && $0 == n.start ? $0 : nil } ?? (x.start == nil && old.allDay == n.allDay ? old.end : n.start.addingTimeInterval(long))
        if n.allDay { n.end = max(n.start, c.startOfDay(for: n.end.addingTimeInterval(3600))) } // 换夏令时那几天差一小时
        return n
    }
    /// 同一段时间里还有别的安排
    private func overlap(_ e: CalEvent) -> String? {
        guard !e.allDay else { return nil }
        return cal.on(e.start).first { !$0.allDay && $0.id != e.id && $0.start < e.end && $0.end > e.start && $0.end.timeIntervalSince($0.start) < 86400 }.map { L("同一时间还有“\($0.title)”（\(Fmt.time.string(from: $0.start))）") }
    }
    /// 能直接加的就加，拿不准的先问。ask：只是在邮件里找到的，要不要加由你点
    private func add(_ e: CalEvent, from m: FoundMail? = nil, ask: Bool = false) -> Card {
        var e = e; if let m { e.notes = [e.notes, AppModel.source(m.subject)].filter { !$0.isEmpty }.joined(separator: "\n") }
        var k = put(e, ask); k.mail = m; if k.kind == .add, k.state == .done, let m { model.remember(m, k.new!) }; return k
    }
    private func put(_ e: CalEvent, _ ask: Bool) -> Card {
        let c = Calendar.current
        guard cal.access == .granted else { return Card(kind: .add, new: e, note: L("要先允许访问日历")) }
        cal.ensure(e.start)
        if (e.allDay ? c.date(byAdding: .day, value: 1, to: e.end)! : e.end) <= Date() { return Card(kind: .add, new: e, note: L("这个时间已经过去了，还要加吗？")) }
        // 要加的是公共假期，而同样这几天已经当作日程加过（“元旦放假”），或者这个假期已经有了、只是到哪天不一样：改那一条，不再加一条
        if let h = e.holiday, let old = cal.on(e.start).first(where: { $0.editable && $0.allDay && $0.start == e.start && ($0.holiday == nil ? $0.end == e.end && Holiday.said($0.title) != nil : $0.holiday == h && $0.end != e.end) }) {
            var n = old; n.title = e.title; n.end = e.end; return Card(kind: .change, old: old, new: n)
        }
        let x = Candidate(title: e.title, start: e.start, end: e.end, allDay: e.allDay, location: e.location, notes: e.notes, kind: .mail, sourceKey: "", sourceTitle: "", sourceLink: "", snippet: "", lowConfidence: false)
        switch Cleanup.match(x, in: model.existing) {
        case .same(let id): return Card(kind: .add, state: .had, new: cal.events.first { $0.id == id })
        case .moved(let id):
            if let old = cal.events.first(where: { $0.id == id }), old.editable { var n = e; n.id = old.id; n.calendarID = old.calendarID; return Card(kind: .change, old: old, new: n, note: L("日历里已经有这一趟，时间不一样")) }
        default: break
        }
        var k = Card(kind: .add, new: e, note: overlap(e)); if !ask { save(&k) }; return k
    }
    private func save(_ k: inout Card) {
        let ok: Bool; k.failed = nil
        switch k.kind {
        case .delete:
            guard let e = current(k.old!) else { k.failed = L("这条已经不在日历里了"); return }
            ok = cal.delete(e)
        case .add, .change:
            var e = k.new!
            if k.kind == .change { guard let now = current(k.old!) else { k.failed = L("这条已经不在日历里了"); return }; e.id = now.id }
            cal.ensure(e.start); ok = cal.save(e)
            if ok { var s = stored(e); s.rule = e.rule; k.new = s; mine.insert(Self.item(s.id)) }
        }
        if ok { k.state = .done } else { k.failed = cal.error ?? L("没有存进日历"); cal.error = nil } // 已经写在这里，不用再弹窗
    }
    private func update(_ id: UUID, _ f: (inout Card) -> Void) {
        for i in lines.indices { if let j = lines[i].cards.firstIndex(where: { $0.id == id }) { var c = lines[i].cards[j]; f(&c); lines[i].cards[j] = c } }
    }
    func confirm(_ k: Card) {
        if cal.access != .granted { cal.askAccess(); return }
        update(k.id) { k in save(&k); if k.kind == .add, k.state == .done, let m = k.mail { model.remember(m, k.new!) } }
    }
    func skip(_ k: Card) { update(k.id) { $0.state = .skipped; $0.note = nil; $0.failed = nil } }
    func undo(_ k: Card) {
        update(k.id) { k in
            k.failed = nil
            let ok: Bool
            switch k.kind {
            case .add:
                guard let e = current(k.new!) else { k.state = .undone; return }
                let c = k.mail == nil ? nil : model.source(of: e)
                ok = cal.delete(e, future: k.new!.rule != nil); if ok, let c { model.setStatus(c, .dismissed) } // 重复的，一次全部撤掉；邮件里的，扫描时也不再加
            case .change: guard let e = current(k.new!) else { k.failed = L("这条已经不在日历里了"); return }; var o = k.old!; o.id = e.id; ok = cal.save(o)
            case .delete: var o = k.old!; o.id = ""; ok = cal.save(o); if ok { k.old = stored(o) }
            }
            if ok { k.state = .undone; k.note = nil } else { k.failed = cal.error ?? L("没有撤销成功"); cal.error = nil }
        }
    }

    // MARK: 准备

    /// app 更新后第一次认图里的字，系统要准备十几秒。打开助手时先悄悄做好
    func warmUp() {
        let d = UserDefaults.standard, exe = Bundle.main.executableURL!, stamp = "\(((try? FileManager.default.attributesOfItem(atPath: exe.path))?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0)"
        guard !model.demo, config.source.isLocal || !config.blind.isEmpty, d.string(forKey: "ocrReady") != stamp else { return }
        var j = AssistantJob(config: config, key: nil, text: ""); j.warm = true
        Task.detached(priority: .utility) { [j] in if (try? await AssistantWorker.run(j, exe)) != nil { await MainActor.run { UserDefaults.standard.set(stamp, forKey: "ocrReady") } } }
    }
    /// 明天 12月25日 周五 15:00 – 16:00
    func when(_ e: CalEvent) -> String {
        let c = Calendar.current, t = Fmt.time.string(from:), one = c.isDate(e.start, inSameDayAs: e.end)
        let near = c.isDateInToday(e.start) ? L("今天 ") : c.isDateInTomorrow(e.start) ? L("明天 ") : "", d = near + (c.isDate(e.start, equalTo: Date(), toGranularity: .year) || e.start.timeIntervalSinceNow < 300 * 86400 ? Fmt.mde : Fmt.ymde).string(from: e.start)
        return (e.rule.map { Self.often($0, e.start) + L(" · 从") } ?? "") + (e.allDay ? d + (one ? L(" 全天") : " – " + Fmt.mde.string(from: e.end)) : d + " " + t(e.start) + " – " + (one ? "" : Fmt.md.string(from: e.end) + " ") + t(e.end))
    }
    /// 每周三；每两周的周三，到3月31日
    private static func often(_ r: Chat.Repeat, _ d: Date) -> String {
        let s: String
        switch r.unit {
        case .day: s = L("每天")
        case .week: s = r.step == 2 ? L("每两周的\(Fmt.weekday.string(from: d))") : L("每\(Fmt.weekday.string(from: d))")
        case .month: s = L("每月\(Calendar.current.component(.day, from: d))日")
        case .year: s = L("每年\(Fmt.md.string(from: d))")
        }
        return s + (r.until.map { L("，到\(Fmt.md.string(from: $0))") } ?? "")
    }
    #if DEBUG
    /// 画图和自测用
    func show(_ l: [Line], busy b: Bool = false, doing d: String? = nil, pictures p: [Picture] = []) { lines = l; busy = b; doing = d; pictures = p }
    #endif
}
