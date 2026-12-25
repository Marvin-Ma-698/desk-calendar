import Foundation

public struct ParsedMail {
    public var subject = "", from = "", messageID = ""
    public var date: Date?
    /// 发件人的时区，比格林尼治时间早多少秒
    public var offset: Int?
    public var text = ""
    public var ics: [ICSEvent] = []
    /// 收件人（小写），用来认出从别的邮箱转发来的邮件
    public var to = ""
    /// 群发邮件：可以退订，或者来自邮件列表
    public var bulk = false
    /// 附件的名字
    public var files: [String] = []
}

public enum MIME {
    public static func parse(_ data: Data) -> ParsedMail {
        // Latin-1 能无损保留每个字节，之后再按各部分的编码还原
        let raw = String(data: data, encoding: .isoLatin1)!.replacingOccurrences(of: "\r\n", with: "\n")
        let (h, body) = split(raw)
        var m = ParsedMail()
        m.subject = decodeHeader(h["subject"] ?? "")
        m.from = decodeHeader(h["from"] ?? "")
        m.messageID = (h["message-id"] ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "<> \t"))
        m.date = h["date"].flatMap(parseDate)
        m.offset = h["date"].flatMap { d in
            d.range(of: "[+-][0-9]{4}(?=\\s*(?:\\(.*\\))?\\s*$)", options: .regularExpression).flatMap { Int(d[$0]) }.map { ($0 / 100 * 60 + $0 % 100) * 60 }
        }
        m.to = ["to", "cc", "delivered-to", "x-original-to", "resent-from", "x-forwarded-for"].compactMap { h[$0] }.joined(separator: " ").lowercased()
        m.bulk = h["list-unsubscribe"] != nil || ["bulk", "list"].contains((h["precedence"] ?? "").lowercased())
        var plain = "", html = ""
        walk(h, body, 0, &plain, &html, &m.ics, &m.files)
        m.text = plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? stripHTML(html) : plain
        return m
    }

    private static func split(_ s: String) -> ([String: String], String) {
        let head: Substring, body: String
        if s.hasPrefix("\n") { return ([:], String(s.dropFirst())) }
        if let r = s.range(of: "\n\n") { head = s[..<r.lowerBound]; body = String(s[r.upperBound...]) } else { head = s[...]; body = "" }
        var d: [String: String] = [:]
        let unfolded = head.replacingOccurrences(of: "\n[ \t]+", with: " ", options: .regularExpression)
        for l in unfolded.components(separatedBy: "\n") {
            guard let c = l.firstIndex(of: ":") else { continue }
            let k = l[..<c].lowercased()
            if d[k] == nil { d[k] = l[l.index(after: c)...].trimmingCharacters(in: .whitespaces) }
        }
        return (d, body)
    }

    private static func param(_ h: String, _ name: String) -> String? {
        guard let r = h.range(of: "(?i)[; ]\(name)=(\"[^\"]*\"|[^; ]+)", options: .regularExpression) else { return nil }
        return h[r].split(separator: "=", maxSplits: 1).last.map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\" ")) }
    }

    /// 附件的名字：filename="…"，或者 filename*=UTF-8''%E3%82%BC…，也可能只写在类型后面
    private static func name(_ h: [String: String]) -> String? {
        let d = h["content-disposition"] ?? "", t = h["content-type"] ?? ""
        if let s = param(d, "filename\\*") ?? param(t, "name\\*"), let q = s.range(of: "''") { return String(s[q.upperBound...]).removingPercentEncoding }
        return (param(d, "filename") ?? param(t, "name")).map(decodeHeader).flatMap { $0.isEmpty ? nil : $0 }
    }
    private static func walk(_ h: [String: String], _ body: String, _ depth: Int, _ plain: inout String, _ html: inout String, _ ics: inout [ICSEvent], _ files: inout [String]) {
        guard depth < 10 else { return }
        let ct = h["content-type"] ?? "text/plain"
        let type = ct.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? "text/plain"
        if type.hasPrefix("multipart/"), let b = param(ct, "boundary") {
            for p in ("\n" + body).components(separatedBy: "\n--" + b).dropFirst() {
                if p.hasPrefix("--") { break }
                // 去掉分隔行剩余的部分
                guard let nl = p.firstIndex(of: "\n") else { continue }
                let (ph, pb) = split(String(p[p.index(after: nl)...]))
                walk(ph, pb, depth + 1, &plain, &html, &ics, &files)
            }
            return
        }
        if type == "message/rfc822" { let (ph, pb) = split(body); walk(ph, pb, depth + 1, &plain, &html, &ics, &files); return }
        let isICS = type == "text/calendar" || type == "application/ics"
        let attached = (h["content-disposition"] ?? "").lowercased().hasPrefix("attachment")
        guard isICS || (!attached && (type == "text/plain" || type == "text/html")) else { if attached, let n = name(h) { files.append(n) }; return }
        let s = string(decodeBody(body, h["content-transfer-encoding"] ?? ""), param(ct, "charset") ?? "utf-8")
        if isICS { if ics.isEmpty { ics = ICS.parse(s) } } else if type == "text/html" { html += s + "\n" } else { plain += s + "\n" }
    }

    private static func decodeBody(_ s: String, _ enc: String) -> Data {
        switch enc.trimmingCharacters(in: .whitespaces).lowercased() {
        case "base64":
            // 截断的邮件可能在一组字符中间断开，去掉不完整的尾部
            var c = s.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "+" || $0 == "/") }
            c = String(c.prefix(c.count - (c.count % 4 == 1 ? 1 : 0)))
            while c.count % 4 != 0 { c += "=" }
            return Data(base64Encoded: c) ?? Data()
        case "quoted-printable": return qp(s, underscore: false)
        default: return s.data(using: .isoLatin1) ?? Data()
        }
    }

    private static func qp(_ s: String, underscore: Bool) -> Data {
        var out = Data(); let b = Array(s.replacingOccurrences(of: "=\n", with: "").utf8Latin1); var i = 0
        while i < b.count {
            if b[i] == 61, i + 2 < b.count, let v = UInt8(String(bytes: b[(i + 1)...(i + 2)], encoding: .ascii) ?? "", radix: 16) { out.append(v); i += 3 }
            else { out.append(underscore && b[i] == 95 ? 32 : b[i]); i += 1 }
        }
        return out
    }

    public static func string(_ d: Data, _ charset: String) -> String {
        var name = charset.lowercased()
        if name == "gb2312" || name == "gbk" { name = "gb18030" }
        let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        if cf != kCFStringEncodingInvalidId,
           let s = String(data: d, encoding: String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))) { return s }
        return String(decoding: d, as: UTF8.self)
    }

    public static func decodeHeader(_ s: String) -> String {
        // 相邻的编码词先按字节拼接，避免一个汉字被拆在两段里
        let re = try! NSRegularExpression(pattern: "=\\?([^?]+)\\?([bq])\\?([^?]*)\\?=", options: .caseInsensitive)
        let n = s as NSString
        var out = "", pos = 0, buf = Data(), cs = ""
        func flush() { if !buf.isEmpty { out += string(buf, cs); buf = Data() } }
        for m in re.matches(in: s, range: NSRange(location: 0, length: n.length)) {
            let gap = n.substring(with: NSRange(location: pos, length: m.range.location - pos))
            let c = n.substring(with: m.range(at: 1))
            if !gap.trimmingCharacters(in: .whitespaces).isEmpty || pos == 0 { flush(); out += plain(gap) } else if c.lowercased() != cs.lowercased() { flush() }
            cs = c
            let v = n.substring(with: m.range(at: 3))
            buf += n.substring(with: m.range(at: 2)).lowercased() == "b" ? decodeBody(v, "base64") : qp(v, underscore: true)
            pos = NSMaxRange(m.range)
        }
        flush()
        return (out + plain(n.substring(from: pos))).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// 有些邮件头直接写 UTF-8 而没有编码
    private static func plain(_ s: String) -> String {
        s.data(using: .isoLatin1).flatMap { String(data: $0, encoding: .utf8) } ?? s
    }

    static func parseDate(_ s: String) -> Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        let c = s.replacingOccurrences(of: "\\s*\\(.*\\)", with: "", options: .regularExpression)
        for p in ["EEE, d MMM yyyy HH:mm:ss Z", "d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "EEE, d MMM yyyy HH:mm Z"] {
            f.dateFormat = p; if let d = f.date(from: c) { return d }
        }
        return nil
    }

    public static func stripHTML(_ h: String) -> String {
        var s = h
        for (p, r) in [("(?is)<(style|script|head)\\b.*?</\\1>", " "), ("(?is)<!--.*?-->", " "), ("\\s+", " "),
                       ("(?i)<(br|/p|/div|/tr|/li|/h\\d)\\b[^>]*>", "\n"), ("<[^>]+>", " ")] {
            s = s.replacingOccurrences(of: p, with: r, options: .regularExpression)
        }
        for (a, b) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] {
            s = s.replacingOccurrences(of: a, with: b, options: .caseInsensitive)
        }
        return s.replacingOccurrences(of: "[ \\u00a0]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "(\\n ?){2,}", with: "\n", options: .regularExpression)
    }
}

private extension String {
    var utf8Latin1: [UInt8] { [UInt8](data(using: .isoLatin1) ?? Data()) }
}
