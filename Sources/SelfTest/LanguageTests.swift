import Foundation
@testable import Core

/// 界面语言：英文说得对、每句话都有英文、起的名字能来回换；还有听懂英文的一句话
func languageTests() {
    let before = Language.now; defer { Language.now = before }

    // 选哪种语言
    check(Language.pick(nil, system: ["zh-Hans-CN", "en-CN"]) == .zh && Language.pick(nil, system: ["zh-Hant-TW"]) == .zh && Language.pick(nil, system: ["en-US", "zh-Hans"]) == .en && Language.pick(nil, system: ["ja-JP"]) == .en && Language.pick(nil, system: []) == .en, "language: follows the system")
    check(Language.pick("en", system: ["zh-Hans"]) == .en && Language.pick("zh", system: ["en-US"]) == .zh && Language.pick("xx", system: ["zh-Hans"]) == .zh, "language: the choice in the settings wins")

    // 填内容
    func fill(_ t: String, _ p: [String]) -> String { Said.fill(t, p, plural: true) }
    check(fill("%2 of %1, %1", ["a", "b"]) == "b of a, a" && fill("%1 {1|day|days}", ["1"]) == "1 day" && fill("%1 {1|day|days}", ["12"]) == "12 days" && fill("%1%", ["50"]) == "50%" && fill("{x} %3", ["1"]) == "{x} %3", "language: values and plurals")
    check(fill("%1", ["%2 {1|a|b}", "x"]) == "%2 {1|a|b}", "language: what is filled in stays as it is")
    let n = 3; check(("还有 \(n) 个" as Said).key == "还有 %1 个" && ("还有 \(n) 个" as Said).text(.zh) == "还有 3 个", "language: the Chinese text is the key")

    // 农历：没选过就跟着语言
    for (l, chosen, w) in [(Language.zh, nil, true), (.en, nil, false), (.en, true, true), (.zh, false, false)] as [(Language, Bool?, Bool)] { Language.now = l; check(Language.lunar(chosen) == w, "language: lunar dates", (l, chosen as Any)) }
    Language.now = before

    // 译文表：每一行都读得懂，没有写了两遍的
    let pairs = English.lines.map { (line: $0, pair: English.pair($0)) }
    check(pairs.allSatisfy { $0.pair != nil }, "language: every line of the table is a pair", pairs.filter { $0.pair == nil }.map(\.line))
    let twice = Dictionary(grouping: pairs.compactMap(\.pair), by: \.0).filter { $0.value.count > 1 }.keys.sorted(); check(twice.isEmpty, "language: no text is there twice", twice)

    // 每句话都有英文
    let used = Texts.all(), table = English.all
    check(used.count > 600, "language: finds the texts in the code", used.count)
    for k in used.subtracting(table.keys).sorted() { check(false, "language: no English for", k) }
    let spare = Set(table.keys).subtracting(used).subtracting(Texts.byName); check(spare.isEmpty, "language: English for texts that are gone", spare.sorted())
    let han = Said.chinese
    for (k, e) in table {
        check(!e.isEmpty && (e == "简体中文" || e.range(of: han, options: .regularExpression) == nil), "language: English without Chinese", (k, e))
        let a = Texts.values(k), b = Texts.values(e); check(b.subtracting(a).isEmpty, "language: only values that exist", (k, e))
        check(a.subtracting(b).isEmpty, "language: no value is lost", (k, e))
        check(k.filter { $0 == "\n" }.count == e.filter { $0 == "\n" }.count, "language: the same lines", (k, e))
    }
    // 助手靠这几个词认出自己问过的话
    for (l, k) in [(LocalChat.what, "%1要做什么？"), (LocalChat.which, "“%1”是哪一天？比如“3月5日”“明天下午三点”。")] { check(table[k].map { t in l.contains(where: t.contains) } == true && l.contains(where: k.contains), "language: the assistant recognises its own question", table[k] as Any) }
    let added = table.filter { $0.key.hasPrefix(LocalChat.done[0]) }; check(!added.isEmpty && added.allSatisfy { $0.value.hasPrefix(LocalChat.done[1]) }, "language: and its own answer", added)

    // 名字
    Language.now = .en
    for (zh, en) in [("坐飞机去新加坡", "Fly to Singapore"), ("坐飞机回伦敦", "Fly back to London"), ("坐飞机去巴黎转机", "Fly to Paris (transfer)"), ("坐高铁去杭州", "High-speed train to Hangzhou"), ("坐新干线去东京", "Shinkansen to Tokyo"), ("坐大巴去名古屋", "Bus to Nagoya"), ("住 Example Hotel", "Stay at Example Hotel"), ("住示例酒店", "Stay at 示例酒店"),
                     ("面试：Example Inc.", "Interview: Example Inc."), ("截止：提交报告", "Due: 提交报告"), ("看牙医：Example Clinic", "Dentist: Example Clinic"), ("开会", "Meeting"), ("新日程", "New event")] {
        check(EventNames.shown(zh) == en && EventNames.canonical(en) == zh && EventNames.shown(en) == en && EventNames.shown(zh, .zh) == zh, "language: \(zh)", (EventNames.shown(zh), EventNames.canonical(en)))
        check(EventKind.of(zh) == EventKind.of(en) || zh.hasPrefix("新日程") || zh == "开会", "language: the same kind", (zh, EventKind.of(zh), EventKind.of(en)))
    }
    for t in ["和 Tom 吃饭", "住院", "Fly fishing", "Stay calm", "Class reunion", "论文：第二章", "Dentist"] where t != "Dentist" { check(EventNames.shown(t) == t && EventNames.canonical(t) == t, "language: your own names stay", (t, EventNames.shown(t), EventNames.canonical(t))) }
    for t in EventNames.tags.sorted() { let zh = EventNames.canonical(t), k = EventKind.of(zh); check(k.icon != nil && k == EventKind.of(t), "language: \(t) and \(zh) have the same icon", (k, EventKind.of(t))) }
    let q = EventKind.parts("Due: Term paper"); check(q.tag == "Due" && q.name == "Term paper" && EventKind.parts("Note: x").tag == nil, "language: tag and name", q)
    check(Airport.all.allSatisfy { Places.names[$0.code] != nil } && Places.names.count == Airport.all.count, "language: every airport has an English name", Airport.all.filter { Places.names[$0.code] == nil }.map(\.code))
    check(Airport.all.first { $0.code == "SIN" }?.full == "Singapore Changi Airport", "language: airport", Airport.all.first { $0.code == "SIN" }?.full as Any)

    // 听懂英文
    let at = d("2026-12-24 14:00"), plans = englishPlans()
    func say(_ t: String, _ w: String, fresh: Bool = false) {
        var l = plans; if fresh { l.append(.init(id: 9, title: "Haircut", start: d("2026-12-29 10:00"), end: d("2026-12-29 11:00"), allDay: false, place: "", fresh: true)) }
        let g = LocalChat(AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: l, now: at)).byRules(t).map(told) ?? "—"; check(g == w, "english: \(t)", g)
    }
    for (t, w) in [("Dentist tomorrow at 3pm", "Dentist 12-25 15:00"), ("Dentist tomorrow 3pm", "Dentist 12-25 15:00"), ("Add a team meeting next Tuesday 10am-11:30am", "Team meeting 12-29 10:00~12-29 11:30"), ("Remind me to call mum tomorrow evening", "Call mum (evening) 12-25"), ("Submit the report by Friday", "Due: Submit the report 12-25"),
                   ("Rent is due on the 1st", "Due: Rent 01-01"), ("Dinner tonight at 7", "Dinner 12-24 19:00"), ("Dinner with Tom tonight", "Dinner with Tom 12-24"), ("Yoga this Saturday morning at 9", "Yoga 12-26 09:00"), ("Can you add dentist on Monday at 4?", "Dentist 12-28 16:00"), ("Put gym on my calendar for tomorrow at 6pm", "Gym 12-25 18:00"),
                   ("Please schedule a call with Tom for Friday at 11am", "Call with Tom 12-25 11:00"), ("I have an exam on January 19 at 10:30", "Exam 01-19 10:30"), ("Book club on the 14th at 8pm in the library", "Book club 01-14 20:00 @library"), ("Exam January 19, 10:30-12:00, room 201", "Exam 01-19 10:30~01-19 12:00 @room 201"), ("Trip to Rome from Jan 5 to Jan 9", "Trip to Rome 01-05~01-09"),
                   ("Study group Friday at 4 in the afternoon for two hours", "Study group 12-25 16:00~12-25 18:00"), ("Call Anna at half past 3", "Call Anna 12-24 15:30"), ("Hotel Jan 5 for 3 nights", "Hotel 01-05~01-08"), ("Party on New Year's Eve at 9pm", "Party 12-31 21:00"), ("Trip to Kyoto next weekend", "Trip to Kyoto 01-02"), ("Report due end of the month", "Due: Report 12-31"),
                   ("tomorrow morning at 9 team call", "Team call 12-25 09:00"), ("Haircut next week Friday at 2", "Haircut 01-01 14:00"), ("Visit the bank Jan 5 in the morning", "Visit the bank (morning) 01-05"), ("Flight to Paris on Jan 3 at 10 in the morning", "Flight to Paris 01-03 10:00"), ("Move to the new flat on Jan 5", "Move to the new flat 01-05"), ("Today's standup at 5pm", "Standup 12-24 17:00"),
                   ("Gym every Monday at 7pm", "Gym 12-28 19:00 *week"), ("Pay rent on the 5th of every month", "Pay rent 01-05 *month"), ("Mum's birthday March 5 every year", "Mum's birthday 03-05 *year"), ("Pills every morning at 8", "Pills 12-25 08:00 *day"), ("Team sync every other Friday at 10", "Team sync 12-25 10:00 *week"), ("Piano on Tuesdays at 5pm until March 30", "Piano 12-29 17:00 *week")] { say(t, "add " + w) }
    say("Gym every Mon, Wed and Fri at 7pm", ["12-28", "12-30", "12-25"].map { "add Gym \($0) 19:00 *week" }.joined(separator: " | "))
    for (t, w) in [("Move the dentist to 4pm", "change#1 · 12-28 16:00~12-28 17:00"), ("Reschedule the interview to Friday", "change#3 · 12-25 11:00~12-25 12:00"), ("Push the team meeting back by 30 minutes", "change#2 · 12-28 15:30~12-28 16:30"), ("Postpone the team meeting by an hour", "change#2 · 12-28 16:00~12-28 17:00"), ("Push back the dentist 30 minutes", "change#1 · 12-28 10:30~12-28 11:30"),
                   ("Bring the interview forward by 2 days", "change#3 · 01-06 11:00~01-06 12:00"), ("Move the team meeting from Monday to Tuesday", "change#2 · 12-29 15:00~12-29 16:00"), ("Change dentist to Tuesday 4pm", "change#1 · 12-29 16:00~12-29 17:00"), ("Change the location of the team meeting to room 402", "change#2 · - @room 402"), ("Rename the dentist to Dental cleaning", "change#1 Dental cleaning -"),
                   ("Cancel the dentist", "delete#1 · -"), ("Delete my lunch with Tom", "delete#6 · -"), ("Please cancel the team meeting on Monday", "delete#2 · -"), ("cancel my flight", "delete#5 · -")] { say(t, w) }
    // 公共假期
    for (t, w) in [("Japan New Year holiday Dec 30 to Jan 2", "Japan holiday: New Year 12-30~01-02"), ("Dec 30 to Jan 2 is a public holiday in Japan", "Public holiday in Japan 12-30~01-02"), ("Add Feb 11 as a public holiday in Japan", "Public holiday in Japan 02-11"), ("make Feb 11 a public holiday", "Public holiday 02-11"),
                   ("Company holiday Dec 30 to Jan 2", "Company holiday 12-30~01-02")] { say(t, "add " + w) }
    say("No, the day after tomorrow", "change#9 · 12-26 10:00~12-26 11:00", fresh: true); say("make it an hour later", "change#9 · 12-29 11:00~12-29 12:00", fresh: true); say("Move it to 4pm", "change#9 · 12-29 16:00~12-29 17:00", fresh: true)
    func shows(_ t: String, _ w: [Int]) { let a = LocalChat(AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: plans, now: at)).byRules(t); check(a?.show == w && a?.actions.isEmpty == true && a!.reply.range(of: han, options: .regularExpression) == nil, "english: \(t)", a.map(told) ?? "—") }
    for (t, w) in [("What's on next week?", [1, 2, 5]), ("What do I have tomorrow?", [6]), ("When is my interview?", [3]), ("What are my plans this weekend?", []), ("Anything on Monday?", [1, 2]), ("When is the term paper due?", [4]), ("How many days until my flight?", [5]), ("Where is the dentist?", [1]), ("Show January", [3, 4]), ("List everything in January", [3, 4])] { shows(t, w) }
    for t in ["hi", "thanks", "what can you do", "So tired today", "It will rain tomorrow", "look at 3 papers", "iOS 18.2"] { check(Chat(now: at).intent(t) != .add, "english: nothing to add in: \(t)", Chat(now: at).items(t).map(\.title)) }

    // 两种语言都能比名字
    func like(_ a: String, _ b: String) -> Int { Chat.likeness(Chat.terms(a), Chat.terms(b)) }
    check(like("the team meeting", "Weekly team meetings") == 4 && like("interview", "Lunch with Ivy") == 0 && like("组会", "周一组会") == 1 && like("zoom", "Zoom 面试") == 2 && like("when is it", "it") == 0, "language: comparing names", [like("the team meeting", "Weekly team meetings"), like("interview", "Lunch with Ivy"), like("组会", "周一组会"), like("zoom", "Zoom 面试")])
}

/// 从源代码里找出每一处 L("…")
private enum Texts {
    /// 不写在 L(…) 里、显示时才翻译的
    static let byName: Set<String> = Set(["来源：%1", Candidate.invitation] + tints + sources + reasons)
    private static let tints = ["墨黑", "圣诞红", "海蓝", "湖青", "松绿", "葡萄紫", "玫红", "陶土橙"], sources = ["本机", "通义千问", "智谱", "豆包", "硅基流动", "Ollama（本机）", "自己填地址"]
    private static let reasons = ["群发邮件里的日历附件", "重复的日程，加入的只有第一次", "笔记里写的，要不要加由你定", "文件里提到的，要不要加由你定", "你忽略过这封邮件里的另一条", "和日历里已经有的入职日期不一样", "一封里有很多条，像是资讯", "一份文件里有很多条，请看看是不是都要",
                                  "这天不是平常上课的星期，几点上课请看看", "还没定下来，对方在问你", "通知里的日期", "通知里的截止日期", "发给很多人的通知", "日期和时间隔得远，请核对", "名字没核对上，请看邮件", "机场没能核对，请看邮件",
                                  "航班时间有变动", "没看出是不是你订的", "没写几点", "没写是哪里的时间", "还没定下来，或者是发给很多人的", "时间没核对上，请看邮件", "拿不准，请看邮件"]
    static func values(_ s: String) -> Set<String> { let n = s as NSString, r = try! NSRegularExpression(pattern: "%(\\d)|\\{(\\d)\\|"); return Set(r.matches(in: s, range: NSRange(location: 0, length: n.length)).map { m in n.substring(with: m.range(at: m.range(at: 1).location == NSNotFound ? 2 : 1)) }) }

    static func all() -> Set<String> {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent(); var out: Set<String> = []
        for dir in ["Core", "Core/Local", "App"] {
            for u in (try? FileManager.default.contentsOfDirectory(at: root.appendingPathComponent(dir), includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "swift" && !["English.swift", "UITest.swift"].contains(u.lastPathComponent) {
                if let s = try? String(contentsOf: u, encoding: .utf8) { var r = Reader(Array(s.utf16)); r.code(false); out.formUnion(r.found) }
            }
        }
        return out
    }
    /// 够用的词法：注释、字符串、字符串里的 \( … )
    private struct Reader {
        let s: [UInt16]; var i = 0, found: Set<String> = []
        init(_ s: [UInt16]) { self.s = s }
        private func at(_ t: String, _ k: Int? = nil) -> Bool { let u = Array(t.utf16), k = k ?? i; return k >= 0 && k + u.count <= s.count && Array(s[k..<k + u.count]) == u }
        mutating func code(_ inner: Bool) {
            var level = 0
            while i < s.count {
                if at("//") { while i < s.count, s[i] != 10 { i += 1 } }
                else if at("/*") { while i < s.count, !at("*/") { i += 1 }; i += 2 }
                else if at("\"") || at("#\"") { string() }
                else { if inner { if at("(") { level += 1 } else if at(")") { if level == 0 { return }; level -= 1 } }; i += 1 }
            }
        }
        private mutating func string() {
            let start = i, raw = at("#"); if raw { i += 1 }
            let q = at("\"\"\"") ? "\"\"\"" : "\"", end = q + (raw ? "#" : ""), esc = raw ? "\\#" : "\\"; i += q.count
            var key = "", n = 0, buf: [UInt16] = []
            func flush() { key += String(decoding: buf, as: UTF16.self) }
            while i < s.count, !at(end) {
                guard at(esc) else { buf.append(s[i]); i += 1; continue }
                i += esc.count
                if at("(") { flush(); buf = []; n += 1; key += "%\(n)"; i += 1; code(true); i += 1 }
                else { buf.append(at("n") ? 10 : at("t") ? 9 : s[i]); i += 1 }
            }
            flush(); i += end.count
            // L(…) 里的才算；后面跟着 en: 的，英文就写在旁边
            guard !raw, q.count == 1, at("L(", start - 2) || at("L(Said(", start - 7), !(start > 2 && at("L(", start - 2) && s[start - 3] != 32 && Character(UnicodeScalar(s[start - 3])!).isLetter), key.range(of: Said.chinese, options: .regularExpression) != nil else { return }
            var k = i; while k < s.count, s[k] == 32 || s[k] == 44 { k += 1 }
            if !at("en:", k) { found.insert(key) }
        }
    }
}
