import AppKit
import Core
import SwiftUI

/// 一个邮箱现在的情况，桌面和“管理邮箱”共用
struct MailRow: Identifiable, Equatable {
    /// ok：能直接读；forward：转发到别的邮箱；waiting：还没读过
    enum State { case ok, forward, reading, waiting, bad }
    var id: String, email: String
    /// 短名字，例如 Gmail
    var name: String
    var state: State
    /// 几个字的状态，例如“已直连”
    var text: String
    /// 一句话的说明
    var detail: String
}

extension AppModel {
    /// 邮箱的短名字；学校或公司的邮箱用域名
    nonisolated private static func short(_ e: String, _ p: MailAccount.Provider?) -> String { let s = (p ?? .custom).short; return s.isEmpty ? String(e.split(separator: "@").last ?? "") : s }
    var mailRows: [MailRow] {
        var out = config.accounts.map { a -> MailRow in
            let s = state.mail?[a.id], read = s?.checked.map { L("\(Fmt.when($0)) 读过，最近 \(config.mailDays) 天有 \(s!.count) 封") }
            func row(_ st: MailRow.State, _ t: String, _ d: String) -> MailRow { MailRow(id: a.id, email: a.email, name: Self.short(a.email, a.provider), state: st, text: t, detail: d) }
            if reading == a.id { return row(.reading, L("正在读取"), read ?? L("第一次要多等一会儿")) }
            if let e = s?.error { return row(.bad, L("连不上"), e) }
            return read.map { row(.ok, L("已直连"), $0) } ?? row(.waiting, L("等待读取"), L("还没有读过"))
        }
        out += (config.forwards ?? []).map { f in
            let s = state.mail?[f.id]
            return MailRow(id: f.id, email: f.email, name: Self.short(f.email, .of(f.email)), state: .forward, text: L("经 \(Self.short(f.to, .of(f.to))) 转发"),
                           detail: L("新邮件会转到 \(f.to)，") + (s.map { L("已经收到 \($0.count) 封") } ?? L("还没有收到过")))
        }
        // 同一家有两个邮箱时，用地址区分
        let twice = Set(Dictionary(grouping: out, by: \.name).filter { $0.value.count > 1 }.keys)
        for i in out.indices where twice.contains(out[i].name) { out[i].name = out[i].email }
        return out
    }
}

/// 邮箱的状态：实心绿点是直连，空心绿圈是转发，红点是连不上
struct MailDot: View {
    let state: MailRow.State
    var size: CGFloat = 8
    var body: some View {
        let c = switch state { case .ok, .forward: Ink.green; case .bad: Ink.red; default: Ink.faint }
        ZStack { if state == .forward { Circle().strokeBorder(c, lineWidth: size * 0.24) } else { Circle().fill(c) } }.frame(width: size, height: size)
    }
}

/// 管理邮箱：每个邮箱通不通，以及添加、重新连接和移除
struct MailView: View {
    @EnvironmentObject var model: AppModel
    /// 正在添加或重新连接的地址；为 nil 时只显示列表
    @State var adding: String?
    @State private var removing: MailRow?
    var login: (MailAccount, String) async throws -> Void = tryLogin
    var signIn: MicrosoftLogin = microsoftLogin
    var openSettings: () -> Void = {}

    var body: some View {
        let rows = model.mailRows
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(L("管理邮箱")).font(20, .semibold)
                    Text(L("只读取最近 \(model.config.mailDays) 天的收件箱，不会改动、标记或发送邮件。")).font(12.5).foregroundStyle(Ink.soft)
                }
                Spacer()
                if !model.config.accounts.isEmpty { Button(model.scanning ? L("正在读取") : L("立即读取")) { model.scan() }.buttonStyle(Pill()).disabled(model.scanning) }
            }
            if !rows.isEmpty {
                VStack(spacing: 0) { ForEach(rows) { r in if r.id != rows[0].id { Rectangle().fill(Ink.line).frame(height: 1) }; item(r) } }
                    .padding(.horizontal, 16).overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ink.line).allowsHitTesting(false) }
            }
            if model.scanning && model.config.scanFiles && model.state.lastScan == nil { Text(L("系统询问能不能访问桌面、文稿和下载时，点“允许”，就能一起找文件里的日程。")).font(12.5).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true) }
            if rows.isEmpty || adding != nil { AddMail(email: adding ?? "", login: login, signIn: signIn, cancel: rows.isEmpty ? nil : { adding = nil }, close: { adding = nil }).id(adding) }
            else { Button { adding = "" } label: { Label(L("添加邮箱"), systemImage: "plus") }.buttonStyle(Pill(main: true)) }
            if !rows.isEmpty && model.config.useClaude && !model.hasClaudeKey {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(L("现在只在本机识别日程，说得含糊的可能漏掉。填上 Claude API key 会更准。")).font(12).foregroundStyle(Ink.soft).fixedSize(horizontal: false, vertical: true)
                    Button(L("去填写"), action: openSettings).buttonStyle(Ghost())
                }
            }
        }
        .padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 24).frame(width: 560, alignment: .leading).foregroundStyle(Ink.text).background(Ink.card)
        .confirmationDialog(L("不再读取 \(removing?.email ?? "")？"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { r in
            Button(L("移除"), role: .destructive) { model.removeMail(r.id) }
        } message: { r in Text(r.state == .forward ? L("只是从这里去掉。Outlook 里的自动转发要到网页上关。") : L("保存在钥匙串里的登录信息会一起删除。已经找到的日程会保留。")) }
    }

    private func item(_ r: MailRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 11) {
            MailDot(state: r.state)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.email).font(13.5, .medium).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                Text(r.detail).font(12).foregroundStyle(r.state == .bad ? Ink.red : Ink.soft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if r.state == .bad { Button(L("重新连接")) { adding = r.email }.buttonStyle(Pill()) } else { Text(r.text).font(12.5).foregroundStyle(Ink.soft).fixedSize() }
            Button(L("移除")) { removing = r }.buttonStyle(Ghost()).padding(.trailing, -6)
        }.padding(.vertical, 11)
    }
}

/// 真的登录一次并打开收件箱，确认地址和授权码可用
func tryLogin(_ a: MailAccount, _ secret: String) async throws {
    let c = IMAPClient(host: a.host, timeout: 15)
    defer { c.close() }
    try await c.connect(); try await c.login(user: a.email, password: secret); _ = try await c.openInbox(); await c.logout()
}

typealias MicrosoftLogin = (MailAccount, @escaping @MainActor (_ code: String, _ url: String) -> Void) async throws -> (token: String, count: Int)
func microsoftLogin(_ a: MailAccount, show: @escaping @MainActor (String, String) -> Void) async throws -> (token: String, count: Int) {
    try await GraphMail(clientID: a.clientID).signIn(a.email, days: 30, show: show)
}

/// 添加邮箱：输入地址，认出是哪家的，再给出那一家的步骤
struct AddMail: View {
    @EnvironmentObject var model: AppModel
    @State var email = ""
    @State var provider: MailAccount.Provider?
    @State private var host = ""
    @State private var clientID = ""
    @State private var secret = ""
    /// 用户自己选过类型后，不再按地址改
    @State private var picked = false
    @State private var looking = false
    @State private var busy = false
    /// 学校或公司的邮箱由谁提供
    @State private var hostedBy: String?
    @State private var error: String?
    /// 微软登录要在网页上输入的代码，以及网址
    @State var code: (text: String, url: String)?
    @State private var task: Task<Void, Never>?
    var login: (MailAccount, String) async throws -> Void = tryLogin
    var signIn: MicrosoftLogin = microsoftLogin
    /// 为 nil 时没有“取消”
    var cancel: (() -> Void)?
    var close: () -> Void = {}

    private var address: String { email.trimmingCharacters(in: .whitespaces) }
    private var domain: String? {
        let p = address.lowercased().split(separator: "@", omittingEmptySubsequences: false)
        return p.count == 2 && !p[0].isEmpty && p[1].range(of: "^[a-z0-9-]+(\\.[a-z0-9-]+)*\\.[a-z]{2,}$", options: .regularExpression) != nil ? String(p[1]) : nil
    }
    private var ready: Bool {
        guard domain != nil, let provider, !busy else { return false }
        return provider == .outlook ? !clientID.isEmpty : !secret.isEmpty && (provider != .custom || !host.isEmpty)
    }
    /// 已经连接的 Outlook 用的微软应用 ID，再连接时直接用它
    private var knownID: String? { model.config.accounts.first { !$0.clientID.isEmpty }?.clientID }
    private var suggestions: [String] { model.calendar.addresses.filter { a in a != address && !model.mailRows.contains { $0.email.lowercased() == a.lowercased() } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Form {
                TextField(L("邮箱地址"), text: $email, prompt: Text("name@example.com"))
                if !suggestions.isEmpty { LabeledContent("") { HStack { ForEach(suggestions.prefix(3), id: \.self) { s in Button(s) { email = s }.buttonStyle(Pill(k: 0.92)) } }.padding(.vertical, 3) } }
                Picker(L("类型"), selection: Binding(get: { provider }, set: { provider = $0; picked = true; hostedBy = nil })) {
                    if provider == nil { Text(looking ? L("正在查询…") : L("输入地址后自动识别")).tag(MailAccount.Provider?.none) }
                    ForEach(MailAccount.Provider.allCases, id: \.self) { Text($0.label).tag(Optional($0)) }
                }
                if let hostedBy { LabeledContent("") { Text(L("这个邮箱由 \(hostedBy) 提供")).foregroundStyle(Ink.soft) } }
            }
            if let provider { steps(provider) }
            if let error { Text(error).font(12.5).foregroundStyle(Ink.red).textSelection(.enabled).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                if busy { ProgressView().controlSize(.small); Text(code == nil ? L("正在登录邮箱") : L("等你在网页上登录")).font(12.5).foregroundStyle(Ink.soft) }
                Spacer()
                if let cancel { Button(L("取消")) { task?.cancel(); cancel() }.buttonStyle(Pill()).keyboardShortcut(.cancelAction) }
                Button(L("连接"), action: connect).buttonStyle(Pill(main: true)).keyboardShortcut(.defaultAction).disabled(!ready)
            }
        }
        .task(id: address) { await identify() }
        .onAppear { if clientID.isEmpty { clientID = knownID ?? "" } }
    }

    // MARK: 步骤

    @ViewBuilder private func steps(_ p: MailAccount.Provider) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch p {
            case .gmail:
                step(1, L("登录后输入任意名称，例如“桌面日程”，再点“创建”。"), L("打开网页"), "https://myaccount.google.com/apppasswords")
                note(sentences(L("网页说不能使用时，要先开启两步验证。"), hostedBy == nil ? "" : L("学校或公司的账号也可能没有开放这项功能。")), L("开启两步验证"), "https://myaccount.google.com/signinoptions/two-step-verification")
                step(2, L("把得到的 16 位应用专用密码粘贴到这里，不要填登录密码。"))
                field(L("应用专用密码"))
            case .qq:
                step(1, L("登录后点右上角头像，进入“设置 → 账号与安全 → 安全设置”，开启 POP3/IMAP/SMTP 服务，再点“生成授权码”。"), L("打开网页"), "https://wx.mail.qq.com/")
                step(2, L("把 16 位授权码粘贴到这里。以后改了 QQ 密码，要重新生成。"))
                field(L("授权码"))
            case .netease163, .netease126:
                step(1, L("登录后点上方的“设置 → POP3/SMTP/IMAP”，开启 IMAP/SMTP 服务，按提示用手机发短信验证。"), L("打开网页"), p.webmail)
                step(2, L("授权码只显示一次。复制后粘贴到这里。"))
                field(L("授权码"))
            case .outlook: outlook
            case .custom:
                Form { TextField(L("IMAP 服务器"), text: $host, prompt: Text("imap.example.com")) }
                field(L("密码或授权码"))
                note(L("登录不上时，先在邮箱网页的设置里开启 IMAP，并看看有没有“客户端专用密码”。"))
            }
        }
    }

    @ViewBuilder private var outlook: some View {
        if knownID == nil {
            Text(L("微软不让其他软件用密码读取邮件。最简单的办法是让 Outlook 把新邮件自动转发到已经连接的邮箱。")).font(13).fixedSize(horizontal: false, vertical: true)
            forwarding
            DisclosureGroup { direct.padding(.top, 8) } label: { Text(L("我有微软应用 ID，直接读取")).font(13) }
        } else {
            direct
            DisclosureGroup { VStack(alignment: .leading, spacing: 12) { forwarding }.padding(.top, 8) } label: { Text(L("改用自动转发")).font(13) }
        }
    }
    @ViewBuilder private var forwarding: some View {
        let to = model.config.accounts.first { $0.provider != .outlook }?.email
        if let to {
            step(1, L("打开“转发和 IMAP”设置。网页要求登录并验证时，先完成验证。"), L("打开网页"),
                 hostedBy == nil ? "https://outlook.live.com/mail/0/options/mail/forwarding" : "https://outlook.office.com/mail/options/mail/forwarding")
            step(2, L("打开“启用转发”，填上 \(to)，选中“保留转发邮件的副本”，再保存。之后的新邮件会从 \(to) 读到。"), L("拷贝地址")) { copy(to) }
            Button(L("我已经设好转发")) { model.addForward(address, to: to); close() }.buttonStyle(Pill(main: true)).disabled(domain == nil).padding(.leading, 32)
        } else { Text(L("先在这里连接 Gmail、QQ 或 163 邮箱，再回来设置转发。")).font(13, .medium) }
        note(L("学校或公司的邮箱可能不允许转发。这时可以只同步日历：在系统设置的“互联网账户”里登录它，并打开“日历”。"), L("打开系统设置"), "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
    }
    private var direct: some View {
        VStack(alignment: .leading, spacing: 12) {
            Form { TextField(L("微软应用 ID"), text: $clientID, prompt: Text(L("Azure 里的“应用程序(客户端) ID”"))) }
            if let code {
                step(1, L("在微软网页上粘贴代码 \(code.text)。"), L("拷贝代码并打开网页")) { copy(code.text); open(code.url) }
                step(2, L("登录 \(address)，同意读取邮件。完成后这里会自动继续。"))
            } else { Text(L("点“连接”后会给出一个代码。在微软网页上输入它，登录，再同意读取邮件。只申请读取，不能改动或发送。")).font(13).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func step(_ n: Int, _ text: String, _ button: String? = nil, _ url: String) -> some View { step(n, text, button) { open(url) } }
    private func step(_ n: Int, _ text: String, _ button: String? = nil, _ act: @escaping () -> Void = {}) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)").font(12, .semibold).frame(width: 22, height: 22).background(Circle().fill(Ink.fill))
            Text(text).font(13).lineSpacing(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let button { Button(button, action: act).buttonStyle(Pill()) }
        }
    }
    private func note(_ text: String, _ button: String? = nil, _ url: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(text).font(12).foregroundStyle(Ink.soft).lineSpacing(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let button { Button(button) { open(url) }.buttonStyle(Ghost()) }
        }.padding(.leading, 32)
    }
    private func field(_ name: String) -> some View { SecureField(name, text: $secret, prompt: Text(name)).labelsHidden().textFieldStyle(.roundedBorder).padding(.leading, 32) }
    private func open(_ u: String) { if let u = URL(string: u) { NSWorkspace.shared.open(u) } }
    private func copy(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }

    // MARK: 识别和连接

    private func identify() async {
        error = nil
        guard !picked else { return }
        hostedBy = nil; looking = false
        guard let d = domain else { provider = nil; return }
        if let p = MailAccount.Provider.of(address) { provider = p; return }
        provider = nil
        try? await Task.sleep(nanoseconds: 600_000_000) // 等用户输完
        if Task.isCancelled { return }
        looking = true
        let mx = await MX.lookup(d)
        if Task.isCancelled || picked { return }
        looking = false
        if let h = MailAccount.Provider.hosted(by: mx) { provider = h.provider; host = h.host; hostedBy = h.name } else { provider = .custom; host = "imap." + d }
    }

    private func connect() {
        guard let provider else { return }
        busy = true; error = nil; code = nil
        let a = MailAccount(provider: provider, email: address, host: provider == .custom ? host.trimmingCharacters(in: .whitespaces) : "", clientID: clientID.trimmingCharacters(in: .whitespaces))
        // Google 把专用密码显示成四段，实际使用时没有空格
        let pw = provider == .gmail ? secret.filter { !$0.isWhitespace } : secret.trimmingCharacters(in: .whitespacesAndNewlines)
        task = Task {
            do {
                var s = pw
                if provider == .outlook { s = try await signIn(a) { code = ($0, $1) }.token } else { try await login(a, s) }
                try Task.checkCancellation()
                try model.connect(a, secret: s)
                close()
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
            busy = false; code = nil
        }
    }
}

/// 命令行连接邮箱：DeskCalendar --connect-mail 地址。授权码从标准输入读，不会出现在进程列表里。
/// Outlook 要加上 --client-id 微软应用ID：先打印网址和代码，再等用户在网页上登录。
func connectFromCommandLine(_ email: String, clientID: String?) async -> Int32 {
    guard let p = clientID == nil ? MailAccount.Provider.of(email) : .outlook, p != .outlook || clientID != nil else { print(L("不支持这个地址。Outlook 要加上 --client-id")); return 2 }
    do {
        var a = MailAccount(provider: p, email: email, clientID: clientID ?? ""), secret = "", note = ""
        if p == .outlook {
            let r = try await microsoftLogin(a) { code, url in print(L("网址 \(url)\n代码 \(code)")); fflush(stdout) }
            secret = r.token; note = L("，最近 30 天有 \(r.count) 封")
        } else {
            secret = readInput(); guard !secret.isEmpty else { print(L("没有收到授权码")); return 2 }
            try await tryLogin(a, secret)
        }
        var c = await AppModel.savedConfig(); a = c.connect(a) // 登录可能等了好几分钟，所以到这时才读设置
        try Keychain.set(a.secretName, secret)
        try saveFromCommandLine(c)
        print(L("已连接 \(p.label)") + note); return 0
    } catch { print(error.localizedDescription); return 1 }
}
/// 命令行记下已经设好的自动转发：DeskCalendar --forwarded-to 收件的邮箱。转发的邮箱地址从标准输入读。
func forwardFromCommandLine(_ to: String) async -> Int32 {
    var c = await AppModel.savedConfig()
    let from = readInput()
    guard from.contains("@"), let a = c.accounts.first(where: { $0.email.lowercased() == to.lowercased() || $0.provider.rawValue == to }) else { print(L("地址不对，或者收件的邮箱还没有连接")); return 2 }
    c.addForward(from, to: a.email)
    do { try saveFromCommandLine(c); print(L("已记下转发")); return 0 } catch { print(error.localizedDescription); return 1 }
}
private func readInput() -> String { String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self).filter { !$0.isWhitespace } }
/// 保存设置，并让正在运行的 app 重新读取。加上 --later 时不通知它，下次启动才生效
private func saveFromCommandLine(_ c: ScanConfig) throws {
    UserDefaults.standard.set(try JSONEncoder().encode(c), forKey: "scanConfig")
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
    if !CommandLine.arguments.contains("--later") { DistributedNotificationCenter.default().postNotificationName(AppDelegate.reloadRequest, object: nil, userInfo: nil, deliverImmediately: true) }
}
