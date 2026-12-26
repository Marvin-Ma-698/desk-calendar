import AppKit
@testable import Core

func day(_ s: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s.count > 10 ? s : s + " 00:00")! }

func monthTests(_ check: (Bool, String, Any) -> Void) {
    func plan(_ b: [(Int, Int)], _ l: [Int], _ rows: Int) -> WeekPlan { planWeek(bars: b.map { (first: $0.0, last: $0.1) }, lines: l, rows: rows) }
    let none = [Int](repeating: 0, count: 7)
    var p = plan([], [0, 1, 3, 4, 0, 0, 0], 3)
    check(p.lines[1] == [0] && p.lines[2] == [0, 1, 2] && p.lines[3] == [0, 1] && p.more == [0, 0, 0, 2, 0, 0, 0], "week: lines and more", p)
    p = plan([(2, 4), (4, 6), (0, 0)], [1, 0, 0, 2, 1, 0, 0], 4)
    check(p.bars.map { [$0.item, $0.first, $0.last, $0.row] } == [[0, 2, 4, 0], [1, 4, 6, 1], [2, 0, 0, 0]], "week: bars side by side or stacked", p.bars)
    check(p.lines[0] == [1] && p.lines[3] == [1, 2] && p.lines[4] == [2] && p.more == none, "week: lines go around the bars", p.lines)
    // 同一条色条不能一段画、一段不画：第 3 天放不下，整条都不画，它经过的每天都算进“还有几个”
    p = plan([(0, 6), (3, 5)], [0, 0, 0, 1, 0, 0, 0], 2)
    check(p.bars.map(\.item) == [0] && p.more == [0, 0, 0, 2, 1, 1, 0] && p.lines[3].isEmpty, "week: a bar is hidden as a whole", p)
    p = plan([(0, 1), (0, 2), (0, 3)], none, 2)
    check(p.bars.map(\.item) == [2] && p.more == [2, 2, 1, 0, 0, 0, 0], "week: longest first", p)
    p = plan([(0, 6)], [2, 0, 0, 0, 0, 0, 0], 1); check(p.bars.isEmpty && p.more == [3, 1, 1, 1, 1, 1, 1], "week: one row", p)
    p = plan([(1, 2)], [1, 0, 0, 0, 0, 0, 0], 0); check(p.bars.isEmpty && p.lines.allSatisfy(\.isEmpty) && p.more == [1, 1, 1, 0, 0, 0, 0], "week: no room", p)
    // 随机排一万次：不重叠、不越界、条数对得上
    var g = SystemRandomNumberGenerator(), ok = true
    for _ in 0..<10_000 {
        let b = (0..<Int.random(in: 0...6, using: &g)).map { _ in let a = Int.random(in: 0...6, using: &g); return (a, Int.random(in: a...6, using: &g)) }
        let l = (0..<7).map { _ in Int.random(in: 0...5, using: &g) }, rows = Int.random(in: 0...6, using: &g), p = plan(b, l, rows)
        for d in 0..<7 {
            let on = p.bars.filter { $0.first <= d && d <= $0.last }.map(\.row), used = on + p.lines[d], total = b.filter { $0.0 <= d && d <= $0.1 }.count + l[d]
            if Set(used).count != used.count || used.contains(where: { $0 < 0 || $0 >= (p.more[d] > 0 ? rows - 1 : rows) }) || used.count + p.more[d] != total || p.lines[d] != p.lines[d].sorted() { ok = false }
        }
    }
    check(ok, "week: random plans stay consistent", "")

    // 色块：一条占整格，几条上下平分，跨天的连成一块
    func tiles(_ b: [(Int, Int)], _ l: [Int], height: Double = 120, keep: Int? = nil) -> TilePlan { planTiles(bars: b.map { (first: $0.0, last: $0.1) }, lines: l, height: height, head: 30, gap: 2, least: 23, keep: keep.map { [$0] } ?? []) }
    func spots(_ b: [TilePlan.Block]) -> [[Double]] { b.map { [Double($0.item), $0.y, ($0.height * 10).rounded() / 10, $0.top ? 1 : 0] } }
    var t = tiles([], [1, 0, 2, 5, 0, 0, 0])
    check(spots(t.lines[0]) == [[0, 0, 120, 1]] && t.lines[1].isEmpty && spots(t.lines[2]) == [[0, 0, 74, 1], [1, 76, 44, 0]], "tiles: one event fills the day, two share it", t.lines)
    check(t.lines[3].count == 3 && t.more == [0, 0, 0, 2, 0, 0, 0] && abs(t.lines[3][2].y + t.lines[3][2].height - 120) < 0.01, "tiles: what does not fit is counted", t)
    t = tiles([(1, 3)], [1, 0, 1, 0, 0, 0, 0])
    check(spots(t.bars) == [[0, 0, 74, 1]] && spots(t.lines[2]) == [[0, 76, 44, 0]] && spots(t.lines[0]) == [[0, 0, 120, 1]], "tiles: several days are one block, at the same height on every day", t)
    t = tiles([], [0, 0, 0, 1, 0, 0, 0], keep: 3)
    check(spots(t.lines[3]) == [[0, 30, 90, 0]], "tiles: today keeps its date line free", t.lines[3])
    t = tiles([(2, 4)], none, keep: 3)
    check(spots(t.bars) == [[0, 30, 90, 0]], "tiles: a block that crosses today leaves the date line free everywhere", t.bars)
    ok = true
    for _ in 0..<10_000 {
        let b = (0..<Int.random(in: 0...5, using: &g)).map { _ in let a = Int.random(in: 0...6, using: &g); return (a, Int.random(in: a...6, using: &g)) }
        let l = (0..<7).map { _ in Int.random(in: 0...6, using: &g) }, height = Double.random(in: 30...300, using: &g), keep = Int.random(in: -3...6, using: &g), p = tiles(b, l, height: height, keep: keep < 0 ? nil : keep)
        for d in 0..<7 {
            let all = (p.bars.filter { $0.first <= d && d <= $0.last } + p.lines[d]).sorted { $0.y < $1.y }, total = b.filter { $0.0 <= d && d <= $0.1 }.count + l[d]
            if all.count + p.more[d] != total || p.lines[d].map(\.item) != Array(0..<p.lines[d].count) || all.contains(where: { $0.y < -0.01 || $0.y + $0.height > height + 0.01 || $0.height < 22.99 || $0.top != ($0.y == 0) || $0.top && $0.height < 52.99 || d == keep && $0.y < 29.99 }) { ok = false }
            for (x, y) in zip(all, all.dropFirst()) where x.y + x.height + 1.99 > y.y { ok = false }
        }
    }
    check(ok, "tiles: random weeks never overlap and lose nothing", "")

    // 按标题分类：颜色、图标，和该认出来的标题
    let kinds = """
    due flag.fill 截止：企画書の提出|作品提出日|交作业|交毕业论文初稿|Report due|报名期限
    health hospital 🦷 洗牙|拔牙|补牙|洗牙|牙疼|看牙医：示例歯科医院|体检|看医生|皮肤科复诊|挂号|做胃镜|抜歯|皮膚科の予約|整形外科でリハビリ|看甲状腺结节|Dentist|Doctor's appointment|root canal
    health syringe.fill 打疫苗|抽血|打退烧针|インフルエンザワクチン|Flu shot
    health pills.fill 取药|买感冒药|薬局に行く|Pick up prescription
    health eyeglasses 配眼镜|コンタクトを買う|New glasses
    health drop.fill 献血|Blood donation
    health pawprint.fill 带猫去宠物医院|犬の健康診断|Vet
    travel airplane 坐飞机去巴黎|去机场接妈妈|Flight to Paris|飞东京
    travel tram.fill 坐新干线去东京|买火车票|Train to Kyoto
    travel bus.fill 坐大巴去东京|夜行バス
    travel ferry.fill 坐船去岛上|フェリー乗船
    travel bed.double.fill 住札幌示例ホテル|🏨 住示例酒店|机场旁边的酒店入住|Hotel check-in
    travel car.fill 自驾去海南|レンタカーを借りる|Taxi to the station
    travel suitcase.fill 暑假旅行|葡萄牙旅行|出差|收拾行李|Pack for the trip
    travel binoculars.fill 参观老城区|3月見学会|City tour
    stage briefcase.fill 面试：示例科技|一次面接|Job interview
    stage graduationcap.fill 期末考试|论文答辩|大学院入試|毕业典礼|卒業式|Math quiz
    stage mic.fill 卒業論文発表会|项目进度汇报|プレゼン|Keynote
    stage building.2.fill 入职：示例公司|入社日|First day at work
    study backpack.fill 开学|入学式|Back to school
    study book.closed.fill 上课：都市環境特論 第3回|細胞工学 第3回|第４回 講演|建筑史课|西班牙语课|中医讲座|ゼミ|入职培训|示例工作坊 workshop
    study book.fill 看文献|論文を読む|Journal club
    study flask.fill 做实验|核磁测样|細胞培養|PCR|Lab work
    study chart.bar.fill 分析数据|データ整理|Data analysis
    study pencil.line 写论文|レポート作成|改PPT|做海报|设计图标|Write essay
    study books.vertical.fill 图书馆自习|背单词|図書館で勉強|Study at the library
    meet briefcase.fill 会社説明会|招聘会|Career fair
    meet person.2.fill 组会|约会议室|和小林讨论海报|见导师|和小林过一遍方案|Project meeting|lab meeting
    meet person.3.fill 学会（札幌）|行业峰会|Annual conference
    meet video.fill 飞书会议|オンライン会議|Zoom sync
    meet phone.fill 给妈妈打电话|電話する|Call Tom
    life fork.knife 和朋友吃饭|火锅|超大寿司|焼肉|Lunch with Tom
    life cup.and.saucer.fill 喝咖啡|カフェ巡り|Coffee with Tom
    life wineglass.fill 去居酒屋|威士忌品鉴|飲み会|Happy hour
    life frying.pan.fill 做红烧肉|お菓子作り|Baking
    life birthday.cake.fill 妈妈生日|誕生日|Tom's birthday
    life gift.fill 给小王挑礼物|誕生日プレゼントを買う|圣诞节|Birthday gift
    life party.popper.fill 同学聚会|送別会|New Year's Eve party
    life heart.fill 约会|小林的婚礼|デート|Wedding
    life popcorn.fill 看电影|映画|Movie night
    life music.mic 看演唱会：示例乐队|唱歌|ライブ|Karaoke
    life music.note 练琴|钢琴课|吹奏楽の練習|Band practice
    life theatermasks.fill 看话剧|落語|Musical
    life photo.artframe 看展|去博物馆|美術館|Exhibition
    life dice.fill 剧本杀|打麻将|Board games
    life gamecontroller.fill 打游戏|ゲーム|Gaming
    life camera.fill 拍证件照|写真撮影|Photo shoot
    life tent.fill 露营|キャンプ|Camping
    life fireworks 看烟花|花火大会
    life pawprint.fill 去动物园|水族館|Zoo
    life ticket.fill 去游乐园|文化祭|Festival tickets
    life sailboat.fill 划船|カヤック|Sailing
    life sun.horizon.fill 看日出|初日の出|Sunset
    life moon.stars.fill 看流星雨|お月見|Stargazing
    life wind 跳伞|スカイダイビング|Skydiving
    life beach.umbrella.fill 去海边|潜水|Beach day
    life bathtub.fill 泡温泉|サウナ|Onsen
    life dumbbell.fill 健身|ジム|Gym
    life figure.run 晨跑|跑步五公里|マラソン|Marathon
    life figure.pool.swim 游泳|プール|Swimming
    life figure.skiing.downhill 滑雪|スキー|Ski
    life snowflake 滑冰|スケート|Ice skating
    life figure.climbing 攀岩|ボルダリング|Climbing
    life figure.hiking 爬山|登山|Hiking
    life basketball.fill 打篮球|バスケ|Basketball
    life soccerball 足球赛|サッカー|Soccer
    life tennis.racket 打网球|テニス|Tennis
    life figure.badminton 羽毛球|バドミントン|Badminton
    life figure.table.tennis 打乒乓球|卓球|Ping-pong
    life volleyball.fill 打排球|バレーボール|Volleyball
    life baseball.fill 棒球|野球|Baseball
    life figure.golf 高尔夫|ゴルフ|Golf
    life figure.bowling 保龄球|ボウリング|Bowling
    life figure.martial.arts 打拳击|カラテ|Judo
    life bicycle 骑行|サイクリング|Cycling
    life figure.dance 练舞|ダンス|Dancing
    life figure.mind.and.body 瑜伽|按摩|ヨガ|Massage
    life trophy.fill 看比赛|試合|Tournament
    life fish.fill 去钓鱼|釣り|Fishing
    life paintpalette.fill 学画画|陶芸|Pottery
    life tv.fill 追剧|アニメ|Watch TV
    life book.fill 读书会|読書|Book club
    life tree.fill 去公园散步|お花見|Picnic
    plain laptopcomputer 写代码|リリース作業|Deploy
    plain figure.and.child.holdinghands 接孩子放学|保育園の面談|School run
    plain leaf.fill 扫墓|浇花|お墓参り|Water the plants
    plain hands.and.sparkles.fill 初詣|去寺庙祈福|Church
    plain pawprint.fill 遛狗|ペットの世話|Feed the cat
    plain scissors 理发|剪头发|美容院|Haircut
    plain paintbrush.pointed.fill 做美甲|ネイル|Manicure
    plain person.text.rectangle.fill 办签证|更新驾照|パスポート申請|Passport renewal
    plain building.columns.fill 住民票を取りに行く|去市役所|City hall
    plain signature 签合同|契約更新|Sign the lease
    plain shippingbox.fill 收快递：示例商店|取快递|荷物の受け取り|Pick up parcel
    plain envelope.fill 去邮局|写邮件|寄挂号信|年賀状|Post office
    plain box.truck.fill 搬家看房|引っ越し|Moving day
    plain house.fill 看房|内見|Apartment viewing
    plain car.fill 洗车|車検|Oil change
    plain wrench.and.screwdriver.fill 修电脑|换门锁|エアコン修理|Plumber
    plain washer.fill 洗衣服|洗濯|Laundry
    plain trash.fill 倒垃圾|ゴミ出し|Take out the trash
    plain bubbles.and.sparkles.fill 大扫除|掃除|Clean the kitchen
    plain banknote.fill 交房租|去银行|家賃の振込|Pay rent
    plain printer.fill 打印海报|コピー|Print posters
    plain doc.text.fill 填表|投简历|履歴書を書く|Application form
    plain bag.fill 逛家具店|买裤子|买运动鞋|デパート|Mall
    plain cart.fill 买菜|牛乳を買う|スーパー|Grocery shopping
    plain waveform 录音棚预约|Podcast
    plain video.fill 直播|動画を撮る|Record vlog
    plain hand.raised.fill 做志愿者|ボランティア|Volunteering
    plain figure.wave 接朋友|見送り|Pick up Tom
    plain briefcase.fill 值班|10日の出勤|バイト|Night shift
    plain beach.umbrella.fill 请年假|有給|Day off
    plain moon.zzz.fill 早点睡|昼寝|Nap
    plain alarm.fill 早起|Wake up early
    plain ticket.fill 活动：示例社团|イベント|Event
    plain clock.fill 预约|予約|Appointment
    """
    var seen: [EventKind] = []
    for row in kinds.split(separator: "\n") {
        let x = row.split(separator: " ", maxSplits: 2).map(String.init), tone = EventKind.Tone(rawValue: x[0])
        for s in x[2].split(separator: "|").map(String.init) { let k = EventKind.of(s); seen.append(k); check(k.tone == tone && k.icon == x[1], "kind: \(s) is \(x[1])", k) }
    }
    let idle = EventKind.all.filter { !seen.contains($0) }; check(idle.isEmpty, "every icon has a title that gets it", idle)
    // 看着像、其实不是的；说不清是什么的没有图标
    for s in ["加入社团", "busy", "待定", "シラバス確認", "アップデート", "コードネームX", "忙", "メモ", "Third-party audit", "周日出发", "骑摩托车", ""] { let k = EventKind.of(s); check(k == EventKind(tone: .plain, icon: nil), "kind: \(s) has no icon", k) }
    for (s, w) in [("都市環境特論（応用編） 第3回", "都市環境特論 第3回"), ("学会（札幌）", "学会"), ("（未定）", "（未定）"), ("组会", "组会")] { check(EventKind.short(s) == w, "shorter name: " + s, EventKind.short(s)) }
    check(EventKind.session("都市環境特論 第3回").map { [$0.name, $0.turn] } == ["都市環境特論", "第3回"] && EventKind.session("第3回 講義") == nil && EventKind.session("组会") == nil, "the number of the session", EventKind.session("都市環境特論 第3回") as Any)
    let missing = Set(EventKind.all.compactMap(\.icon)).filter { $0 != EventKind.hospital && NSImage(systemSymbolName: $0, accessibilityDescription: nil) == nil }
    check(missing.isEmpty, "every icon exists on this Mac", missing)
    for (s, tag, name) in [("截止：企画書の提出", "截止", "企画書の提出"), ("上课：都市環境特論 第3回", "上课", "都市環境特論 第3回"), ("坐飞机去巴黎", nil, "坐飞机去巴黎"), ("Zoom: sync", nil, "Zoom: sync"), ("安排 1：很长的名字", nil, "安排 1：很长的名字"), ("读书笔记整理：第三章", nil, "读书笔记整理：第三章"), ("截止：", nil, "截止：")] as [(String, String?, String)] {
        let q = EventKind.parts(s); check(q.tag == tag && q.name == name, "tag and name: " + s, q)
    }

    // 对照手机日历：2026-06-15 五月初一，07-20 初七
    for (d, w) in [("2026-06-15", "五月"), ("2026-06-16", "初二"), ("2026-06-07", "廿二"), ("2026-06-05", "二十"), ("2026-07-14", "六月"), ("2026-07-20", "初七"), ("2026-02-17", "正月"), ("2026-02-16", "廿九")] {
        check(Lunar.short(day(d)) == w, "lunar " + d, Lunar.short(day(d)))
    }
    check(Lunar.full(day("2026-07-20 23:30")) == "六月初七" && Lunar.full(day("2025-07-25")) == "闰六月初一", "lunar in full", (Lunar.full(day("2026-07-20 23:30")), Lunar.full(day("2025-07-25"))))

    // 合并
    func c(_ t: String, _ s: String, all: Bool = false, src: String, low: Bool = true) -> Candidate {
        Candidate(title: t, start: day(s), end: day(s), allDay: all, kind: .file, sourceKey: src, sourceTitle: src, sourceLink: src, snippet: "", lowConfidence: low)
    }
    var list = [c("交电费", "2026-12-28", all: true, src: "a")]
    let id = list[0].id
    check(Cleanup.merge([c("记得交电费", "2026-12-28 10:00", src: "b")], into: &list) == 0 && list.count == 1 && list[0].id == id && !list[0].allDay, "merge keeps the one with a time", list)
    check(Cleanup.merge([c("交电费提醒", "2026-12-28 15:00", src: "c"), c("交电费", "2026-12-29", all: true, src: "a"), c("牙医复诊", "2026-12-28", all: true, src: "a")], into: &list) == 3, "different time, day or thing is kept", list.map(\.title))
    list = [c("项目例会", "2026-12-28", all: true, src: "a")]; list[0].status = .dismissed
    check(Cleanup.merge([c("项目例会改期", "2026-12-28 10:00", src: "b")], into: &list) == 0 && list[0].allDay, "a dismissed one does not come back", list)
    check(Cleanup.merge([c("项目例会改期", "2026-12-28 10:00", src: "b", low: false)], into: &list) == 1, "a certain one is always kept", list)

    // 你不要的那封邮件，规则改了重新读，又读出别的日子：先问，不自动加
    func letter(_ t: String, _ s: String, _ src: String, _ status: Candidate.Status = .pending) -> Candidate { var x = c(t, s, all: true, src: src); x.kind = .mail; x.sure = true; x.status = status; return x }
    list = [letter("截止：示例财团奖学金", "2027-01-26", "m1", .dismissed), letter("开会：示例", "2027-01-05", "m3", .dismissed)]
    _ = Cleanup.merge([letter("截止：奖学金申请书", "2027-01-25", "m1"), letter("入职：示例公司", "2027-07-05", "m3"), letter("截止：另一家的奖学金", "2027-01-25", "m2")], read: ["m1", "m2", "m3"], into: &list)
    check(list.dropFirst(2).map { "\($0.title) \($0.sure == true) \($0.hint != nil)" } == ["截止：奖学金申请书 false true", "入职：示例公司 true false", "截止：另一家的奖学金 true false"], "a mail you turned down: asks about what it finds there next", list.map { ($0.title, $0.sure as Any, $0.hint as Any) })

    // 识别规则更新
    var st = ScanState(); st.candidates = [c("旧", "2026-12-28", src: "a"), c("确定", "2026-12-28", src: "b", low: false), list[0]]; st.processed = ["x"]
    check(st.renew() && st.candidates.count == 3 && st.processed.isEmpty && st.rules == Scanner.rules && !st.renew(), "new rules: everything is read again, nothing is lost before that", st.candidates.map(\.title))
    list = [c("旧", "2026-12-28", src: "a"), c("读不到了", "2026-12-28", src: "z"), c("邀请", "2026-12-28", src: "a", low: false), c("忽略", "2026-12-28", src: "a")]; list[3].status = .dismissed
    check(Cleanup.merge([c("新", "2026-12-30", src: "a")], read: ["a", "b"], into: &list) == 1 && list.map(\.title) == ["读不到了", "邀请", "忽略", "新"], "reading a source again replaces its undecided results only", list.map(\.title))
    // 旧版保存的数据没有后来加的项目，也要读得出来
    let old = #"{"candidates":[],"processed":["x"],"usage":{}}"#, cfg = #"{"accounts":[],"folders":["/x"],"scanFiles":true,"useClaude":true,"model":"m","mailDays":30,"fileDays":90,"intervalMinutes":60,"maxRequests":10}"#
    let a = try? JSONDecoder().decode(ScanState.self, from: Data(old.utf8)), b = try? JSONDecoder().decode(ScanConfig.self, from: Data(cfg.utf8))
    check(a?.processed == ["x"] && a?.mail == nil && b?.folders == ["/x"] && b?.forwards == nil, "reads what the previous version saved", (a as Any, b as Any))
}

/// 从假的邮箱服务器读几封邮件：正常的、广告、从别的邮箱转发来的
func mailScanTests(_ check: (Bool, String, Any) -> Void) async {
    func mail(_ subject: String, _ body: String, to: String = "me@gmail.com", more: String = "") -> Data {
        Data("Subject: =?UTF-8?B?\(Data(subject.utf8).base64EncodedString())?=\r\nFrom: x@example.com\r\nTo: \(to)\r\nDate: Thu, 24 Dec 2026 09:00:00 +0900\r\n\(more)Content-Type: text/plain; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(Data(body.utf8).base64EncodedString())\r\n".utf8)
    }
    let box: [Int: Data] = [1: mail("组会改期", "组会改到12月28日 14:00"), 2: mail("年末大促", "12月28日 活动开始，全场8折", more: "List-Unsubscribe: <mailto:x@example.com>\r\n"),
                            3: mail("牙医预约", "预约时间：12月29日 10:00", to: "Someone <Me@Outlook.com>")]
    let srv = await Fake(greet: "* OK hi\r\n") { s in
        guard s.hasSuffix("\r\n") else { return nil }
        let t = s.split(separator: " ")[0]
        if s.contains("bad") { return Data("\(t) NO wrong\r\n".utf8) }
        if s.contains("EXAMINE") { return Data("* 3 EXISTS\r\n* OK [UIDVALIDITY 7] ok\r\n\(t) OK done\r\n".utf8) }
        if s.contains("SEARCH") { return Data("* SEARCH 1 2 3\r\n\(t) OK done\r\n".utf8) }
        if s.contains("FETCH"), let n = s.split(separator: " ").compactMap({ Int($0) }).first, let m = box[n] { return Data("* 1 FETCH (UID \(n) BODY[]<0> {\(m.count)}\r\n".utf8) + m + Data(")\r\n\(t) OK done\r\n".utf8) }
        return Data("\(t) OK done\r\n".utf8)
    }
    var cfg = ScanConfig(); cfg.scanFiles = false
    cfg.accounts = [MailAccount(provider: .gmail, email: "me@gmail.com"), MailAccount(provider: .qq, email: "me@qq.com")]
    cfg.forwards = [Forward(email: "Me@Outlook.com", to: "me@gmail.com"), Forward(email: "other@outlook.com", to: "me@gmail.com")]
    let ids = cfg.accounts.map(\.id); var seen: [String] = []
    let s = Scanner(config: cfg, processed: [], claude: nil, secret: { $0 == "mail:" + ids[0] ? "good" : "bad" }, saveSecret: { _, _ in }, progress: { _ in }, onMail: { id, e in
        let n = ids.firstIndex(of: id)!
        switch e { case .reading: seen.append("\(n) reading"); case .done(let c): seen.append("\(n) done \(c)"); case .failed(let m): seen.append("\(n) " + (m.contains("授权码") ? "wrong code" : m)) }
    })
    let port = srv.l.port!.rawValue
    s.client = { _ in IMAPClient(host: "127.0.0.1", port: port, tls: false, timeout: 5) }
    let r = await s.run(now: day("2026-12-24 12:00"))
    check(seen == ["0 reading", "0 done 3", "1 reading", "1 wrong code"], "each mailbox reports whether it can be read", seen)
    check(r.found.map(\.title) == ["牙医预约", "组会改期"] && r.mails == 3 && r.processed.count == 3 && r.problems.isEmpty, "advertising is skipped", r.found.map(\.title))
    check(r.forwarded.keys.sorted() == ["me@outlook.com"] && r.forwarded["me@outlook.com"]?.count == 1, "recognises forwarded mail", r.forwarded)

    // 有本机大模型时
    func again(_ read: @escaping (SourceDoc) throws -> Reading) async -> ScanReport {
        let x = Scanner(config: cfg, processed: [], claude: nil, secret: { $0 == "mail:" + ids[0] ? "good" : "bad" }, saveSecret: { _, _ in }, progress: { _ in })
        x.client = s.client; x.reader = { d, _, _ in try read(d) }
        return await x.run(now: day("2026-12-24 12:00"))
    }
    var asked: [String] = []
    let good = await again { asked.append($0.title); return Reading(.personal, [$0.title.contains("组会") ? Finding(.meeting, "组会", "2026-12-28 14:00") : Finding(.appointment, "牙医", "2026-12-29 10:00")]) }
    check(asked.sorted() == ["牙医预约", "组会改期"] && good.found.map(\.title) == ["看牙医", "组会"] || good.found.map(\.title) == ["组会", "看牙医"], "model: reads what is not advertising, and names it", (asked, good.found.map(\.title)))
    check(good.found.allSatisfy { $0.sure == true && $0.mail?.text.isEmpty == false } && good.understood == 2 && !good.busy && good.processed.count == 3, "model: certain, with the mail kept", good.found.map(\.sure))
    let wait = await again { _ in throw LocalModel.Busy() }
    check(wait.found.isEmpty && wait.busy && wait.deferred == 2 && wait.processed.count == 1, "model is busy: the mails are left for the next scan", (wait.found.count, wait.deferred, wait.processed.count))
    // 内存吃紧：等一会儿还不行就留到下次；缓解了就接着读
    func pressed(_ answers: [Bool]) async -> ScanReport {
        var l = answers
        let x = Scanner(config: cfg, processed: [], claude: nil, secret: { $0 == "mail:" + ids[0] ? "good" : "bad" }, saveSecret: { _, _ in }, progress: { _ in })
        x.client = s.client; x.reader = { d, _, _ in Reading(.personal, [Finding(.meeting, "组会", "2026-12-28 14:00")]) }; x.patience = 0.01; x.tight = { l.isEmpty ? false : l.removeFirst() }
        return await x.run(now: day("2026-12-24 12:00"))
    }
    let never = await pressed(Array(repeating: true, count: 20)), soon = await pressed([true, false])
    check(never.understood == 0 && never.busy && never.deferred == 2 && never.processed.count == 1, "memory is tight: the model is not used, the mails wait", (never.understood, never.deferred))
    check(soon.understood == 2 && !soon.busy && soon.processed.count == 3, "memory is fine again after a moment: goes on", (soon.understood, soon.deferred))
    let hard = await again { _ in throw LocalModel.Unreadable() }
    check(hard.found.map(\.title) == r.found.map(\.title) && hard.processed.count == 3 && hard.found.allSatisfy { $0.sure != true }, "model cannot read a mail: the old rules are used", hard.found.map(\.title))
}
