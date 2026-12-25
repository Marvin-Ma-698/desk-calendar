import AppKit

/// 桌面上的时间。只在看得见桌面时每分钟走一次；桌面被挡住时停下，不唤醒处理器，露出来时马上对准。
@MainActor final class Clock: ObservableObject {
    @Published private(set) var now = Date()
    private var timer: Timer?
    var running: Bool { timer != nil }

    func run(_ on: Bool) {
        timer?.invalidate(); timer = nil
        guard on else { return }
        now = Date()
        let next = Calendar.current.nextDate(after: now, matching: DateComponents(second: 0), matchingPolicy: .nextTime)!
        let t = Timer(fire: next, interval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.set(Date()) } }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
    func set(_ d: Date) { now = d }
}
