import Core
import Foundation

func cleanupTests(_ check: (Bool, String, Any) -> Void) {
    let ads: [(String, String, String, Bool, Bool)] = [ // 标题、发件人、正文、群发、应判广告
        ("星空合唱団 / 劇団ひまわり", "news@tickets.example", "[先行抽選] 開催地：全国 お申込はこちら", true, true),
        ("年末大促！全场8折", "shop@example.com", "优惠码限时抢购。退订", false, true),
        ("週末限定クーポンをお届け", "shop@example.jp", "全品20%OFFセール。配信停止はこちら", false, true),
        ("This week's deals", "promo@example.com", "Shop now, 30% off. Unsubscribe", false, true),
        ("下一次旅行，从这里开始", "news@example.com", "为你推荐更多房源，发现更多", true, true),
        ("新作のご案内", "news@example.jp", "予約受付中！今すぐチェック。おすすめ商品", true, true),
        ("机票订单确认", "air@example.com", "航司预订号：ABC123 优惠券 特价。退订", true, false),
        ("ご予約ありがとうございます", "hotel@example.jp", "クーポンもあります", true, false),
        ("【公演】抽選結果のお知らせ", "t@example.jp", "先行抽選の結果です", true, false),
        ("大学院説明会のご案内", "office@example.ac.jp", "配信停止はこちら", true, false),
        ("Interview schedule", "hr@example.com", "Unsubscribe", true, false),
        ("周五组会改时间", "a@example.com", "改到下午三点", false, false),
        ("抽選で1,000ポイントが当たる！冬の写真を投稿しよう", "shop@example.jp", "ご当選者にはアプリでお知らせします。1/15まで", false, true),
        ("チケット抽選結果のお知らせ：ご当選", "t@example.jp", "1月15日 18:00 開演", false, false),
        ("研究室からの連絡", "b@example.ac.jp", "来週の予定です", true, false),
        ("朋友聚餐", "c@example.com", "这家店有优惠，周六去吗", false, false),
    ]
    for c in ads { check(Cleanup.isAd(subject: c.0, from: c.1, text: c.2, bulk: c.3) == c.4, "isAd", c.0) }

    func title(_ line: String, _ date: String, _ limit: Int = 40) -> String? {
        Cleanup.title(line: line, date: (line as NSString).range(of: date), limit: limit)
    }
    let titles: [(String, String, String?)] = [
        ("## 1月8日 实验室大扫除", "1月8日", "实验室大扫除"),
        ("- [ ] **交房租**：1月5日前", "1月5日", "交房租：1月5日前"),
        ("> 3. 看[场地说明](https://example.com/a)后于1月9日彩排", "1月9日", "看场地说明后于1月9日彩排"),
        ("先整理材料。1月12日去银行开户；然后回家", "1月12日", "去银行开户"),
        ("1月8日（金）10:00〜11:00 会議室A", "1月8日", "会議室A"),
        ("1月5日前交房租", "1月5日", "1月5日前交房租"),
        ("3.5 版本 1月8日发布", "1月8日", "3.5 版本 1月8日发布"),
        ("| 牙医复诊 | 1月15日 10:00 | 带病历 |", "1月15日", "牙医复诊"),
        ("| 3 | 读书会 | 1月20日讨论第二章 |", "1月20日", "读书会：讨论第二章"),
        ("Send the draft by Jan 7, 2027. Then rest.", "Jan 7", "Send the draft by Jan 7, 2027"),
        ("**2027年 1月 6日**", "2027年", nil),
        ("日時：2027年3月9日（火）17:00", "2027年", nil),
        ("| 2027-01-06 | 14:00 |", "2027-01-06", nil),
    ]
    for c in titles { check(title(c.0, c.1) == c.2, "title \(c.0)", title(c.0, c.1) ?? "nil") }
    for (l, at, t) in [("组会 2027年1月2日 14:00", "2027", "组会"), ("组会改到12月28日 14:00", "12月", "组会改到12月28日 14:00"), ("例会（12月28日 14:00-15:30）", "12月", "例会"), ("看完 Chapter 3.2 12月28日", "12月", "看完 Chapter 3.2"),
                       ("12月28日 看完 Chapter 3.2", "12月", "看完 Chapter 3.2"), ("Interview on January 12, 2027 at 3:30 PM", "January", "Interview"), ("Submit the report by Dec 28", "Dec", "Submit the report by Dec 28"),
                       ("组会 12月28日 14:00 三楼", "12月", "组会 三楼"), ("提 出 期 限 2027 年 1 月 15 日（金） 17 時", "2027", "提出期限"), ("第４回 2027 年 1 月 20 日（水）14:45 – 16:15 講演 同上", "2027", "第４回 講演 同上"), ("Interview on January 12, 2027 with Dr. Lee", "January", "Interview on January 12, 2027 with Dr. L")] { check(title(l, at) == t, "title at the end: \(l)", title(l, at) ?? "nil") }
    func phrase(_ line: String, _ date: String) -> String? { Cleanup.phrase(line: line, date: (line as NSString).range(of: date)) }
    for (l, at, t) in [("- 毕业与入职：预计2027年6月30日毕业，之后旅行", "2027", "预计毕业"), ("入职日期：2027-07-05（已确认）", "2027", "入职日期"), ("到岗：最早 2027-07-01 入职（示例大学）", "2027", "最早入职"),
                       ("已核对：2024-10-01入学 → 2027-09-30 修了", "2027-09", "修了"), ("提 出 期 限 2027 年 1 月 15 日（金） 17 時", "2027", nil), ("概 要 提 出　令和 9 年 3 月 8 日", "3 月", "概要提出"), ("12-16 09:30 回执确认 2027-07-05 入职", "2027", "回执确认入职"),
                       ("概要提出期限 2027 年 1 月 29 日（金）正午 【厳守】", "2027", "概要提出期限"), ("交房租：1月5日前", "1月5日", nil), ("什么时候能来？：最早 2027 年 7 月 1 日，", "2027", nil), ("见 1月5日 的记录", "1月5日", nil)] as [(String, String, String?)] {
        check(phrase(l, at) == t, "phrase: \(l)", phrase(l, at) ?? "nil")
    }
    check(Cleanup.clipped("截止：論文概要", "截止：論文概要の提出") && !Cleanup.clipped("截止：概要の提出", "截止：概要の提出期限") && !Cleanup.clipped("截止：題目届の提出、発表形式の連絡", "截止：題目届の提出") && !Cleanup.clipped("截止：概要", "截止：概要"), "a shorter name is no better name", "")
    check(Cleanup.fileName("2 論文題目届（別紙1）.docx") == "論文題目届（別紙1）" && Cleanup.fileName("講義日程表_20261102.pdf") == "講義日程表" && Cleanup.fileName("2027.pdf") == "2027", "file name as a title", Cleanup.fileName("2 論文題目届（別紙1）.docx"))
    // 笔记和简历里，只有要去做的事才列
    func todo(_ line: String, _ day: String) -> Bool {
        let at = NSRange(location: (line as NSString).range(of: day).location, length: 0)
        return Cleanup.isTodo(Cleanup.phrase(line: line, date: at) ?? Cleanup.title(line: line, date: at) ?? "文件名", line: line, date: at)
    }
    for (l, day, yes) in [("1月8日 实验室大扫除", "1月8日", true), ("- [ ] 把样品寄给合作方，1月8日", "1月8日", true), ("1月20日之前把修改稿发给编辑，并附上三张照片的原图和说明", "1月20日", true), ("| 牙医复诊 | 1月15日 10:00 |", "1月15日", true),
                          ("入职体检 1月8日", "1月8日", true), ("毕业典礼：6月30日", "6月30日", true), ("提交毕业论文 1月8日", "1月8日", true), ("记得 1月8日 给房东打电话", "1月8日", true), ("Send the draft by Jan 7, 2027", "Jan 7", true),
                          ("毕业与入职：预计2027年6月30日毕业", "2027", false), ("到岗：最早 2027-07-01 入职", "2027", false), ("- 2027-07-05 入职", "2027", false), ("预计到达 2027-07-02(暂定)", "2027", false), ("表格里填的是 2027-07-01 到岗", "2027", false),
                          ("2027-09-30 修了", "2027", false), ("上次改这份说明是 1月5日，改了第三段和标题", "1月5日", false), ("- **组会**：1 月 5 日 → **1 月 8 日**", "1 月 5", false), ("- **组会**：1 月 5 日 → **1 月 8 日**", "1 月 8", true), ("1月8日 东京 → 台北", "1月8日", true)] as [(String, String, Bool)] { check(todo(l, day) == yes, "a thing to do in a file: \(l)", "") }
    func inFile(_ name: String, _ text: String) -> [String] {
        let f = DateFinder(), ref = Date(), d = SourceDoc(key: name, kind: .file, title: name, date: ref, text: text, link: name)
        return f.localCandidates(d, f.snippets(in: text, reference: ref, now: ref, requireKeyword: true).items).map { $0.title + ($0.allDay ? "" : " …") }
    }
    let days = DateFormatter(); days.dateFormat = "yyyy 年 M 月 d 日"
    let first = days.string(from: Date().addingTimeInterval(20 * 86400)), second = days.string(from: Date().addingTimeInterval(21 * 86400))
    check(inFile("改动.md", "- **作品の提出日**：\(first) → **\(second)**。会务组通知写的提出日是 \(second)17 时。").map { $0.hasPrefix("会务组通知写的提出日是") && $0.hasSuffix(" …") } == [true], "a note about a changed date: the new one, once", inFile("改动.md", "- **作品の提出日**：\(first) → **\(second)**。会务组通知写的提出日是 \(second)17 时。"))
    check(inFile("2 题目申请.docx", "論 文 題 目 届\n\n   \(first)\n\n学科長 殿\n題目を届け出いたします").isEmpty, "a date filled in on a form", inFile("2 题目申请.docx", "論 文 題 目 届\n\n   \(first)\n\n学科長 殿\n題目を届け出いたします"))
    // 几份笔记反复提到同一天，只留一条说得清的；同一天的两份材料要交，是两件事
    func note(_ t: String, _ day: Int, _ file: String) -> Candidate {
        let s = Calendar.current.startOfDay(for: Date()).addingTimeInterval(Double(day) * 86400)
        return Candidate(title: t, start: s, end: s, allDay: true, kind: .file, sourceKey: file, sourceTitle: file, sourceLink: file, snippet: "", lowConfidence: true)
    }
    var list: [Candidate] = []
    _ = Cleanup.merge([note("和组长说好的那一天", 30, "a.md"), note("论文答辩", 30, "b.md"), note("要带的东西", 30, "c.md"), note("提交成绩单", 50, "a.md"), note("报告提交", 50, "b.md"), note("截止", 60, "a.md"), note("截止：論文概要の提出", 60, "c.pdf")], into: &list)
    check(list.map(\.title) == ["论文答辩", "提交成绩单", "报告提交", "截止：論文概要の提出"], "notes about the same day", list.map(\.title))
    func at(_ t: String, _ hour: Double, _ file: String) -> Candidate { var c = note(t, 70, file); c.start += hour * 3600; c.end = c.start + 3600; c.allDay = false; return c }
    list = []
    _ = Cleanup.merge([note("論文提出日", 70, "e.pdf"), at("通知里写着要在这一天的下午五点以前送到窗口", 17, "a.md"), at("截止：論文提出日", 17, "b.pdf"), at("通知里要求：一页、带照片、写上编号的那一份", 12, "a.md"), at("截止：論文概要の提出", 12, "b.pdf"), at("第3回 講義", 14, "c.pdf"), at("第4回 講義", 16, "c.pdf"), at("第3回 講義 A101", 9, "d.pdf")], into: &list)
    check(list.map(\.title) == ["截止：論文提出日", "截止：論文概要の提出", "第3回 講義", "第4回 講義", "第3回 講義 A101"], "files that mention the same moment", list.map(\.title))
    check(title("1月8日聚会👨‍👩‍👧一起去", "1月8日", 3) == "聚会👨‍👩‍👧", "title emoji", title("1月8日聚会👨‍👩‍👧一起去", "1月8日", 3) ?? "nil")
    check(Cleanup.title(line: "短", date: NSRange(location: 9, length: 2)) == nil, "title out of range", "")

    let same: [(String, String, Bool)] = [
        ("组会", "周三组会（A201）", true),
        ("毕业论文提交截止", "提交毕业论文的截止时间", true),
        ("**提出期限** 1月15日 17時", "提出期限：2027年1月15日", true),
        ("Project review meeting", "Review meeting for the project", true),
        ("组会", "牙医复诊", false),
        ("第3回 講義 A101", "第4回 講義 A101", false),
        ("游泳课", "房租缴费", false),
        ("1月7日", "组会", false),
    ]
    for c in same { check(Cleanup.sameThing(c.0, c.1) == c.2 && Cleanup.sameThing(c.1, c.0) == c.2, "sameThing \(c.0) / \(c.1)", "") }
}
