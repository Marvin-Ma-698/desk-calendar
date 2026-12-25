import Core
import Foundation

/// 在默认文件夹上试跑本机初筛，只输出数量和耗时，不输出任何文件名或内容，也不联网。
func stats(_ shard: String) { // 例如 "0/3"：只处理第 0 份，共 3 份
    let p = shard.split(separator: "/").compactMap { Int($0) }, (k, n) = p.count == 2 ? (p[0], p[1]) : (0, 1)
    let cfg = ScanConfig(), now = Date(), finder = DateFinder()
    var t0 = Date()
    let (list, bad) = FileSource.list(cfg.folders, since: now.addingTimeInterval(-Double(cfg.fileDays) * 86400))
    print("files \(list.count), unreadable folders \(bad.count), listing \(String(format: "%.1f", Date().timeIntervalSince(t0))) s")
    print("types", Dictionary(grouping: list) { $0.url.pathExtension.lowercased() }.mapValues(\.count))
    t0 = Date()
    var done = 0, failed = 0, hit = 0, chars = 0, clipped = 0, local = 0, ics = 0, slowest = 0.0
    for (i, f) in list.enumerated() where i % n == k {
        if Date().timeIntervalSince(t0) > 45 { break }
        let t = Date()
        autoreleasepool {
            guard let d = FileSource.load(f.url, modified: f.modified, key: f.url.path) else { failed += 1; return }
            ics += d.ics.count
            let r = finder.snippets(in: d.text, reference: d.date, now: now, requireKeyword: true)
            if !r.items.isEmpty { hit += 1; chars += r.items.reduce(0) { $0 + $1.text.count }; local += finder.localCandidates(d, r.items).count }
            if r.clipped { clipped += 1 }
        }
        done += 1; slowest = max(slowest, Date().timeIntervalSince(t))
    }
    print("read \(done) in \(String(format: "%.1f", Date().timeIntervalSince(t0))) s, slowest \(String(format: "%.1f", slowest)) s, unreadable \(failed)")
    print("with dates \(hit), chars \(chars), clipped \(clipped), local candidates \(local), ics events \(ics)")
}

/// 只读：按真正扫描的流程读一遍默认文件夹，打印“待确认”里会出现什么（有文件名和标题）。不保存，也不联网
private func when(_ c: Candidate, _ f: DateFormatter) -> String {
    let a = f.string(from: c.start), b = f.string(from: c.end)
    return !c.allDay ? a : String(a.prefix(5)) + (c.end > c.start ? "–" + b.prefix(5) : "      ")
}
/// SelfTest --kept：只读。app 里还留着正文的那些邮件，按现在的规则再读一遍，看会不会自动加入
func keptTrial() async {
    let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/DeskCalendar/state.json"), f = DateFormatter(); f.dateFormat = "MM-dd HH:mm"
    guard let st = try? ScanState.load(url) else { print("读不到列表"); return }
    let finder = DateFinder(), now = Date(); var seen = Set<String>(), all: [Candidate] = []
    for o in st.candidates.sorted(by: { $0.start < $1.start }) where o.mail != nil && seen.insert(o.sourceKey).inserted {
        let m = o.mail!, d = SourceDoc(key: o.sourceKey, kind: .mail, title: o.sourceTitle, date: m.date, text: o.sourceTitle + "\n" + m.text, link: "", from: m.from), ms = finder.moments(in: d.text, reference: m.date, now: now)
        let ad = Cleanup.isAd(subject: d.title, from: d.from, text: d.text, bulk: false), r = ad || ms.isEmpty ? nil : try? await LocalModel.read(d, ms, now)
        let got = ad || ms.isEmpty ? [] : Composer.candidates(d, r, ms, home: .current, now: now)
        all += got
        print("[\(o.status)]", ad ? "广告" : r.map { "\($0.mail)" } ?? "-", got.isEmpty ? "不列" : got.map { "\(when($0, f)) \($0.sure == true ? "自动!" : "问") \($0.title)\($0.hint.map { "（" + $0 + "）" } ?? "")" }.joined(separator: " | "))
    }
    // 装上新版、重新读完以后，列表会变成这样
    var list = st.candidates; list.removeAll { $0.status == .pending && $0.kind == .mail }
    _ = Cleanup.merge(all, read: Set(all.map(\.sourceKey)), into: &list)
    for c in list.filter({ $0.kind == .mail && $0.status == .pending }).sorted(by: { $0.start < $1.start }) { print("→", when(c, f), c.sure == true ? "自动!" : "问", c.title, c.hint ?? "") }
}
func fileTrial() async {
    var cfg = ScanConfig(); cfg.accounts = []; cfg.useClaude = false
    let s = Scanner(config: cfg, processed: [], claude: nil, secret: { _ in nil }, saveSecret: { _, _ in }, progress: { _ in })
    if LocalModel.problem == nil { s.reader = LocalModel.read }
    let t = Date(), r = await s.run(), f = DateFormatter(); f.dateFormat = "MM-dd HH:mm"
    var st = ScanState(); st.take(r); let list = st.candidates
    for c in list.sorted(by: { $0.start < $1.start }) { print(when(c, f), c.sure == true ? "自动!" : "问    ", c.title, "←", c.sourceTitle) }
    print("files \(r.files), read by the model \(r.understood), found \(r.found.count), listed \(list.count), \(String(format: "%.0f", Date().timeIntervalSince(t))) s", r.problems)
}

/// SelfTest --file 路径 [字数]：只读。看一份文件读出来的文字，以及会列出什么
func oneFile(_ path: String, _ limit: Int) async {
    let u = URL(fileURLWithPath: path), at = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
    guard let d = FileSource.load(u, modified: at, key: path) else { print("读不了"); return }
    let finder = DateFinder(), now = Date(), ms = finder.moments(in: d.text, reference: d.date, now: now), f = DateFormatter(); f.dateFormat = "MM-dd HH:mm"
    print("== \(d.title) 改动于 \(f.string(from: at)) 文字 \(d.text.count) 日历事件 \(d.ics.count) 今后的日期 \(ms.count)"); print(d.text.prefix(limit))
    if let p = Lessons.read(d, ms, now) { print("课表", p.course ?? "-"); for c in p.found { print("→", when(c, f), c.sure == true ? "自动!" : "问", c.title, "@", c.location) }; return }
    if path.lowercased().hasSuffix(".xlsx") { for c in Sheets.dues(d, finder, now) { print("→", when(c, f), c.sure == true ? "自动!" : "问", c.title, c.hint ?? "") }; return }
    let r = ms.isEmpty ? nil : try? await LocalModel.read(d, ms, now), plain = finder.localCandidates(d, finder.snippets(in: d.text, reference: d.date, now: now, requireKeyword: true).items)
    if let r { print("模型说：\(r.mail)"); for e in r.events { print("  ", e.kind, "|", e.name, "|", e.title, "|", e.start, "~", e.end ?? "-", "|", e.place ?? "-") } }
    for c in r.map({ Composer.document(d, $0, ms, plain, home: .current, now: now) }) ?? plain { print("→", when(c, f), c.sure == true ? "自动!" : "问", c.title, c.hint ?? "") }
}

/// SelfTest --dates 0/3：只读。哪些文件里写着今后的日期，写在哪一行（用来找漏掉的事）
func dateLines(_ shard: String, _ folder: String? = nil) {
    let p = shard.split(separator: "/").compactMap { Int($0) }, (k, n) = p.count == 2 ? (p[0], p[1]) : (0, 1)
    let cfg = ScanConfig(), now = Date(), finder = DateFinder()
    let (list, _) = FileSource.list(folder.map { [$0] } ?? cfg.folders, since: now.addingTimeInterval(-Double(cfg.fileDays) * 86400))
    for (i, x) in list.enumerated() where i % n == k {
        autoreleasepool {
            guard let d = FileSource.load(x.url, modified: x.modified, key: x.url.path) else { print("打不开 \(x.url.path)"); return }
            if d.text.filter({ !$0.isWhitespace }).count < 20 { print("没有文字 \(x.url.path) \(x.size / 1024) KB"); return }
            let ms = finder.moments(in: d.text, reference: d.date, now: now); if ms.isEmpty { return }
            print("## \(x.url.path) | \(ms.count)"); let ns = d.text as NSString
            for m in ms.prefix(7) { print("   ", m.label, "|", ns.substring(with: ns.lineRange(for: m.range)).trimmingCharacters(in: .whitespacesAndNewlines).prefix(110)) }
        }
    }
}
