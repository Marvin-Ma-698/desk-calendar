import Core
import Foundation

/// 回信里引用的旧邮件、入职日期、群发的招募和到期的积分。写法是真实见过的，内容是编的
func quoteTests() {
    let me = ["wang@example.com"], tokyo = TimeZone(identifier: "Asia/Tokyo")!
    func latest(_ s: String, _ t: String) -> String { Quotes.latest(t, subject: s, mine: me).trimmingCharacters(in: .whitespacesAndNewlines) }
    let hr = "\"Lee, Ann\" <ann.lee@Samplefoods.com>", offer = "RE: Samplefoods Offer Letter - Wang"
    let first = "Hi Wang,\nThanks for accepting the offer. Would it be possible for you to start on 7 June 2027 instead?\nPlease let me know.\nAnn Lee"
    let mine = "Hi Ann,\nThank you for the update. I look forward to joining Samplefoods on 14 June\n2027.\nBest regards,\nWang"
    func outlook(_ from: String, _ to: String, _ body: String) -> String { "\n________________________________\nFrom: \(from)\nSent: Tuesday, 15 December 2026 10:55 am\nTo: \(to)\nCc: Someone Else <x@samplefoods.com>\nSubject: \(offer)\n\n\(body)" }

    // 只留这封信自己写的
    check(latest(offer, "What is your T-shirt size?\nAnn" + outlook(hr, "Wang <wang@example.com>", first)) == "What is your T-shirt size?\nAnn", "quotes: what others wrote before is left out", latest(offer, "What is your T-shirt size?\nAnn" + outlook(hr, "Wang <wang@example.com>", first)))
    let size = "What is your T-shirt size?\nAnn" + outlook("Wang <wang@example.com>", hr, mine + outlook(hr, "Wang <wang@example.com>", first)), kept = latest(offer, size)
    check(kept.contains("T-shirt size") && kept.contains("14 June") && !kept.contains("7 June") && !kept.contains("Sent:"), "quotes: my own last answer stays, nothing below it", kept)
    let zh = "好的，收到。\n\n发件人: 王某 <wang@example.com><mailto:wang@example.com>\n日期: 星期五, 2026年12月11日 17:42\n收件人: 李某 <li@example.org>\n主题: 答复: 讨论\n\n1月5日下午3点见。\n\n发件人: 李某 <li@example.org>\n日期: 星期四, 2026年12月10日 09:00\n收件人: 王某 <wang@example.com>\n主题: 讨论\n\n1月4日可以吗？"
    check(latest("答复: 讨论", zh).contains("1月5日下午3点见") && !latest("答复: 讨论", zh).contains("1月4日"), "quotes: Chinese Outlook", latest("答复: 讨论", zh))
    let qq = "改到1月8日。\n\n------------------ 原始邮件 ------------------\n发件人: \"王某\" <wang@example.com>;\n发送时间: 2026年12月10日(星期四) 晚上9:00\n收件人: \"李某\"<li@example.org>;\n主题: 讨论\n\n1月7日可以吗？"
    check(latest("回复：讨论", qq).hasPrefix("改到1月8日") && latest("回复：讨论", qq).contains("1月7日可以吗"), "quotes: QQ mail, my question stays below the answer", latest("回复：讨论", qq))
    let gm = "On Mon, Dec 14, 2026 at 5:05 PM Wang\n<wang@example.com> wrote:\n\n> Shall we meet on Jan 5 at 15:00?\n\nYes.\n\n> On Dec 13, 2026, Li <li@example.org> wrote:\n>> How about Jan 4?\n"
    check(latest("Re: meeting", gm).contains("Jan 5 at 15:00?") && latest("Re: meeting", gm).contains("Yes.") && !latest("Re: meeting", gm).contains("Jan 4"), "quotes: answers between the lines", latest("Re: meeting", gm))
    let ja = "承知しました。\n\n2026年12月14日(月) 17:05 李 <li@example.org>:\n> 1月5日はいかがですか。\n"
    check(latest("Re: 打ち合わせ", ja) == "承知しました。", "quotes: Japanese Gmail", latest("Re: 打ち合わせ", ja))
    // 不该去掉的
    check(latest("Fwd: 讨论", zh) == zh && latest("転送: 讨论", zh) == zh, "quotes: a forwarded mail stays whole")
    let relay = "以下のとおり案内がありましたので、お知らせします。\n" + outlook("財団 <info@example.org>", "教務係 <kyomu@example.ac.jp>", "申請書を1月25日までに提出してください。")
    check(latest("奨学生の募集について", relay) == relay.trimmingCharacters(in: .whitespacesAndNewlines), "quotes: an office passing on a notice", latest("奨学生の募集について", relay))
    let added = "Adding Wang to this thread." + outlook("Li <li@example.org>", "Ann <ann@example.org>", "We meet on 5 January at 15:00.")
    check(latest("Re: meeting", added).contains("5 January"), "quotes: written before I was in the thread", latest("Re: meeting", added))
    check(latest("Re: x", outlook(hr, "Wang <wang@example.com>", first)).contains("7 June"), "quotes: nothing written above: keep it", latest("Re: x", outlook(hr, "Wang <wang@example.com>", first)))
    let ticket = "Your trip\nFrom: Tokyo\nTo: Taipei\nDate: 9 January 2027\nFlight XX101"
    check(latest("Re: Your trip", ticket) == ticket && latest("Re: x", "明天见") == "明天见", "quotes: a ticket is not a mail header", latest("Re: Your trip", ticket))

    // 入职
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = tokyo; f.dateFormat = "MM-dd HH:mm"
    func doc(_ title: String, _ text: String, _ from: String, _ date: Date = now, bulk: Bool = false, offset: Int = 32400) -> SourceDoc { SourceDoc(key: title + "\(date)", kind: .mail, title: title, date: date, text: title + "\n" + Quotes.latest(text, subject: title, mine: me), link: "", from: from, bulk: bulk, offset: offset) }
    func found(_ d: SourceDoc, _ r: Reading?) -> [Candidate] { Composer.candidates(d, r, finder.moments(in: d.text, reference: d.date, now: now), home: tokyo, now: now) }
    func show(_ c: [Candidate]) -> [String] { c.map { "\($0.sure == true ? "+" : "?")\($0.title) \(f.string(from: $0.start).prefix($0.allDay ? 5 : 11))\($0.allDay ? " 全天" : "")" } }
    let wrong = Reading(.announcement, [Finding(.meeting, "Samplefoods Offer Letter", "2027-06-14")])
    check(show(found(doc(offer, size, hr), wrong)) == ["+入职：Samplefoods 06-14 全天"], "first day at work: from my own answer", show(found(doc(offer, size, hr), wrong)))
    let ask = doc(offer, first, hr, now.addingTimeInterval(-9 * 86400)), better = doc(offer, "Would be great if you could start on 14 June 2027 instead.\nAnn" + outlook(hr, "Wang <wang@example.com>", first), hr, now.addingTimeInterval(-8 * 86400))
    check(show(found(ask, wrong)) == ["?入职：Samplefoods 06-07 全天"] && show(found(better, nil)) == ["?入职：Samplefoods 06-14 全天"], "first day at work: only a proposal", show(found(ask, wrong)) + show(found(better, nil)))
    for order in [[ask, better, doc(offer, size, hr)], [doc(offer, size, hr), better, ask], [better, doc(offer, size, hr), ask]] {
        var l: [Candidate] = []; for m in order { _ = Cleanup.merge(found(m, wrong), read: [m.key], into: &l) }
        check(show(l) == ["+入职：Samplefoods 06-14 全天"], "first day at work: the last mail counts, in any order", show(l))
    }
    // 商量日子的那封信里还提到别的日子：定下来以后不再问；信里说定的事照样留着
    func line(_ t: String, _ at: Double, _ key: String, _ ago: Double, _ hint: String?) -> Candidate {
        let s = now.addingTimeInterval(at * 86400); var c = Candidate(title: t, start: s, end: s, allDay: true, notes: "", kind: .mail, sourceKey: key, sourceTitle: "Offer", sourceLink: "", snippet: "", lowConfidence: true)
        c.sure = hint == nil; c.hint = hint; c.mail = MailText(from: hr, date: now.addingTimeInterval(-ago * 86400), text: "x"); return c
    }
    let why = found(ask, wrong)[0].hint, b = [line("入职：Samplefoods", 100, "B", 8, why), line("开会：Offer Letter", 110, "B", 8, why), line("体检：示例医院", 60, "B", 8, nil)], c = [line("入职：Samplefoods", 100, "C", 0, nil)]
    for (n, steps) in [("one by one", [b, c]), ("newest first", [c, b]), ("all at once", [b + c]), ("all at once, newest first", [c + b])] {
        var l: [Candidate] = []; for s in steps { _ = Cleanup.merge(s, read: Set(s.map(\.sourceKey)), into: &l) }
        check(l.map(\.title).sorted() == ["体检：示例医院", "入职：Samplefoods"] && l.allSatisfy { $0.sure == true }, "first day at work is settled: other days are no longer asked, \(n)", l.map { ($0.title, $0.sure as Any) })
    }
    var still: [Candidate] = []; _ = Cleanup.merge(b, into: &still); check(still.count == 3, "first day at work is not settled: every day is asked", still.map(\.title))
    var l = found(ask, wrong); l[0].status = .accepted
    _ = Cleanup.merge(found(doc(offer, size, hr), wrong), into: &l)
    check(l.count == 2 && l[1].sure == false && l[1].hint?.contains("不一样") == true, "first day at work: another day is already in the calendar", show(l))
    for (title, text, from, want) in [
        ("录用通知", "恭喜您被录用！\n入职时间：2027年4月6日 9:30\n报到地点：3楼前台", "示例科技 人力资源部 <hr@example.com>", ["?入职：示例科技 04-06 10:30"]),
        ("内定のご連絡", "内定おめでとうございます。\n入社日：2027年4月1日（木）", "株式会社サンプル 採用担当 <saiyo@example.jp>", ["+入职：株式会社サンプル 04-01 全天"]),
        ("【新卒採用】エントリー受付中", "2027年4月1日入社の新卒採用を開始しました。", "株式会社サンプル <info@example.jp>", []),
        ("Onboarding", "Welcome! The onboarding training starts on 13 April 2027.", hr, []),
    ] as [(String, String, String, [String])] { let r = show(found(doc(title, text, from, offset: title == "录用通知" ? 28800 : 32400), Reading(.personal, []))).filter { !$0.hasPrefix("?截止") }; check(r == want, "first day at work: " + title, r) }

    // 群发的招募，去不去随你；奖学金和课不是
    let office = "大学からのお知らせ <info@example.ac.jp>", program = "【1/13（水）正午締切】示例市海外派遣プログラム 参加者募集のご案内", call = "学生の皆さん\n参加を希望する学生を募集します。\n・ 募集人数：最大2名\n・ 応募締切：2027年1月13日（水）正午（厳守）\n・ 応募方法：申込フォームから"
    for e in [[], [Finding(.deadline, "海外派遣プログラム", "2027-01-13 12:00")]] { check(found(doc(program, call, office), Reading(.announcement, e)).isEmpty, "optional: a programme looking for people", show(found(doc(program, call, office), Reading(.announcement, e)))) }
    let grant = doc("(大学院生対象）【奨学金】示例育英財団2027年度奨学生の募集について", "大学院生各位\n応募締切：2027年1月26日（火）正午\n応募する人は、教務係へ申込書を提出してください。", "kyomu <kyomu@adm.example.ac.jp>")
    for e in [[], [Finding(.deadline, "(大学院生対象）【奨学金】示例育英財団2027年度奨学生の募集", "2027-01-26 12:00")]] { check(show(found(grant, Reading(.announcement, e))) == ["+截止：示例育英財団2027年度奨学生の募集 01-26 12:00"], "a scholarship: with the hour, without the brackets", show(found(grant, Reading(.announcement, e)))) }
    let open = doc("公開講座「やさしい天気図の読み方」について", "示例大学の皆さん\n「やさしい天気図の読み方」を開講します。\nこの第1回（2027年2月20日（土））には、見本教授が講義を行います。\n参加は無料です。関心のある方は、お申込みはこちら。", office)
    check(found(open, Reading(.announcement, [Finding(.talk, "やさしい天気図の読み方", "2027-02-20")])).isEmpty, "optional: a course anyone can join", show(found(open, Reading(.announcement, [Finding(.talk, "やさしい天気図の読み方", "2027-02-20")]))))
    let class1 = doc("都市環境特論の教室変更", "履修者各位\n2027年1月12日（火）13:00の講義は、教室をB棟101に変更します。オンラインでの参加も可能です。", office)
    check(show(found(class1, Reading(.announcement, [Finding(.talk, "都市環境特論", "2027-01-12 13:00")]))) == ["+上课：都市環境特論 01-12 13:00"], "a class for those who take it", show(found(class1, Reading(.announcement, [Finding(.talk, "都市環境特論", "2027-01-12 13:00")]))))
    // 旧规则已经自动加入的：现在看得出不该加
    func old(_ m: SourceDoc, _ title: String, _ day: String) -> Candidate { var c = Candidate(title: title, start: d(day + " 00:00"), end: d(day + " 00:00"), allDay: true, kind: .mail, sourceKey: "k", sourceTitle: m.title, sourceLink: "", snippet: "", lowConfidence: true); c.mail = MailText(m); return c }
    check(Composer.isOptional(old(doc(program, call, office), "截止：海外派遣", "2027-01-13")) && Composer.isOptional(old(open, "上课：やさしい天気図の読み方", "2027-02-20")), "added before by mistake: a programme, an open course")
    check(!Composer.isOptional(old(grant, "截止：奨学生", "2027-01-26")) && !Composer.isOptional(old(class1, "上课：都市環境特論", "2027-01-12")) && !Composer.isOptional(old(open, "上课：やさしい天気図の読み方", "2027-02-21")), "added before and right: a scholarship, a class")

    // 积分到期、群发招聘、别人的休假
    let points = "いつもご利用ありがとうございます。\n総保有ポイント： 1,000 ポイント\n有効期限： 2027年01月20日\n配信停止はこちら", brand = "示例ブランド <news@example.com>"
    for m in [Reading.Mail.notice, .announcement] { check(found(doc("会員情報のお知らせ", points, brand), Reading(m, [Finding(.deadline, "有効期限", "2027-01-20")])).isEmpty && found(doc("会員情報のお知らせ", points, brand), Reading(m, [])).isEmpty, "points that expire are nothing to do", show(found(doc("会員情報のお知らせ", points, brand), Reading(m, [Finding(.deadline, "有効期限", "2027-01-20")])))) }
    for (t, b, ad) in [("ポイントの有効期限のお知らせ", "有効期限：2027年1月20日", true), ("【300ポイント】アプリに登録するともらえる", "メルマガの解除はこちら", true), ("三个方向任你选｜示例公司2027校招开始了", "不想再收到，请点 退订\n简历投递截止：2026年12月30日24:00\n笔试 → 面试", true),
                        ("🔔【締切間近】今週の奨学金ニュース", String(repeating: "財団 1月7日まで 詳細を見る\n", count: 400) + "このメールの配信停止", true), ("示例公司2027校招笔试通知", "请于1月6日 14:00 参加在线笔试。退订", false), ("奨学生の募集について", "1月25日までに提出してください。", false), ("論文のポイント（1月28日期限）", "A4で1枚にまとめて提出してください。", false)] {
        check(Cleanup.isAd(subject: t, from: "", text: b, bulk: false) == ad, "advertising: " + t)
    }
    let away = doc("Re: data", "Please find the data attached.\nUpcoming OoO: 4 January 2027 - 8 January 2027", "Li <li@example.org>")
    check(found(away, Reading(.personal, [Finding(.other, "Upcoming OoO", "2027-01-04", "2027-01-08")])).isEmpty, "somebody else's holiday", show(found(away, Reading(.personal, [Finding(.other, "Upcoming OoO", "2027-01-04", "2027-01-08")]))))
    let trial = doc("Your position", "The Clinical Data Analyst role: let's talk on 5 January 2027 at 15:00.", "Ann <ann@example.org>")
    check(!show(found(trial, Reading(.personal, [Finding(.appointment, "Clinical Data Analyst role", "2027-01-05 15:00")]))).joined().contains("看医生"), "clinical data is not a clinic", show(found(trial, Reading(.personal, [Finding(.appointment, "Clinical Data Analyst role", "2027-01-05 15:00")]))))
    // 看原文时，引用的旧邮件也在
    var full = doc(offer, size, hr); full.whole = size
    check(MailText(full).text.contains("7 June"), "the whole mail can still be read")
}
