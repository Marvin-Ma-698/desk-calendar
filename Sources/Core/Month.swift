import Foundation

/// 月历里一周的排法。每格从上到下是一行一行的：跨天的日程是连续的色条，在每一天都占同一行；其他日程填进空着的行；放不下时最后一行写“还有几个”。
public struct WeekPlan: Equatable {
    public struct Bar: Equatable { public var item: Int, first: Int, last: Int, row: Int }
    /// 画得下的色条
    public var bars: [Bar] = []
    /// 每天：前几条单行日程各在第几行
    public var lines = [[Int]](repeating: [], count: 7)
    /// 每天没画出来的条数
    public var more = [Int](repeating: 0, count: 7)
}

/// bars：每条色条从第几天到第几天（0...6）；lines：每天有几条单行日程；rows：每格放得下几行
public func planWeek(bars: [(first: Int, last: Int)], lines: [Int], rows: Int) -> WeekPlan {
    var p = WeekPlan(), ends: [Int] = [], row = [Int](repeating: 0, count: bars.count)
    // 先排开始早的，同一天开始的先排长的
    for i in bars.indices.sorted(by: { (bars[$0].first, -bars[$0].last, $0) < (bars[$1].first, -bars[$1].last, $1) }) {
        let r = ends.firstIndex { $0 < bars[i].first } ?? ends.count
        if r == ends.count { ends.append(bars[i].last) } else { ends[r] = bars[i].last }
        row[i] = r
    }
    func on(_ d: Int) -> [Int] { bars.indices.filter { bars[$0].first <= d && d <= bars[$0].last } }
    // 放不下的日子，最后一行留给“还有几个”
    var full = (0..<7).map { d in max(on(d).count + lines[d], (on(d).map { row[$0] }.max() ?? -1) + 1) > rows }
    var shown = Set(bars.indices.filter { row[$0] < rows })
    for i in bars.indices where row[i] == rows - 1 && (bars[i].first...bars[i].last).contains(where: { full[$0] }) {
        shown.remove(i)
        for d in bars[i].first...bars[i].last { full[d] = true }
    }
    p.bars = bars.indices.filter(shown.contains).map { .init(item: $0, first: bars[$0].first, last: bars[$0].last, row: row[$0]) }
    for d in 0..<7 {
        let taken = Set(on(d).filter(shown.contains).map { row[$0] })
        p.lines[d] = Array((0..<max(0, full[d] ? rows - 1 : rows)).filter { !taken.contains($0) }.prefix(lines[d]))
        p.more[d] = on(d).count + lines[d] - taken.count - p.lines[d].count
    }
    return p
}

/// 月历里一周的色块。有事的日子整格涂满：一条占整格，几条上下平分；跨天的把经过的几格连成一块，在每一天都占同样的位置。
public struct TilePlan: Equatable {
    /// 第 first 到 last 天，y 从格子顶端算起。top：这一块包着写日期的那一行，文字要让开
    public struct Block: Equatable { public var item: Int, first: Int, last: Int, y: Double, height: Double, top: Bool }
    public var bars: [Block] = []
    public var lines = [[Block]](repeating: [], count: 7)
    /// 每天没画出来的条数
    public var more = [Int](repeating: 0, count: 7)
}

/// bars：跨天的从第几天到第几天（0...6）；lines：每天另外有几条；height：格子多高；head：写日期的那一行多高；least：一条至少多高；keep：这几天写日期的那一行要露出来（今天和公共假期）
public func planTiles(bars: [(first: Int, last: Int)], lines: [Int], height: Double, head: Double, gap: Double, least: Double, keep: Set<Int> = []) -> TilePlan {
    let most = max(0, Int((height - head + gap) / (least + gap)))
    var p = TilePlan(), ends: [Int] = [], row = [Int](repeating: 0, count: bars.count)
    // 先排开始早的，同一天开始的先排长的
    for i in bars.indices.sorted(by: { (bars[$0].first, -bars[$0].last, $0) < (bars[$1].first, -bars[$1].last, $1) }) {
        let r = ends.firstIndex { $0 < bars[i].first } ?? ends.count
        if r == ends.count { ends.append(bars[i].last) } else { ends[r] = bars[i].last }
        row[i] = r
    }
    let shown = bars.indices.filter { row[$0] < most }
    var free = [[Int]](repeating: [], count: 7), used = [[Int]](repeating: [], count: 7), rows = [Int](repeating: 0, count: 7), open = (0..<7).map(keep.contains)
    for d in 0..<7 {
        let on = bars.indices.filter { bars[$0].first <= d && d <= bars[$0].last }, taken = Set(on.filter(shown.contains).map { row[$0] })
        free[d] = (0..<most).filter { !taken.contains($0) }; used[d] = Array(free[d].prefix(lines[d]))
        rows[d] = (taken.union(used[d]).max() ?? -1) + 1
        p.more[d] = on.count - taken.count + lines[d] - used[d].count
    }
    // 被同一块连着的几天，行数要一样，块才接得上
    var again = true
    while again {
        again = false
        for i in shown {
            let days = bars[i].first...bars[i].last, n = days.map { rows[$0] }.max()!, o = days.contains { open[$0] }
            for d in days where rows[d] != n || open[d] != o { rows[d] = n; open[d] = o; again = true }
        }
    }
    /// 第 d 天第 a 到 b 行占的位置
    func place(_ d: Int, _ a: Int, _ b: Int) -> (y: Double, height: Double, top: Bool) {
        let u = (height - head - gap * Double(rows[d] - 1)) / Double(rows[d]), top = a == 0 && !open[d], y = top ? 0 : head + Double(a) * (u + gap)
        return (y, head + Double(b) * (u + gap) + u - y, top)
    }
    p.bars = shown.map { let q = place(bars[$0].first, row[$0], row[$0]); return .init(item: $0, first: bars[$0].first, last: bars[$0].last, y: q.y, height: q.height, top: q.top) }
    for d in 0..<7 where rows[d] > 0 {
        // 连在一起的空行，由排在里面的几条平分
        let inside = free[d].filter { $0 < rows[d] }
        var i = 0
        while i < inside.count {
            var j = i
            while j + 1 < inside.count, inside[j + 1] == inside[j] + 1 { j += 1 }
            let here = used[d].filter { (inside[i]...inside[j]).contains($0) }.count, before = used[d].filter { $0 < inside[i] }.count
            if here > 0 {
                let q = place(d, inside[i], inside[j]), h = q.top ? head : 0, u = (q.height - h - gap * Double(here - 1)) / Double(here)
                for n in 0..<here { p.lines[d].append(.init(item: before + n, first: d, last: d, y: q.y + (n == 0 ? 0 : h + Double(n) * (u + gap)), height: n == 0 ? h + u : u, top: q.top && n == 0)) }
            }
            i = j + 1
        }
    }
    return p
}

/// 农历日期：平时是“初二”，每月第一天写月份
public enum Lunar {
    private static let ones = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十"]
    private static let months = ["正月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "冬月", "腊月"]
    private static func parts(_ d: Date) -> (month: String, day: Int) {
        var c = Calendar(identifier: .chinese); c.timeZone = .current
        let p = c.dateComponents([.month, .day], from: d)
        return ((p.isLeapMonth == true ? "闰" : "") + months[((p.month ?? 1) - 1) % 12], p.day ?? 1)
    }
    private static func name(_ n: Int) -> String {
        switch n {
        case ...10: "初" + ones[n - 1]
        case ..<20: "十" + ones[n - 11]
        case 20: "二十"
        case ..<30: "廿" + ones[n - 21]
        default: "三十"
        }
    }
    public static func short(_ d: Date) -> String { let p = parts(d); return p.day == 1 ? p.month : name(p.day) }
    public static func full(_ d: Date) -> String { let p = parts(d); return p.month + name(p.day) }
}
