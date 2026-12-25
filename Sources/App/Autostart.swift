import Foundation
import ServiceManagement

/// 登录后自动显示壁纸；意外退出时由系统重新启动。
/// 用 LaunchAgent 而不用“登录项”，因为登录项在 app 崩溃后不会再启动它。
enum Autostart {
    static let label = "local.deskcalendar.app"
    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    /// 只有放在“应用程序”里才设置，免得指向以后会删掉的编译目录
    static var possible: Bool { Bundle.main.bundlePath.contains("/Applications/") }
    static var enabled: Bool { FileManager.default.fileExists(atPath: file.path) }

    static func job(_ executable: String) -> NSDictionary {
        ["Label": label, "ProgramArguments": [executable, "--login"], "RunAtLoad": true,
         "KeepAlive": ["SuccessfulExit": false], // 从菜单退出算正常结束，不会再启动
         "ProcessType": "Interactive", "LimitLoadToSessionType": "Aqua", "AssociatedBundleIdentifiers": label]
    }
    /// 返回是否真的写了。内容没变就不动它，免得系统又弹一次“后台项目”通知。
    @discardableResult
    static func write(_ job: NSDictionary, to f: URL) throws -> Bool {
        guard NSDictionary(contentsOf: f) != job else { return false }
        try FileManager.default.createDirectory(at: f.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0).write(to: f, options: .atomic)
        return true
    }

    static func set(_ on: Bool) throws {
        UserDefaults.standard.set(on, forKey: "autostart")
        guard on else { if enabled { try FileManager.default.removeItem(at: file) }; return }
        try write(job(Bundle.main.executablePath!), to: file)
    }

    /// 默认开启，用户在设置里关掉后不再自动写回
    static func ensure() {
        // 旧版用的是“登录项”，留着会在登录时启动两次
        if SMAppService.mainApp.status == .enabled { try? SMAppService.mainApp.unregister() }
        if possible && UserDefaults.standard.object(forKey: "autostart") as? Bool ?? true { try? set(true) }
    }

    /// 同一时间只运行一个：自动启动和手动打开可能撞在一起。锁在进程结束时自动释放。
    static func isOnlyInstance(_ dir: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("DeskCalendar")) -> Bool {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fd = open(dir.appendingPathComponent("running.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        return fd < 0 || flock(fd, LOCK_EX | LOCK_NB) == 0
    }
}
