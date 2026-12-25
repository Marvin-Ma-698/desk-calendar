import Foundation

public enum SourceKind: String, Codable { case mail, file }

/// 从邮件或文件里找到、等用户确认的日程。
public struct Candidate: Codable, Identifiable, Equatable {
    public enum Status: String, Codable { case pending, accepted, dismissed }
    public var id = UUID().uuidString
    public var title: String
    public var start: Date
    public var end: Date
    public var allDay: Bool
    public var location: String
    public var notes: String
    public var kind: SourceKind
    public var sourceKey: String
    public var sourceTitle: String
    /// 文件路径，或邮件的网页链接（可能为空）
    public var sourceLink: String
    public var snippet: String
    public var lowConfidence: Bool
    public var status: Status = .pending
    // 下面这些是后来加的，必须可选，否则读不出旧版保存的列表
    /// 确定是用户自己的安排，时间也核对过，可以自动加入
    public var sure: Bool?
    /// 不能自动加入的原因，给用户看
    public var hint: String?
    /// 时间按哪个时区算的；全天的是“哪一天”按哪个时区算的
    public var zone: String?
    /// 自动加入日历的时间，以及加入后的编号（EKEvent.calendarItemIdentifier）
    public var added: Date?, eventID: String?
    /// 邮件原文
    public var mail: MailText?
    /// 按“每周一次”推算出来的课，记着是哪一门
    public var weekly: String?
    /// 来自表格：同一天可以有好几件事
    var inTable: Bool { kind == .file && sourceTitle.lowercased().hasSuffix(".xlsx") }

    public init(title: String, start: Date, end: Date, allDay: Bool, location: String = "", notes: String = "",
                kind: SourceKind, sourceKey: String, sourceTitle: String, sourceLink: String, snippet: String,
                lowConfidence: Bool) {
        self.title = title; self.start = start; self.end = end; self.allDay = allDay
        self.location = location; self.notes = notes; self.kind = kind; self.sourceKey = sourceKey
        self.sourceTitle = sourceTitle; self.sourceLink = sourceLink; self.snippet = snippet
        self.lowConfidence = lowConfidence
    }

    /// 来自日历邀请的，snippet 写这个
    public static let invitation = "来自日历邀请"
    /// 给用户看的原文
    public var excerpt: String { snippet == Self.invitation ? L(Said(Self.invitation)) : snippet }
    /// 邮箱自己也会把邀请放进日历。刚收到的先等它同步过来，免得有两条
    public func tooFresh(_ now: Date) -> Bool { snippet == Self.invitation && now.timeIntervalSince(mail?.date ?? .distantPast) < 1800 }

    /// 全天的日程记的是哪一天的零点。电脑换了时区，零点也变了，要挪到新时区的同一天
    public mutating func anchor(to z: TimeZone) {
        guard allDay, let old = zone.flatMap(TimeZone.init(identifier:)), old.identifier != z.identifier else { return }
        var a = Calendar(identifier: .gregorian), b = a; a.timeZone = old; b.timeZone = z
        func move(_ d: Date) -> Date { b.date(from: a.dateComponents([.year, .month, .day], from: d)) ?? d }
        start = move(start); end = move(end); zone = z.identifier
    }

    public func isSame(as o: Candidate) -> Bool {
        // 文件改动后 sourceKey 会变，所以文件按路径比较
        let sameSource = sourceKey == o.sourceKey || (kind == .file && o.kind == .file && sourceLink == o.sourceLink)
        if sameSource && abs(start.timeIntervalSince(o.start)) < 60 && allDay == o.allDay && (!inTable || title == o.title) { return true }
        func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }
        // 同一天、同样的名字，但写的时间不同：可能是改了时间，不能当成同一条丢掉
        return !norm(title).isEmpty && norm(title) == norm(o.title) && Calendar.current.isDate(start, inSameDayAs: o.start) && (allDay || o.allDay || abs(start.timeIntervalSince(o.start)) < 60)
    }
}

/// 留着给用户看的邮件原文
public struct MailText: Codable, Equatable {
    public var from: String, date: Date, text: String
    public init(from: String, date: Date, text: String) { self.from = from; self.date = date; self.text = text }
    /// 去掉空行，太长的只留前面一部分
    public init(_ d: SourceDoc) {
        let t = d.whole ?? (d.text.hasPrefix(d.title + "\n") ? String(d.text.dropFirst(d.title.count + 1)) : d.text)
        self.init(from: d.from, date: d.date, text: String(t.replacingOccurrences(of: "[ \\t]*\\n\\s*\\n+", with: "\n\n", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines).prefix(6000)))
    }
}

/// 一封邮件或一个文件，已经提取成纯文本。
public struct SourceDoc {
    public var key: String
    public var kind: SourceKind
    public var title: String
    public var date: Date
    public var text: String
    public var link: String
    public var ics: [ICSEvent]
    public var from: String
    /// 群发邮件
    public var bulk: Bool
    /// 发件人那边比格林尼治时间早多少秒（邮件头 Date 里的 +0900）
    public var offset: Int?
    /// 连同引用的旧邮件，给用户看原文时用；没有引用时为空
    public var whole: String?
    public init(key: String, kind: SourceKind, title: String, date: Date, text: String, link: String, ics: [ICSEvent] = [], from: String = "", bulk: Bool = false, offset: Int? = nil) {
        self.offset = offset; self.key = key; self.kind = kind; self.title = title; self.date = date
        self.text = text; self.link = link; self.ics = ics; self.from = from; self.bulk = bulk
    }
}

public struct MailAccount: Codable, Identifiable, Equatable, Sendable {
    public enum Provider: String, Codable, CaseIterable, Sendable {
        case gmail, qq, netease163, netease126, outlook, custom
        public var label: String {
            switch self {
            case .gmail: "Gmail"
            case .qq: L("QQ 邮箱")
            case .netease163: L("163 邮箱")
            case .netease126: L("126 邮箱")
            case .outlook: L("Outlook / 微软账号")
            case .custom: L("其他 IMAP 邮箱")
            }
        }
        /// 桌面上用的短名字
        public var short: String {
            switch self {
            case .gmail: "Gmail"
            case .qq: "QQ"
            case .netease163: "163"
            case .netease126: "126"
            case .outlook: "Outlook"
            case .custom: ""
            }
        }
        public var host: String {
            switch self {
            case .gmail: "imap.gmail.com"
            case .qq: "imap.qq.com"
            case .netease163: "imap.163.com"
            case .netease126: "imap.126.com"
            case .outlook, .custom: ""
            }
        }
        public var webmail: String {
            switch self {
            case .gmail: "https://mail.google.com/"
            case .qq: "https://mail.qq.com/"
            case .netease163: "https://mail.163.com/"
            case .netease126: "https://mail.126.com/"
            case .outlook: "https://outlook.office.com/mail/"
            case .custom: ""
            }
        }
    }
    public var id = UUID().uuidString
    public var provider: Provider
    public var email: String
    public var host: String
    /// 仅 Outlook：用户自己在 Microsoft Entra 注册的应用 ID
    public var clientID: String
    public init(provider: Provider, email: String, host: String = "", clientID: String = "") {
        self.provider = provider; self.email = email
        self.host = host.isEmpty ? provider.host : host
        self.clientID = clientID
    }
    public var secretName: String { "mail:" + id }
}

/// 微软不让其他软件用密码读取的邮箱，由用户在网页上设成自动转发到另一个已经连接的邮箱
public struct Forward: Codable, Identifiable, Equatable {
    public var email: String, to: String
    public var id: String { email.lowercased() }
    public init(email: String, to: String) { self.email = email; self.to = to }
}

/// 一个邮箱上次读取的情况
public struct MailStatus: Codable, Equatable {
    /// 上次读成功的时间；转发的邮箱是最近一封转来的邮件的时间
    public var checked: Date?
    /// 上次没读成的原因
    public var error: String?
    /// 收件箱里最近这段时间有多少封；转发的邮箱是已经收到几封
    public var count = 0
    public init(checked: Date? = nil, error: String? = nil, count: Int = 0) { self.checked = checked; self.error = error; self.count = count }
}

public struct ScanConfig: Codable, Equatable {
    public var accounts: [MailAccount] = []
    /// 后来才加的项目都要是可选的，否则读不出旧版保存的设置
    public var forwards: [Forward]?
    public var folders: [String] = ["Desktop", "Documents", "Downloads"].map { NSHomeDirectory() + "/" + $0 }
    public var scanFiles = true
    public var useClaude = true
    public var model = "claude-opus-5-6"
    public var mailDays = 30
    public var fileDays = 90
    public var intervalMinutes = 60
    /// 每次扫描最多调用几次 Claude，剩下的留到下一次
    public var maxRequests = 10
    /// 确定的日程自动加入日历，没设过就是打开
    public var autoAdd: Bool?
    /// 平时住的地方的时区。邮件里没写是哪里的时间时按它算；出门时电脑的时区会变，这个不变
    public var homeZone: String?
    public var home: TimeZone { homeZone.flatMap(TimeZone.init(identifier:)) ?? .current }
    public init() {}
}

public struct AppError: LocalizedError {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}
