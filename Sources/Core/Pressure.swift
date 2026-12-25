import Darwin

/// 系统自己判断的内存压力，也就是“活动监视器”里的绿、黄、红
public enum Pressure {
    /// 1 是绿，2 是黄，4 是红
    public static var level: Int {
        var level: Int32 = 1, size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? Int(level) : 1
    }
    /// 黄或红。本机大模型要占两三个 GB，这时候再用它，电脑会变卡
    public static var tight: Bool { level > 1 }
}
