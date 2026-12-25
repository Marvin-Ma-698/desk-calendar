import Core
import Foundation

/// 课表和表格。课名、老师、公司都是编的
func lessonTests() {
    let own = Lessons.school; Lessons.school = .usual; defer { Lessons.school = own }
    let finder = DateFinder(), jst = TimeZone(identifier: "Asia/Tokyo")!, now = at("2026-12-24 20:00", jst)
    func at(_ s: String, _ z: TimeZone) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = z; f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)! }
    func show(_ l: [Candidate], _ z: TimeZone) -> [String] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = z; f.dateFormat = "MM-dd HH:mm"; let e = DateFormatter(); e.locale = f.locale; e.timeZone = z; e.dateFormat = "HH:mm"
        return l.map { ($0.allDay ? String(f.string(from: $0.start).prefix(5)) : f.string(from: $0.start) + "–" + e.string(from: $0.end)) + " " + $0.title + ($0.location.isEmpty ? "" : " @" + $0.location) + ($0.sure == true ? "" : " ?") }
    }
    func doc(_ title: String, _ text: String, _ day: String = "2026-10-20 12:00") -> SourceDoc { SourceDoc(key: "file|/x/\(title)|1|2", kind: .file, title: title, date: at(day, jst), text: text, link: "/x/\(title)") }
    func plan(_ d: SourceDoc, _ t: Date) -> Lessons.Plan? { Lessons.read(d, finder.moments(in: d.text, reference: d.date, now: t), t) }

    let form = """
    履修登録の一覧(控え)
    2026/10/09
    ※この一覧の内容は、まだ確定していません。
    確定するのは 10/22(木) 12:00 です。
    曜時限 コード 対象 開講期 科目名
    火2 H101000 全専攻 後期 (文(院) ) 都市計画論 山田 太郎 1.5
    金2 H102M00 全専攻 後期 (文(院) ) データ・デザイン論 佐藤 花子 1.5
    月3 H103000 全専攻 後期 (文(院) ) 統計学(基礎) 鈴木 一郎 1.5
    火1 H104000 全専攻 前期 (文(院) ) 建築史 田中 二郎 1.5
    集中 H914000 全専攻 後期集中(文(院) ) 特別講義Ⅲ(造園) 高橋 三郎 1
    (1/1)
    """
    let weekly = plan(doc("touroku.pdf", form), now)!
    check(show(weekly.found.filter { $0.title.hasSuffix("デザイン論") }, jst) == ["12-25", "01-08", "01-15", "01-22", "01-29"].map { $0 + " 10:40–12:10 上课：データ・デザイン論" }, "weekly class until the last day of term, not in the winter break", show(weekly.found, jst))
    check(show(weekly.found.filter { $0.title.contains("統計") }, jst) == ["12-28", "01-04", "01-18", "01-25"].map { $0 + " 13:00–14:30 上课：統計学(基礎)" }, "a holiday Monday has no class", show(weekly.found, jst))
    check(!weekly.found.contains { $0.title.contains("建築史") || $0.title.contains("特別講義") }, "last term and block courses are not weekly classes")
    check(weekly.found.allSatisfy { $0.weekly != nil && $0.notes.contains("推算") && $0.notes.contains("上课到1月31日") && $0.zone == "Asia/Tokyo" }, "weekly classes say that they are worked out")
    check(plan(doc("touroku.pdf", form), at("2027-02-01 09:00", jst))!.found.isEmpty, "no classes after the end of term")
    check(show(plan(doc("touroku.pdf", form), at("2027-01-29 09:00", jst))!.found, jst) == ["01-29 10:40–12:10 上课：データ・デザイン論"] && plan(doc("touroku.pdf", form), at("2027-01-29 11:00", jst))!.found.isEmpty, "a class that has begun is not listed")

    let sheet = """
    令和８年度　大学院授業　都市計画論

    開講日時：　後期火曜２限（毎週）
    教室：　　C2棟101号室：対面
    単位：　　1.5

    講義日程（予定）
    １０月　６日　　　休講
    １０月１３日　　　講義0　ガイダンス
    １２月２２日　　　演習1
    １月　５日　　　演習2
    １月１２日　　　休講
    １月１３日　　　演習3 
    １月１９日　　　
    １月２６日　　　予備日
    """
    let dated = plan(doc("都市計画論2026講義日程.docx", sheet, "2026-10-14 10:00"), now)!
    check(show(dated.found, jst) == ["01-05 10:40–12:10 上课：都市計画論 演習2 @C2棟101号室", "01-13 10:40–12:10 上课：都市計画論 演習3 @C2棟101号室 ?", "01-19 10:40–12:10 上课：都市計画論 @C2棟101号室"], "a list of dates: no cancelled or spare days, another weekday is asked", show(dated.found, jst))
    check(plan(doc("日程.docx", sheet, "2026-10-14 10:00"), now)?.found.first?.title == "上课：都市計画論 演習2", "course name from the first line")
    check(plan(doc("x.pdf", "後期火曜2限\n第1回 1月19日 13:00–14:30 講義\n第2回 1月19日 14:45–16:15 講演\n第3回 1月20日 10:00–11:30 講義\n特別講義 日程"), now) == nil, "dates with their own times are left to the model")
    check(plan(doc("会议.docx", "组会安排\n1月6日 张三\n1月13日 李四\n1月20日 王五"), now) == nil && plan(doc("a.md", "火曜2限の授業について相談した"), now) == nil, "other lists are not timetables")

    // 两份都读过：写明日期的那门课以它为准，不管哪份先读到
    for swap in [false, true] {
        var st = ScanState(); let a = ScanReport.of(weekly), b = ScanReport.of(dated)
        for r in swap ? [b, a] : [a, b] { st.take(r) }
        let l = show(st.candidates.filter { $0.title.contains("都市計画") }.sorted { $0.start < $1.start }, jst)
        check(l.count == 3 && l[0].contains("演習2") && !l.contains { $0.hasPrefix("01-12") } && st.candidates.contains { $0.title.hasSuffix("デザイン論") }, "the list of dates replaces the weekly guess, first or second: \(swap)", l)
        // 日程表里今后没有课了，也不再推算
        var late = ScanState(); late.courses = st.courses; late.take(ScanReport.of(weekly))
        check(!late.candidates.contains { $0.title.contains("都市計画") }, "still known after the list has run out")
    }

    // 表格：有“截止日期”一栏的，只列还没做完的
    let table = [["求职进度"], ["编号", "公司", "岗位", "截止日期", "投递日期", "状态", "备注"], ["1", "甲公司 (Alpha)", "研究员（南京）", "2027-01-05", "-", "待投递", "2027-09-01入职"], ["2", "乙公司", "质量", "2027-01-05", "", "准备材料", ""],
                 ["3", "丙公司", "管培", "2027-01-08", "2026-12-20", "", ""], ["4", "丁公司", "管培", "2027-01-08", "", "已提交", ""], ["5", "戊公司", "管培", "46410", "", "", "Excel 自己的日期"], ["6", "己公司", "管培", "2026-10-01至2027-09-30毕业可投", "", "", ""],
                 ["7", "庚公司", "管培", "9月30日", "", "", ""], ["8", "辛公司", "管培", "1月12日 17:00", "-", "", ""], ["9", "壬公司", "管培", "面议", "", "", ""]].map { $0.joined(separator: "\t") }.joined(separator: "\n")
    let here = TimeZone.current, due = Sheets.dues(doc("进度表.xlsx", table, "2026-12-24 10:00"), finder, now)
    check(show(due, here) == ["01-05 截止：甲公司 研究员", "01-05 截止：乙公司 质量", "01-23 截止：戊公司 管培", "01-12 17:00–17:30 截止：辛公司 管培"], "open rows of a table with a deadline column", show(due, here))
    var st = ScanState(); var r = ScanReport(); r.found = due; r.processed = ["file|/x/进度表.xlsx|1|2"]; st.take(r)
    check(st.candidates.count == 4, "two things due on one day are both kept", show(st.candidates, here))
    r.found = [due[1]]; r.found[0].sourceKey = "file|/x/进度表.xlsx|9|9"; r.processed = ["file|/x/进度表.xlsx|9|9"]; st.take(r)
    check(show(st.candidates, here) == ["01-05 截止：乙公司 质量"], "a changed file replaces what is still waiting", show(st.candidates, here))
    check(Sheets.dues(doc("岗位汇总.xlsx", "公司\t岗位\t截止日期\n甲\t研究\t2027-01-05"), finder, now).isEmpty && Sheets.dues(doc("实验.xlsx", "样品\t日期\nA\t2027-01-05"), finder, now).isEmpty, "a list of openings or samples is not a to-do list")
    check(show(Sheets.dues(doc("作业.xlsx", "作业\t截止时间\n第三次报告\t2027-01-15 23:59"), finder, now), here) == ["01-15 23:59–00:29 截止：第三次报告"], "a list of tasks needs no status")
    check(Sheets.isCopy("进度表_备份-20261102.xlsx") && Sheets.isCopy("backup_清单.xlsx") && !Sheets.isCopy("进度表.xlsx"), "copies are skipped")

    // 真的 .xlsx：zip 里有存储的，也有压缩的
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("desk-\(ProcessInfo.processInfo.processIdentifier).xlsx"); defer { try? FileManager.default.removeItem(at: u) }
    let shared = "<sst xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><si><t>任务</t></si><si><r><t>截止</t></r><r><t>日期</t></r><rPh sb=\"0\" eb=\"1\"><t>シメキリ</t></rPh></si><si><t>交 &lt;报告&gt;</t></si></sst>"
    let page = "<worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\"><sheetData><row r=\"1\"><c r=\"A1\" t=\"s\"><v>0</v></c><c r=\"C1\" t=\"s\"><v>1</v></c></row><row r=\"2\"><c r=\"A2\" t=\"s\"><v>2</v></c><c r=\"C2\"><v>46410.5</v></c></row><row r=\"3\"><c r=\"A3\" t=\"inlineStr\"><is><t>填表</t></is></c><c r=\"C3\" t=\"inlineStr\"><is><t>2027-01-06</t></is></c></row></sheetData></worksheet>"
    try? zip(["xl/sharedStrings.xml": (shared, true), "xl/worksheets/sheet1.xml": (page, false), "xl/theme.xml": ("x", false)]).write(to: u)
    let read = FileSource.load(u, modified: now, key: "k")
    check(read?.text == "任务\t\t截止日期\n交 <报告>\t\t46410.5\n填表\t\t2027-01-06", "an xlsx file is read cell by cell", read?.text ?? "nil")
    check(read.map { show(Sheets.dues($0, finder, now), here) } == ["01-23 12:00–12:30 截止：交 <报告>", "01-06 截止：填表"], "dates in Excel's own format and as text", read.map { show(Sheets.dues($0, finder, now), here) } ?? [])
    try? Data("不是表格".utf8).write(to: u); check(FileSource.load(u, modified: now, key: "k") == nil, "a broken xlsx file is skipped")
    var bad = [UInt8](zip(["xl/worksheets/sheet1.xml": (page, true)])); var g = SystemRandomNumberGenerator()
    for _ in 0..<400 { let i = Int.random(in: 0..<bad.count, using: &g), old = bad[i]; bad[i] = .random(in: 0...255, using: &g); try? Data(bad).write(to: u); _ = Sheets.text(u); bad[i] = old }
    check(true, "damaged xlsx files do not crash")
}
private extension ScanReport { static func of(_ p: Lessons.Plan) -> ScanReport { var r = ScanReport(); r.found = p.found; r.courses = p.course.map { [$0] }; r.processed = Set(p.found.map(\.sourceKey)); return r } }

/// 最简单的 zip。true 是压缩过的
private func zip(_ files: [String: (String, Bool)]) -> Data {
    var out = Data(), list = Data()
    func put(_ d: inout Data, _ l: [(Int, Int)]) { for (v, k) in l { for i in 0..<k { d.append(UInt8(v >> (8 * i) & 255)) } } }
    for (name, f) in files {
        let raw = Data(f.0.utf8), body: Data = f.1 ? (try! (raw as NSData).compressed(using: .zlib)) as Data : raw, at = out.count, m = f.1 ? 8 : 0, l = name.utf8.count
        put(&out, [(0x04034b50, 4), (20, 2), (0, 2), (m, 2), (0, 8), (body.count, 4), (raw.count, 4), (l, 2), (0, 2)]); out.append(contentsOf: name.utf8); out.append(body)
        put(&list, [(0x02014b50, 4), (20, 2), (20, 2), (0, 2), (m, 2), (0, 8), (body.count, 4), (raw.count, 4), (l, 2), (0, 12), (at, 4)]); list.append(contentsOf: name.utf8)
    }
    let at = out.count; out.append(list)
    put(&out, [(0x06054b50, 4), (0, 4), (files.count, 2), (files.count, 2), (list.count, 4), (at, 4), (0, 2)])
    return out
}
