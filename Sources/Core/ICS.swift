import Foundation

public struct ICSEvent {
    public var title = "", location = "", notes = ""
    public var start = Date(), end = Date()
    public var allDay = false
    /// 每周、每月重复的，这里只有第一次
    public var repeats = false
}

public enum ICS {
    public static func parse(_ raw: String) -> [ICSEvent] {
        let text = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
        var out: [ICSEvent] = []
        var cur: ICSEvent?
        var hasStart = false, hasEnd = false, cancelled = false, nested = 0
        for line in text.components(separatedBy: "\n") {
            if line == "BEGIN:VEVENT" { cur = ICSEvent(); hasStart = false; hasEnd = false; cancelled = false; nested = 0; continue }
            if line == "END:VEVENT" {
                if var e = cur, hasStart, !cancelled {
                    if !hasEnd { e.end = e.allDay ? e.start : e.start.addingTimeInterval(3600) }
                    // 全天日程的 DTEND 是“次日”，换成最后一天
                    else if e.allDay && e.end > e.start { e.end = Calendar.current.date(byAdding: .day, value: -1, to: e.end)! }
                    out.append(e)
                }
                cur = nil; continue
            }
            // 取消、别人对你的邀请的回复，都不是新的日程
            if cur == nil, line.uppercased().hasPrefix("METHOD:"), ["CANCEL", "REPLY", "COUNTER", "DECLINECOUNTER", "REFRESH"].contains(line.dropFirst(7).trimmingCharacters(in: .whitespaces).uppercased()) { return [] }
            guard cur != nil else { continue }
            if line.hasPrefix("BEGIN:") { nested += 1; continue }
            if line.hasPrefix("END:") { nested -= 1; continue }
            guard nested == 0, let colon = splitPoint(line) else { continue }
            let head = line[..<colon].components(separatedBy: ";")
            let val = String(line[line.index(after: colon)...])
            switch head[0].uppercased() {
            case "SUMMARY": cur!.title = unescape(val)
            case "LOCATION": cur!.location = unescape(val)
            case "DESCRIPTION": cur!.notes = unescape(val)
            case "STATUS": cancelled = val.uppercased() == "CANCELLED"
            case "RRULE": cur!.repeats = true; cur!.notes += "\n" + L("（原邀请是重复日程，这里只取第一次）")
            case "DTSTART": if let (d, a) = date(val, head) { cur!.start = d; cur!.allDay = a; hasStart = true }
            case "DTEND": if let (d, _) = date(val, head) { cur!.end = d; hasEnd = true }
            default: break
            }
        }
        return out
    }

    private static func splitPoint(_ l: String) -> String.Index? {
        var q = false
        for i in l.indices { if l[i] == "\"" { q.toggle() } else if l[i] == ":" && !q { return i } }
        return nil
    }
    private static func unescape(_ s: String) -> String {
        s.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\N", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }
    private static func date(_ v: String, _ head: [String]) -> (Date, Bool)? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        if v.count == 8 { f.dateFormat = "yyyyMMdd"; return f.date(from: v).map { ($0, true) } }
        f.dateFormat = "yyyyMMdd'T'HHmmss"
        if v.hasSuffix("Z") { f.timeZone = TimeZone(identifier: "UTC") }
        else if let tz = head.first(where: { $0.uppercased().hasPrefix("TZID=") }) {
            let name = tz.dropFirst(5).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            // Outlook 使用 Windows 时区名
            let win = ["China Standard Time": "Asia/Shanghai", "Tokyo Standard Time": "Asia/Tokyo", "Taipei Standard Time": "Asia/Taipei",
                       "Singapore Standard Time": "Asia/Singapore", "Korea Standard Time": "Asia/Seoul", "India Standard Time": "Asia/Kolkata",
                       "GMT Standard Time": "Europe/London", "W. Europe Standard Time": "Europe/Berlin", "Romance Standard Time": "Europe/Paris",
                       "Eastern Standard Time": "America/New_York", "Central Standard Time": "America/Chicago",
                       "Mountain Standard Time": "America/Denver", "Pacific Standard Time": "America/Los_Angeles"]
            f.timeZone = TimeZone(identifier: name) ?? win[name].flatMap { TimeZone(identifier: $0) } ?? .current
        }
        return f.date(from: v.hasSuffix("Z") ? String(v.dropLast()) : v).map { ($0, false) }
    }
}
