import Foundation

public struct ScanState: Codable {
    public var candidates: [Candidate] = []
    /// 已处理过的邮件和文件（文件包含修改时间，改动后会重新处理）
    public var processed: Set<String> = []
    public var usage: [String: ClaudeUsage] = [:]
    public var lastScan: Date?
    /// 每个邮箱上次读取的情况，按账号编号；转发的邮箱按地址
    public var mail: [String: MailStatus]?
    /// 保存时用的是第几版识别规则
    public var rules: Int?
    /// 本机大模型从什么时候开始一直忙。太久了就先不用它
    public var busySince: Date?
    /// 哪些课有写明每一次日期的日程表
    public var courses: Set<String>?
    /// 以前自动加入的，已经按第几版规则复查过
    public var checked: Int?
    public init() {}

    /// 识别规则更新后，下次扫描把所有内容重新识别一遍。已有的结果先留着，重新读到时再换掉（Cleanup.merge）。返回是否需要重新扫描
    public mutating func renew() -> Bool {
        guard rules != Scanner.rules else { return false }
        rules = Scanner.rules
        guard !processed.isEmpty else { return false }
        processed = []
        return true
    }

    /// 收下这次找到的，返回新增了几条。有日程表的课，按“每周一次”推算的就不要了
    @discardableResult public mutating func take(_ r: ScanReport) -> Int {
        let known = (courses ?? []).union(r.courses ?? []); courses = known
        func extra(_ c: Candidate) -> Bool { c.status == .pending && c.weekly.map(known.contains) == true }
        candidates.removeAll(where: extra)
        return Cleanup.merge(r.found.filter { !extra($0) }, read: r.processed, into: &candidates)
    }

    /// 可以自动写进日历的：读得确定、还没过去的。一下子从文件里冒出很多条，多半是哪里不对，全都先让人看一眼
    public func ready(_ now: Date) -> [Candidate] {
        let l = candidates.filter { $0.status == .pending && $0.sure == true && ($0.allDay ? $0.start >= Calendar.current.startOfDay(for: now) : $0.start > now) }
        return l.filter { $0.kind == .file }.count > 30 ? l.filter { $0.kind != .file } : l
    }

    public static func load(_ url: URL) throws -> ScanState {
        guard FileManager.default.fileExists(atPath: url.path) else { return ScanState() }
        return try JSONDecoder().decode(ScanState.self, from: Data(contentsOf: url))
    }
    public func save(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

public struct ScanReport: Codable {
    public var found: [Candidate] = []
    public var processed: Set<String> = []
    public var usage = ClaudeUsage()
    public var mails = 0, files = 0, deferred = 0, clipped = 0
    public var problems: [String] = []
    /// 从转发的邮箱（按地址）新收到几封，以及最近一封的时间
    public var forwarded: [String: MailStatus] = [:]
    /// 本机大模型读了几封，有没有因为它忙而留下没读的
    public var understood = 0, busy = false
    /// 这次读到的日程表写明了哪些课
    public var courses: Set<String>?
    /// 邮件太多，这次只读了一部分，还剩几封
    public var left: Int?
    public init() {}
}

/// 读一个邮箱的进展
public enum MailEvent: Codable { case reading, done(Int), failed(String) }

public final class Scanner {
    let cfg: ScanConfig, processed: Set<String>, claude: ClaudeExtractor?, finder = DateFinder()
    let secret: (String) -> String?, saveSecret: (String, String) throws -> Void
    let progress: (String) -> Void, onMail: (String, MailEvent) -> Void
    /// 马上要读哪个文件；读完时是空的
    public var onFile: (String) -> Void = { _ in }
    /// 自测时换成连到本机的假服务器
    public var client: (MailAccount) -> IMAPClient = { IMAPClient(host: $0.host) }
    public var graph: (MailAccount) -> GraphMail = { GraphMail(clientID: $0.clientID) }
    /// 读懂一封邮件。为空时只用规则；自测时换成假的
    public var reader: ((SourceDoc, [DateFinder.Moment], Date) async throws -> Reading)?
    /// 内存吃紧时先等一会儿；还没缓解，就留到下次再读。自测时换成假的
    public var tight: () -> Bool = { Pressure.tight }, patience = 20.0
    /// 识别规则改了就加一，读过的内容会重新识别一遍
    public static let rules = 7
    /// 一次最多读这么多封，剩下的接着再来一次
    public var most = 300
    private var rep = ScanReport()
    private var queue: [ClaudeExtractor.Item] = []
    private var requests = 0, claudeFailed = false, busy = 0

    public init(config: ScanConfig, processed: Set<String>, claude: ClaudeExtractor?, secret: @escaping (String) -> String?,
                saveSecret: @escaping (String, String) throws -> Void, progress: @escaping (String) -> Void, onMail: @escaping (String, MailEvent) -> Void = { _, _ in }) {
        cfg = config; self.processed = processed; self.claude = claude
        self.secret = secret; self.saveSecret = saveSecret; self.progress = progress; self.onMail = onMail
    }

    public func run(now: Date = Date()) async -> ScanReport {
        for a in cfg.accounts {
            progress(L("正在读取 \(a.email)")); onMail(a.id, .reading)
            do { onMail(a.id, .done(try await (a.provider == .outlook ? outlook(a, now) : imap(a, now)))) }
            catch { onMail(a.id, .failed(error.localizedDescription)) }
        }
        if cfg.scanFiles { await files(now) }
        await flush(now)
        return rep
    }

    /// 返回收件箱里最近这段时间有多少封
    private func imap(_ a: MailAccount, _ now: Date) async throws -> Int {
        guard let pw = secret(a.secretName) else { throw AppError(L("没有保存授权码")) }
        let c = client(a)
        defer { c.close() }
        try await c.connect()
        try await c.login(user: a.email, password: pw)
        let v = try await c.openInbox()
        let all = try await c.search(since: now.addingTimeInterval(-Double(cfg.mailDays) * 86400))
        let uids = all.filter { !processed.contains("\(a.id)|\(v)|\($0)") }
        for (i, uid) in uids.prefix(most).enumerated() {
            if Task.isCancelled { return all.count }
            if i % 10 == 0 { progress(L("\(a.email)：第 \(i + 1) / \(min(most, uids.count)) 封")) }
            guard let d = try await c.fetch(uid: uid) else { rep.processed.insert("\(a.id)|\(v)|\(uid)"); continue }
            let m = MIME.parse(d)
            await read(m, "\(a.id)|\(v)|\(uid)", a.link(m), now)
        }
        await c.logout()
        rest(uids.count)
        return all.count
    }

    private func outlook(_ a: MailAccount, _ now: Date) async throws -> Int {
        guard let rt = secret(a.secretName) else { throw AppError(L("还没有登录微软账号")) }
        let g = graph(a), (access, fresh) = try await g.refresh(rt)
        if fresh != rt { try saveSecret(a.secretName, fresh) }
        let all = try await g.inbox(access, since: now.addingTimeInterval(-Double(cfg.mailDays) * 86400))
        let new = all.filter { !processed.contains("\(a.id)|\($0.id)") }
        for (i, m) in new.prefix(most).enumerated() {
            if Task.isCancelled { return all.count }
            if i % 10 == 0 { progress(L("\(a.email)：第 \(i + 1) / \(min(most, new.count)) 封")) }
            guard let d = try await g.message(m.id, access) else { rep.processed.insert("\(a.id)|\(m.id)"); continue }
            await read(MIME.parse(d), "\(a.id)|\(m.id)", m.link.isEmpty ? a.provider.webmail : m.link, now)
        }
        rest(new.count)
        return all.count
    }
    /// 这一批顺利读完了，记下还剩几封
    private func rest(_ n: Int) {
        guard n > most else { return }
        rep.deferred += n - most; rep.left = (rep.left ?? 0) + n - most
    }

    /// 一封新邮件：先看是不是从别的邮箱转发来的，再找日程
    private func read(_ m: ParsedMail, _ key: String, _ link: String, _ now: Date) async {
        rep.mails += 1
        for f in cfg.forwards ?? [] where m.to.contains(f.id) {
            let o = rep.forwarded[f.id], t = m.date ?? now
            rep.forwarded[f.id] = MailStatus(checked: max(o?.checked ?? t, t), count: (o?.count ?? 0) + 1)
        }
        await take(SourceDoc(m, key: key, link: link, mine: cfg.accounts.map { $0.email.lowercased() } + (cfg.forwards ?? []).map { $0.id.lowercased() }, date: now), now)
    }

    private func files(_ now: Date) async {
        progress(L("正在查找文件"))
        let (list, bad) = FileSource.list(cfg.folders, since: now.addingTimeInterval(-Double(cfg.fileDays) * 86400))
        for b in bad { rep.problems.append(L("无法读取文件夹：\(b)")) }
        let todo = list.compactMap { f -> (URL, Date, String)? in
            let k = "file|\(f.url.path)|\(Int(f.modified.timeIntervalSince1970))|\(f.size)"
            return processed.contains(k) ? nil : (f.url, f.modified, k)
        }
        for (i, f) in todo.enumerated() {
            if Task.isCancelled { return }
            if i % 10 == 0 { progress(L("文件：第 \(i + 1) / \(todo.count) 个")) }
            onFile(f.2)
            let doc = autoreleasepool { FileSource.load(f.0, modified: f.1, key: f.2) }
            onFile("")
            guard let d = doc else { rep.processed.insert(f.2); continue }
            rep.files += 1
            await take(d, now)
        }
    }

    private func take(_ d: SourceDoc, _ now: Date) async {
        if d.kind == .file {
            if (d.title as NSString).pathExtension.lowercased() == "xlsx" { rep.found += Sheets.dues(d, finder, now); rep.processed.insert(d.key); return }
            if let p = Lessons.read(d, finder.moments(in: d.text, reference: d.date, now: now), now) {
                rep.found += p.found; if let c = p.course { rep.courses = (rep.courses ?? []).union([c]) }
                rep.processed.insert(d.key); return
            }
        }
        if !d.ics.isEmpty {
            for e in d.ics where e.end >= Calendar.current.startOfDay(for: now) {
                var c = Candidate(title: e.title.isEmpty ? d.title : e.title, start: e.start, end: e.end, allDay: e.allDay, location: e.location,
                                  notes: e.notes, kind: d.kind, sourceKey: d.key, sourceTitle: d.title, sourceLink: d.link,
                                  snippet: Candidate.invitation, lowConfidence: false)
                c.zone = TimeZone.current.identifier
                if d.kind == .mail {
                    let ad = d.bulk || Cleanup.isAd(subject: d.title, from: d.from, text: d.text, bulk: d.bulk)
                    c.mail = MailText(d); c.sure = !ad && !e.repeats; c.hint = ad ? "群发邮件里的日历附件" : e.repeats ? "重复的日程，加入的只有第一次" : nil
                }
                rep.found.append(c)
            }
            rep.processed.insert(d.key); return
        }
        // 有 Claude 时由它判断；只在本机识别时，先去掉广告和资讯推送
        if d.kind == .mail && claude == nil && Cleanup.isAd(subject: d.title, from: d.from, text: d.text, bulk: d.bulk) { rep.processed.insert(d.key); return }
        if d.kind == .mail && claude == nil { await understand(d, now); return }
        let (s, clipped) = finder.snippets(in: d.text, reference: d.date, now: now, requireKeyword: d.kind == .file || claude == nil)
        if clipped { rep.clipped += 1 }
        if s.isEmpty { rep.processed.insert(d.key); return }
        if claude == nil {
            // 自己写的笔记不用大模型：同几个日期反复提到，它容易张冠李戴
            if d.kind == .file && reader != nil && !Self.notes.contains((d.title as NSString).pathExtension.lowercased()) { await understand(d, now) }
            else { rep.found += local(d, s); rep.processed.insert(d.key) }
            return
        }
        queue.append(.init(doc: d, snippets: s))
        let size = queue.reduce(0) { $0 + $1.snippets.reduce(0) { $0 + $1.text.count } }
        if queue.count >= 8 || size > 16000 { await flush(now) }
    }

    private func local(_ d: SourceDoc, _ s: [DateFinder.Snippet]) -> [Candidate] {
        finder.localCandidates(d, s).map { var c = $0; c.zone = TimeZone.current.identifier; if d.kind == .mail { c.mail = MailText(d) } else { c.hint = Self.notes.contains((d.title as NSString).pathExtension.lowercased()) ? "笔记里写的，要不要加由你定" : "文件里提到的，要不要加由你定" }; return c }
    }

    static let notes: Set<String> = ["md", "txt"]

    /// 在本机读懂一封邮件，或者一份 PDF、Word。里面没有今后的日期就不用读
    private func understand(_ d: SourceDoc, _ now: Date) async {
        let ms = finder.moments(in: d.text, reference: d.date, now: now)
        if ms.isEmpty { rep.processed.insert(d.key); return }
        var r: Reading?
        if let reader {
            do {
                guard busy < 3 else { throw LocalModel.Busy() } // 连着三次都忙，这次就不再试了
                if tight() { try? await Task.sleep(nanoseconds: UInt64(patience * 1e9)); if tight() { throw LocalModel.Busy() } }
                progress(L("正在读“\(d.title.prefix(24))”"))
                r = try await reader(d, ms, now); rep.understood += 1; busy = 0
            } catch is LocalModel.Busy { busy += 1; rep.busy = true; rep.deferred += 1; return } catch {}
        }
        if d.kind == .file {
            let plain = local(d, finder.snippets(in: d.text, reference: d.date, now: now, requireKeyword: true).items)
            rep.found += r.map { Composer.document(d, $0, ms, plain, home: cfg.home, now: now) } ?? plain
            rep.processed.insert(d.key); return
        }
        let found = Composer.candidates(d, r, ms, home: cfg.home, now: now)
        // 没有大模型，或者它读不了这一封：按老办法找
        rep.found += r == nil && found.isEmpty ? local(d, finder.snippets(in: d.text, reference: d.date, now: now, requireKeyword: true).items) : found
        rep.processed.insert(d.key)
    }

    private func flush(_ now: Date) async {
        let batch = queue; queue = []
        guard let claude, !batch.isEmpty else { return }
        await send(batch, claude, now)
    }

    /// 机票以程序核对过的为准
    private func checked(_ found: [Candidate], _ batch: [ClaudeExtractor.Item], _ now: Date) -> [Candidate] {
        batch.reduce(into: found) { out, it in
            guard it.doc.kind == .mail else { return }
            let legs = Composer.candidates(it.doc, nil, finder.moments(in: it.doc.text, reference: it.doc.date, now: now), home: cfg.home, now: now)
            out.removeAll { c in c.sourceKey == it.doc.key && legs.contains { abs($0.start.timeIntervalSince(c.start)) < 60 } }
            out += legs
        }
    }

    private func send(_ batch: [ClaudeExtractor.Item], _ claude: ClaudeExtractor, _ now: Date) async {
        // 没处理的内容不标记为“已处理”，下次扫描会继续
        guard requests < cfg.maxRequests, !claudeFailed, !Task.isCancelled else { rep.deferred += batch.count; return }
        requests += 1
        progress(L("Claude 正在识别 \(batch.count) 份内容"))
        func add(_ u: ClaudeUsage) { rep.usage.input += u.input; rep.usage.output += u.output }
        do {
            let (c, u) = try await claude.extract(batch, now: now)
            rep.found += checked(c, batch, now); add(u)
            rep.processed.formUnion(batch.map(\.doc.key))
        } catch let e as ClaudeExtractor.BadOutput {
            add(e.usage)
            if batch.count > 1 {
                // 拆开重试，一份有问题的内容不会拖累其他内容
                for it in batch { await send([it], claude, now) }
            } else {
                // 标记为已处理，否则每次扫描都会为它重复付费
                rep.processed.insert(batch[0].doc.key)
                rep.problems.append(L("“\(batch[0].doc.title)”没能识别，已跳过"))
            }
        } catch {
            claudeFailed = true
            rep.deferred += batch.count
            rep.problems.append(error.localizedDescription)
        }
    }
}

/// 该不该自动扫描。到点由系统挑省电的时候来问，可能提前或推后四分之一；从来没扫描过的不自动开始
public func scanDue(last: Date?, minutes: Int, now: Date = Date()) -> Bool {
    guard let last, minutes > 0 else { return false }
    return now.timeIntervalSince(last) > Double(minutes) * 60 * 0.7
}

/// 把时间重叠的日程分到并排的列里，返回每个日程的 (列, 总列数)。
public func layoutColumns(_ items: [(start: Double, end: Double)]) -> [(col: Int, cols: Int)] {
    var res = Array(repeating: (col: 0, cols: 1), count: items.count)
    var group: [Int] = [], ends: [Double] = [], groupEnd = -Double.infinity
    func close() { for i in group { res[i].cols = ends.count }; group = []; ends = [] }
    for i in items.indices.sorted(by: { (items[$0].start, -items[$0].end) < (items[$1].start, -items[$1].end) }) {
        let e = items[i]
        if e.start >= groupEnd { close(); groupEnd = -Double.infinity }
        if let c = ends.firstIndex(where: { $0 <= e.start }) { ends[c] = e.end; res[i].col = c } else { res[i].col = ends.count; ends.append(e.end) }
        group.append(i); groupEnd = max(groupEnd, e.end)
    }
    close()
    return res
}

/// 一条日程占用哪些日期（每天的零点），只算 lo 到 hi 之间。结束在零点的不算到第二天。
public func coveredDays(start: Date, end: Date, allDay: Bool, from lo: Date, to hi: Date, calendar c: Calendar = .current) -> [Date] {
    let last = c.startOfDay(for: min(hi, max(start, allDay ? end : end.addingTimeInterval(-1))))
    var day = c.startOfDay(for: max(lo, start)), out: [Date] = []
    while day <= last {
        out.append(day)
        day = c.startOfDay(for: c.date(byAdding: .day, value: 1, to: day)!)
    }
    return out
}
