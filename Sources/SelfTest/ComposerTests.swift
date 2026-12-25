import Core
import Foundation

/// 把读到的内容变成日程的规则。不用大模型，所以每次结果都一样
func composerTests() {
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!, f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tokyo; f.dateFormat = "MM-dd HH:mm"
    func doc(_ s: Sample) -> SourceDoc { SourceDoc(key: s.name, kind: .mail, title: s.subject, date: d(s.date), text: s.subject + "\n" + s.text, link: "", from: s.from, offset: s.offset) }
    func moments(_ x: SourceDoc) -> [DateFinder.Moment] { finder.moments(in: x.text, reference: x.date, now: now) }
    func show(_ c: [Candidate]) -> [String] { c.map { "\($0.sure == true ? "+" : "?")\($0.title) \(f.string(from: $0.start))–\(f.string(from: $0.end))\($0.allDay ? " 全天" : "")" } }
    func run(_ x: SourceDoc, _ r: Reading?) -> [String] { show(Composer.candidates(x, r, moments(x), home: tokyo, now: now)) }

    // 机票：不用大模型也认得出，名字、时区、往返、转机、第二天到
    let tickets: [(String, [String])] = [
        ("机票往返", ["+坐飞机去台北 01-09 09:40–01-09 13:30", "+坐飞机回东京 01-12 15:00–01-12 19:10"]),
        ("机票中转", ["+坐飞机去台北转机 03-13 13:45–03-13 17:50", "+坐飞机去新加坡 03-13 19:20–03-13 23:55"]),
        ("日文机票", ["+坐飞机去台北 01-15 10:05–01-15 14:10", "+坐飞机回东京 01-20 15:10–01-20 18:15"]),
        ("英文机票", ["+坐飞机去台北 01-12 08:05–01-12 12:10"]),
        ("夜间航班", ["+坐飞机去新加坡 01-26 23:50–01-27 07:30", "+坐飞机回东京 01-30 03:20–01-30 09:50"]),
        ("机票改时间", ["?坐飞机去台北 01-09 10:20–01-09 14:10"]), ("已退票", []), ("高铁票", []), ("新干线", []), ("促销", []), ("快递", []), ("英文酒店", []),
    ]
    for (n, want) in tickets { let r = run(doc(Sample.all.first { $0.name == n }!), nil); check(r == want, "ticket: " + n, r) }
    // 大模型说是广告，又没有订好的字样
    let sale = SourceDoc(key: "s", kind: .mail, title: "低价提醒", date: now, text: "低价提醒\n2027年1月16日 示例航空 XX101\n东京成田 09:40 - 台北桃园 12:30 299元起", link: "")
    check(run(sale, Reading(.advertisement, [])).isEmpty, "fare alert: nothing", run(sale, Reading(.advertisement, [])))
    check(run(sale, nil) == ["?坐飞机去台北 01-16 09:40–01-16 13:30"], "ticket without booking words is not certain", run(sale, nil))
    // 网页邮件转成文字之后，时间和机场常常各占一行
    let rows = [("机场在时间下面", "2027年1月9日 您已成功预订\n09:40\nNRT 成田国际机场 T2\nXX101\n12:30\nTPE 桃园国际机场 T1\n2027年1月12日\n14:00\nTFU 天府国际机场 T2\nXX202\n19:10\nNRT 成田国际机场 T1"),
                ("机场在时间上面", "2027年1月9日 您已成功预订\nNRT 成田国际机场 T2\n09:40\nXX101\nTPE 桃园国际机场 T1\n12:30\n2027年1月12日\nTFU 天府国际机场 T2\n14:00\nXX202\nNRT 成田国际机场 T1\n19:10"),
                ("航线写在上面", "您已成功预订\nXX101 东京-台北 2027年1月9日\n起飞 09:40\n到达 12:30\nXX202 成都-东京 2027年1月12日\n起飞 14:00\n到达 19:10"),
                ("出发到达分开写", "您已成功预订 XX101\n出发：东京成田机场 2027年1月9日 09:40\n到达：台北桃园机场 2027年1月9日 12:30\nXX202\n出发：成都天府机场 2027年1月12日 14:00\n到达：东京成田机场 2027年1月12日 19:10"),
                ("一行一段", "您已成功预订\nXX101 1月9日 09:40-12:30 东京成田T2-台北桃园T1\nXX202 1月12日 14:00-19:10 成都天府T2-东京成田T1")]
    for (n, t, want) in [("英文，没有航班号", "Your e-ticket\nFlight details\nDeparture: Friday, January 8, 2027, 10:50 PM (Japan time)\nFrom: Narita International Airport, Terminal 1\nTo: Taipei Taoyuan International Airport, Terminal 2\nArrival: Saturday, January 9, 2027, 1:50 AM (Taipei time)", ["+坐飞机去台北 01-08 22:50–01-09 02:50"]),
                         ("片假名", "ご予約内容\n2027年2月6日(土) XX731便 成田国際空港 10:30発 → ソウル(仁川) 13:05着", ["+坐飞机去首尔 02-06 10:30–02-06 13:05"]),
                         ("时间有变动", "您预订的航班时刻已调整\n航班号：XX 4310\n航班日期：2027年1月22日\n原起飞时间：08:45（台北时间）\n新起飞时间：10:15（台北时间）\n到达时间：14:30（日本时间，原为 13:00）\n出发机场：台北桃园国际机场 T2\n到达机场：东京成田国际机场 T1", ["?坐飞机去东京 01-22 11:15–01-22 14:30"]),
                         ("高铁票很像机票", "购票成功\n车次：G1234\n乘车日期：2027年1月15日\n发站：北京南站\n到站：济南西站\n开车时间：08:12\n到达时间：09:31", [])] as [(String, String, [String])] { let r = run(SourceDoc(key: n, kind: .mail, title: "行程", date: now, text: "行程\n" + t, link: ""), nil); check(r == want, "ticket: " + n, r) }
    for (n, t) in rows { let r = run(SourceDoc(key: n, kind: .mail, title: "行程", date: now, text: "行程\n" + t, link: ""), nil); check(r == tickets[0].1, "ticket layout: " + n, r) }
    let c0 = Composer.candidates(doc(Sample.all.first { $0.name == "机票往返" }!), nil, moments(doc(Sample.all.first { $0.name == "机票往返" }!)), home: tokyo, now: now)[0]
    check(c0.location == "东京成田机场 T2" && c0.notes == "XX101  09:40 东京成田机场 T2 → 12:30 台北桃园机场 T1（都是当地时间）" && !c0.notes.contains("ABCDEF") && c0.zone == "Asia/Tokyo", "ticket: place and notes, no booking reference", c0.notes)
    check(c0.mail?.text.contains("示例航空") == true && c0.mail?.text.hasPrefix("机票订单确认") == false, "mail text is kept without the subject", c0.mail?.text.prefix(30) ?? "")
    check(Airport.of(city: "东京（羽田）")?.code == "HND" && Airport.of(city: "北京大兴")?.code == "PKX" && Trips.simplified("東京(羽田)→大阪(関西)・成都") == "东京(羽田)→大阪(关西)・成都", "city names", Trips.simplified("東京(羽田)→大阪(関西)・成都"))

    // 其他邮件：大模型的结果是写死的，看核对和取名
    func mail(_ title: String, _ text: String, _ kind: Reading.Mail, _ e: [Finding], offset: Int = 32400, from: String = "") -> [String] {
        run(SourceDoc(key: "k", kind: .mail, title: title, date: now, text: title + "\n" + text, link: "", from: from, offset: offset), Reading(kind, e))
    }
    var r = mail("予約完了", "ホテル：札幌サンプルホテル\nチェックイン 2027年2月11日 15:00\nチェックアウト 2027年2月13日 11:00", .booking, [Finding(.hotel, "札幌サンプルホテル", "2027-02-11 15:00", "2027-02-13 11:00")])
    check(r == ["+住札幌サンプルホテル 02-11 00:00–02-13 00:00 全天"], "hotel: whole days", r)
    r = mail("予約完了", "チェックイン 2027年2月11日 15:00", .booking, [Finding(.hotel, "Hilton Tokyo", "2027-02-11 15:00")])
    check(r.first?.hasPrefix("?") == true && !r[0].contains("Hilton"), "a name that is not in the mail is not used", r)
    r = mail("ご予約の確認", "山田歯科医院\n1月8日（金）15:30", .booking, [Finding(.appointment, "山田歯科医院", "2027-01-08 15:30")])
    check(r == ["+看牙医：山田歯科医院 01-08 15:30–01-08 16:30"], "dentist", r)
    r = mail("面接のご案内", "日時：1月14日（木）13:00〜14:00 よろしくお願いいたします。", .announcement, [Finding(.interview, "面接", "2027-01-14 13:00", "2027-01-14 14:00")], from: "サンプル株式会社 採用 <hr@example.com>")
    check(r == ["+面试：サンプル株式会社 採用 01-14 13:00–01-14 14:00"], "interview: named after the sender", r)
    r = mail("讨论海报", "1月5日下午3点碰一下可以吗？", .personal, [Finding(.meeting, "讨论海报", "2027-01-05 15:00")])
    check(r.count == 1 && r[0].hasPrefix("?"), "a question is not an appointment", r)
    r = mail("日程調整のお願い", "ご都合のよい日時をお知らせください。\n1月12日（火）10:00\n1月13日（水）14:00", .personal, [Finding(.meeting, "日程調整", "2027-01-12 10:00")])
    check(r.first?.hasPrefix("?") == true, "choosing a date is not an appointment", r)
    r = mail("Zoom invitation", "Topic: Project sync\nTime: Jan 7, 2027 09:00 AM Beijing, Shanghai\nJoin https://us02web.zoom.us/j/81234567890?pwd=abc", .personal, [Finding(.meeting, "Project sync", "2027-01-07 09:00")], offset: 0)
    check(r == ["+Project sync 01-07 10:00–01-07 11:00"], "time zone written next to the time", r)
    r = mail("会议通知", "会议名称：季度例会\n时间：1月7日 北京时间14:00（日本时间15:00）", .personal, [Finding(.meeting, "季度例会", "2027-01-07 14:00")], offset: 28800)
    check(r == ["+季度例会 01-07 15:00–01-07 16:00"], "two time zones: the nearest one counts", r)
    r = mail("线上面试邀请", "示例科技\n1月6日下午2点", .personal, [Finding(.interview, "示例科技", "2027-01-06 14:00")], offset: 28800)
    check(r == ["?面试：示例科技 01-06 15:00–01-06 16:00"], "sender in another time zone: ask", r)
    r = mail("购票成功", "示例乐队演唱会 成都站\n2027年1月23日 19:30", .booking, [Finding(.show, "示例乐队演唱会 成都站", "2027-01-23 19:30")])
    check(r == ["+看演唱会：示例乐队演唱会 成都站 01-23 20:30–01-23 21:30"], "concert in Chengdu: local time there", r)
    r = mail("提出のお願い", "1月19日（火）17:00までに申請書を提出してください。", .personal, [Finding(.deadline, "申請書", "2027-01-19 17:00")])
    check(r == ["+截止：提出のお願い 01-19 17:00–01-19 17:30"] || r == ["+截止：申請書 01-19 17:00–01-19 17:30"], "deadline", r)
    r = mail("【重要】奨学生募集について", "【2027年1月25日（月）まで】に提出してください。\n採用は2027年4月1日です。", .announcement, [])
    check(r == ["?截止：奨学生募集 01-25 00:00–01-25 00:00 全天"], "announcement with a deadline the model missed", r)
    r = mail("予約キャンセルのお知らせ", "1月8日（金）15:30のご予約をキャンセルしました。", .booking, [Finding(.appointment, "ご予約", "2027-01-08 15:30")])
    check(r.isEmpty, "cancelled: nothing", r)
    r = mail("車票", "2027年1月12日10:20开，北京南-济南西，G1234次", .notice, [Finding(.train, "x", "2027-01-12 10:20", from: "北京南", to: "济南西", number: "G1234次列车")], offset: 28800)
    check(r.first?.dropFirst().hasPrefix("坐高铁去济南 01-12 11:20") == true, "train: city instead of station, time in China", r)
    r = mail("eチケット", "のぞみ12号 名古屋(10:00)→東京(11:39) 1月10日(日) ご予約内容", .booking, [Finding(.flight, "x", "2027-01-10 10:00", "2027-01-10 11:39", from: "名古屋", to: "東京", number: "12号")])
    check(r == ["+坐新干线去东京 01-10 10:00–01-10 11:39"], "shinkansen that the model called a flight", r)
    r = mail("今週のイベント", (5...11).map { "1月\($0)日 10:00 イベント\($0)のご案内" }.joined(separator: "\n"), .personal, (5...10).map { Finding(.meeting, "イベント\($0)", String(format: "2027-01-%02d 10:00", $0)) })
    check(r.count == 6 && r.allSatisfy { $0.hasPrefix("?") }, "a long list is news, not appointments", r)

    r = mail("荷物お届け予定", "お荷物のお届け予定です。\nお届け日時：12月26日（土）14時～16時\nご依頼主：成都 示例商店", .notice, [Finding(.delivery, "成都 示例商店", "2026-12-26 14:00", "2026-12-26 16:00")])
    check(r == ["?收快递：成都 示例商店 12-26 14:00–12-26 16:00"], "a parcel from Chengdu still comes in Japan time", r)
    r = mail("预约成功", "成都料理 示例小馆\n1月9日 19:00 已为您订位", .booking, [Finding(.meal, "成都料理 示例小馆", "2027-01-09 19:00")])
    check(r == ["+吃饭：成都料理 示例小馆 01-09 19:00–01-09 20:00"], "Chengdu food is not in Chengdu", r)
    r = mail("ご予約の確認 1/16(土) 13:00", "お時間: 13:00 〜 14:30\nメニュー: カット\n店舗: 横浜市中区", .booking, [Finding(.appointment, "横浜市中区", "2027-01-16 13:00", "2027-01-16 14:30")], from: "ヘアサロン サンプル <s@example.com>")
    check(r == ["+剪头发：ヘアサロン サンプル 01-16 13:00–01-16 14:30"], "an address is not a name", r)
    r = mail("購入完了", "公演名: 春を待つ室内楽の夕べ\n公演日時: 2027年2月14日(日) 開演 18:00（開場 17:15）\n会場: 示例コンサートホール", .booking, [Finding(.show, "示例コンサートホール", "2027-02-14 17:15", "2027-02-14 18:00")])
    check(r == ["+看演出：春を待つ室内楽の夕べ 02-14 18:00–02-14 19:00"], "starts when the concert starts, not when the doors open", r)
    r = mail("ご予約確定", "高速バス 乗車日: 2027年1月6日(水)\n乗車時刻: 22:30\n到着予定: 2027年1月7日(木) 06:40\n仙台駅東口 → 東京駅八重洲南口", .booking, [Finding(.train, "x", "2027-01-06 22:30", "2027-01-07 06:40", from: "仙台駅東口", to: "東京駅八重洲南口")])
    check(r == ["+坐大巴去东京 01-06 22:30–01-07 06:40"], "night bus", r)
    r = mail("会议邀请", "会议主题：期末汇报会（问卷分析）\n会议时间：2027年1月19日 20:00-21:00（北京时间）\n会议号：123 456 789", .announcement, [Finding(.meeting, "汇报", "2027-01-19 20:00", "2027-01-19 21:00")], offset: 28800)
    check(r == ["+期末汇报会（问卷分析） 01-19 21:00–01-19 22:00"], "an online meeting with a meeting number is an invitation", r)
    let call = "奨学生募集\n申請書を1月26日までに提出してください", reasons = Composer.candidates(SourceDoc(key: "k", kind: .mail, title: "奨学生募集", date: now, text: call, link: ""), Reading(.announcement, [Finding(.deadline, "奨学生募集", "2027-01-26")]), finder.moments(in: call, reference: now, now: now), home: tokyo, now: now)
    check(reasons.first?.hint == "发给很多人的通知" && c0.hint == nil, "says why it asks", reasons.first?.hint as Any)

    // 时刻
    func labels(_ s: String) -> [String] { finder.moments(in: s, reference: now, now: now).map(\.label) }
    check(labels("12月28日\n19:30 出发\n21:20 到达") == ["2026-12-28", "2026-12-28 19:30", "2026-12-28 21:20"], "times belong to the date above", labels("12月28日\n19:30 出发\n21:20 到达"))
    check(labels("明晚8点") == ["2026-12-25", "2026-12-25 20:00"] && labels("截止 12月31日 24:00") == ["2026-12-31", "2026-12-31 23:59"], "tomorrow evening, midnight", labels("明晚8点") + labels("截止 12月31日 24:00"))
    check(labels("12月28日 10:00 开会\n客服热线：400-000-0000（每日 09:00-21:00）\n営業時間 11:00〜20:00") == ["2026-12-28", "2026-12-28 10:00"], "opening hours are not events", labels("12月28日 10:00 开会\n客服热线：400-000-0000（每日 09:00-21:00）"))
    check(labels("3 PM on Dec 28") == ["2026-12-28 15:00", "2026-12-28"] && labels("12月20日 10:00").isEmpty, "time before the date; the past is left out", labels("3 PM on Dec 28"))

    // 太长的邮件：日期附近的留着
    let long = "开头 https://example.com/" + String(repeating: "a", count: 300) + "\n" + String(repeating: "无关的内容。\n", count: 900) + "面试时间：2027年1月6日 14:00\n" + String(repeating: "页脚。\n", count: 900)
    let x = LocalModel.excerpt(long, finder.moments(in: long, reference: now, now: now))
    check(x.count <= 2400 && x.contains("面试时间：2027年1月6日 14:00") && x.hasPrefix("开头") && !x.contains("aaaa"), "long mail: the part around the date is read", x.count)

    // 日历里有没有
    func e(_ t: String, _ s: String, _ n: String = "", all: Bool = false) -> Cleanup.Existing { .init(id: t, title: t, notes: n, start: d(s), end: d(s).addingTimeInterval(3600), allDay: all) }
    check(Cleanup.match(c0, in: [e("圣诞节", "2026-12-25 00:00", all: true)]) == .none, "calendar: not there")
    check(Cleanup.match(c0, in: [e("Flight to Taipei (XX 101)", "2027-01-09 09:40")]) == .same("Flight to Taipei (XX 101)"), "calendar: same flight in English")
    check(Cleanup.match(c0, in: [e("去台北", "2027-01-09 08:10", "XX101")]) == .moved("去台北"), "calendar: same flight at another time")
    check(Cleanup.match(c0, in: [e("和朋友吃饭", "2027-01-09 09:40")]) == .busy("和朋友吃饭"), "calendar: something else at that time")
    check(Cleanup.match(c0, in: [e("飞机出差", "2027-01-09 07:10")]) == .busy("飞机出差"), "calendar: a trip noted by hand at about that time")
    check(Cleanup.match(c0, in: [e("坐飞机去东京转机", "2027-01-09 05:10", "XX123  05:10 札幌 → 06:45 东京")]) == .none, "calendar: another flight on the same day")
    // 真实邮箱里见过的几种写法（内容是编的）
    func read(_ title: String, _ text: String, _ r: Reading) -> [String] { run(SourceDoc(key: title, kind: .mail, title: title, date: now, text: title + "\n" + text, link: ""), r) }
    var got = read("Your receipt from Example Store.", "App Store\n示例阅读 - 每天一本\n高级会员连续包月 (Monthly)\nRenews 15 Jan 2027\nTOTAL ¥12.00", Reading(.notice, [Finding(.hotel, "高级会员连续包月", "2027-01-15")]))
    check(got.isEmpty, "a renewal is not something to do", got)
    // 只列要去做的事
    for (name, title, text, r, n) in [
        ("a card bill", "【账单通知】12月账单已出", "应还款额 ¥3,210.55\n到期还款日：2027年1月5日", Reading(.notice, [Finding(.deadline, "12月账单", "2027-01-05")]), 0),
        ("tuition is paid by hand", "授業料の納付について", "授業料の納付期限は2027年1月29日（金）です。", Reading(.notice, [Finding(.deadline, "授業料の納付", "2027-01-29")]), 1),
        ("a password that runs out", "パスワード更新のお願い", "2027年1月15日までにパスワードを変更してください。", Reading(.notice, [Finding(.deadline, "パスワードを変更", "2027-01-15")]), 1),
        ("maintenance", "システムメンテナンス", "2027年1月9日 10:00〜12:00 は利用できません。", Reading(.notice, [Finding(.other, "システムメンテナンス", "2027-01-09 10:00")]), 0),
        ("an open seminar", "【セミナーのご案内】古地図研究会", "関心のある方はぜひお越しください。\n日時：2027年1月21日 16:00", Reading(.announcement, [Finding(.talk, "古地図研究会", "2027-01-21 16:00")]), 0),
        ("a talk everyone must attend", "安全講習会", "全員参加です。\n日時：2027年1月21日 16:00", Reading(.announcement, [Finding(.talk, "安全講習会", "2027-01-21 16:00")]), 1),
        ("a defence", "卒業論文発表会のお知らせ", "日時：2027年2月24日 10:00", Reading(.announcement, [Finding(.meeting, "卒業論文発表会", "2027-02-24 10:00")]), 1),
        ("a class", "講義日程の変更", "都市環境特論の講義は2027年1月12日 13:00に行います。", Reading(.announcement, [Finding(.talk, "都市環境特論", "2027-01-12 13:00")]), 1),
    ] as [(String, String, String, Reading, Int)] { check(read(title, text, r).count == n, "only things to do: " + name, read(title, text, r)) }
    got = read("【奨学金】示例育英財団 奨学生の募集について", "応募する人は、【2027年1月25日（月）まで】に教務係へ提出してください。", Reading(.announcement, [Finding(.meeting, "示例育英財団 奨学生", "2027-01-25")]))
    check(got == ["?截止：示例育英財団 奨学生 01-25 00:00–01-25 00:00 全天"], "a scholarship: a deadline, not a meeting", got)
    let two = "■地域交流 Meetup\n【日時】2027年2月15日（月）、2月17日（水）14:00〜16:30（13:40開場）\n【場所】示例会館2階"
    check(labels(two).prefix(6).sorted() == ["2027-02-15", "2027-02-15 14:00", "2027-02-15 16:30", "2027-02-17", "2027-02-17 14:00", "2027-02-17 16:30"], "one time for two dates", labels(two))
    got = read("地域交流 Meetup", two, Reading(.announcement, [Finding(.meeting, "地域交流 Meetup", "2027-02-15"), Finding(.meeting, "地域交流 Meetup", "2027-02-17")]))
    check(got.isEmpty, "an open event is not something to do", got)
    got = read("地域交流 Meetup", two, Reading(.booking, [Finding(.meeting, "地域交流 Meetup", "2027-02-15"), Finding(.meeting, "地域交流 Meetup", "2027-02-17")]))
    check(got == ["+开会：地域交流 Meetup 02-15 14:00–02-15 16:30", "+开会：地域交流 Meetup 02-17 14:00–02-17 16:30"], "signed up for it: two days, with the time", got)
    got = read("地域交流 Meetup", two, Reading(.booking, [Finding(.meeting, "地域交流 Meetup", "2027-02-15 14:00", "2027-02-17 16:30")]))
    check(got == ["+开会：地域交流 Meetup 02-15 14:00–02-15 16:30", "+开会：地域交流 Meetup 02-17 14:00–02-17 16:30"], "not one event across three days", got)
    check(labels("1月5日〜1月8日 10:00").contains("2027-01-05 10:00") == false, "a range is not a list", labels("1月5日〜1月8日 10:00"))
    for (t, b, ad) in [("服务协议更新", "1月21日起，您须阅读并接受更新后的协议。", true), ("抽選で1,000ポイントが当たる！冬の写真", "1/15(金)までに投稿した人の中から、抽選で100名に当たります。配信停止はこちら", true), ("建议: Watercolor Basics", "Starts Feb 2. Unsubscribe", true), ("抽選結果のお知らせ", "1月15日 18:00 開演", false)] {
        check(Cleanup.isAd(subject: t, from: "", text: b, bulk: false) == ad, "advertising: " + t)
    }
    // 文件：PDF 和 Word。写法是真实见过的，内容是编的
    check(labels("入职 2027-07-05。回执：12-16 09:30 已发") == ["2027-07-05"] && labels("集合 12/28 14:00") == ["2026-12-28", "2026-12-28 14:00"], "a short date keeps its own time", labels("入职 2027-07-05。回执：12-16 09:30 已发") + labels("集合 12/28 14:00"))
    check(labels("Volume 26 April 1, 2015").isEmpty && labels("26 April 2027") == ["2027-04-26"], "a volume number is not a day", labels("Volume 26 April 1, 2015"))
    check(labels("期限 2027 年 1 月 28 日（木）正午") == ["2027-01-28", "2027-01-28 12:00"] && labels("by noon on Jan 28").contains("2027-01-28 12:00"), "noon", labels("期限 2027 年 1 月 28 日（木）正午"))
    func file(_ name: String, _ text: String, _ r: Reading) -> [Candidate] {
        let x = SourceDoc(key: "file|/x/" + name, kind: .file, title: name, date: now, text: text, link: "/x/" + name), sn = finder.snippets(in: text, reference: now, now: now, requireKeyword: true).items
        return Composer.document(x, r, moments(x), finder.localCandidates(x, sn), home: tokyo, now: now)
    }
    let notice = "卒業論文発表会と論文提出日のお知らせ\n＜題目届の提出について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係\n＜発表会＞\n日 時 2027 年 2 月 24 日（水） 時間は後で知らせます\n概要提出期限 2027 年 1 月 29 日（金）正午 【厳守】\n＜論文提出日＞\n日 時 2027 年 3 月 8 日（月）17 時 【厳守】"
    var docs = file("通知.pdf", notice, Reading(.announcement, [Finding(.deadline, "題目届の提出", "2027-01-15 17:00"), Finding(.meeting, "卒業論文発表会", "2027-02-24"), Finding(.deadline, "概要提出期限", "2027-01-29 12:00"), Finding(.deadline, "論文提出日", "2027-03-08 17:00")]))
    check(show(docs).map { $0.components(separatedBy: "–")[0] } == ["+截止：題目届の提出 01-15 17:00", "+卒業論文発表会 02-24 00:00", "+截止：概要提出 01-29 12:00", "+截止：論文提出日 03-08 17:00"], "a notice from the school office", show(docs))
    check(docs.allSatisfy { $0.mail == nil && $0.hint == nil && $0.sourceTitle == "通知.pdf" && $0.lowConfidence } && docs[2].snippet.contains("正午"), "files: no mail text, shows the lines around the date", docs[2].snippet)
    docs = file("経歴書.docx", "到岗：最早 2027-07-01 入职（示例大学 2024–2027.06.30 毕业）\n硕士入学考试 85 分", Reading(.personal, [Finding(.meeting, "硕士入学考试", "2027-06-30"), Finding(.interview, "示例大学", "2027-07-01")]))
    check(docs.isEmpty, "a CV has no things to do", docs.map(\.title))
    docs = file("題目届（別紙1）.docx", "別紙1\n論 文 題 目 届\n\n 2027年 1月 14日\n\n学科長 殿", Reading(.personal, [Finding(.deadline, "論文題目届", "2027-01-14")]))
    check(docs.isEmpty, "a form with a date on it is not a deadline", docs.map(\.title))
    docs = file("booking.pdf", "ご予約ありがとうございます。予約確認書\n■宿泊施設：札幌示例ホテル\n■チェックイン：2027年2月11日（木） 15:00\n■チェックアウト：2027年2月13日（土）", Reading(.booking, [Finding(.hotel, "札幌示例ホテル", "2027-02-11 15:00", "2027-02-13")]))
    check(show(docs) == ["+住札幌示例ホテル 02-11 00:00–02-13 00:00 全天"], "a booking saved as a PDF", show(docs))
    docs = file("講義日程表_20261102.pdf", "第３回 2027 年 1 月 20 日（水）13:00 – 14:30 講義 B1-204\n第４回 2027 年 1 月 20 日（水）14:45 – 16:15 講演 同上\n講義タイトル：街の地形学", Reading(.announcement, [Finding(.talk, "街の地形学", "2027-01-20 13:00", "2027-01-20 14:30")]))
    check(show(docs).map { $0.components(separatedBy: "–")[0] } == ["+上课：街の地形学 第3回 01-20 13:00", "+上课：街の地形学 第4回 01-20 14:45"], "a course: every session, also the one the model left out", show(docs))
    // 大模型漏掉的，用上面的小标题起名
    docs = file("通知(学生用).pdf", "卒業論文発表会と論文提出日のお知らせ\n＜論文題目届（別紙１）の提出について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係\n＜論文概要の提出について＞\n概要提出期限 2027 年 1 月 29 日（金）正午\n＜論文提出日＞\n日 時 2027 年 3 月 8 日（月）17 時", Reading(.announcement, [Finding(.deadline, "論文提出日", "2027-03-08 17:00")]))
    check(show(docs).map { $0.components(separatedBy: "–")[0] }.sorted() == ["+截止：論文提出日 03-08 17:00", "+截止：論文概要の提出 01-29 12:00", "+截止：論文題目届の提出 01-15 17:00"], "what the model left out is named after the heading above it", show(docs))
    let four = "卒業論文発表会と論文提出日のお知らせ\n＜論文題目届（別紙１）の提出について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係\n＜論文概要の提出について＞\n概要提出期限 2027 年 1 月 29 日（金）正午\n＜発表会＞\n日 時 2027 年 2 月 24 日（水） 時間は後で知らせます\n2027 年 2 月 25 日（木）\n場 所 示例会館\n＜論文提出日＞\n日 時 2027 年 3 月 8 日（月）17 時"
    for (n, e) in [("two of four", [Finding(.deadline, "論文提出日", "2027-03-08 17:00"), Finding(.deadline, "概要の提出期限", "2027-01-29 12:00")]), ("none", [])] {
        docs = file("卒業論文発表会と提出日(通知用).pdf", four, Reading(.announcement, e))
        let l = show(docs).map { $0.hasSuffix("全天") ? $0 : $0.components(separatedBy: "–")[0] }
        check(l.count == 4 && l.contains("+卒業論文発表会 02-24 00:00–02-25 00:00 全天") && l.contains("+截止：論文題目届の提出 01-15 17:00") && l.contains("+截止：論文提出日 03-08 17:00") && l.contains { $0.hasPrefix("+截止：") && $0.hasSuffix("01-29 12:00") }, "a notice in four parts, the model found " + n, l)
    }
    // 大模型的归类会随当天的日期变：同一份通知，今天说是预约，明天说是会议。要交的一样都不能少
    for m in [Reading.Mail.announcement, .notice, .personal] {
        for k in [Finding.Kind.appointment, .meeting, .talk, .other] {
            docs = file("卒業論文発表会と提出日(通知用).pdf", four, Reading(m, [Finding(k, "論文提出日", "2027-03-08 17:00", "2027-03-08", place: "教務係"), Finding(.meeting, "論文概要", "2027-01-29 12:00")]))
            let l = show(docs).map { $0.hasSuffix("全天") ? $0 : $0.components(separatedBy: "–")[0] }
            check(Set(l) == ["+卒業論文発表会 02-24 00:00–02-25 00:00 全天", "+截止：論文題目届の提出 01-15 17:00", "+截止：論文提出日 03-08 17:00", "+截止：論文概要の提出 01-29 12:00"], "a notice in four parts, the model says \(m), \(k)", l)
        }
    }
    // 名字太短时用小标题，但小标题说的要是同一件事：“＜発表会＞”下面写的概要期限，不能叫“截止：発表会”
    for (n, t) in [("概要", "截止：概要"), ("概要の提出期限", "截止：概要の提出"), ("卒業論文概要", "截止：卒業論文概要")] {
        docs = file("通知.pdf", notice, Reading(.announcement, [Finding(.meeting, n, "2027-01-29 12:00")]))
        check(show(docs).contains { $0.hasPrefix("+" + t + " 01-29 12:00") } && docs.count == 4, "a deadline inside another section: " + n, show(docs))
    }
    // 同一个时刻要交两样
    docs = file("4_通知.pdf", "学生各位\n＜題目届の提出について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係\n＜発表形式の連絡について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係（フォーム）", Reading(.announcement, [Finding(.deadline, "題目届の提出", "2027-01-15 17:00"), Finding(.meeting, "発表形式の連絡について", "2027-01-15 17:00")]))
    check(show(docs).map { $0.components(separatedBy: "–")[0] } == ["+截止：題目届の提出、発表形式の連絡 01-15 17:00"], "two things due at the same moment", show(docs))
    docs = file("5_通知.pdf", "学生各位\n＜題目届の提出について＞\n提出期限 2027 年 1 月 15 日（金） 17 時\n提出先 教務係", Reading(.announcement, [Finding(.deadline, "題目届の提出", "2027-01-15 17:00"), Finding(.deadline, "題目届", "2027-01-15 17:00")]))
    check(show(docs).map { $0.components(separatedBy: "–")[0] } == ["+截止：題目届の提出 01-15 17:00"], "one thing named twice", show(docs))
    docs = file("電気料金のお知らせ.pdf", "電気料金のお知らせ\nご請求金額 5,000円\nお支払期限 2027年1月25日（月）", Reading(.notice, [Finding(.deadline, "電気料金", "2027-01-25")]))
    check(docs.isEmpty, "a bill is not something to do", show(docs))
    docs = file("学会参加のお知らせ.pdf", "学会参加のお知らせ\n参加費のお支払期限 2027年1月25日（月）", Reading(.announcement, []))
    check(docs.count == 1 && docs[0].sure != true, "a fee in a notice: asks", show(docs))
    docs = file("授業料納付のお知らせ.pdf", "授業料納付のお知らせ\n学生各位\n納付期限 2027年1月25日（月）\nお支払は口座振替でも可能です。", Reading(.notice, []))
    check(docs.count == 1 && docs[0].sure == true, "tuition has to be paid: adds it", show(docs))
    docs = file("都市環境特論（水と緑）_講義日程表_20261102.pdf", "開講についてお知らせいたします。\n第３回 2027 年 1 月 20 日（水）13:00 – 14:30 講義 B1-204\n第４回 2027 年 1 月 20 日（水）14:45 – 16:15 講演\n担当講師：見本大学 佐藤花子 准教授", Reading(.announcement, [Finding(.talk, "見本大学 佐藤花子 准教授", "2027-01-20 13:00", "2027-01-20 14:30")]))
    check(show(docs) == ["+上课：都市環境特論（水と緑） 第3回 01-20 13:00–01-20 14:30", "+上课：都市環境特論（水と緑） 第4回 01-20 14:45–01-20 16:15"], "a course named after its schedule, not after the teacher", show(docs))
    // 学校通知里的发表会写了两天
    docs = file("2_通知.pdf", "卒業論文発表会のお知らせ\n＜発表会＞\n日 時 2027 年 2 月 24 日（水） 時間は後で知らせます\n2027 年 2 月 25 日（木）\n場 所 示例会館", Reading(.announcement, [Finding(.meeting, "卒業論文発表会", "2027-02-24")]))
    check(show(docs) == ["+卒業論文発表会 02-24 00:00–02-25 00:00 全天"], "a presentation on two days", show(docs))
    docs = file("3_通知.pdf", "卒業論文発表会のお知らせ\n2027 年 2 月 24 日（水） 発表会\n2027 年 2 月 25 日（木） 会場の片付け", Reading(.announcement, [Finding(.meeting, "卒業論文発表会", "2027-02-24")]))
    check(show(docs).first == "+卒業論文発表会 02-24 00:00–02-24 00:00 全天", "the next day says something else: one day", show(docs))
    // 不像通知的文件（谁写的稿子、笔记）：不自动加入
    docs = file("スピーチ原稿.docx", "皆様、本日はお集まりいただきありがとうございます。\n論文は2027年1月28日までに提出します。", Reading(.announcement, [Finding(.deadline, "論文", "2027-01-28")]))
    check(docs.allSatisfy { $0.sure != true && $0.hint != nil }, "somebody's own text is never added by itself", show(docs))
    docs = file("時間割.pdf", "2027年度 授業日程表\n" + (4...17).map { "第\($0)回 2027年1月\($0 + 4)日 13:00 講義" }.joined(separator: "\n"), Reading(.announcement, (4...17).map { Finding(.talk, "講義", String(format: "2027-01-%02d 13:00", $0 + 4)) }))
    check(docs.count == 14 && docs.allSatisfy { $0.sure != true && $0.hint?.contains("很多条") == true }, "a file full of dates: asks", show(docs))
    // 学校发的通知：要交的、要上的课、必须去的，自动加入；自愿的、报名的先问
    let office = "教務係 <kyomu@example.ac.jp>"
    for (name, from, title, text, e, want) in [
        ("a scholarship", office, "奨学生募集について", "応募する人は、【2027年1月25日（月）まで】に申請書を提出してください。", Finding(.deadline, "奨学生募集", "2027-01-25"), "+截止：奨学生募集 01-25 00:00"),
        ("a scholarship, sent by a company", "Info <info@example.com>", "奨学生募集について", "応募する人は、【2027年1月25日（月）まで】に申請書を提出してください。", Finding(.deadline, "奨学生募集", "2027-01-25"), "?截止：奨学生募集 01-25 00:00"),
        ("a form to hand in", office, "論文題目届の提出について", "提出期限：2027年1月15日（金）17:00\n提出先：教務係", Finding(.deadline, "論文題目届の提出", "2027-01-15 17:00"), "+截止：論文題目届の提出 01-15 17:00"),
        ("a form, from a school in China", "研究生院 <yjs@example.edu.cn>", "关于提交开题报告的通知", "请各位同学于2027年1月15日17:00前提交开题报告。", Finding(.deadline, "提交开题报告", "2027-01-15 17:00"), "+截止：提交开题报告"),
        ("a notice from China, named without the wrapping", "研究生院 <yjs@example.edu.cn>", "关于提交开题报告的通知", "请于2027年1月15日17:00前将电子版提交至学院教务办公室邮箱。", Finding(.deadline, "开题报告", "2027-01-15 17:00"), "+截止：提交开题报告 01-15 18:00"),
        ("a presentation for students of the master's course", office, "卒業論文発表会について", "学部4年生の皆さん\n日時：2027年2月24日（水）10:00〜17:00", Finding(.talk, "卒業論文発表会", "2027-02-24 10:00", "2027-02-24 17:00"), "+卒業論文発表会 02-24 10:00"),
        ("a survey", "大学からのお知らせ <info@example.ac.jp>", "学生生活アンケートのお願い", "回答期限：2027年1月22日（金）", Finding(.deadline, "学生生活アンケート", "2027-01-22"), "?截止：学生生活アンケート"),
        ("signing up for something", office, "インターンシップ説明会", "申込締切：2027年1月15日（金）", Finding(.deadline, "インターンシップ説明会", "2027-01-15"), ""),
        ("a call for papers", office, "学会発表の演題募集のお知らせ", "演題の提出締切：2027年1月15日（金）", Finding(.deadline, "学会発表の演題募集", "2027-01-15"), "?截止：学会発表の演題募集"),
        ("a class", office, "講義日程のお知らせ", "都市環境特論の講義は2027年1月12日（火）13:00に行います。", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), "+上课：都市環境特論 01-12 13:00"),
        ("a class, sent by a company", "Info <info@example.com>", "講義日程のお知らせ", "都市環境特論の講義は2027年1月12日（火）13:00に行います。", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), "?上课：都市環境特論 01-12 13:00"),
        ("a class in another room", office, "集中講義の教室変更について", "1月12日（火）13:00からの「都市環境特論」は、教室をB棟101に変更します。", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), "+上课：都市環境特論 01-12 13:00"),
        ("a defence", office, "卒業論文発表会のお知らせ", "日時：2027年2月24日 10:00", Finding(.meeting, "卒業論文発表会", "2027-02-24 10:00"), "+卒業論文発表会 02-24 10:00"),
        ("somebody else's defence", office, "博士学位論文公聴会のお知らせ", "日時：2027年2月3日 10:00\n申請者：見本花子", Finding(.meeting, "博士学位論文公聴会", "2027-02-03 10:00"), "?博士学位論文公聴会 02-03 10:00"),
        ("no class on that day", office, "講義について", "2027年1月12日（火）13:00の都市環境特論の講義は休講とします。", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), ""),
        ("no class, said in the subject", office, "休講のお知らせ", "科目：都市環境特論の講義\n日時：2027年1月12日（火）13:00", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), ""),
        ("停课", "教务处 <jwc@example.edu.cn>", "停课通知", "2027年1月12日 13:00 的《建筑史》课程停课。", Finding(.talk, "建筑史", "2027-01-12 13:00"), ""),
        ("a talk that was called off", office, "安全講習会について", "全員参加です。\n2027年1月21日 16:00の安全講習会は中止します。", Finding(.talk, "安全講習会", "2027-01-21 16:00"), ""),
    ] as [(String, String, String, String, Finding, String)] {
        r = mail(title, text, .announcement, [e], from: from)
        check(want.isEmpty ? r.isEmpty : r.count == 1 && r[0].hasPrefix(want), "from a school: " + name, r)
    }
    // 大模型有时把学校的通知说成“系统消息”，结果要一样；真的是系统维护的不列
    for m in [Reading.Mail.notice, .announcement] {
        for (name, title, text, e, want) in [
            ("a defence", "卒業論文発表会のお知らせ", "日時：2027年2月24日 10:00", Finding(.meeting, "卒業論文発表会", "2027-02-24 10:00"), "+卒業論文発表会 02-24 10:00"),
            ("a class in another room", "集中講義の教室変更について", "1月12日（火）13:00からの「都市環境特論」は、教室をB棟101に変更します。", Finding(.talk, "都市環境特論", "2027-01-12 13:00"), "+上课：都市環境特論 01-12 13:00"),
            ("a class about systems", "情報システム論の教室変更について", "1月12日（火）13:00からの「情報システム論」の講義は、教室をB棟101に変更します。", Finding(.talk, "情報システム論", "2027-01-12 13:00"), "+上课：情報システム論 01-12 13:00"),
            ("upkeep", "授業支援システムのメンテナンスについて", "授業支援システムは2027年1月10日（日）9:00〜12:00に停止します。", Finding(.talk, "授業支援システムのメンテナンス", "2027-01-10 09:00", "2027-01-10 12:00"), ""),
        ] as [(String, String, String, Finding, String)] {
            r = mail(title, text, m, [e], from: office)
            check(want.isEmpty ? r.isEmpty : r.count == 1 && r[0].hasPrefix(want), "from a school, called \(m): " + name, r)
        }
    }
    r = mail("休講・補講のお知らせ", "1月12日（火）13:00の都市環境特論の講義は休講とし、補講を1月19日（火）13:00に行います。", .announcement, [Finding(.talk, "都市環境特論", "2027-01-12 13:00"), Finding(.talk, "都市環境特論", "2027-01-19 13:00")], from: office)
    check(r.count == 1 && r[0].hasPrefix("?上课：都市環境特論 01-19 13:00"), "from a school: the make-up class only, as a question", r)
    r = mail("学位申請のお知らせ", "題目届の提出期限：2027年1月15日（金）17:00\n概要の提出期限：2027年1月29日（金）12:00", .announcement, [Finding(.deadline, "題目届の提出", "2027-01-15 17:00"), Finding(.deadline, "概要の提出", "2027-01-29 12:00")], from: office)
    check(r.count == 2 && r.allSatisfy { $0.hasPrefix("+截止：") }, "from a school: two things to hand in", r)
    // 自动写进日历之前，和日历里已经有的比一比
    var hand = c0; hand.title = "截止：概要の提出"; hand.notes = ""
    check(Cleanup.match(hand, in: [e("组会", "2027-01-09 09:40")]) == .none, "calendar: a deadline during something else is still added")
    check(Cleanup.match(hand, in: [e("論文 提出", "2027-01-09 09:40")]) != .none, "calendar: noted by hand already", Cleanup.match(hand, in: [e("論文 提出", "2027-01-09 09:40")]))
    var st = ScanState(), one = hand; one.sure = true; one.kind = .file
    var asks = one; asks.id = "asks"; asks.sure = nil
    var gone = one; gone.id = "gone"; gone.start = now.addingTimeInterval(-60)
    var today = one; today.id = "today"; today.allDay = true; today.start = cal.startOfDay(for: now)
    var said = one; said.id = "said"; said.status = .dismissed
    st.candidates = [one, asks, gone, today, said]
    check(st.ready(now).map(\.id) == [one.id, "today"], "added by itself: certain, not over, not turned down", st.ready(now).map(\.id))
    var post = one; post.id = "mail"; post.kind = .mail
    st.candidates = [post] + (0..<31).map { var x = one; x.id = "\($0)"; return x }
    check(st.ready(now).map(\.id) == ["mail"], "dozens at once from files: something is wrong, ask", st.ready(now).count)
    // 日历邀请
    func ics(_ method: String, _ more: String = "") -> [ICSEvent] { ICS.parse("BEGIN:VCALENDAR\r\n\(method)BEGIN:VEVENT\r\nSUMMARY:项目会\r\nDTSTART:20261228T050000Z\r\nDTEND:20261228T060000Z\r\n\(more)END:VEVENT\r\nEND:VCALENDAR") }
    check(ics("METHOD:REQUEST\r\n").count == 1 && ics("").count == 1 && ics("METHOD:CANCEL\r\n").isEmpty && ics("METHOD:REPLY\r\n").isEmpty && ics("", "STATUS:CANCELLED\r\n").isEmpty, "invitations: not the cancelled ones or replies")
    check(ics("", "RRULE:FREQ=WEEKLY\r\n")[0].repeats && !ics("")[0].repeats, "invitations: a weekly one is marked")
    var fresh = c0; fresh.snippet = Candidate.invitation; fresh.mail = MailText(from: "", date: now, text: "")
    check(fresh.tooFresh(now.addingTimeInterval(600)) && !fresh.tooFresh(now.addingTimeInterval(3600)) && !c0.tooFresh(now), "invitations: wait for the mailbox to add them itself")

    // 换了时区，全天的还是那一天
    var h = Candidate(title: "住酒店", start: d("2027-02-11 00:00"), end: d("2027-02-13 00:00"), allDay: true, kind: .mail, sourceKey: "", sourceTitle: "", sourceLink: "", snippet: "", lowConfidence: true)
    h.zone = TimeZone.current.identifier; let was = h.start, la = TimeZone(identifier: "America/Los_Angeles")!; h.anchor(to: la)
    var lc = Calendar(identifier: .gregorian); lc.timeZone = la
    check(h.start != was && lc.dateComponents([.month, .day, .hour], from: h.start) == DateComponents(month: 2, day: 11, hour: 0) && h.zone == la.identifier, "whole days move with the time zone", h.start)
    // 旧版保存的列表没有这些新项目
    let old = "{\"id\":\"1\",\"title\":\"t\",\"start\":0,\"end\":0,\"allDay\":false,\"location\":\"\",\"notes\":\"\",\"kind\":\"mail\",\"sourceKey\":\"k\",\"sourceTitle\":\"s\",\"sourceLink\":\"\",\"snippet\":\"\",\"lowConfidence\":true,\"status\":\"accepted\"}"
    check((try? JSONDecoder().decode(Candidate.self, from: Data(old.utf8)))?.sure == nil && (try? JSONDecoder().decode(Candidate.self, from: Data(old.utf8))) != nil, "an old list can still be read")
}
