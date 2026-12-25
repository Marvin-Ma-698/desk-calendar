import Core
import Foundation

/// 编出来的邮件，各种常见的样子。want 是最后应该得到的日程；空的表示什么都不该有
struct Sample {
    /// 时间都是日本时间；全天的只写日期。title 开头对得上就行
    struct Want { var title: String, start: String, end: String?, sure: Bool }
    var name: String, subject: String, date = "2026-12-24 10:00", from = "", offset = 32400, text: String, want: [Want], maybe = false, file = false
    static func w(_ title: String, _ start: String, _ end: String? = nil, _ sure: Bool = true) -> Want { Want(title: title, start: start, end: end, sure: sure) }

    static let all: [Sample] = [
        Sample(name: "文件：论文提交通知", subject: "卒業論文発表会と提出日(通知用).pdf", offset: 0, text: "卒業論文発表会と論文提出日のお知らせ\n＜論文題目届（別紙１）の提出について＞\n提 出 期 限 2027 年 1 月 15 日（金） 17 時\n提出先 学務課教務係 （窓口）\n注 意 題目を変えたいときは、先に指導教員へ伝えてください。\n＜論文概要の提出について＞\n概要提出期限 2027 年 1 月 29 日（金）正午 【厳守】\n概 要 提 出 先 Web フォーム\n＜発表会＞\n日 時 2027 年 2 月 24 日（水） 時間は後で知らせます\n場 所 示例図書館 多目的室\n発表 順 学籍番号順\n＜論文提出日＞\n日 時 2027 年 3 月 8 日（月）17 時 【厳守】\n提出場所 学務課教務係 （窓口）\n2026 年 11 月 20 日\n示例工学科",
               want: [w("截止：", "2027-01-15 17:00"), w("截止：", "2027-01-29 12:00"), w("卒業論文発表会", "2027-02-24"), w("截止：", "2027-03-08 17:00")], file: true),
        Sample(name: "文件：讲课日程表", subject: "都市環境特論（水と緑）講義日程表_20261102.pdf", offset: 0, text: "「都市環境特論（水と緑）」の開講について\n今のところ決まっている日程は次のとおりです。\n第１回 2026 年 12 月 2 日（水）13:00 – 14:30 講義 B1-204 講義室\n第２回 2026 年 12 月 2 日（水）14:45 – 16:15 講演 同 上\n担当講師：示例大学 山田太郎 教授\n第３回 2027 年 1 月 20 日（水）13:00 – 14:30 講義 B1-204 講義室\n第４回 2027 年 1 月 20 日（水）14:45 – 16:15 講演 同 上\n担当講師：見本大学 佐藤花子 准教授\n講義タイトル：川と街の地形学",
               want: [w("上课：", "2027-01-20 13:00"), w("上课：", "2027-01-20 14:45")], file: true),
        Sample(name: "文件：简历", subject: "张三_简历.docx", offset: 0, text: "张三\n到岗：最早 2027-07-01 入职（示例大学 2024.09–2027.06.30 毕业）\n教育经历\n示例大学 建筑学院 硕士，入学考试 85 分\n项目经历\n项目一：雨水回收系统设计，参加学会报告两次",
               want: [], file: true),
        Sample(name: "文件：机票行程单", subject: "itinerary.pdf", offset: 0, text: "电子客票行程单 Itinerary\n订单已出票成功\n旅客 ZHANG/SAN 票号 000-0000000000\n东京 - 台北 | 2027年3月20日\n10:30 NRT 成田国际机场 T1\n示例航空 XX516 | 经济舱\n13:25 TPE 桃园国际机场 T1",
               want: [w("坐飞机去台北", "2027-03-20 10:30", "2027-03-20 14:25")], file: true),
        Sample(name: "文件：论文", subject: "Paper.pdf", offset: 0, text: "Journal of Example Studies\nVolume 26 April 1, 2015\nHow small towns share their bicycles: a field study. Submitted: Oct 14, 2014; Accepted: Jan 28, 2015.\nThis article was published online ahead of print.", want: [], file: true),
        Sample(name: "订阅收据", subject: "Your receipt from Example Store.", from: "Example Store <no_reply@example.com>", offset: 0, text: "Receipt\nDATE Dec 15, 2026\nORDER ID ABC123\nApp Store\n示例阅读 - 每天一本\n高级会员连续包月 (Monthly)\nRenews 15 Jan 2027\nReport a Problem ¥12.00\nTOTAL ¥12.00\nPrivacy: We use a Subscriber ID to provide reports to developers.",
               want: []),
        Sample(name: "奖学金截止", subject: "（大学院生対象）【奨学金】示例財団 2027年度4月奨学生の募集について", from: "教務係 <kyomu@example.ac.jp>", text: "大学院生の皆さん\n奨学金の案内が届きました。\n金額：毎月5万円\n対象：建築を学ぶ学生\n応募する人は、【2027年1月25日（月）まで】に教務係へ「申込書」をメールで提出してください。",
               want: [w("截止：", "2027-01-25")]),
        Sample(name: "休講", subject: "【休講】都市環境特論", from: "教務係 <kyomu@example.ac.jp>", text: "履修者各位\n下記の講義は休講となりますのでお知らせします。\n科目：都市環境特論\n日時：2027年1月12日（火）13:00〜14:30\n担当教員：見本 花子", want: []),
        Sample(name: "休講和補講", subject: "都市環境特論の休講・補講について", from: "教務係 <kyomu@example.ac.jp>", text: "履修者各位\n1月12日（火）13:00からの講義「都市環境特論」は、担当教員の都合により休講とします。\n補講は1月19日（火）13:00からB1-204講義室で行います。",
               want: [w("上课：", "2027-01-19 13:00", nil, false)]),
        Sample(name: "论文发表会邮件", subject: "卒業論文発表会について", from: "学科事務室 <jimu@example.ac.jp>", text: "学部4年生の皆さん\n卒業論文発表会を下記のとおり実施します。\n日時：2027年2月24日（水）10:00〜17:00\n場所：示例会館2階ホール\n発表時間は1人10分です。", want: [w("", "2027-02-24 10:00")]),
        Sample(name: "中文开题通知", subject: "关于提交开题报告的通知", from: "研究生院 <yjs@example.edu.cn>", offset: 28800, text: "各位同学：\n请于2027年1月15日17:00前将开题报告电子版提交至学院教务办公室邮箱，逾期不予受理。", want: [w("截止：", "2027-01-15 18:00")]),
        Sample(name: "两天的活动", subject: "【2/15・17開催】地域の方との交流イベント 示例 Meetup", from: "大学からのお知らせ <info@example.ac.jp>", text: "学生の皆さんへ\n学生ならどなたでも参加できます。下のフォームから申し込んでください。片方の日だけでも歓迎です。\n■示例 Meetup 2026\n【日時】2027年2月15日（月）、2月17日（水）14:00〜16:30（13:40開場）\n【場所】大学構内 示例会館2階\n【対象】学部生・大学院生",
               want: []),
        Sample(name: "机票往返", subject: "机票订单确认（附件：行程单）", offset: 28800, text: "您3月2日下的订单100000000000，机票已预订成功！想改签或退票，请打开“我的订单”。\n航司预订号：ABCDEF，GHIJKL\n· 办理登机手续时，请报上面的预订号。\n1: 东京 - 台北 | 2027年1月9日\n* 下面的时间都是当地时间。\n09:40 NRT 成田国际机场 T2\n示例航空 XX101 | 经济舱 | 空中客车 A321 | 无餐食\n不含托运行李\n12:30 TPE 桃园国际机场 T1\n2: 成都 - 东京 | 2027年1月12日\n14:00 TFU 天府国际机场 T2\n北京首都示例航空公司 XX202 | 经济舱 | 空中客车 A321 | 小食\n19:10 NRT 成田国际机场 T1\n失效时间：2027-02-14 23:59:59\n退改签政策\n起飞以后不能退票",
               want: [w("坐飞机去台北", "2027-01-09 09:40", "2027-01-09 13:30"), w("坐飞机回东京", "2027-01-12 15:00", "2027-01-12 19:10")]),
        Sample(name: "机票中转", subject: "机票订单确认", offset: 28800, text: "东京 - 新加坡 | 2027年3月13日\n* 下面的时间都是当地时间。\n13:45 NRT 成田国际机场 T1\n台北示例航空公司 XX210 | 经济舱 | 波音 787-9 | 小食\n16:50 TPE 桃园国际机场 T2\n中转台北: 1小时30分\n需要重新托运行李\n18:20 TPE 桃园国际机场 T2\n台北示例航空公司 XX211 | 经济舱 | 空中客车 A319 | 有餐食\n22:55 SIN 樟宜国际机场 T3\n优惠券 x1 出票成功\n失效时间：2027-02-20 23:59:59",
               want: [w("坐飞机去台北转机", "2027-03-13 13:45", "2027-03-13 17:50"), w("坐飞机去新加坡", "2027-03-13 19:20", "2027-03-13 23:55")]),
        Sample(name: "日文机票", subject: "【サンプル航空】ご予約内容のお知らせ", text: "サンプル航空をご利用いただきありがとうございます。ご予約が完了いたしました。\n予約番号：ABC123\n2027年1月15日(金) XX981便 東京(成田) 10:05発 - 台北(桃園) 13:10着 エコノミークラス\n2027年1月20日(水) XX974便 台北(桃園) 14:10発 - 東京(成田) 18:15着 エコノミークラス\n購入期限：2026年12月27日 23:59",
               want: [w("坐飞机去台北", "2027-01-15 10:05", "2027-01-15 14:10"), w("坐飞机回东京", "2027-01-20 15:10", "2027-01-20 18:15")]),
        Sample(name: "英文机票", subject: "Your booking is confirmed - ABC123", offset: 0, text: "Thank you for flying with us.\nBooking reference: ABC123\nFlight XX079\nTuesday, January 12, 2027\nTokyo (NRT) Terminal 2 08:05 - Taipei (TPE) Terminal 1 11:10\nPassengers: 1 adult\nCheck-in closes 50 minutes before departure.",
               want: [w("坐飞机去台北", "2027-01-12 08:05", "2027-01-12 12:10")]),
        Sample(name: "高铁票", subject: "购票成功通知", offset: 28800, text: "尊敬的旅客：您好！您于2026年12月24日在铁路购票网站成功购买了1张车票，票款共计184.50元，订单号码 E123456789。所购车票信息如下：\n1.张三，2027年1月12日10:20开，北京南-济南西，G1234次列车，03车08A号，二等座，成人票，票价184.50元，检票口5B，电子客票。",
               want: [w("坐高铁去济南", "2027-01-12 11:20")]),
        Sample(name: "新干线", subject: "【スマートEX】予約内容のお知らせ", text: "ご予約ありがとうございます。\n乗車日 1月10日（日）\nのぞみ12号 名古屋(10:00)→東京(11:39)\n普通車指定席 7号車 12番 E席\n預かり番号 2001",
               want: [w("坐新干线去东京", "2027-01-10 10:00", "2027-01-10 11:39")]),
        Sample(name: "英文酒店", subject: "Your reservation at Harbour Hotel Taipei is confirmed", offset: 0, text: "Thanks! Your booking in Taipei is confirmed.\nHarbour Hotel Taipei is expecting you on 16 January.\nCheck-in: Saturday, January 16, 2027 (from 15:00)\nCheck-out: Monday, January 18, 2027 (until 12:00)\nYou can cancel for free until January 14, 2027 11:59 PM.\nAddress: 20 Example Road, Taipei",
               want: [w("住 Harbour Hotel Taipei", "2027-01-16", "2027-01-18")]),
        Sample(name: "日文酒店", subject: "【サンプルトラベル】予約完了メール", text: "ご予約ありがとうございます。以下の内容でご予約を承りました。\n■宿泊施設：札幌サンプルホテル\n■チェックイン：2027年2月18日（木） 15:00\n■チェックアウト：2027年2月20日（土）\n■キャンセルは2027年2月15日まで無料です。",
               want: [w("住札幌サンプルホテル", "2027-02-18", "2027-02-20")]),
        Sample(name: "牙医", subject: "ご予約の確認", text: "山田歯科医院です。\nご予約日時：2027年1月8日（金）15:30\n診療内容：定期検診\n変更される場合は前日までにお電話ください。",
               want: [w("看牙医：山田歯科医院", "2027-01-08 15:30")]),
        Sample(name: "日文面试", subject: "一次面接のご案内", from: "株式会社サンプル 人事部 <hr@example.com>", text: "この度は弊社の選考にご応募いただきありがとうございます。書類選考の結果、ぜひ一次面接にお越しいただきたく、ご連絡いたしました。\n日時：1月14日（木）13:00〜14:00\n方法：Teams（URLは前日にお送りします）\n株式会社サンプル 人事部",
               want: [w("面试：株式会社サンプル", "2027-01-14 13:00", "2027-01-14 14:00")]),
        Sample(name: "中文面试", subject: "面试邀请 - 示例科技", offset: 28800, text: "您好！感谢您投递示例科技的研发岗位。我们邀请您参加线上面试。\n面试时间：2027年1月6日下午2点\n腾讯会议：123-456-789\n收到请回复。",
               want: [w("面试：示例科技", "2027-01-06 15:00", nil, false)]),
        Sample(name: "组会", subject: "下周组会", text: "各位好，\n下周的组会改到12月30日（周三）10:00，地点在三楼会议室。请小李和小王准备文献汇报。\n谢谢！",
               want: [w("组会", "2026-12-30 10:00")]),
        Sample(name: "讲座通知", subject: "【セミナーのご案内】第45回 古地図研究会", text: "研究科の皆様\n次のとおりセミナーを開きます。関心のある方はぜひお越しください。\n日時：2027年1月21日（木）16:00〜17:30\n場所：図書館 A棟2階 セミナー室\n演者：佐藤先生\n事前申込不要",
               want: []),
        Sample(name: "投稿截止", subject: "Call for abstracts: Annual Map Design Meeting 2027", text: "Dear colleagues,\nWe are pleased to announce the Annual Map Design Meeting, which will be held in Sapporo on June 3-5, 2027.\nAbstract submission deadline: February 5, 2027 23:59 (JST)\nWe look forward to your participation.",
               want: [w("截止：Call for abstracts: Annual Map Design", "2027-02-05", nil, false)]),
        Sample(name: "奖学金", subject: "（大学院生対象）【奨学金】サンプル財団 2027年度奨学生の募集について", text: "金額：毎月5万円\n対象：2027年4月に大学院にいる学生\n応募する人は、【2027年1月25日（月）まで】に教務係へ申込書をメールで提出してください。",
               want: [w("截止：サンプル財団", "2027-01-25", nil, false)]),
        Sample(name: "海外研修招募", subject: "【1/13（水）正午締切】示例市海外派遣プログラム 参加者募集のご案内", from: "大学からのお知らせ <info@example.ac.jp>", text: "学生の皆さん\n姉妹都市で二週間くらし、現地の仕事を手伝うプログラムです。\n今年も、参加を希望する学生を募集します。\n■ 詳細\n・ 募集人数：最大2名\n・ 対象：全学部の学生\n・ 応募締切：2027年1月13日（水）正午（厳守）\n・ 応募方法：申込フォームから\n・ 選考：書類と面接\n■ 問合せ先 学務課", want: []),
        Sample(name: "谁都能听的课", subject: "公開講座「やさしい天気図の読み方」について", from: "大学からのお知らせ <info@example.ac.jp>", text: "示例大学の皆さん\n生涯学習センターは、見本気象台といっしょに「やさしい天気図の読み方」を開講します。\n第1回（2027年2月20日（土））は、見本太郎教授が「雲の名前」について講義をします。\n学生でなくても参加できます。関心のある方に、ぜひ教えてあげてください。\n参加は無料です。お申込みはこちら。", want: []),
        Sample(name: "奖学金正午", subject: "(大学院生対象）【奨学金】示例育英財団2027年度奨学生の募集について", from: "学務課 <gakumu@adm.example.ac.jp>", text: "大学院生各位\n奨学金の案内が届きました。\n推薦できるのは2名までです。\n金額：毎月5万円\n応募する人は、【2027年1月26日（火）正午まで】に教務係へ「申込書2027」をメールで提出してください。\n※年3回の交流会（5,8,11月）に出られることが条件です。",
               want: [w("截止：示例育英財団", "2027-01-26 12:00")]),
        Sample(name: "入职：还在商量", subject: "RE: Samplefoods Offer Letter - Wang", from: "\"Lee, Ann\" <ann.lee@samplefoods.com>", text: "Hi Wang,\nFollowing my previous email, we noticed that the office moves in the first week of June. Would be great if you could start on 14 June 2027 instead.\nMany thanks!\nBest Regards,\nAnn Lee\nTalent Acquisition\nSamplefoods Ltd.",
               want: [w("入职：Samplefoods", "2027-06-14", nil, false)]),
        Sample(name: "入职：自己回信里说定了", subject: "RE: Samplefoods Offer Letter - Wang", from: "\"Lee, Ann\" <ann.lee@samplefoods.com>", text: "Hi Wang,\nAs part of the onboarding process, could you tell us your T-shirt size?\nFeel free to let me know if you have any questions. Thanks!\nBest Regards,\nAnn Lee\n\nFrom: Wang <wang@example.com>\nSent: Tuesday, 15 December 2026 10:55 am\nTo: Lee, Ann <ann.lee@samplefoods.com>\nSubject: Re: Samplefoods Offer Letter - Wang\n\nHi Ann,\nThank you for the update and for your help throughout the process.\nI look forward to joining Samplefoods on 14 June 2027.\nBest regards,\nWang\n\nFrom: Lee, Ann <ann.lee@samplefoods.com>\nSent: Monday, 14 December 2026 5:05 pm\nTo: Wang <wang@example.com>\nSubject: RE: Samplefoods Offer Letter - Wang\n\nWould it be possible for you to start on 7 June 2027 instead?",
               want: [w("入职：Samplefoods", "2027-06-14")]),
        Sample(name: "回信里只有旧日期", subject: "RE: Samplefoods Offer Letter - Wang", from: "\"Lee, Ann\" <ann.lee@samplefoods.com>", text: "Hi Wang,\nYes, you will get a laptop and a phone from us.\nAnn Lee\n\nFrom: Wang <wang@example.com>\nSent: Friday, December 11, 2026 6:07 PM\nTo: Lee, Ann <ann.lee@samplefoods.com>\nSubject: Re: Samplefoods Offer Letter - Wang\n\nCould you let me know what equipment I will need?\n\nFrom: Lee, Ann <ann.lee@samplefoods.com>\nSent: Friday, December 11, 2026 5:42 PM\nTo: Wang <wang@example.com>\nSubject: RE: Samplefoods Offer Letter - Wang\n\nPlease start on 7 June 2027. The hotel in Berlin is booked from 6 June to 8 June 2027.", want: []),
        Sample(name: "积分到期", subject: "会員情報のお知らせ", from: "示例ブランド <info@example.com>", text: "いつもご利用ありがとうございます。\nお持ちのポイントをお知らせします。\n総保有ポイント： 1,000 ポイント\n有効期限： 2027年01月20日\n期限を過ぎたポイントは使えません。", want: []),
        Sample(name: "登录提醒", subject: "新设备登录提醒", text: "您的账号于2026年12月24日 12:32 在新设备上登录。\n设备：Mac\n地点：日本 札幌\n如果不是您本人操作，请立即修改密码。", want: []),
        Sample(name: "促销", subject: "圣诞限时大促", text: "圣诞限时大促，全场低至5折！活动时间：12月25日10:00 至 12月27日24:00。\n优惠券有效期至2027年1月14日。立即抢购！", want: []),
        Sample(name: "快递", subject: "お荷物お届けのお知らせ", text: "お荷物を以下の日時にお届け予定です。\nお届け予定日時：12月27日（日） 14時～16時\nご依頼主：サンプル書店\n伝票番号：1234-5678-9012",
               want: [w("", "2026-12-27 14:00", "2026-12-27 16:00", false)]),
        Sample(name: "演唱会", subject: "购票成功通知", offset: 28800, text: "您已成功购买演出票！\n演出名称：示例乐队2027巡回演唱会 成都站\n演出时间：2027年1月23日 19:30\n演出场馆：示例体育馆\n票档：680元 x 1",
               want: [w("看演唱会：示例乐队2027巡回演唱会", "2027-01-23 20:30")]),
        Sample(name: "已退票", subject: "退票成功通知", text: "您的机票已退票成功，退款将在7个工作日内原路退回。\n东京 - 台北 | 2027年1月9日\n09:40 NRT 成田国际机场 T2 - 12:30 TPE 桃园国际机场 T1\n示例航空 XX101", want: []),
        Sample(name: "信用卡", subject: "ご請求金額のお知らせ", text: "いつもカードをご利用いただきありがとうございます。\n今回のお支払日：2027年1月27日（水）\nご請求金額：12,345円\n口座振替のため、前日までに残高をご確認ください。",
               want: [w("", "2027-01-27", nil, false)], maybe: true),
        Sample(name: "Zoom", subject: "Zoom invitation: Project sync", offset: 0, text: "Alex Smith is inviting you to a scheduled Zoom meeting.\nTopic: Project sync\nTime: Jan 7, 2027 09:00 AM Osaka, Sapporo, Tokyo\nJoin Zoom Meeting\nMeeting ID: 812 3456 7890\nPasscode: 123456",
               want: [w("Project sync", "2027-01-07 09:00")]),
        Sample(name: "约饭", subject: "来成都聚一下", offset: 28800, text: "听说你要来成都啦！1月16日晚上6点半一起吃饭吧，还是春熙路那家老地方，我已经订好位子了。小陈也来。",
               want: [w("吃饭：", "2027-01-16 19:30", nil, false)]),
        Sample(name: "停课", subject: "集中講義の教室変更について", text: "履修者各位\n1月12日（火）13:00からの「都市環境特論」は、教室をB棟101に変更します。",
               want: [w("上课：都市環境特論", "2027-01-12 13:00", nil, false)]),
        Sample(name: "值机提醒", subject: "值机提醒：XX101 东京-台北", date: "2027-01-08 19:00", offset: 28800, text: "尊敬的旅客，您预订的航班XX101（东京成田T2—台北桃园T1）将于明天09:40起飞，12:30到达。请提前2小时到达机场。",
               want: [w("坐飞机去台北", "2027-01-09 09:40", "2027-01-09 13:30")]),
        Sample(name: "餐厅", subject: "Reservation confirmed at Sample Bistro", offset: 0, text: "Your table is booked!\nSample Bistro, Sapporo\nFriday, January 22, 2027 at 7:30 PM\nParty of 4\nPlease call us if you are running late.",
               want: [w("吃饭：Sample Bistro", "2027-01-22 19:30")]),
        Sample(name: "商量时间", subject: "讨论一下海报", text: "你好，我们1月5日下午3点碰一下可以吗？主要讨论海报的排版。不方便的话换一天也行。", want: [w("", "2027-01-05 15:00", nil, false)]),
        Sample(name: "候补日期", subject: "【日程調整】打ち合わせの件", text: "お世話になっております。打ち合わせの候補日を以下の通りお送りします。ご都合のよい日時をお知らせください。\n・1月12日（火）10:00〜11:00\n・1月13日（水）14:00〜15:00", want: [w("", "2027-01-12 10:00", nil, false), w("", "2027-01-13 14:00", nil, false)], maybe: true),
        Sample(name: "机票改时间", subject: "航班时刻变更通知", offset: 28800, text: "尊敬的旅客，您预订的航班XX101起飞时间有变动。\n原计划：2027年1月9日 东京成田T2 09:40 - 台北桃园T1 12:30\n变更后：2027年1月9日 东京成田T2 10:20 - 台北桃园T1 13:10\n给您带来不便，敬请谅解。", want: [w("坐飞机去台北", "2027-01-09 10:20", "2027-01-09 14:10", false)]),
        Sample(name: "特价机票", subject: "东京-台北 特价机票来了", offset: 28800, text: "限时抢购！示例航空 XX101 东京成田 09:40 - 台北桃园 12:30，2027年1月16日出发，仅需299元起。\n更多特价航线，立即抢购。退订请点击这里。", want: []),
        Sample(name: "学校通知", subject: "1月の図書館開館時間について", text: "図書館からのお知らせです。\n1月4日（月）から通常開館します。開館時間は9:00〜22:00です。\n1月16日（土）は入試のため休館します。", want: []),
        Sample(name: "订会议室", subject: "予約完了：大判プリンター", from: "共通機器室 <core@example.ac.jp>", text: "予約が完了しました。\n装置：大判プリンター A-1\n日時：2027年1月6日（水）13:00〜17:00\n利用者：サンプル\n変更は前日までにお願いします。", want: [w("", "2027-01-06 13:00", "2027-01-06 17:00")]),
        Sample(name: "夜间航班", subject: "Your itinerary", offset: 0, text: "Your booking is confirmed. Confirmation code: ABC123\nXX031 Tue, January 26, 2027\nTokyo HND 23:50 - Singapore SIN 06:30 +1\nXX038 Sat, January 30, 2027\nSingapore SIN 02:20 - Tokyo HND 09:50", want: [w("坐飞机去新加坡", "2027-01-26 23:50", "2027-01-27 07:30"), w("坐飞机回东京", "2027-01-30 03:20", "2027-01-30 09:50")]),
    ]
}

/// SelfTest --model [名字]：用真的本机大模型读这些邮件，看读对多少。结果和系统版本有关，所以不放进普通的自测。
/// 不写名字，写 1/3：分成三份只读第一份，三份可以一起开
/// 环境变量 LATER=2：当成两天以后才读，看它的说法会不会跟着变
func modelTests(_ only: String?) async -> Bool {
    let later = (Double(ProcessInfo.processInfo.environment["LATER"] ?? "") ?? 0) * 86400
    if let p = LocalModel.problem { print("用不了本机大模型：" + p); return false }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"
    let finder = DateFinder(), part = (only ?? "").split(separator: "/").compactMap { Int($0) }; var good = 0, bad = 0, seconds = 0.0
    for (i, s) in Sample.all.enumerated() where part.count == 2 && part[1] > 0 ? i % part[1] == part[0] - 1 : only == nil || s.name.contains(only!) {
        let date = f.date(from: s.date)!, t0 = Date(), day = DateFormatter(); day.locale = f.locale; day.dateFormat = "yyyy-MM-dd"
        let text = s.file ? s.text : Quotes.latest(s.text, subject: s.subject, mine: ["wang@example.com"])
        let doc = SourceDoc(key: s.name, kind: s.file ? .file : .mail, title: s.subject, date: date, text: s.file ? text : s.subject + "\n" + text, link: "", from: s.from, offset: s.offset)
        let ms = finder.moments(in: doc.text, reference: date, now: date)
        var r: Reading?, error = ""
        do { if !ms.isEmpty { r = try await LocalModel.read(title: s.subject, text: text, date: date, moments: ms.reduce(into: []) { if !$0.contains($1.label) { $0.append($1.label) } }, now: date.addingTimeInterval(later), file: s.file) } } catch let e { error = "\(e)" }
        let took = Date().timeIntervalSince(t0); seconds += took
        let home = TimeZone(identifier: "Asia/Tokyo")!, plain = s.file ? finder.localCandidates(doc, finder.snippets(in: doc.text, reference: date, now: date, requireKeyword: true).items) : []
        let got = s.file ? r.map { Composer.document(doc, $0, ms, plain, home: home, now: date) } ?? plain : Composer.candidates(doc, r, ms, home: home, now: date)
        func t(_ c: Candidate) -> (String, String) { let g = c.allDay ? day : f; return (g.string(from: c.start), g.string(from: c.end)) }
        var why: [String] = error.isEmpty ? [] : [error], left = got
        for w in s.want {
            guard let i = left.firstIndex(where: { t($0).0 == w.start }) else { if !s.maybe { why.append("没找到 \(w.title) \(w.start)") }; continue }
            let g = left.remove(at: i)
            if !g.title.hasPrefix(w.title) { why.append("名字") }
            if let e = w.end, t(g).1 != e { why.append("结束时间") }
            if (g.sure == true) != w.sure { why.append(g.sure == true ? "不该自动加入" : "应该自动加入") }
        }
        if !left.isEmpty { why.append("多出 \(left.count) 条") }
        if why.isEmpty { good += 1 } else { bad += 1 }
        print((why.isEmpty ? "ok   " : "FAIL ") + s.name + String(format: "  %.1fs  \(r.map { "\($0.mail)" } ?? "-") ", took) + got.map { "[\($0.sure == true ? "自动" : "确认") \($0.title) \(t($0).0)–\(t($0).1) @\($0.location)\($0.notes.isEmpty ? "" : " / " + $0.notes)]" }.joined(separator: " ") + (why.isEmpty ? "" : "  ← " + why.joined(separator: "；")))
        if !why.isEmpty, let r { print("       读到：", r.events.map { "\($0.kind) “\($0.name)” \($0.start)→\($0.end ?? "-") \($0.from ?? "")>\($0.to ?? "") \($0.number ?? "") @\($0.place ?? "")" }) }
    }
    print(String(format: "读对 %d 封，读错 %d 封，平均 %.1f 秒", good, bad, seconds / Double(max(1, good + bad))))
    return bad == 0
}

/// SelfTest --mails 文件 [名字]：读一批别人写的样例邮件，和它们写的答案对照。和真正扫描时走同样的步骤
func mailFileTests(_ path: String, _ only: String?) async -> Bool {
    struct Expect: Decodable { var what: String, start: String, end: String?, zone: String, certain: Bool }
    struct Mail: Decodable { var name: String, subject: String, from: String, date: String, offset: Int, text: String, expect: [Expect] }
    guard let mails = try? JSONDecoder().decode([Mail].self, from: Data(contentsOf: URL(fileURLWithPath: path))) else { print("读不了这个文件"); return false }
    func fmt(_ z: TimeZone, _ p: String) -> DateFormatter { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = z; f.dateFormat = p; return f }
    let home = TimeZone(identifier: "Asia/Tokyo")!, show = fmt(home, "MM-dd HH:mm"), whole = fmt(home, "MM-dd"), finder = DateFinder()
    var right = 0, wrong = 0
    for m in mails where only == nil || m.name.contains(only!) {
        let now = fmt(home, "yyyy-MM-dd HH:mm").date(from: m.date)!
        let doc = SourceDoc(key: m.name, kind: .mail, title: m.subject, date: now, text: m.subject + "\n" + m.text, link: "", from: m.from, offset: m.offset)
        let ad = Cleanup.isAd(subject: m.subject, from: m.from, text: doc.text, bulk: false), ms = ad ? [] : finder.moments(in: doc.text, reference: now, now: now)
        var r: Reading?, error = ""
        if !ms.isEmpty { do { r = try await LocalModel.read(doc, ms, now) } catch let e { error = "\(e)" } }
        var left = ms.isEmpty ? [] : Composer.candidates(doc, r, ms, home: home, now: now), why: [String] = error.isEmpty ? [] : [error]
        let all = left
        for e in m.expect {
            let z = TimeZone(identifier: e.zone) ?? home, t = e.start.count > 10 ? fmt(z, "yyyy-MM-dd HH:mm").date(from: e.start)! : fmt(home, "yyyy-MM-dd").date(from: e.start)!
            guard let i = left.firstIndex(where: { abs($0.start.timeIntervalSince(t)) < 60 || ($0.allDay && home == .current && Calendar.current.isDate($0.start, inSameDayAs: t)) }) else { why.append("没找到 \(e.what) \(e.start)"); continue }
            let g = left.remove(at: i)
            if g.sure == true && !e.certain { why.append("不该自动：" + e.what) }
            if g.sure != true && e.certain { why.append("没有自动：" + e.what) }
            if let end = e.end, end.count > 10, !g.allDay, let x = fmt(z, "yyyy-MM-dd HH:mm").date(from: end), abs(g.end.timeIntervalSince(x)) > 60 { why.append("结束时间 \(end)") }
        }
        for x in left { why.append((x.sure == true ? "多了一条自动的：" : "多了：") + x.title) }
        if why.isEmpty { right += 1 } else { wrong += 1 }
        print((why.isEmpty ? "ok   " : "差别 ") + m.name + (ad ? " 广告" : " \(r.map { "\($0.mail)" } ?? "-") ") + all.map { "[\($0.sure == true ? "自动" : "确认") \($0.title) \($0.allDay ? whole.string(from: $0.start) + "–" + whole.string(from: $0.end) : show.string(from: $0.start) + "–" + show.string(from: $0.end))]" }.joined(separator: " ") + (why.isEmpty ? "" : "  ← " + why.joined(separator: "；")))
        if !why.isEmpty, let r { print("       读到：", r.events.map { "\($0.kind) “\($0.name)” \($0.start)→\($0.end ?? "-") \($0.from ?? "")>\($0.to ?? "") \($0.number ?? "") @\($0.place ?? "")" }) }
    }
    print("和答案一致 \(right) 封，有差别 \(wrong) 封"); return wrong == 0
}
