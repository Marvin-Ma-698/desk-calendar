import Core
import Foundation

/// 用 Claude 读邮件：当地时间换算、核对原文里的时间、机票以程序核对过的为准
func claudeMailTests() async {
    func ev(_ doc: Int, _ title: String, _ start: String, _ end: String?, _ zone: String?, _ endZone: String? = nil, settled: Bool = true, confidence: String = "high", allDay: Bool = false) -> [String: Any] {
        ["doc": doc, "title": title, "start": start, "end": end ?? NSNull(), "zone": zone ?? NSNull(), "end_zone": endZone ?? NSNull(), "all_day": allDay, "location": NSNull(), "notes": NSNull(), "confidence": confidence, "settled": settled] as [String: Any]
    }
    let events = [ev(0, "坐飞机到台北", "2027-01-09T09:40", "2027-01-09T12:30", "Asia/Tokyo", "Asia/Taipei"), ev(0, "住桃园示例酒店", "2027-01-09T00:00", "2027-01-11T00:00", nil, allDay: true),
                  ev(1, "面试：示例科技", "2027-01-11T14:00", "2027-01-11T15:00", "Asia/Shanghai"), ev(1, "复试", "2027-01-13T14:00", nil, "Asia/Shanghai"), ev(2, "说明会", "2027-01-15T10:00", nil, nil, settled: false),
                  ev(2, "说不准的会", "2027-01-15T10:00", nil, nil, confidence: "low")]
    let srv = await httpFake(200, ["stop_reason": "end_turn", "usage": ["input_tokens": 1, "output_tokens": 1], "content": [["type": "text", "text": String(decoding: try! JSONSerialization.data(withJSONObject: ["events": events]), as: UTF8.self)]]])
    let c = ClaudeExtractor(key: "k", model: "claude-opus-5-6", base: "http://127.0.0.1:\(srv.l.port!.rawValue)", tz: TimeZone(identifier: "Asia/Tokyo")!)
    func doc(_ k: String, _ t: String, _ body: String) -> ClaudeExtractor.Item { .init(doc: SourceDoc(key: k, kind: .mail, title: t, date: now, text: t + "\n" + body, link: ""), snippets: DateFinder().snippets(in: body, reference: now, now: now, requireKeyword: false).items) }
    let trip = doc("a", "机票预订成功", "您的订单已成功预订。\n2027年1月9日 东京 - 台北\n09:40 NRT 成田国际机场 T2\n示例航空 XX101\n12:30 TPE 桃园国际机场 T1\n桃园示例酒店 2027-01-09 入住 2027-01-11 离店")
    let items = [trip, doc("b", "面试邀请", "请参加 1月11日 14:00-15:00 的线上面试。"), doc("c", "说明会", "1月15日 10:00 召开说明会，欢迎参加。")]
    guard let (l, _) = try? await c.extract(items, now: now) else { check(false, "claude reads mail"); return }
    func at(_ t: String, _ z: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: z); f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: t)! }
    check(l.count == 6 && l[0].start == at("2027-01-09 09:40", "Asia/Tokyo") && l[0].end == at("2027-01-09 12:30", "Asia/Taipei") && l[0].sure == true, "claude: each time in its own zone", l.first as Any)
    check(l[1].allDay && l[1].sure == true && l[1].end == at("2027-01-11 00:00", "Asia/Tokyo"), "claude: a stay", l[1])
    check(l[2].start == at("2027-01-11 15:00", "Asia/Tokyo") && l[2].sure == true && l[2].mail?.text.contains("线上面试") == true, "claude: an interview in Chinese time", l[2])
    check(l[3].sure == false && l[3].hint?.contains("时间") == true, "claude: a time that is not in the mail is not added by itself", l[3])
    check(l[4].sure == false && l[5].sure == false && l[4].hint != nil, "claude: open or doubtful things wait for the user", (l[4], l[5]))
    check(srv.seen.contains("end_zone") && srv.seen.contains("坐飞机去巴黎"), "claude: naming rules are sent")
}
