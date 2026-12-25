import Foundation

/// 交给扫描进程的任务。密码经管道传过去，不会出现在命令行里
public struct ScanJob: Codable, @unchecked Sendable {
    public var config: ScanConfig, processed: Set<String>, secrets: [String: String], claudeKey: String?
    /// 用本机大模型读邮件
    public var understand = true
    public init(config: ScanConfig, processed: Set<String>, secrets: [String: String], claudeKey: String?, understand: Bool = true) {
        self.understand = understand; self.config = config; self.processed = processed; self.secrets = secrets; self.claudeKey = claudeKey
    }
}

/// 扫描进程发回来的消息。file：马上要读这个文件；secret：要保存的新密码（微软登录会定期换）
public enum ScanMessage: Codable { case progress(String), mail(String, MailEvent), file(String), secret(String, String), done(ScanReport) }

/// 扫描进程没有给出结果就结束了
public struct ScanStopped: Error {
    /// 当时正在读的文件
    public let file: String?
}

/// 扫描放在单独的进程里做：读 PDF 和 Word 要用一两百 MB 内存，进程一结束就全部还给系统；
/// 万一某个文件把系统的解析器弄崩，也不会连累壁纸。
public enum ScanWorker {
    public static let flag = "--scan-worker"

    /// 在扫描进程里运行：从标准输入读任务，把进展和结果写到标准输出
    public static func main() async {
        // 系统的解析器有时会往标准输出打印东西，会弄乱结果，所以把原来的通道留给自己用
        let out = FileHandle(fileDescriptor: dup(1)), lock = NSLock()
        dup2(open("/dev/null", O_WRONLY), 1)
        guard let job: ScanJob = receive(.standardInput) else { return }
        // 主程序退出了，扫描也就不用做完
        Thread.detachNewThread { _ = read(.standardInput, 1); exit(0) }
        func send(_ m: ScanMessage) { lock.withLock { ScanWorker.send(m, out) } }
        let s = Scanner(config: job.config, processed: job.processed, claude: job.claudeKey.map { ClaudeExtractor(key: $0, model: job.config.model) }, secret: { job.secrets[$0] },
                        saveSecret: { send(.secret($0, $1)) }, progress: { send(.progress($0)) }, onMail: { send(.mail($0, $1)) })
        s.onFile = { send(.file($0)) }
        if job.understand && job.claudeKey == nil && LocalModel.problem == nil { s.reader = LocalModel.read }
        send(.done(await s.run()))
    }

    /// 启动扫描进程，等它做完。background：自动扫描时用，只占用省电的核心，也不和别的程序抢磁盘。
    /// patience：一个文件读了这么多秒还没读完，就当作卡死，结束扫描进程
    public static func run(_ job: ScanJob, _ program: URL, _ arguments: [String] = [flag], background: Bool, patience: Double = 180, on: @MainActor (ScanMessage) -> Void) async throws -> ScanReport {
        let p = Process(), i = Pipe(), o = Pipe()
        p.executableURL = program; p.arguments = arguments; p.qualityOfService = background ? .background : .utility
        p.standardInput = i; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        _ = fcntl(i.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) // 对方已经结束时，写入只返回错误，不会让整个 app 退出
        try p.run()
        let messages = AsyncStream<ScanMessage> { c in
            Thread.detachNewThread {
                send(job, i.fileHandleForWriting)
                while let m: ScanMessage = receive(o.fileHandleForReading) { c.yield(m) }
                c.finish()
            }
        }
        var file: String?, report: ScanReport?, stuck: DispatchWorkItem?
        for await m in messages {
            stuck?.cancel()
            switch m {
            case .file(let f):
                file = f.isEmpty ? nil : f
                guard file != nil else { break }
                let w = DispatchWorkItem { p.terminate() }; stuck = w
                DispatchQueue.global().asyncAfter(deadline: .now() + patience, execute: w)
            case .done(let r): report = r
            default: await on(m)
            }
        }
        stuck?.cancel()
        try? i.fileHandleForWriting.close()
        guard let report else { throw ScanStopped(file: file) }
        return report
    }

    // 每条消息：4 个字节的长度，后面是 JSON
    static func send<T: Encodable>(_ v: T, _ h: FileHandle) {
        guard let d = try? JSONEncoder().encode(v) else { return }
        var n = UInt32(d.count).littleEndian
        try? h.write(contentsOf: Data(bytes: &n, count: 4) + d)
    }
    static func receive<T: Decodable>(_ h: FileHandle) -> T? {
        guard let a = read(h, 4) else { return nil }
        let n = a.reversed().reduce(0) { $0 << 8 | Int($1) }
        return read(h, n).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
    /// 正好读 n 个字节；对方关掉了就返回 nil
    static func read(_ h: FileHandle, _ n: Int) -> Data? {
        var d = Data()
        while d.count < n { guard let x = try? h.read(upToCount: n - d.count), !x.isEmpty else { return nil }; d.append(x) }
        return d
    }
}
