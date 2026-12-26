import AppKit
@testable import Core

/// 画一张假的截图：每行的字、大小、离左边多远。同一行写几块用 | 隔开
func drawn(_ rows: [(String, CGFloat)], width: Int = 900, dark: Bool = false) -> Data {
    let gap: CGFloat = 26, h = rows.reduce(CGFloat(60)) { $0 + $1.1 * 1.3 + gap }
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: Int(h), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    (dark ? NSColor(white: 0.12, alpha: 1) : .white).setFill(); NSRect(x: 0, y: 0, width: CGFloat(width), height: h).fill()
    var y = h - 30
    for (t, size) in rows {
        y -= size * 1.3
        let cells = t.components(separatedBy: "|"), step = (CGFloat(width) - 60) / CGFloat(cells.count)
        for (i, c) in cells.enumerated() { (c.trimmingCharacters(in: .whitespaces) as NSString).draw(at: NSPoint(x: 30 + CGFloat(i) * step, y: y), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: size > 40 ? .bold : .regular), .foregroundColor: dark ? NSColor.white : .black]) }
        y -= gap
    }
    NSGraphicsContext.restoreGraphicsState()
    return r.representation(using: .png, properties: [:])!
}
private func short(_ d: Date?) -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm"; return d.map(f.string) ?? "-" }
/// 问联网模型的一次，和它的回答
private func asked() -> AssistantJob {
    var c = AssistantConfig(); c.provider = "custom"; c.base = "http://127.0.0.1:1/v1"; c.model = "m"
    return AssistantJob(config: c, key: "secret-key", text: "x", schedule: plans(), now: d("2026-12-24 14:00"))
}
private let good = ##"{"reply":"加上了","actions":[{"type":"add","event":null,"title":"坐飞机去东京","start":"2027-01-02T09:00","end":"2027-01-02T12:10","all_day":false,"zone":"Asia/Taipei","location":"TPE","notes":"XX1234"},{"type":"change","event":3,"title":null,"start":"2026-12-28T11:00","end":"2026-12-28T12:00","all_day":false},{"type":"delete","event":"#5"},{"type":"delete","event":99},{"type":"add","title":"没有日期","start":null}],"show":[4,77]}"##
private func notice() -> Data { drawn([("组会通知", 52), ("12月28日 14:00 三楼会议室", 34)]) }
/// 一句话看懂一条回答
func told(_ a: AssistantAnswer) -> String {
    let l = a.actions.map { x -> String in
        var s = "\(x.kind)"
        if let e = x.event { s += "#\(e)" }
        s += " " + (x.title ?? "·") + " "
        if x.allDay == true { s += short(x.start).prefix(5); if let e = x.end { s += "~" + short(e).prefix(5) } } else { s += short(x.start); if let e = x.end { s += "~" + short(e) } }
        if let p = x.place { s += " @" + p }
        if let n = x.notes { s += " /" + n }
        if let r = x.rule { s += " *\(r.unit)" }
        return s
    }
    return (a.reply.isEmpty ? "" : "“\(a.reply)” ") + l.joined(separator: " | ") + (a.show.isEmpty ? "" : " show\(a.show)")
}

func plans() -> [Chat.Entry] {
    func e(_ i: Int, _ t: String, _ a: String, _ h: Double = 1, all: Bool = false, place: String = "", locked: Bool = false, fresh: Bool = false) -> Chat.Entry { let s = d(a); return Chat.Entry(id: i, title: t, start: s, end: all ? s : s.addingTimeInterval(h * 3600), allDay: all, place: place, locked: locked, fresh: fresh) }
    return [e(1, "视频面试", "2026-12-25 13:00"), e(2, "看牙医：示例诊所", "2026-12-25 15:00"), e(3, "组会", "2026-12-28 10:00", place: "三楼"), e(4, "坐飞机去首尔", "2026-12-28 18:10", 2.5), e(5, "截止：提交论文摘要", "2027-01-05 00:00", all: true), e(6, "组会", "2027-01-04 10:00"), e(7, "元旦", "2027-01-01 00:00", all: true, locked: true)]
}

func assistantTests() async {
    let at = d("2026-12-24 14:00"), list = plans()
    func ask(_ t: String, _ l: [Chat.Entry]? = nil) -> String { told(LocalChat(AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: l ?? list, now: at)).byRules(t) ?? AssistantAnswer("?")) }
    func says(_ t: String, _ w: String, _ l: [Chat.Entry]? = nil) { let g = ask(t, l); check(g == w, "assistant: \(t)", g) }
    says("明天三点和小王开会，地点在二楼", "add 和小王开会 12-25 15:00 @二楼")
    says("把明天的面试改到四点", "change#1 · 12-25 16:00~12-25 17:00")
    says("取消牙医", "delete#2 · -")
    // 颜色和图标：看名字自动给的
    for t in ["看牙能不能单独换个颜色和图标", "补牙怎么没有图标", "给补牙加个医院的图标", "把组会改成红色", "组会能不能换个颜色？", "周五的面试能不能换个颜色", "can I change the icon of an event?"] { says(t, "“\(LocalChat.paint)” ") }
    says("明天买颜色笔", "add 买颜色笔 12-25"); says("设计图标", "““设计图标”是哪一天？比如“3月5日”“明天下午三点”。” ")
    // 问图标的时候，联网的助手才看得到每一条现在是什么图标
    func seen(_ t: String) -> String { CloudChat(AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: list, now: at)).prompt(nil) }
    let icons = seen("牙医怎么没有图标"); check(icons.contains("[icon hospital, the colour for health]") && icons.contains("[icon airplane, the colour for travel]") && !seen("牙医是几点").contains("[icon"), "assistant: the model knows the icons when it is asked about them", icons)
    // 提到了、但不是要做的事，不问是哪一天
    for t in ["补牙疼不疼", "论文怎么降重", "牙疼", "我喜欢打篮球", "怎么做提拉米苏", "面试紧张怎么办", "推荐一家餐厅", "昨天的电影很好看", "I love hiking"] { says(t, "“?” ") }
    says("我想学吉他", "““学吉他”是哪一天？比如“3月5日”“明天下午三点”。” "); do { let g = ask("I'd like to add lunch with Tom"); check(g.contains("是哪一天"), "assistant: “I'd like to add” still asks for the day", g) }
    // 后一段只是个地点，还是同一件事；是另一件事的才分开
    says("1月8日组会下午3点图书馆", "add 组会图书馆 01-08 15:00"); says("1月8日组会下午3点洗牙", "add 组会 01-08 | add 洗牙 01-08 15:00")
    says("删掉组会", "“找到 2 条，要删哪些？” delete#3 · - | delete#6 · -")
    says("组会改到下午两点", "“有 2 条都像，说的是哪一条？加上日期再说一遍就行。”  show[3, 6]")
    says("把滑雪改到周六", "“日历里没有找到这一条。可以告诉我它叫什么、在哪一天。” ")
    says("28号有什么安排", "“12月28日（周一）有 2 个安排：”  show[3, 4]")
    says("28号几点的飞机", "“12月28日（周一）：”  show[4]")
    says("后天有空吗", "“12月26日（周六）没有安排。” ")
    says("论文摘要什么时候交", "“1月5日（周二），还有 12 天。”  show[5]")
    says("下周有什么安排", "“12月28日（周一）到1月3日（周日）有 3 个安排：”  show[3, 4, 7]")
    says("随便说点什么", "“?” "); says("谢谢！", "“不客气。” "); check(ask("你好").contains("你好。我可以"), "greets"); check(ask("你能做什么").contains("我可以加日程") && ask("怎么用？").contains("我可以加日程"), "what it can do"); check(!ask("明天能做什么").contains("我可以加日程"), "a question about a day is about that day", ask("明天能做什么"))
    // 没说哪天的，直接问是哪一天；不是要做的事，不追问
    let which = "是哪一天？比如“3月5日”“明天下午三点”。” "
    says("帮我安排个时间写论文", "““写论文”" + which); says("写论文", "““写论文”" + which); says("入职示例公司", "““入职示例公司”" + which); says("今天好累", "“?” "); says("开心", "“?” ")
    says("明年6/14入职示例公司", "add 入职示例公司 06-14"); says("每周三下午3点组会", "add 组会 12-30 15:00 *week"); says("明天三点开会，带上电脑", "add 开会 12-25 15:00 /带上电脑")
    // 冒号后面写着 1/5 的；“添加”“是”不算名字；问句
    for (t, w) in [("旅行：1/5到1/8", "旅行 01-05~01-08"), ("时间：1/5下午3点 组会", "组会 01-05 15:00"), ("体检：1/5", "体检 01-05"), ("报名截止：1/8", "截止：报名 01-08"), ("考试：1/12 10:30", "考试 01-12 10:30"), ("添加明天三点开会", "开会 12-25 15:00"), ("添加剂采购 1/8", "添加剂采购 01-08"), ("1月20日是示例公司周年庆", "示例公司周年庆 01-20")] { says(t, "add " + w) }
    says("28号是不是有组会", "“12月28日（周一）：”  show[3]")
    says("28号", "“12月28日（周一）要做什么？”  show[3, 4]"); says("明天下午三点", "“12月25日（周五）15:00要做什么？”  show[1, 2]")
    // 接着刚加的那条说
    var fresh = list; let s = d("2026-12-26 15:00"); fresh.append(Chat.Entry(id: 9, title: "喝咖啡", start: s, end: s.addingTimeInterval(3600), allDay: false, fresh: true))
    says("不对，是后天下午五点", "change#9 · 12-26 17:00~12-26 18:00", fresh); says("改到周日", "change#9 · 12-27 15:00~12-27 16:00", fresh); says("删掉吧", "delete#9 · -", fresh); says("改名叫下午茶", "change#9 下午茶 -", fresh)

    // 先说做什么，再说时间；贴进来的一大段字；只有日期的图
    func then(_ first: String, _ second: String, _ w: String) {
        var j = AssistantJob(config: AssistantConfig(), key: nil, text: first, schedule: list, now: at); let a = LocalChat(j).byRules(first); j.turns = [.init(mine: true, text: first), .init(mine: false, text: a?.reply ?? "嗯")]
        let g = LocalChat(j).byRules(second).map(told); check(g == w, "assistant: \(first) / \(second)", g as Any)
    }
    holidayTalk()
    then("帮我安排个时间写论文", "周六上午10点", "add 写论文 12-26 10:00"); then("入职示例公司", "明年6/14", "add 入职示例公司 06-14"); then("入职示例公司", "是2027/6/14", "add 入职示例公司 06-14")
    then("明年6/14", "入职示例公司", "add 入职示例公司 06-14"); then("6月14日", "体检，下午三点", "add 体检 06-14 15:00"); then("6月14日", "1月8日看牙", "add 看牙 01-08"); then("6月14日", "谢谢", "“不客气。” "); then("你好", "周六", "“12月26日（周六）要做什么？” ")
    // 订阅：登录了没有、是哪种账号；没登录时打开官方工具自己的登录
    #if LOCAL
    localTests()
    #endif
    check(state(.chatgpt, "Logged in using ChatGPT\n") == "ChatGPT 账号" && state(.chatgpt, "Not logged in\n") == "out" && state(.chatgpt, "Logged in using an API key - sk-***\n").contains("另外计费"), "ChatGPT's account", state(.chatgpt, "Not logged in\n"))
    let place = FileManager.default.temporaryDirectory.appendingPathComponent("plan-\(getpid())")
    for p in Plan.all where p.program != nil {
        let u = try? p.signIn(in: place), t = u.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "", mode = u.flatMap { (try? FileManager.default.attributesOfItem(atPath: $0.path))?[.posixPermissions] as? Int }
        check(mode == 0o700 && t.hasPrefix("#!/bin/zsh\n") && t.contains("'\(p.program!.path)' \(p.login)\n"), "\(p.tool) signs in by itself", t)
    }
    try? FileManager.default.removeItem(at: place)
    let shots = [URL(fileURLWithPath: "/tmp/1.jpg")], cx = Codex.arguments("default", schema: URL(fileURLWithPath: "/tmp/s.json"), pictures: shots, off: Codex.off), pick = Codex.arguments("gpt-x", schema: URL(fileURLWithPath: "/tmp/s.json"), pictures: [], off: [])
    check(cx.first == "exec" && cx.last == "-" && cx.contains("--ephemeral") && cx.contains("--ignore-user-config") && cx.contains("features.shell_tool=false") && cx.contains("features.unified_exec=false") && cx.contains("/tmp/1.jpg") && !cx.contains("-m"), "Codex runs without tools or settings", cx)
    check(Array(pick.suffix(3)) == ["-m", "gpt-x", "-"] && !pick.contains("-i"), "with the chosen model", pick)
    func codex(_ s: String) -> String { do { return try Codex.reply(Data(s.utf8)) } catch { return "! " + error.localizedDescription } }
    check(codex("{\"type\":\"thread.started\"}\n{\"type\":\"item.completed\",\"item\":{\"type\":\"reasoning\",\"text\":\"想\"}}\n{\"type\":\"item.completed\",\"item\":{\"type\":\"agent_message\",\"text\":\"{}\"}}\n{\"type\":\"turn.completed\"}\n") == "{}", "Codex's answer is found")
    check(codex(#"{"type":"error","message":"You've hit your usage limit. Try again at 3pm."}"#).hasPrefix("! ChatGPT 订阅的额度用完了") && codex(#"{"type":"turn.failed","error":{"message":"401 Unauthorized"}}"#).contains("还没有登录") && codex("Not logged in").contains("还没有登录"), "and its reasons", codex("Not logged in"))
    check(Codex.unknown(Data("Error: unknown configuration field `features.pets` in -c".utf8)) == "pets" && Codex.unknown(Data("ok".utf8)) == nil && Codex.list(Data(#"{"models":[{"slug":"a","visibility":"list"},{"slug":"b","visibility":"hide"}]}"#.utf8)) == ["a"], "switches and models it does not know")
    check(AIProvider.plans.map(\.name).last == "ChatGPT 订阅" && AIProvider.plans.allSatisfy { !$0.needsKey && !$0.isLocal && $0.plan != nil } && AIProvider.keyed.allSatisfy { $0.plan == nil }, "subscriptions need no key")
    // 模型把地点当成名字时，用话里写的事
    func title(_ said: String, _ name: String, _ place: String?, _ head: String = "", _ row: (String, String?)? = nil) -> String { let x = LocalChat.renamed(Candidate(title: name, start: at, end: at, allDay: false, location: place ?? "", kind: .file, sourceKey: "", sourceTitle: "", sourceLink: "", snippet: said, lowConfidence: false), head, place, row.map { (title: $0.0, place: $0.1) }); return x.title + (x.location.isEmpty ? "" : " @" + x.location) }
    let hall = "综合楼 B1 报告厅"
    let four = [title("明天下午三点在三楼会议室开组会", "三楼会议室", "三楼会议室", "", ("组会", "三楼会议室")), title("时间：1月8日 15:30", "听讲座：" + hall, hall, "城市公园设计的新方法"), title("明天三点开会", "和小王开会", nil, "小王", ("开会", nil)), title("看牙", "看牙医", "示例路 3 楼", "示例诊所")]
    check(four == ["组会 @三楼会议室", "听讲座：城市公园设计的新方法 @" + hall, "和小王开会", "看牙医 @示例路 3 楼"], "a place is not a name", four)
    var own = AssistantConfig(); own.provider = "codex"; check(own.model == "default" && !own.source.needsKey && !own.source.isLocal, "no key needed", own.model)

    // 自己列的几件事
    let three = await LocalChat(AssistantJob(config: AssistantConfig(), key: nil, text: "1/5 下午3点 组会\n1/6 体检\n1/8前 交报告", schedule: list, now: at)).answer()
    check(told(three) == "add 组会 01-05 15:00 | add 体检 01-06 | add 截止：交报告 01-08", "a typed list", told(three))
    func simple(_ rows: [String], _ head: String, _ w: String) {
        let t = Chat(now: at).plain(rows.joined(separator: "\n"), as: .picture), l = LocalChat.simple(t, DateFinder().moments(in: t, reference: at, now: at), head, at)
        let g = told(AssistantAnswer("", l.map { .init(.add, title: $0.title, start: $0.start, end: $0.end, allDay: $0.allDay, place: $0.location.isEmpty ? nil : $0.location, notes: $0.notes.isEmpty ? nil : $0.notes) })); check(g == w, "without the model: \(rows[0])", g)
    }
    simple(["电子客票", "G1234", "北京南站  →  济南西站", "2026年12月30日 09:12开  05车 07F号"], "G1234", "add 坐高铁去济南 12-30 09:12~12-30 10:12 @北京南站 /G1234")
    simple(["城市公园设计的新方法", "时间：2027年1月8日（周五）15:30-17:00", "地点：综合楼 B1 报告厅"], "城市公园设计的新方法", "add 城市公园设计的新方法 01-08 15:30~01-08 17:00 @综合楼 B1 报告厅")
    simple(["示例大酒店", "入住 12月28日 周一 15:00后  离店 12月30日 周三 12:00前"], "示例大酒店", "add 住示例大酒店 12-28~12-30")
    simple(["1月12日  10:30-12:00  高等数学", "1月14日  13:00-14:30  大学物理"], "期末考试", "add 高等数学 01-12 10:30~01-12 12:00 | add 大学物理 01-14 13:00~01-14 14:30")
    simple(["您的包裹已到店，请于12月26日 20:00前取件"], "", "add 取快递 12-26 20:00~12-26 21:00")

    // 模型的回答：带围栏的、带思考的、编号对不上的、时间不对的
    let cloud = CloudChat(asked())
    let a = cloud.parse("<think>{想一想}</think>\n```json\n" + good + "\n```")
    var there = DateFormatter(); there = { $0.timeZone = TimeZone(identifier: "Asia/Taipei"); $0.dateFormat = "yyyy-MM-dd HH:mm"; return $0 }(there)
    check(a.reply == "加上了" && a.actions.map(\.kind) == [.add, .change, .delete] && a.actions[0].start == there.date(from: "2027-01-02 09:00") && a.actions[0].notes == "XX1234" && a.actions[1].event == 3 && a.actions[2].event == 5 && a.show == [4], "a model's answer is checked", told(a))
    check(a.actions[1].title == nil && a.actions[1].start == d("2026-12-28 11:00"), "only what changes")
    let days = cloud.parse(#"{"reply":"","actions":[{"type":"add","title":"旅行","start":"2027-01-05","end":"2027-01-08","all_day":true},{"type":"add","title":"面试","start":"2027-01-05 10:30:00"}],"show":[]}"#)
    check(days.actions[0].allDay == true && days.actions[0].end == d("2027-01-08 00:00") && days.actions[1].start == d("2027-01-05 10:30") && days.actions[1].allDay == false, "whole days and other ways to write a time", told(days))
    check(cloud.parse("你好，有什么可以帮你？").reply == "你好，有什么可以帮你？" && cloud.parse(#"{"reply":"","actions":[{"type":"delete","event":99}]}"#).reply.contains("对不上"), "plain words, and an unknown event")
    let p = cloud.prompt(nil)
    check(p.contains("#4 2026-12-28 18:10–20:40 坐飞机去首尔") && p.contains("#7 2027-01-01 all day 元旦 (public holiday) (read-only)") && p.contains("2026-12-25 Fri") && !p.contains("secret-key"), "what the model is told", p.prefix(700))
}

/// 联网的模型：假的服务器
func answerTests() async {
    let j = asked(), cloud = CloudChat(j); var c = j.config
    func answer(_ status: Int, _ o: [String: Any], _ more: String = "") -> Data { let b = try! JSONSerialization.data(withJSONObject: o); return Data("HTTP/1.1 \(status) X\r\nContent-Type: application/json\r\n\(more)Content-Length: \(b.count)\r\nConnection: close\r\n\r\n".utf8) + b }
    func whole(_ s: String) -> Bool { guard let r = s.range(of: "\r\n\r\n") else { return false }; guard let m = s.range(of: "(?i)content-length: \\d+", options: .regularExpression), let n = Int(s[m].split(separator: " ")[1]) else { return true }; return s[r.upperBound...].utf8.count >= n }
    func said(_ t: String) -> [String: Any] { ["choices": [["message": ["role": "assistant", "content": t]]]] }
    func to(_ f: Fake, _ change: (inout AssistantJob) -> Void = { _ in }) async -> (AssistantAnswer?, String) {
        var k = j; k.config.base = "http://127.0.0.1:\(f.l.port!.rawValue)/v1"; change(&k)
        do { return (try await k.answer(), "") } catch { return (nil, error.localizedDescription) }
    }
    let shot = notice()
    let full = await Fake(greet: nil) { s in whole(s) ? answer(200, said(good)) : nil }
    let r1 = await to(full) { $0.pictures = [shot] }
    check(r1.0?.actions.count == 3 && r1.0?.blind == false && full.seen.contains("POST /v1/chat/completions") && full.seen.contains("Bearer secret-key") && full.seen.contains("image_url") && full.seen.contains("json_object"), "a model that can see pictures", r1)
    let dim = await Fake(greet: nil) { s in !whole(s) ? nil : s.contains("image_url\"") ? answer(400, ["error": ["message": "unknown variant `image_url`, expected `text`"]]) : answer(200, said(good)) }
    let r2 = await to(dim) { $0.pictures = [shot] }
    check(r2.0?.blind == true && r2.0?.actions.count == 3 && dim.seen.contains("Text recognised") && dim.seen.contains("三楼会议室"), "a model that cannot see gets the words of the picture", r2)
    let known = await Fake(greet: nil) { s in whole(s) ? answer(200, said(good)) : nil }
    _ = await to(known) { $0.pictures = [shot]; $0.config.blind = ["custom/m"] }
    check(!known.seen.contains("image_url\\\"") && !known.seen.contains("\"image_url\"") && known.seen.contains("三楼会议室"), "and is not asked a second time")
    let plain = await Fake(greet: nil) { s in !whole(s) ? nil : s.contains("response_format") ? answer(400, ["error": ["message": "response_format is not supported"]]) : answer(200, said("好的")) }
    let r3 = await to(plain); check(r3.0?.reply == "好的", "a server without JSON mode", r3)
    let no = await Fake(greet: nil) { s in whole(s) ? answer(401, ["error": ["message": "Incorrect API key: secret-key"]]) : nil }
    let r4 = await to(no); check(r4.1.contains("API key 不对") && !r4.1.contains("secret-key"), "a wrong key", r4.1)
    let other = await Fake(greet: nil) { s in whole(s) ? answer(200, said(good)) : nil }
    let away = await Fake(greet: nil) { s in whole(s) ? answer(307, [:], "Location: http://127.0.0.1:\(other.l.port!.rawValue)/v1/chat/completions\r\n") : nil }
    let r5 = await to(away); check(r5.0 == nil && r5.1.contains("地址不对") && other.seen.isEmpty, "the key never follows to another server", r5)
    let shop = await Fake(greet: nil) { s in whole(s) ? answer(200, ["data": [["id": "model-a"], ["id": "models/model-b"]]]) : nil }
    let r6 = await to(shop) { $0.list = true }; check(r6.0?.models == ["model-a", "model-b"] && shop.seen.contains("GET /v1/models"), "which models there are", r6)
    var bad = c; bad.base = "http://example.com/v1"; check(bad.addressProblem?.contains("https") == true, "no keys over plain http"); bad.base = "哈哈"; check(bad.addressProblem != nil, "not an address")
    c.provider = "openai"; check(c.addressProblem == nil && AIProvider.all.filter { $0.needsKey }.allSatisfy { $0.base.hasPrefix("https://") }, "the built-in addresses")
    let keyless = await to(full) { $0.config.provider = "openai"; $0.key = nil }; check(keyless.1.contains("还没有填 OpenAI 的 API key"), "no key yet", keyless.1)
    // Claude：图片、固定的回答格式、拒答
    let claude = await Fake(greet: nil) { s in whole(s) ? answer(200, ["stop_reason": "end_turn", "usage": ["input_tokens": 1, "output_tokens": 1], "content": [["type": "text", "text": good]]]) : nil }
    let t1 = try? await ClaudeExtractor.ask("k", "http://127.0.0.1:\(claude.l.port!.rawValue)", "claude-opus-5-6", system: CloudChat.system, content: [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": "AAAA"]], ["type": "text", "text": "x"]], schema: CloudChat.schema)
    check(t1.map { cloud.parse($0.text).actions.count } == 3 && claude.seen.contains("image\\/jpeg") && claude.seen.contains("json_schema"), "claude sees the picture", claude.seen.prefix(300))
}

/// 图片：很长的截图切开，字认得出
func screenshotTests() {
    let long = drawn([("聊天记录", 50)] + (0..<70).map { ("第 \($0) 行 示例内容", 30) }, width: 800), cut = Pictures.prepare(long)
    check(cut.count >= 2 && cut.count <= 4 && cut.allSatisfy { $0.count < 900_000 }, "a long screenshot is cut", cut.map(\.count))
    let read = Pictures.lines(cut).map(\.text); check(read.count >= 70 && read.count <= 74, "every line once", read.count)
}

/// 图片：表格里同一行的合在一起，看不出日期的说一声
func pictureTests() async {
    let table = Pictures.lines(Pictures.prepare(drawn([("期末考试安排", 50), ("1月12日|10:30|高等数学|A101", 30), ("1月14日|13:00|大学物理|B202", 30)], width: 1200)))
    check(table.count == 3 && table[1].text.contains("10:30") && table[1].text.contains("高等数学") && table[0].height > table[1].height, "a table row stays together", table)
    check(Pictures.prepare(Data("not a picture".utf8)).isEmpty && Pictures.prepare(notice()).count == 1, "not a picture")
    let idle = await LocalChat(AssistantJob(config: AssistantConfig(), key: nil, text: "", pictures: Pictures.prepare(drawn([("14:05", 26), ("今天天气真好", 40)])), now: d("2026-12-24 14:00"))).answer(); check(idle.actions.isEmpty && idle.reply.contains("没有找到日期"), "a picture without a date", told(idle))
}

/// 单独的进程；取消时马上结束
func processTests() async {
    let at = d("2026-12-24 14:00"), j = asked()
    let me = URL(fileURLWithPath: CommandLine.arguments[0]).absoluteURL
    let w = try? await AssistantWorker.run(AssistantJob(config: AssistantConfig(), key: nil, text: "明天三点开会", now: at), me); check(w.map(told) == "add 开会 12-25 15:00", "answers from its own process", w.map(told) as Any)
    // 查邮件：账号和密码经管道过去，一边找一边说到哪了；连不上的邮箱说清楚
    final class Heard: @unchecked Sendable { let lock = NSLock(); private var l: [String] = []; func add(_ n: AssistantNews) { if case .progress(let t) = n { lock.withLock { l.append(t) } } }; var all: [String] { lock.withLock { l } } }
    let heard = Heard(); var post = AssistantJob(config: AssistantConfig(), key: nil, text: "查一下邮件里面试的时间", now: at)
    post.look = MailQuery(["面试"]); post.accounts = [MailAccount(provider: .custom, email: "a@example.edu", host: "127.0.0.1")]; post.secrets = [post.accounts[0].secretName: "x"]
    let nobody = try? await AssistantWorker.run(post, me) { heard.add($0) }
    check(heard.all.first == "正在翻 example.edu 的邮件…" && nobody?.reply.contains("example.edu 没有读到") == true && nobody?.actions.isEmpty == true, "looks for mail in its own process and tells how far it is", (heard.all, nobody?.reply as Any))
    let slow = await Fake(greet: nil) { _ in nil }; var k = j; k.config.base = "http://127.0.0.1:\(slow.l.port!.rawValue)/v1"
    let t0 = Date(), job = k, task = Task { try await AssistantWorker.run(job, me) }; try? await Task.sleep(nanoseconds: 500_000_000); task.cancel()
    let gone = await task.result; if case .failure(let e) = gone { check(e is CancellationError && Date().timeIntervalSince(t0) < 5, "stops when asked to", e) } else { check(false, "stops when asked to") }
}

/// 官方工具说登录了没有
func state(_ p: Plan, _ s: String) -> String { switch p.read(Data(s.utf8)) { case .on(let n): return n; case .out: return "out"; case .missing: return "missing" } }

/// 用真的本机大模型：截图和闲聊。都是编的内容
func chatTrial(_ only: String?) async {
    // 环境变量 SOURCE=codex：换一个来源回答，MODEL 可以指定模型。只用下面这些编的句子和图
    let at = d("2026-12-24 14:00"), env = ProcessInfo.processInfo.environment; var config = AssistantConfig()
    if let s = env["SOURCE"] { config.provider = s; config.model = env["MODEL"] ?? "" }
    let shots: [(String, Data)] = [
        ("聊天", drawn([("王老师", 40), ("明天下午三点在三楼会议室开组会", 32), ("记得带上最新的数据", 32), ("好的老师", 32)], dark: true)),
        ("火车票", drawn([("电子客票", 34), ("G1234", 52), ("北京南站|→|济南西站", 38), ("2026年12月30日 09:12开|05车 07F号|二等座", 30), ("检票口 B8", 28)], width: 1100)),
        ("讲座海报", drawn([("示例大学 建筑学院", 30), ("城市公园设计的新方法", 64), ("主讲人：示例教授", 32), ("时间：2027年1月8日（周五）15:30-17:00", 32), ("地点：综合楼 B1 报告厅", 32)], width: 1100)),
        ("餐厅预约", drawn([("ご予約ありがとうございます", 36), ("レストラン サンプル亭", 44), ("日時：12月27日（日）18:30", 32), ("人数：2名様", 32), ("住所：札幌市中央区見本町1-2", 30)], width: 1000)),
        ("考试表", drawn([("期末考试安排", 50), ("日期|时间|科目|教室", 30), ("1月12日|10:30-12:00|高等数学|A101", 30), ("1月14日|13:00-14:30|大学物理|B202", 30), ("1月19日|10:30-12:00|世界历史|A101", 30)], width: 1300)),
        ("酒店", drawn([("预订成功", 44), ("示例大酒店", 48), ("入住 12月28日 周一 15:00后|离店 12月30日 周三 12:00前", 30), ("1间 大床房 2晚", 30)], width: 1200)),
        ("机票", drawn([("行程单", 40), ("XX0000  台北桃园 TPE → 东京成田 NRT", 36), ("2027年1月12日 10:05 起飞  14:20 到达", 32), ("乘机人 示例", 28)], width: 1100)),
        ("快递", drawn([("【示例快递】您的包裹已到店，请于12月26日 20:00前到示例路店取件，取件码 0-0-0000", 28)], width: 1500)),
        ("没有日期", drawn([("今天天气真好", 40), ("一起去爬山吧", 40)]))]
    for (n, p) in shots where only == nil || n.contains(only!) {
        let t = Date(), a = try? await AssistantJob(config: config, key: nil, text: "", pictures: Pictures.prepare(p), schedule: plans(), now: at).answer()
        print(String(format: "%@  %.1fs  ", n, Date().timeIntervalSince(t)) + (a.map(told) ?? "failed"))
    }
    for t in ["你好", "你能做什么", "我这周忙吗，给点建议", "帮我安排个时间写论文", "牙医之前我还有别的事吗", "谢谢", "Do I have anything on Monday morning?", "面试要准备什么"] where only == nil || t.contains(only!) {
        let s = Date(), a = try? await AssistantJob(config: config, key: nil, text: t, schedule: plans(), now: at).answer()
        print(String(format: "%@  %.1fs  ", t, Date().timeIntervalSince(s)) + (a.map(told) ?? "failed"))
    }
    // 颜色和图标：不能单独设，也不往名字里加表情
    for (n, t) in [("图标1", "看牙能不能单独换个颜色和图标"), ("图标2", "给1月7日的补牙加个医院的图标"), ("图标3", "1月12日下午两点洗牙，要有图标")] where only == nil || n.contains(only!) {
        let s = Date(), a = try? await AssistantJob(config: config, key: nil, text: t, schedule: plans() + [.init(id: 9, title: "补牙", start: d("2027-01-07 10:00"), end: d("2027-01-07 11:00"), allDay: false)], now: at).answer()
        print(String(format: "%@ %@  %.1fs  ", n, t, Date().timeIntervalSince(s)) + (a.map(told) ?? "failed"))
    }
    // 公共假期：直接加；先当作日程加过的，改成假期；已经是的不用改；改回日程；自己休假和只是在问的
    func free(_ t: String) -> [Chat.Entry] { [.init(id: 9, title: t, start: day("2026-12-30"), end: day("2027-01-02"), allDay: true, fresh: true)] }
    func before(_ t: String) -> [AssistantJob.Turn] { [.init(mine: true, text: "日本元旦放假从12/30到1/2都是"), .init(mine: false, text: "已加入日历：12月30日 周三 – 1月2日 周六 \(t)")] }
    let talks: [(String, String, [Chat.Entry], [AssistantJob.Turn])] = [
        ("假期1", "日本元旦放假从12/30到1/2都是", [], []), ("假期2", "作为公共假期添加，不要当日程", free("元旦放假"), before("元旦放假")), ("假期3", "作为公共假期添加，不要当日程", free("日本元旦放假"), before("日本元旦放假")), ("假期4", "还是当成普通日程吧", free("日本假期：元旦"), before("日本假期：元旦")),
        ("假期5", "1/5到1/8我休假", [], []), ("假期6", "1月11日日本放假吗", [], []), ("假期7", "把日本1月和2月的公共假期都加上", [], []), ("假期8", "Dec 30 to Jan 2 are public holidays in Japan", [], [])]
    for (n, t, more, turns) in talks where only == nil || n.contains(only!) {
        let s = Date(); var j = AssistantJob(config: config, key: nil, text: t, schedule: plans() + more, now: at, home: TimeZone(identifier: "Asia/Tokyo")!); j.turns = turns
        do { let a = try await j.answer(); print(String(format: "%@ %@  %.1fs  ", n, t, Date().timeIntervalSince(s)) + told(a)) } catch { print(n, t, "failed:", error.localizedDescription) }
    }
}

/// SelfTest --say "Dentist tomorrow at 3pm" …：不用大模型，只靠规则，每一句会听成什么。日历里是编的安排，界面是英文
func sayTrial(_ l: [String]) {
    Language.now = .en; let at = d("2026-12-24 14:00"), c = Chat(now: at); var turns: [AssistantJob.Turn] = []
    for t in l {
        var j = AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: englishPlans(), now: at); j.turns = turns
        let a = LocalChat(j).byRules(t); if ProcessInfo.processInfo.environment["SHOW"] != nil { print("  1:", c.englishBefore(t), "\n  2:", c.foreign(t), "\n  3:", c.foreign(c.foreign(t)), "\n  4:", c.plain(t)) }
        print("\(t)\n    \(c.intent(t))  " + (a.map(told) ?? "—"))
        turns = [.init(mine: true, text: t), .init(mine: false, text: a?.reply ?? "")]
    }
}
func englishPlans() -> [Chat.Entry] {
    func e(_ i: Int, _ t: String, _ a: String, _ b: String, _ all: Bool = false, _ p: String = "") -> Chat.Entry { .init(id: i, title: t, start: d(a), end: d(b), allDay: all, place: p) }
    return [e(1, "Dentist", "2026-12-28 10:00", "2026-12-28 11:00", false, "Example Clinic"), e(2, "Team meeting", "2026-12-28 15:00", "2026-12-28 16:00", false, "Room 301"), e(3, "Interview: Example Corp", "2027-01-08 11:00", "2027-01-08 12:00"),
            e(4, "Due: Term paper", "2027-01-21 00:00", "2027-01-21 00:00", true), e(5, "Fly to Singapore", "2026-12-30 09:20", "2026-12-30 15:40", false, "Example Airport"), e(6, "Lunch with Tom", "2026-12-25 12:30", "2026-12-25 13:30")]
}

/// 公共假期：加上、把日程改成假期、再改回来。自己和公司的休假还是日程
func holidayTalk() {
    let at = d("2026-12-24 14:00"), base = plans()
    func e(_ i: Int, _ t: String, _ a: String, _ b: String? = nil, fresh: Bool = false, locked: Bool = false) -> Chat.Entry { .init(id: i, title: t, start: day(a), end: day(b ?? a), allDay: true, locked: locked, fresh: fresh) }
    func says(_ t: String, _ w: String, _ l: [Chat.Entry] = [], home: String = "Asia/Tokyo") {
        let j = AssistantJob(config: AssistantConfig(), key: nil, text: t, schedule: (base + l).sorted { $0.start < $1.start }, now: at, home: TimeZone(identifier: home)!), g = LocalChat(j).byRules(t).map(told) ?? "-"; check(g == w, "holiday talk: \(t)", g)
    }
    // 还没有的，加上。说得出名字的用名字
    for t in ["日本元旦放假从12/30到1/2都是", "日本元旦12/30到1/2放假", "把12/30到1/2标成日本的公共假期，元旦", "元旦放假12/30到1/2"] { says(t, "add 日本假期：元旦 12-30~01-02") }
    says("元旦放假12/30到1/2", "add 中国假期：元旦 12-30~01-02", home: "Asia/Shanghai"); says("日本元旦放假12/30到1/2", "add 日本假期：元旦 12-30~01-02", home: "Asia/Shanghai"); says("中国国庆放假10月1日到7日", "add 中国假期：国庆 10-01~10-07")
    for t in ["日本12/30到1/2放假", "把12/30到1/2作为日本的公共假期", "作为日本的公共假期添加：12/30到1/2", "12/30から1/2まで日本の祝日として追加して", "Dec 30 to Jan 2 is a public holiday in Japan"] { says(t, "add 日本放假 12-30~01-02") }
    for t in ["1月11日是日本的公共假期，成人の日", "1月11日日本公共假期 成人の日", "把1月11日成人の日标成公共假期", "1月11日は日本の祝日、成人の日"] { says(t, "add 日本假期：成人の日 01-11") }
    says("帮我加一个公共假期，1月2日", "add 公共假期 01-02"); says("make Feb 11 a public holiday", "add 公共假期 02-11"); says("把1月20日示例纪念活动当作公共假期", "add 公共假期：示例纪念活动 01-20"); says("作为日本的公共假期添加：12/30到1/2，年末年始", "add 日本假期：年末年始 12-30~01-02")
    // 自己的、公司的，和只是在问的
    says("示例公司放假12/30到1/2", "add 示例公司放假 12-30~01-02"); says("日本公司元旦放假12/30到1/2", "add 日本公司元旦放假 12-30~01-02"); says("1/5到1/8去日本休假", "add 去日本休假 01-05~01-08"); says("12/30到1/2放假", "add 放假 12-30~01-02"); says("1月11日公共假期去爬山", "add 公共假期去爬山 01-11"); says("10月1日国庆去北京", "add 国庆去北京 10-01")
    says("明天三点开会，加到日程", "add 开会 12-25 15:00"); says("把明天三点开会作为日程添加", "add 开会 12-25 15:00"); says("明天问老师是不是要交作业", "add 问老师是不是要交作业 12-25")
    for t in ["1月5日是日本的公共假期吗", "1月5日是不是公共假期", "1月5日是否放假"] { says(t, "“1月5日（周二）有 1 个安排：”  show[5]") }
    // 刚加的那条，改成假期。用户不想要它当日程
    let off = e(20, "元旦放假", "2026-12-30", "2027-01-02", fresh: true), rent = e(21, "交房租", "2027-01-11"), exam = e(23, "体检", "2027-02-20", fresh: true)
    for t in ["作为公共假期添加，不要当日程", "请当成公共假期，而不是日程", "加到公共假期里", "改成公共假期", "这是公共假期", "不是日程，是公共假期", "公共假期，不是日程", "不对，是公共假期", "可以改成公共假期吗？", "这几天是日本的公共假期", "把元旦放假改成公共假期", "把元旦改成公共假期", "把12/30到1/2改成日本的公共假期", "make it a public holiday", "add it as a public holiday, not an event"] {
        says(t, "change#20 日本假期：元旦 -", [off, rent, exam])
    }
    says("把体检改成公共假期", "change#23 公共假期：体检 -", [off, exam]); says("都改成公共假期", "change#20 日本假期：元旦 - | change#23 公共假期：体检 -", [off, exam])
    says("把1月11日标成日本的公共假期", "add 日本放假 01-11", [off, rent]) // 同一天的房租不动
    let due = e(25, "交房租", "2027-01-11", fresh: true); says("1月11日是日本的公共假期", "add 日本放假 01-11", [due]); says("把1月11日标成日本的公共假期，成人の日", "add 日本假期：成人の日 01-11", [due])
    // 假期里要做的事，另外加一条
    says("1月11日日本放假，去滑雪", "add 日本放假 01-11 | add 去滑雪 01-11"); says("1月11日是公共假期，去爬山", "add 公共假期 01-11 | add 去爬山 01-11"); says("1/5到1/8是假期", "add 假期 01-05~01-08"); says("1月11日是成人の日", "add 成人の日 01-11"); says("周五是小王生日", "add 小王生日 12-25")
    let lost = "“日历里没有找到这一条。可以告诉我它叫什么、在哪一天。” "; says("作为公共假期添加", lost); says("把滑雪改成公共假期", lost)
    // 已经是假期的：再说一遍不用改；改回日程、改名字、换一个国家
    let own = e(22, "日本假期：元旦", "2026-12-30", "2027-01-02", fresh: true), bare = e(24, "日本放假", "2026-12-30", "2027-01-02", fresh: true)
    for t in ["作为公共假期", "12/30到1/2是日本的公共假期"] { says(t, "““元旦”已经标成公共假期了。” ", [own, rent]) }
    for t in ["改回日程", "不是公共假期，是日程", "把日本元旦改成普通日程", "change it back to an event"] { says(t, "change#22 元旦放假（日本） -", [own, rent]) }
    let jan = e(26, "中国假期：元旦", "2027-01-01", fresh: true), odd = e(27, "公共假期：示例纪念活动", "2027-01-20")
    says("1月1日是日本的公共假期，元日", "add 日本假期：元日 01-01", [jan]); says("1月1日是中国的公共假期", "““元旦”已经标成公共假期了。” ", [jan]); says("1月20日是公共假期", "““示例纪念活动”已经标成公共假期了。” ", [odd]); says("把1月20日改回日程", "change#27 示例纪念活动 -", [odd])
    says("是中国的公共假期", "change#22 中国假期：元旦 -", [own]); says("改名叫年末年始", "change#22 日本假期：年末年始 -", [own]); says("改名叫年末年始", "change#24 日本假期：年末年始 -", [bare]); says("改回日程", "change#24 放假（日本） -", [bare])
    for t in ["作为普通日程添加：12/30到1/2日本元旦放假", "12/30到1/2日本元旦放假，不要当公共假期"] { says(t, "add 元旦放假（日本） 12-30~01-02") }
    // 联网的模型看得到哪些已经是假期
    let c = Chat(now: at); func marked(_ x: Chat.Entry) -> Bool { c.line(x, id: true).contains("(public holiday)") }
    check(marked(own) && marked(bare) && marked(base[6]) && !marked(off) && !marked(rent), "holiday talk: the model is told what is a holiday", c.line(own, id: true)); check(CloudChat.system.contains("日本假期：元日") && CloudChat.system.contains("元日放假（日本）"), "holiday talk: the model is told how to name one")
}
