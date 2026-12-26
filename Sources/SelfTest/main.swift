import Core
import Foundation
import Network
import Security

if CommandLine.arguments.contains(ScanWorker.flag) { await ScanWorker.main(); exit(0) } // 自测会启动自己来当扫描进程
if CommandLine.arguments.contains(AssistantWorker.flag) { await AssistantWorker.main(); exit(0) }
setvbuf(stdout, nil, _IONBF, 0)
var failed = 0, passed = 0
func check(_ ok: Bool, _ name: String, _ detail: Any = "") { if ok { passed += 1 } else { failed += 1; print("FAIL", name, detail) } }

/// SelfTest --only composer,quotes：只跑这几组，可以几个一起开；不写就全部跑
let only = CommandLine.arguments.firstIndex(of: "--only").flatMap { $0 + 1 < CommandLine.arguments.count ? CommandLine.arguments[$0 + 1].split(separator: ",").map(String.init) : nil }
func group(_ n: String, _ f: () async -> Void) async {
    guard only?.contains(n) ?? true else { return }
    let t0 = Date(); await f(); let s = Date().timeIntervalSince(t0); if s > 0.5 { print(String(format: "ok 用时 %@ %.1f 秒", n, s)) }
}
let cal = Calendar.current
if let i = CommandLine.arguments.firstIndex(of: "--model") { exit(await modelTests(i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : nil) ? 0 : 1) }
if let i = CommandLine.arguments.firstIndex(of: "--mails"), i + 1 < CommandLine.arguments.count { exit(await mailFileTests(CommandLine.arguments[i + 1], i + 2 < CommandLine.arguments.count ? CommandLine.arguments[i + 2] : nil) ? 0 : 1) }
if CommandLine.arguments.contains("--files") { await fileTrial(); exit(0) }
if CommandLine.arguments.contains("--ai") { await aiTrial(); exit(0) }
if CommandLine.arguments.contains("--memory") { memoryTrial(); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--say") { sayTrial(Array(CommandLine.arguments.dropFirst(i + 1))); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--kinds"), i + 1 < CommandLine.arguments.count { // 文件里每行一个标题，看各认成哪一类
    for t in (try! String(contentsOfFile: CommandLine.arguments[i + 1], encoding: .utf8)).split(separator: "\n") { let k = EventKind.of(String(t)); print(t, k.tone.rawValue, k.icon ?? "-", separator: "\t") }; exit(0)
}
if let i = CommandLine.arguments.firstIndex(of: "--chat") { await chatTrial(i + 1 < CommandLine.arguments.count ? CommandLine.arguments[i + 1] : nil); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--mail") { await mailTrial(Array(CommandLine.arguments.dropFirst(i + 1))); exit(0) }
if CommandLine.arguments.contains("--kept") { await keptTrial(); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--corpus"), i + 1 < CommandLine.arguments.count { corpusTrial(CommandLine.arguments[i + 1]); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--file"), i + 1 < CommandLine.arguments.count { await oneFile(CommandLine.arguments[i + 1], i + 2 < CommandLine.arguments.count ? Int(CommandLine.arguments[i + 2]) ?? 600 : 600); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--dates") { let a = CommandLine.arguments.dropFirst(i + 1); dateLines(a.first ?? "0/1", a.dropFirst().first); exit(0) }
if CommandLine.arguments.contains("--stats") { stats(CommandLine.arguments.last!); exit(0) }
func d(_ s: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)! }
let now = d("2026-12-24 10:00") // 周四
let finder = DateFinder()

let cases: [(String, String, String?, Bool)] = [
    ("会议时间：2026年12月28日（周一）下午3点", "2026-12-28 15:00", nil, true),
    ("12月28日 14:00-15:30 组会", "2026-12-28 14:00", "2026-12-28 15:30", true),
    ("面试安排在1月5日上午10点半", "2027-01-05 10:30", nil, true),
    ("明天下午三点前 或 明天 15:00", "2026-12-25 00:00", nil, false),
    ("明晚8点聚餐", "2026-12-25 20:00", nil, true),
    ("下周三 9:30 例会", "2026-12-30 09:30", nil, true),
    ("Interview on January 12, 2027 at 3:30 PM", "2027-01-12 15:30", nil, true),
    ("Meeting at 3 PM on Dec 28", "2026-12-28 15:00", nil, true),
    ("The seminar is on 7 Jan 2027, 2:00-3:30 pm", "2027-01-07 14:00", "2027-01-07 15:30", true),
    ("ゼミ 12月28日 午後2時から4時", "2026-12-28 14:00", "2026-12-28 16:00", true),
    ("提交截止 2027-01-31 23:59", "2027-01-31 23:59", nil, true),
    ("提交截止 2027/2/1", "2027-02-01 00:00", nil, false),
    ("12月28日 22:00-01:00 演出", "2026-12-28 22:00", "2026-12-29 01:00", true),
    ("Dec 28, 3-5 PM", "2026-12-28 15:00", "2026-12-28 17:00", true),
    ("Dec 28 11-1 PM lunch", "2026-12-28 11:00", "2026-12-28 13:00", true),
    ("12月28日下午3-5点", "2026-12-28 15:00", "2026-12-28 17:00", true),
    ("12月28日 14-16点", "2026-12-28 14:00", "2026-12-28 16:00", true),
    ("12月28日（周一）15:00", "2026-12-28 15:00", nil, true),
    ("ゼミ １２月２８日（月）１４：００〜１５：３０", "2026-12-28 14:00", "2026-12-28 15:30", true),
    ("1月6日24:00截止", "2027-01-07 00:00", nil, true),
]
for (t, s, e, h) in cases {
    let r = finder.find(in: t, reference: now)
    check(r.first?.start == d(s) && r.first?.end == e.map(d) && r.first?.hasTime == h, "date: " + t, r)
}
check(finder.find(in: "版本 3.14.15，电话 012-345-6789，共 13月45日", reference: now).isEmpty, "no false dates")
check(finder.find(in: "٢٠٢٦年١٢月٢٨日 १२月२८日 １３月９９日", reference: now).isEmpty, "other digits do not crash")
check(finder.find(in: "2026年2月30日", reference: now).isEmpty, "invalid day")
check(finder.find(in: "from 28 December 2026 Dec 29 is the last day", reference: now).map(\.start) == [d("2026-12-28 00:00"), d("2026-12-29 00:00")], "a year belongs to the date before it", finder.find(in: "from 28 December 2026 Dec 29 is the last day", reference: now))
// 下一段的编号、“可以”的 may、以月份开头的别的词，都不是日期
for t in ["I said we can open in May.\n\n8. Rental contract: when will it arrive?", "we can open in May\n8. Rental contract", "Maybe 5 people, market 12, junior 3 and decade 4", "you may 5 times", "Room 8 may be used", "Please use room 8\nMay I ask why?", "finished in 2027.\n1.\n2. Results", "ends 2027\n- 1\n- 2"] {
    check(finder.find(in: t, reference: now).isEmpty, "not a date: " + t.replacingOccurrences(of: "\n", with: "⏎"), finder.find(in: t, reference: now))
}
for (t, s) in [("the shop opens on 14\nMay 2027", "2027-05-14 00:00"), ("opens on May\n14, 2027", "2027-05-14 00:00"), ("DEC\n\n28\nMonday", "2026-12-28 00:00"), ("see you\n28\n\nDEC\n", "2026-12-28 00:00"), ("Sept. 3, 2027", "2027-09-03 00:00"), ("3 sept 2027", "2027-09-03 00:00"),
               ("due may 8, 2027", "2027-05-08 00:00"), ("the 8th of may, 2027", "2027-05-08 00:00"), ("MAY 8 at the office", "2027-05-08 00:00"), ("on 8 May.", "2027-05-08 00:00"), ("2027年\n1月\n7日", "2027-01-07 00:00"), ("2027 - 1 - 7", "2027-01-07 00:00"), ("J Example Stud. 2004 May 7;279(19):20471-9.", "2004-05-07 00:00"), ("Epub 2019\n Jan  5.", "2019-01-05 00:00"), ("Room 2026 May 5, 2027", "2027-05-05 00:00"), ("Jan. 7", "2027-01-07 00:00")] {
    check(finder.find(in: t, reference: now).map(\.start) == [d(s)], "date: " + t.replacingOccurrences(of: "\n", with: "⏎"), finder.find(in: t, reference: now))
}
check(finder.snippets(in: "论文发表于 2019年3月4日 的会议", reference: now, now: now, requireKeyword: true).items.isEmpty, "past dropped")
check(finder.snippets(in: "👨‍👩‍👧" + String(repeating: "字", count: 170) + "会议 12月28日 14:00", reference: now, now: now, requireKeyword: true).items.count == 1, "snippet w/ emoji")
do { // 日期极多的大文件：要快，而且取出的内容有上限
    let big = (0..<40000).map { "2027-01-\(String(format: "%02d", $0 % 28 + 1)) 10:00 会议记录 \($0)" }.joined(separator: "\n")
    let t0 = Date(), r = finder.snippets(in: big, reference: now, now: now, requireKeyword: true)
    let used = r.items.reduce(0) { $0 + $1.text.count }, sec = Date().timeIntervalSince(t0)
    check(r.clipped && used > 1000 && used <= 6000 && sec < 15, "big file", (used, sec))
    print(String(format: "big file: %.1f s", sec))
}

let ics = ICS.parse("BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\nSUMMARY:组会\\, 周报\r\nDTSTART;TZID=\"China Standard Time\":20261228T140000\r\nDTEND;TZID=\"China Standard Time\":20261228T150000\r\nLOCATION:Room\r\n  5\r\nBEGIN:VALARM\r\nDESCRIPTION:x\r\nEND:VALARM\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:旅行\r\nDTSTART;VALUE=DATE:20261230\r\nDTEND;VALUE=DATE:20270102\r\nEND:VEVENT\r\nBEGIN:VEVENT\r\nSUMMARY:x\r\nSTATUS:CANCELLED\r\nDTSTART:20261230T000000Z\r\nEND:VEVENT\r\nEND:VCALENDAR")
check(ics.count == 2 && ics[0].title == "组会, 周报" && ics[0].location == "Room 5" && ics[0].notes.isEmpty, "ics basic", ics)
check(ics[0].start == ISO8601DateFormatter().date(from: "2026-12-28T06:00:00Z"), "ics tz", ics[0].start)
check(ics[1].allDay && ics[1].end == d("2027-01-01 00:00"), "ics allday end", ics[1])

let gb = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)))
let gbBody = "您好，组会改到12月28日 14:00，地点：会议室。".data(using: gb)!.base64EncodedString()
let sub = Data("组会通知".utf8).base64EncodedString()
let mail = "Subject: =?UTF-8?B?\(sub)?=\r\n =?utf-8?Q?=EF=BC=9A=E5=91=A8=E4=B8=80?=\r\nFrom: a@example.com\r\nDate: Thu, 24 Dec 2026 09:00:00 +0900 (JST)\r\nMessage-ID: <abc@example.com>\r\nContent-Type: multipart/alternative; boundary=\"b1\"\r\n\r\npreamble\r\n--b1\r\nContent-Type: text/plain; charset=gb2312\r\nContent-Transfer-Encoding: base64\r\n\r\n\(gbBody)\r\n--b1\r\nContent-Type: text/html; charset=utf-8\r\n\r\n<p>x</p>\r\n--b1--\r\n"
let pm = MIME.parse(Data(mail.utf8))
check(pm.subject == "组会通知：周一", "subject", pm.subject)
check(pm.text.contains("组会改到12月28日 14:00"), "gbk body", pm.text)
check(pm.messageID == "abc@example.com" && pm.date == ISO8601DateFormatter().date(from: "2026-12-24T00:00:00Z"), "mail meta", pm)
check(MIME.stripHTML("<style>a{}</style><p>会议<br>12月28日&nbsp;14:00</p>").contains("会议\n12月28日 14:00") , "html", MIME.stripHTML("<style>a{}</style><p>会议<br>12月28日&nbsp;14:00</p>"))

func cover(_ a: String, _ b: String, _ all: Bool) -> [String] {
    let f = DateFormatter(); f.dateFormat = "MMdd"
    return coveredDays(start: d(a), end: d(b), allDay: all, from: d("2026-12-01 00:00"), to: d("2027-12-31 00:00")).map(f.string)
}
check(cover("2026-12-28 14:00", "2026-12-28 15:00", false) == ["1228"], "cover one day")
check(cover("2026-12-28 22:00", "2026-12-29 00:00", false) == ["1228"], "cover ends at midnight")
check(cover("2026-12-28 22:00", "2026-12-29 01:00", false) == ["1228", "1229"], "cover overnight")
check(cover("2026-12-31 00:00", "2027-01-02 00:00", true) == ["1231", "0101", "0102"], "cover all-day span")
check(cover("2026-12-28 00:00", "2026-12-28 00:00", false) == ["1228"], "cover zero length")
check(cover("2020-01-01 00:00", "2030-01-01 00:00", true).count == 396, "cover clipped to range", cover("2020-01-01 00:00", "2030-01-01 00:00", true).count)
check(cover("2025-01-01 00:00", "2025-01-02 00:00", true).isEmpty, "cover outside range")

let cols = layoutColumns([(0, 60), (30, 90), (60, 120), (200, 210)])
check(cols.map(\.col) == [0, 1, 0, 0] && cols.map(\.cols) == [2, 2, 2, 1], "columns", cols)

// 认出邮箱类型
typealias P = MailAccount.Provider
for (a, w) in [("a@gmail.com", P.gmail), ("A@QQ.com", .qq), ("a@foxmail.com", .qq), ("a@126.com", .netease126), ("a@hotmail.com", .outlook), ("a@example.ac.jp", nil), ("", nil)] as [(String, P?)] {
    check(P.of(a) == w, "provider of " + a)
}
for (h, p, host) in [("example-ac-jp.mail.protection.outlook.com", P.outlook, ""), ("aspmx.l.google.com", .gmail, "imap.gmail.com"), ("mxbiz1.qq.com", .custom, "imap.exmail.qq.com"),
                     ("qiye163mx01.mxmail.netease.com", .custom, "imap.qiye.163.com"), ("mx.example.ac.jp", nil, ""), ("outlook.com.example.org", nil, "")] as [(String, P?, String)] {
    let r = P.hosted(by: [h]); check(r?.provider == p && (r?.host ?? "") == host, "provider behind " + h)
}
var record: [UInt8] = [0, 10]
for part in ["Aspmx", "l", "google", "com"] { record.append(UInt8(part.utf8.count)); record += Array(part.utf8) }
record.append(0)
check(MX.host(record) == "aspmx.l.google.com" && MX.host([0, 10, 60, 1]) == nil && MX.host([0]) == nil, "mail server record")
do { // 同一个地址再次连接：换掉授权码，但保留编号，读过的邮件不会重读
    var c = ScanConfig(); let a = c.connect(MailAccount(provider: .qq, email: "u@qq.com")), b = c.connect(MailAccount(provider: .qq, email: "U@qq.com")); _ = c.connect(MailAccount(provider: .gmail, email: "u@gmail.com"))
    check(a.id == b.id && c.accounts.count == 2, "reconnect keeps the account id", c.accounts)
}
// 钥匙串：几个密码放在同一个条目里，互不影响。用单独的名字，测完删掉；两个进程不能同时写它，所以只有一个跑
if only?.contains("base") ?? true {
    Keychain.service = "local.deskcalendar.selftest"
    let q = [kSecClass: kSecClassGenericPassword, kSecAttrService: Keychain.service] as CFDictionary
    defer { SecItemDelete(q); Keychain.service = "local.deskcalendar.app"; Keychain.reload() }
    SecItemDelete(q)
    try Keychain.set("a", "1"); try Keychain.set("b", "二"); Keychain.reload()
    let both = (Keychain.get("a"), Keychain.get("b")); try Keychain.set("a", nil); Keychain.reload()
    check(both == ("1", "二") && Keychain.get("a") == nil && Keychain.get("b") == "二" && Keychain.get("c") == nil, "keychain", both)
}

// 本地假服务器：检查 IMAP 与 Claude 的完整往返，不接触真实账号
final class Fake {
    let l = try! NWListener(using: .tcp, on: .any); var seen = ""
    let q = DispatchQueue(label: "fake")
    init(greet: String?, reply: @escaping (String) -> Data?) async {
        l.newConnectionHandler = { c in
            c.start(queue: self.q)
            if let greet { c.send(content: Data(greet.utf8), completion: .idempotent) }
            var acc = ""
            func loop() {
                c.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, _, e in
                    guard let data, e == nil else { return }
                    acc += String(decoding: data, as: UTF8.self)
                    if let r = reply(acc) { self.seen += acc; acc = ""; c.send(content: r, completion: .idempotent) }
                    loop()
                }
            }
            loop()
        }
        await withCheckedContinuation { k in l.stateUpdateHandler = { if case .ready = $0 { k.resume() } }; l.start(queue: q) }
    }
}
let mb = Data(mail.utf8)
let im = await Fake(greet: "* OK hi\r\n") { s in
    guard s.hasSuffix("\r\n") else { return nil }
    let t = s.split(separator: " ")[0]
    if s.contains("LOGIN") && s.contains("bad") { return Data("\(t) NO wrong\r\n".utf8) }
    if s.contains("EXAMINE") { return Data("* 2 EXISTS\r\n* OK [UIDVALIDITY 77] ok\r\n\(t) OK [READ-ONLY] done\r\n".utf8) }
    if s.contains("SEARCH") { return Data("* SEARCH 5 9\r\n\(t) OK done\r\n".utf8) }
    if s.contains("FETCH") { return Data("* 2 FETCH (UID 9 BODY[]<0> {\(mb.count)}\r\n".utf8) + mb + Data(")\r\n\(t) OK done\r\n".utf8) }
    return Data("\(t) OK done\r\n".utf8)
}
do {
    let c = IMAPClient(host: "127.0.0.1", port: im.l.port!.rawValue, tls: false, timeout: 5)
    try await c.connect(); try await c.login(user: "u@example.com", password: "p\"w")
    let v = try await c.openInbox(), u = try await c.search(since: now), raw = try await c.fetch(uid: 9)
    check(v == "77" && u == [9, 5] && raw == mb, "imap roundtrip", (v, u))
    check(im.seen.contains("\"p\\\"w\"") && !im.seen.contains("SELECT") && im.seen.contains("BODY.PEEK"), "imap read-only")
    let c2 = IMAPClient(host: "127.0.0.1", port: im.l.port!.rawValue, tls: false, timeout: 5)
    try await c2.connect()
    do { try await c2.login(user: "u", password: "bad"); check(false, "bad login") } catch { check(error.localizedDescription.contains("授权码"), "bad login msg", error) }
} catch { check(false, "imap", error) }
await group("cleanup") { cleanupTests { check($0, $1, $2) } }
await group("month") { monthTests { check($0, $1, $2) } }
await group("holiday") { holidayTests() }
await group("mailscan") { await mailScanTests { check($0, $1, $2) } }
await group("composer") { composerTests() }
await group("quotes") { quoteTests() }
await group("chat") { chatTests() }
await group("lessons") { lessonTests() }
await group("graph") { await graphTests { check($0, $1, $2) } }
await group("worker") { await workerTests { check($0, $1, $2) } }
await group("search") { await searchTests() }
let mute = await Fake(greet: nil) { _ in nil }
do { let t0 = Date(); do { try await IMAPClient(host: "127.0.0.1", port: mute.l.port!.rawValue, tls: false, timeout: 1).connect(); check(false, "timeout") } catch { check(Date().timeIntervalSince(t0) < 3, "imap timeout") } }

func httpFake(_ status: Int, _ json: [String: Any]) async -> Fake {
    await Fake(greet: nil) { s in
        guard let r = s.range(of: "\r\n\r\n"), let m = s.range(of: "(?i)content-length: \\d+", options: .regularExpression),
              let n = Int(s[m].split(separator: " ")[1]), s[r.upperBound...].utf8.count >= n else { return nil }
        let b = try! JSONSerialization.data(withJSONObject: json)
        return Data("HTTP/1.1 \(status) X\r\nContent-Type: application/json\r\nContent-Length: \(b.count)\r\nConnection: close\r\n\r\n".utf8) + b
    }
}
let evs = "{\"events\":[{\"doc\":0,\"title\":\"组会\",\"start\":\"2026-12-28T14:00\",\"end\":null,\"all_day\":false,\"location\":null,\"notes\":null,\"confidence\":\"high\",\"settled\":true,\"zone\":null,\"end_zone\":null},{\"doc\":9,\"title\":\"x\",\"start\":\"2026-12-28T14:00\",\"end\":null,\"all_day\":false,\"location\":null,\"notes\":null,\"confidence\":\"high\"}]}"
let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("deskcal-" + UUID().uuidString)
try FileManager.default.createDirectory(at: tmp.appendingPathComponent("node_modules"), withIntermediateDirectories: true)
for p in ["a.txt", "node_modules/b.txt"] { try "组会 2026年12月28日 14:00".write(to: tmp.appendingPathComponent(p), atomically: true, encoding: .utf8) }
try "没有日程".write(to: tmp.appendingPathComponent("c.md"), atomically: true, encoding: .utf8)
var cfg = ScanConfig(); cfg.folders = [tmp.path]; cfg.fileDays = 5000
func scan(_ c: ClaudeExtractor?, _ done: Set<String> = []) async -> ScanReport {
    await Scanner(config: cfg, processed: done, claude: c, secret: { _ in nil }, saveSecret: { _, _ in }, progress: { _ in }).run(now: now)
}
let okSrv = await httpFake(200, ["stop_reason": "end_turn", "usage": ["input_tokens": 10, "output_tokens": 5], "content": [["type": "thinking", "thinking": ""], ["type": "text", "text": evs]]])
let r1 = await scan(ClaudeExtractor(key: "k", model: "claude-opus-5-6", base: "http://127.0.0.1:\(okSrv.l.port!.rawValue)"))
check(r1.found.count == 1 && r1.found[0].start == d("2026-12-28 14:00") && r1.usage.input == 10 && r1.processed.count == 2, "scan+claude", r1)
check(r1.found[0].sure == nil, "nothing from a file is added by itself", r1.found[0])
await group("claude") { await claudeMailTests() }
await group("ai") { await aiTests() }
await group("memory") { memoryTests() }
await group("language") { languageTests() }
await group("assistant") { await assistantTests() }
await group("answers") { await answerTests() }
await group("pictures") { await pictureTests() }
await group("screenshots") { screenshotTests() }
await group("process") { await processTests() }
check(okSrv.seen.contains("json_schema") && okSrv.seen.contains("2026-10-21") && !okSrv.seen.contains(tmp.path), "claude request; no path leaked")
let r1b = await scan(nil, r1.processed)
check(r1b.files == 0, "processed skipped", r1b.files)
let bad = await httpFake(401, ["error": ["message": "no"]])
let r2 = await scan(ClaudeExtractor(key: "k", model: "claude-haiku-5-5", base: "http://127.0.0.1:\(bad.l.port!.rawValue)"))
check(r2.problems.count == 1 && r2.deferred == 1 && r2.processed.count == 1 && !bad.seen.contains("fallbacks"), "claude failure keeps doc for retry", r2)
// 拒答：两份内容先一起发，再拆开各试一次；跳过后不再重复付费
try "组会 2026年12月29日 14:00".write(to: tmp.appendingPathComponent("d.txt"), atomically: true, encoding: .utf8)
let ref = await httpFake(200, ["stop_reason": "refusal", "usage": ["input_tokens": 10, "output_tokens": 0], "content": []])
let r4 = await scan(ClaudeExtractor(key: "k", model: "claude-opus-5-6", base: "http://127.0.0.1:\(ref.l.port!.rawValue)"))
check(r4.problems.count == 2 && r4.usage.input == 30 && r4.processed.count == 3 && r4.deferred == 0, "refusal split", r4)
try FileManager.default.removeItem(at: tmp.appendingPathComponent("d.txt"))
let r3 = await scan(nil)
check(r3.found.count == 1 && r3.found[0].lowConfidence, "local only", r3)
try? FileManager.default.removeItem(at: tmp)
print("passed \(passed), failed \(failed)")
exit(failed == 0 ? 0 : 1)
