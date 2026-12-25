import Core
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable {
        case look, sources, chat
        var name: String { switch self { case .look: L("外观"); case .sources: L("邮件和文件"); case .chat: L("AI 助手") } }
    }
    @EnvironmentObject var model: AppModel
    @ObservedObject var chat: Assistant
    @AppStorage("settingsPage") private var saved = Page.look
    @AppStorage("language") private var language: String?
    /// 只看这一页，画图用
    let only: Page?
    @AppStorage("skinMode") var mode = "auto"
    @AppStorage("skinGlass") var glass = false
    @AppStorage("wpAI") var showAI = true
    @AppStorage("wpMem") var showMemory = true
    @AppStorage("wpEnabled") var enabled = true
    @AppStorage("wpBackground") var background = "photo"
    @AppStorage("wpScale") var scale = 1.0
    @AppStorage("wpBoard") var showBoard = true
    @AppStorage("lunar") var lunar: Bool?
    @State private var login = Autostart.enabled
    @State private var key = ""
    @State private var message: String?
    @State private var chatKey = ""
    @State private var trying = false
    @State private var tried: (ok: Bool, text: String)?
    let height: CGFloat, wallpaperChanged: () -> Void, openMail: () -> Void

    init(chat: Assistant, only: Page? = nil, height: CGFloat = 640, wallpaperChanged: @escaping () -> Void = {}, openMail: @escaping () -> Void = {}) {
        self.chat = chat; self.only = only; self.height = height; self.wallpaperChanged = wallpaperChanged; self.openMail = openMail
    }

    var body: some View {
        VStack(spacing: 0) {
            Segments(items: Page.allCases.map { ($0, $0.name) }, value: $saved, k: 1.08, width: 92).padding(.top, 14).padding(.bottom, 2)
            Form { switch only ?? saved { case .look: look; case .sources: sources; case .chat: talk } }.formStyle(.grouped)
        }
        .frame(width: 560, height: height)
        .alert(L("设置"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button(L("好")) {} } message: { Text(message ?? "") }
    }
    private func note(_ t: String) -> some View { Text(t).font(.callout).foregroundStyle(.secondary) }

    // MARK: 外观

    @ViewBuilder private var look: some View {
        Section(L("语言")) {
            LabeledContent(L("界面的语言")) { Segments(items: [("", L("跟随系统")), ("zh", "简体中文"), ("en", "English")], value: Binding(get: { language ?? "" }, set: { language = $0.isEmpty ? nil : $0 }), width: 84) }
            note(L("界面、助手的回答和以后自动加入的日程都用它。日历里已经有的不改。"))
        }
        Section(L("外观")) {
            LabeledContent(L("主题")) { ThemePicker(width: 132) }
            LabeledContent(L("深浅")) { Segments(items: [("auto", L("自动")), ("light", L("浅色")), ("dark", L("深色"))], value: $mode, width: 66) }
            LabeledContent(L("主题色")) { TintPicker(size: 22, gap: 9) }
            LabeledContent(L("桌面卡片透明度")) { ClearSlider() }
            LabeledContent(L("日程色块透明度")) { TileSlider() }
            Toggle(L("毛玻璃"), isOn: $glass)
            note(L("毛玻璃让卡片后面的壁纸变模糊，字最清楚。色块平时跟着卡片一起变，也可以单独调。深浅选“自动”时，平时跟随系统；卡片比较透明时，改成跟着壁纸的深浅。弹出的窗口始终不透明。"))
            LabeledContent(L("大小")) { Slider(value: $scale, in: 0.7...1.5) }
            Picker(L("背景"), selection: $background) { Text(L("保留我的壁纸")).tag("photo"); Text(L("纯色")).tag("plain") }
            Button(L("恢复默认外观")) { Skin.reset() }.disabled(Skin.untouched)
        }
        Section(L("桌面上显示什么")) {
            Toggle(L("在桌面显示日程"), isOn: $enabled).onChange(of: enabled) { wallpaperChanged() }
            Toggle(L("月历和年历"), isOn: $showBoard)
            if showBoard { note(L("点右边的桌面图标时，日历会让到图标下面；点“切回日历”，或切换到别的 app，它就会回来。")) }
            if model.demo || AIStatus.installed {
                Toggle(L("AI 额度和工作区"), isOn: $showAI)
                note(L("只读 Claude Code 和 Codex 存在这台电脑上的数字，不读登录信息。"))
            }
            Toggle(L("内存"), isOn: $showMemory)
            note(L("在桌面上看哪些程序最占内存，点开可以关掉不用的。只看占了多少，不看程序在做什么。"))
            Toggle(L("农历"), isOn: Binding(get: { Language.lunar(lunar) }, set: { lunar = $0 }))
            Toggle(L("登录后自动显示"), isOn: $login).disabled(!Autostart.possible).onChange(of: login) { _, on in
                guard on != Autostart.enabled else { return }
                attempt { try Autostart.set(on) }
                login = Autostart.enabled
            }
            if !Autostart.possible { note(L("先把 app 放进“应用程序”文件夹，才能自动显示。")) }
        }
    }

    // MARK: 邮件和文件

    @ViewBuilder private var sources: some View {
        Section(L("邮箱（只读，不会改动或标记邮件）")) {
            LabeledContent(model.mailRows.isEmpty ? L("还没有连接邮箱") : model.mailRows.map(\.name).joined(separator: L("、"))) { Button(L("管理邮箱…"), action: openMail) }
            Stepper(L("读取最近 \(model.config.mailDays) 天的邮件"), value: $model.config.mailDays, in: 7...180, step: 7)
        }
        Section(L("文件")) {
            Toggle(L("扫描文件夹里的 PDF、Word、Excel、文本和日历文件"), isOn: $model.config.scanFiles)
            ForEach(model.config.folders, id: \.self) { f in
                HStack { Text((f as NSString).abbreviatingWithTildeInPath).lineLimit(1).truncationMode(.middle); Spacer(); Button(L("移除")) { model.config.folders.removeAll { $0 == f } } }
            }
            Button(L("添加文件夹…"), action: addFolder)
            Stepper(L("只看最近 \(model.config.fileDays) 天改动过的文件"), value: $model.config.fileDays, in: 30...720, step: 30)
        }
        Section(L("读懂邮件和文件")) {
            LabeledContent(L("苹果本机大模型"), value: LocalModel.problem ?? L("可以使用"))
            Text(L("邮件和文件由它在这台电脑上读，内容不会发到别处。用不了时只认机票和写得很清楚的日期。")).font(.callout).foregroundStyle(.secondary)
            Toggle(L("确定的日程自动加入日历"), isOn: Binding(get: { model.config.autoAdd ?? true }, set: { model.config.autoAdd = $0 }))
            Text(L("加进“\(model.calendar.calendars.first { $0.id == model.calendar.defaultCalendarID }?.title ?? L("日历"))”，也就是系统日历设置里的默认日历。你订好的、专门约你的，还有学校通知里要交的和要上的课，都会加；加错了可以在大窗口右边撤销。拿不准的和你自己笔记里的，由你来定。账单、续费和群发的活动不列。")).font(.callout).foregroundStyle(.secondary)
            Picker(L("平时按哪里的时间"), selection: Binding(get: { model.config.home.identifier }, set: { model.config.homeZone = $0 })) { ForEach(Self.zones, id: \.id) { Text(Places.shown($0.name) + L("时间", en: " time")).tag($0.id) } }
            Text(L("邮件里没写是哪里的时间时，就按这个算。机票总是按机场当地的时间算。")).font(.callout).foregroundStyle(.secondary)
        }
        Section(L("Claude 识别")) {
            Toggle(L("用 Claude 识别日程"), isOn: $model.config.useClaude)
            Text(L("会发送：日期附近的文字片段，以及邮件主题或文件名。关闭或没有 key 时只在本机识别。")).font(.callout).foregroundStyle(.secondary)
            HStack {
                SecureField(model.hasClaudeKey ? L("API key 已保存在钥匙串") : "API key", text: $key)
                Button(L("保存")) { attempt { try model.setClaudeKey(key); key = "" } }.disabled(key.isEmpty)
                if model.hasClaudeKey { Button(L("移除")) { attempt { try model.setClaudeKey("") } } }
            }
            Picker(L("模型"), selection: $model.config.model) { ForEach(ClaudeExtractor.models, id: \.id) { Text($0.label).tag($0.id) } }
            Stepper(L("每次扫描最多调用 \(model.config.maxRequests) 次"), value: $model.config.maxRequests, in: 1...50)
            LabeledContent(L("累计费用（按标价估算）"), value: String(format: "$%.3f", model.cost))
        }
        Section(L("扫描")) {
            Picker(L("自动扫描"), selection: $model.config.intervalMinutes) {
                Text(L("关闭")).tag(0); Text(L("每 30 分钟")).tag(30); Text(L("每小时")).tag(60); Text(L("每 6 小时")).tag(360)
            }
            HStack {
                Button(L("重新识别全部内容")) { model.scan(everything: true) }.disabled(model.scanning)
                Text(L("已忽略的不会再次出现")).font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: AI 助手

    private var privacy: String {
        let s = chat.config.source, sent = sentences(L("你说的话和图片，还有前一周到后两个月的日程，以及你提到的那几条（名称、时间、地点）。"), chat.boxes.isEmpty ? L("邮件和文件的内容不会发。") : L("文件的内容不会发；邮件只在你问到时才发，见下面。"))
        if s.isLocal { return L("免费，内容不离开这台电脑。能听懂加日程、改时间、删除和查安排，也能认截图里的字。话说得比较绕时，联网的模型更准。") }
        if let p = s.plan {
            return L("由这台电脑上官方的 \(p.tool) 回答，算在你 \(p.account) 订阅的额度里，不用 API key。额度用完以后会不会另外计费，看你在 \(p.account) 账号里的设置。会发给 \(p.company)：") + sent
        }
        if s.id == "ollama" { return L("模型在这台电脑上运行，内容不会发出去。先打开 Ollama，并下载好一个模型。") }
        return (s.id == "custom" ? L("会发给你填的地址：") : L("会发给 \(s.name) ：")) + sentences(sent, L("看不了图片的模型，会先在本机认出文字再发。"))
    }
    @ViewBuilder private var talk: some View {
        let s = chat.config.source
        Section(L("用哪个模型回答")) {
            Picker(L("模型来源"), selection: $chat.config.provider) {
                Text(L("本机（苹果自带）")).tag("local")
                Section(L("用订阅的额度，登录账号就行")) { ForEach(AIProvider.plans) { Text($0.name).tag($0.id) } }
                Section(L("用 API key，或者自己的服务")) { ForEach(AIProvider.keyed) { Text($0.name).tag($0.id) } }
            }
            note(privacy)
        }
        .onChange(of: chat.config.provider) { chatKey = ""; tried = nil }
        if let p = s.plan {
            Section(s.name) {
                PlanLogin(plan: p, ready: { list(quiet: true) }, fixed: model.demo ? .on(L("示例订阅")) : nil).id(p.id)
                Picker(L("模型"), selection: $chat.config.model) { ForEach(planModels(p), id: \.id) { Text($0.label).tag($0.id) } }
                attemptRow
                if let r = p.remark() { note(r) }
            }
        } else if !s.isLocal { Section(s.name) { address(s); secret(s); models(s); attemptRow } }
        Section(L("邮件")) {
            Toggle(L("可以替你查邮件"), isOn: $chat.config.readsMail)
            note(chat.connected.isEmpty ? L("还没有连接邮箱。在“管理邮箱”里添加以后，就能问它邮件里的事。")
                : sentences(L("你问到邮件里的事时，由这个 app 直接到 \(chat.connected.joined(separator: L("、"))) 里找，只读，不会改动或标成已读。"), s.isLocal || s.id == "ollama" ? L("找到的内容不离开这台电脑。") : L("找到的那几封（最多 8 封，只取有关的部分）会发给 \(s.plan?.company ?? (s.id == "custom" ? L("你填的地址") : s.name))，由它来回答。")))
        }
        Section(L("怎么打开")) { note(L("点桌面左下角的“问 AI”，或在任何地方按 ⌃⌥A。对话不会保存，退出就没有了。")) }
    }
    /// 订阅能用的模型。有的要问过才知道有哪些
    private func planModels(_ p: Plan) -> [(id: String, label: String)] {
        var l = p.models() + (chat.models[p.id] ?? []).map { ($0, $0) }
        if !l.contains(where: { $0.id == chat.config.model }) { l.append((chat.config.model, chat.config.model)) }
        return l
    }
    @ViewBuilder private func address(_ s: AIProvider) -> some View {
        if s.id == "custom" {
            TextField(L("接口地址"), text: $chat.config.base, prompt: Text(verbatim: "https://api.example.com/v1"))
            if !chat.config.base.isEmpty, let p = chat.config.addressProblem { Text(p).font(.callout).foregroundStyle(Ink.red) } else { note(L("填兼容 OpenAI 接口的地址，写到 /v1 为止。")) }
        }
    }
    @ViewBuilder private func secret(_ s: AIProvider) -> some View {
        if s.id != "ollama" {
            HStack {
                SecureField(chat.hasKey(s) ? L("API key 已保存在钥匙串") : s.needsKey ? "API key" : L("API key（没有就不填）"), text: $chatKey)
                Button(L("保存")) { attempt { try chat.setKey(chatKey, s); chatKey = "" }; if s.id != "claude" { list(quiet: true) } }.disabled(chatKey.isEmpty)
                if chat.hasKey(s) { Button(L("移除")) { attempt { try chat.setKey("", s) } } }
            }
            if s.id == "claude" { note(L("和“邮件和文件”里用 Claude 识别日程的是同一个 key。")) }
            if let u = URL(string: s.site), !s.site.isEmpty { Link(L("去 \(s.name) 的网站拿 API key"), destination: u) }
        }
    }
    @ViewBuilder private func models(_ s: AIProvider) -> some View {
        if s.id == "claude" { Picker(L("模型"), selection: $chat.config.model) { ForEach(ClaudeExtractor.models, id: \.id) { Text($0.label).tag($0.id) } } }
        else if let l = chat.models[s.id], !l.isEmpty {
            Picker(L("模型"), selection: $chat.config.model) {
                if !l.contains(chat.config.model) { Text(chat.config.model.isEmpty ? L("请选一个") : chat.config.model).tag(chat.config.model) }
                ForEach(l, id: \.self) { Text($0).tag($0) }
            }
        } else {
            HStack { TextField(L("模型"), text: $chat.config.model, prompt: Text(L("模型名"))); Button(L("列出可用的")) { list() }.disabled(trying) }
        }
    }
    private var attemptRow: some View {
        HStack(spacing: 10) {
            Button(L("试一下")) { attempt(tryIt) }.disabled(trying || !chat.ready)
            if trying { ProgressView().controlSize(.small) }
            if let t = tried { Text(t.text).font(.callout).foregroundStyle(t.ok ? Color.secondary : Ink.red).lineLimit(4).textSelection(.enabled) }
        }
    }
    private func tryIt() { work { tried = (true, try await chat.test()) } }
    private func list(quiet: Bool = false) { work(quiet) { try await chat.loadModels(); tried = nil } }
    private func work(_ quiet: Bool = false, _ f: @escaping @MainActor () async throws -> Void) {
        trying = true; tried = nil
        Task { do { try await f() } catch { if !quiet { tried = (false, error.localizedDescription) } }; trying = false }
    }

    /// 每个时区用一个城市代表；现在用的时区不在表里时也列上
    private static let zones: [(id: String, name: String)] = {
        var l = Airport.all.reduce(into: [(id: String, name: String)]()) { l, a in if !l.contains(where: { $0.id == a.zone.identifier }) { l.append((a.zone.identifier, a.city)) } }
        let c = TimeZone.current.identifier; if !l.contains(where: { $0.id == c }) { l.insert((c, c), at: 0) }
        return l
    }()
    private func attempt(_ f: () throws -> Void) { do { try f() } catch { message = error.localizedDescription } }
    private func addFolder() {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = true
        if p.runModal() == .OK { for u in p.urls where !model.config.folders.contains(u.path) { model.config.folders.append(u.path) } }
    }
}

/// 订阅登录了没有。没登录时，打开官方工具自己的登录；登录信息只有它自己有，这里不经手
struct PlanLogin: View {
    let plan: Plan
    /// 确认登录着的时候
    let ready: () -> Void
    @State private var state: Plan.State?
    @State private var tries = 0
    @State private var trouble: String?
    /// 画图用
    var fixed: Plan.State?

    var body: some View {
        LabeledContent(L("账号")) {
            HStack(spacing: 8) {
                switch fixed ?? state {
                case nil: ProgressView().controlSize(.small)
                case .on(let n): Image(systemName: "checkmark.circle.fill").foregroundStyle(Ink.green); Text(L("已登录 · ") + n)
                case .out:
                    if tries > 0 { ProgressView().controlSize(.small); Text(L("登录好以后，这里会自己变过来")).font(.callout).foregroundStyle(.secondary) } else { Text(L("还没有登录")).foregroundStyle(.secondary) }
                    Button(L("登录…")) { do { NSWorkspace.shared.open(try plan.signIn()); trouble = nil; tries += 1 } catch { trouble = error.localizedDescription } }
                case .missing: Text(L("没有找到 \(plan.tool)")).foregroundStyle(.secondary); if let u = URL(string: plan.site) { Link(L("去安装"), destination: u) }
                }
            }
        }
        .task(id: tries) {
            guard fixed == nil else { return }
            // 点了“登录”以后每 5 秒看一次，最多三分钟；关掉设置就停
            for i in 0..<(tries > 0 ? 36 : 1) {
                if i > 0 { try? await Task.sleep(for: .seconds(5)) }
                if Task.isCancelled { return }
                let s = await plan.state(); if Task.isCancelled { return }
                state = s; if case .on = s { ready(); return }
            }
            tries = 0
        }
        if let trouble { Text(trouble).font(.callout).foregroundStyle(Ink.red) }
        else if fixed ?? state == .out { Text(L("点“登录…”会打开“终端”，由 \(plan.tool) 自己打开网页让你登录 \(plan.account) 账号。")).font(.callout).foregroundStyle(.secondary) }
    }
}
