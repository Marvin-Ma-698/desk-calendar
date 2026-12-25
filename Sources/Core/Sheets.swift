import Foundation

/// 读 .xlsx（一个 zip，里面是 XML），只取文字；在有“截止日期”一栏的表里找还没做完的事
public enum Sheets {
    private static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: [.caseInsensitive]) }
    private static func has(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: s.utf16.count)) != nil }

    private static let due = re("^(?:申请|投递|报名|提交|応募|申込)?(?:截止(?:日期|时间|日)?|締切日?|締め切り|〆切|提出期限|deadline|ddl|due(?: date)?)$")
    private static let name = re("^(?:公司|企业|单位|学校|会社|项目|事项|事情|任务|待办|to-?do|内容|名称|标题|课程|科目|課題|作业|岗位|职位|職種|タスク|件名|company|project|task|item|title|name|position|role)(?:名称?)?$")
    private static let task = re("^(?:事项|事情|任务|作业|課題|待办|タスク|task|to-?do)")
    private static let status = re("^(?:当前)?(?:状态|进度|完成(?:情况)?|結果|结果|状況|ステータス|進捗|status|progress|done)$"), handed = re("^(?:投递|提交|完成|提出|応募|完了|交付)(?:日期?|时间)$")
    private static let closed = re("已|完了|完成|済|拒|不合格|不通过|落选|放弃|取消|中止|不投|过期|投递中|筛|测评中|评估|面试|✓|✔|√|done|yes|submitted|applied|closed|reject|withdr|declin|offer|review")
    private static let copy = re("备份|備份|副本|backup|バックアップ|コピー|\\bcopy\\b"), aside = re("[（(【][^）)】]*[）)】]"), more = re("[年月日号時点分前截止至まで正午中下上周星期曜一二三四五六七火水木金土TZ]")

    public static func isCopy(_ file: String) -> Bool { has(copy, file) }

    /// text：每行是表里的一行，各栏用制表符隔开，表之间用换页符隔开
    public static func dues(_ d: SourceDoc, _ finder: DateFinder, _ now: Date) -> [Candidate] {
        func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
        func short(_ s: String) -> String {
            let t = trim(aside.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: s.utf16.count), withTemplate: " ")).replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)
            return t.contains(where: { $0.isLetter }) ? String(t.prefix(32)) : ""
        }
        var out: [Candidate] = []
        for table in d.text.components(separatedBy: "\u{0C}") {
            let rows = table.components(separatedBy: "\n").map { $0.components(separatedBy: "\t").map(trim) }
            guard let h = rows.prefix(10).firstIndex(where: { $0.contains { has(due, $0) } }), let at = rows[h].firstIndex(where: { has(due, $0) }) else { continue }
            let head = rows[h], names = head.indices.filter { has(name, head[$0]) }, state = head.firstIndex { has(status, $0) }, sent = head.firstIndex { has(handed, $0) }
            // 没有“状态”一栏的公司、岗位列表是资料，不是要做的事
            if state == nil && sent == nil && !names.contains(where: { has(task, head[$0]) }) { continue }
            var list: [Candidate] = []
            for r in rows[(h + 1)...] where r.count > at {
                guard let m = date(r[at], d, finder, now) else { continue }
                if let i = state, i < r.count, has(closed, r[i]) { continue }
                if let i = sent, i < r.count, r[i].contains(where: \.isNumber) { continue }
                let t = (names.isEmpty ? r.indices.filter { $0 != at && !short(r[$0]).isEmpty } : names).prefix(2).compactMap { $0 < r.count ? short(r[$0]) : nil }.filter { !$0.isEmpty }.joined(separator: " ")
                guard !t.isEmpty, let start = Trips.date(m.day, m.time ?? "00:00", .current) else { continue }
                var c = Candidate(title: "截止：" + t, start: start, end: start.addingTimeInterval(m.time == nil ? 3600 : 1800), allDay: m.time == nil, kind: .file, sourceKey: d.key, sourceTitle: d.title, sourceLink: d.link,
                                  snippet: String(r.filter { !$0.isEmpty }.joined(separator: " | ").prefix(200)), lowConfidence: true)
                c.zone = TimeZone.current.identifier; c.sure = true
                list.append(c)
            }
            if list.count > 12 { for i in list.indices { list[i].sure = false; list[i].hint = "一份文件里有很多条，请看看是不是都要" } }
            out += list
        }
        return out
    }
    /// 格子里只有一个日期才算。Excel 自己的日期是从 1899-12-30 数起的天数
    private static func date(_ s: String, _ d: SourceDoc, _ finder: DateFinder, _ now: Date) -> DateFinder.Moment? {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = c.timeZone; f.dateFormat = "yyyy-MM-dd HH:mm"
        var text = s
        if let v = Double(s) {
            guard (40000..<60000).contains(v) else { return nil }
            let t = f.string(from: Date(timeIntervalSince1970: ((v - 25569) * 1440).rounded() * 60))
            text = v == v.rounded() ? String(t.prefix(10)) : t
        }
        guard more.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: text.utf16.count), withTemplate: "").filter(\.isLetter).count <= 1 else { return nil }
        let l = finder.moments(in: text, reference: d.date, now: now), timed = l.filter { $0.time != nil } // 写了几点的，日期和时间各算一条
        guard Set(l.map(\.day)).count == 1, timed.count <= 1, let m = timed.first ?? l.first, let day = f.date(from: m.day + " 00:00") else { return nil }
        // 没写年份的“9月30日”，离现在很远的多半是已经过去的那个
        return text.range(of: "20[0-9]{2}", options: .regularExpression) != nil || day.timeIntervalSince(now) < 120 * 86400 ? m : nil
    }

    // MARK: 读文件

    public static func text(_ u: URL) -> String? {
        guard let d = try? Data(contentsOf: u), d.count < 5_000_000 else { return nil }
        let z = unzip(d) { $0 == "xl/sharedStrings.xml" || $0.hasPrefix("xl/worksheets/sheet") }
        if z.isEmpty { return nil }
        let shared = z["xl/sharedStrings.xml"].map { XML($0, []).strings } ?? []
        return z.keys.filter { $0.hasPrefix("xl/worksheets/") }.sorted { ($0.count, $0) < ($1.count, $1) }.map { XML(z[$0]!, shared).rows.joined(separator: "\n") }.joined(separator: "\u{0C}")
    }

    static func unzip(_ d: Data, _ want: (String) -> Bool) -> [String: Data] {
        let b = [UInt8](d)
        func n(_ i: Int, _ k: Int) -> Int { i >= 0 && i + k <= b.count ? (0..<k).reduce(0) { $0 | Int(b[i + $1]) << (8 * $1) } : 0 }
        guard b.count > 22, let e = stride(from: b.count - 22, through: max(0, b.count - 65557), by: -1).first(where: { n($0, 4) == 0x06054b50 }) else { return [:] }
        var out: [String: Data] = [:], p = n(e + 16, 4)
        for _ in 0..<n(e + 10, 2) {
            let packed = n(p + 20, 4), l = n(p + 28, 2), at = n(p + 42, 4), from = at + 30 + n(at + 26, 2) + n(at + 28, 2)
            guard n(p, 4) == 0x02014b50, p + 46 + l <= b.count else { break }
            let name = String(decoding: b[p + 46..<p + 46 + l], as: UTF8.self)
            if want(name), n(p + 24, 4) < 30_000_000, n(at, 4) == 0x04034b50, packed > 0, from + packed <= b.count {
                let raw = Data(b[from..<from + packed])
                out[name] = n(p + 10, 2) == 0 ? raw : try? (raw as NSData).decompressed(using: .zlib) as Data
            }
            p += 46 + l + n(p + 30, 2) + n(p + 32, 2)
        }
        return out
    }

    private final class XML: NSObject, XMLParserDelegate {
        let shared: [String]
        var strings: [String] = [], rows: [String] = []
        private var text = "", taking = false, phonetic = false, row: [Int: String] = [:], col = 0, type = ""
        init(_ d: Data, _ shared: [String]) {
            self.shared = shared; super.init()
            let p = XMLParser(data: d); p.delegate = self; p.parse()
        }
        func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch e {
            case "si": text = ""
            case "rPh": phonetic = true
            case "row": row = [:]; col = 0
            case "c":
                let l = (a["r"] ?? "").prefix { $0.isLetter }.uppercased().unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 }
                col = l > 0 ? l : col + 1; type = a["t"] ?? ""; text = ""
            case "t", "v": taking = !phonetic
            default: break
            }
        }
        func parser(_ p: XMLParser, foundCharacters s: String) { if taking && text.count < 400 { text += s } }
        func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName: String?) {
            switch e {
            case "si": strings.append(text)
            case "rPh": phonetic = false
            case "t", "v": taking = false
            case "c": if col <= 40 { row[col] = (type == "s" ? Int(text).flatMap { shared.indices.contains($0) ? shared[$0] : nil } ?? "" : text).replacingOccurrences(of: "[\\t\\n\\r\u{0C}]+", with: " ", options: .regularExpression) }
            case "row":
                rows.append(row.isEmpty ? "" : (1...row.keys.max()!).map { row[$0] ?? "" }.joined(separator: "\t"))
                if rows.count >= 3000 { p.abortParsing() }
            default: break
            }
        }
    }
}
