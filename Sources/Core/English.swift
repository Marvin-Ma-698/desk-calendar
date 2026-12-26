import Foundation

/// 界面的英文。每行一句：中文 ⇒ English。两边的 %1、%2 是同一处内容，\n 是换行，␣ 是开头或结尾的空格；
/// {1|event|events} 按 %1 的数字选单数或复数。少了哪一句、多了哪一句，SelfTest 会说出来
enum English {
    static let all: [String: String] = Dictionary(lines.compactMap(pair), uniquingKeysWith: { a, _ in a })
    static let lines = [desktop, window, mail, settings, assistant, reading, names, Extra.english].flatMap { $0.split(separator: "\n") }
    static func pair(_ line: Substring) -> (String, String)? {
        let p = line.components(separatedBy: " ⇒ ").map { $0.replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "␣", with: " ") }
        return p.count == 2 ? (p[0], p[1]) : nil
    }

    /// 桌面上的卡片和月历
    private static let desktop = #"""
    没有找到 Claude Code ⇒ Claude Code not found
    这次没有读到新的额度： ⇒ Usage could not be updated this time:␣
    天气 app ⇒ Weather app
    加上夜间模式 ⇒ Add a night mode
    网站 ⇒ Website
    修首页排版 ⇒ Fix the homepage layout
    等你批准 ⇒ Needs approval
    数据看板 ⇒ Dashboard
    统计脚本 ⇒ Stats script
    记账本 ⇒ Budget app
    导出表格 ⇒ Export to a spreadsheet
    博客 ⇒ Blog
    整理旧文章 ⇒ Tidy up old posts
    已恢复 ⇒ Reset
    %1 恢复 ⇒ Resets %1
    明天␣ ⇒ Tomorrow␣
    %1 个在等你 ⇒ %1 waiting for you
    %1 个在运行 ⇒ %1 running
    ， ⇒ ,␣
    %1 分 ⇒ %1 min
    %1 小时 ⇒ %1 h
    %1 天 ⇒ %1 {1|day|days}
    等你处理 ⇒ Waiting for you
    运行中 ⇒ Running
    运行 %1 ⇒ Running %1
    刚做完 ⇒ Just finished
    空闲 %1 ⇒ Idle %1
    空闲 ⇒ Idle
    还没开始的会话 ⇒ New session
    点一下切到这个工作区 ⇒ Click to switch to this workspace
    ␣额度 ⇒ ␣usage
    AI 额度 ⇒ AI usage
    正在更新 ⇒ Updating…
    %1 更新 ⇒ Updated %1
    点一下马上更新 ⇒ Click to update now
    %1 %2%3额度：还剩 %4%\n ⇒ %1 %2 usage%3: %4% left\n
    （%1） ⇒ ␣(%1)
    %1 恢复\n ⇒ Resets %1\n
    %1 读到 ⇒ As of %1
    AI 工作区 ⇒ AI workspaces
    全部 ⇒ All
    查看全部工作区 ⇒ View all workspaces
    没有开着的 AI 会话 ⇒ No open AI sessions
    \n点一下查看全部 ⇒ \nClick to view all
    另外 %1 个 ⇒ %1 more
    ，%1 个在等你 ⇒ , %1 waiting for you
    ，%1 个在运行 ⇒ , %1 running
    今天 ⇒ Today
    没有安排 ⇒ Nothing planned
    新建 ⇒ New
    放大 ⇒ Enlarge
    \n双击修改 ⇒ \nDouble-click to edit
    中国、日本假期 ⇒ China and Japan
    %1（%2） ⇒ %1 (%2)
    中国调休上班 ⇒ Workday in China (make-up)
    中国假期 ⇒ Holiday in China
    日本假期 ⇒ Holiday in Japan
    调休上班 ⇒ Make-up workday
    公共假期 ⇒ Public holiday
    班 ⇒ Work
    休 ⇒ Off
    日历权限没有打开。在系统设置里把“桌面日程”设为“完全访问”，这里就会显示你的日程。 ⇒ Calendar access is off. In System Settings, give “Desk Calendar” full access, and your events show up here.
    允许访问日历后，这里会显示你的日程。 ⇒ Once you allow access to the calendar, your events show up here.
    打开系统设置 ⇒ Open System Settings
    允许访问日历 ⇒ Allow calendar access
    新建日程 ⇒ New event
    有内容没有读到 ⇒ Some things could not be read
    自动加入了 %1 条 ⇒ Added %1 {1|event|events} automatically
    从邮件和文件里读到的，已经放进日历。点开可以查看、修改或撤销 ⇒ Found in mail and files and already added to the calendar. Click to view, edit or undo
    %1 条待确认 ⇒ %1 to confirm
    从邮件和文件里找到的日程，确认后才会加入日历 ⇒ Events found in mail and files are added to the calendar only after you confirm them
    还有 %1 个 ⇒ %1 more
    查看这一天的全部日程 ⇒ View all events for this day
    进行中 ⇒ Now
    接下来 ⇒ Coming up
    半年内没有安排 ⇒ Nothing planned for the next six months
    双击查看这一天 ⇒ Double-click to view this day
    问 AI，或贴截图加日程 ⇒ Ask AI, or paste a screenshot
    打开 AI 助手（⌃⌥A） ⇒ Open the assistant (⌃⌥A)
    管理邮箱 ⇒ Manage mailboxes
    设置 ⇒ Settings
    连接邮箱，找出邮件里的日程 ⇒ Connect a mailbox to find events in your mail
    前 12 个月 ⇒ Previous 12 months
    上个月 ⇒ Previous month
    后 12 个月 ⇒ Next 12 months
    下个月 ⇒ Next month
    月 ⇒ Month
    年 ⇒ Year
    外观 ⇒ Appearance
    主题、深浅、颜色和透明度 ⇒ Theme, light or dark, colors and transparency
    打开大窗口（⌃⌥D） ⇒ Open the main window (⌃⌥D)
    截止 ⇒ Due
    截止日 ⇒ Due date
    深浅 ⇒ Mode
    自动 ⇒ Auto
    浅色 ⇒ Light
    深色 ⇒ Dark
    主题色 ⇒ Accent color
    卡片透明 ⇒ Card transparency
    色块透明 ⇒ Tile transparency
    毛玻璃 ⇒ Frosted glass
    大小 ⇒ Size
    恢复默认 ⇒ Reset to default
    更多设置… ⇒ More settings…
    关掉（点别处也可以） ⇒ Close (or click anywhere else)
    关掉 ⇒ Close
    卡片透明度 ⇒ Card transparency
    日程色块透明度 ⇒ Event tile transparency
    点一下，改回跟着卡片一起变 ⇒ Click to change together with the cards again
    跟随 ⇒ Linked
    跟着卡片一起变透明。拖动滑块可以单独调 ⇒ Changes together with the cards. Drag the slider to set it on its own
    已用内存 %1% ⇒ Memory used %1%
    偏紧 ⇒ Tight
    很紧 ⇒ Very tight
    内存 ⇒ Memory
    看每个程序占多少内存，可以关掉不用的 ⇒ See how much memory each app uses, and quit the ones you don't need
    够用 ⇒ Fine
    偏紧，电脑可能会变慢 ⇒ Tight, the Mac may slow down
    很紧，关掉几个大的会好一些 ⇒ Very tight, quitting a few large ones will help
    已用 %1 / %2 GB ⇒ %1 / %2 GB used
    另有 %1 挪到了硬盘 ⇒ %1 moved to disk
    内存放不下时，系统把不常用的内容挪到硬盘上，切换程序时就会慢 ⇒ When memory runs short, the system moves less-used content to disk, so switching apps will be slower
    没有列出系统自己用的。程序的数字包含压缩和挪到硬盘的部分，所以加起来会超过已用内存。 ⇒ System processes are not listed. App figures include compressed and moved-to-disk parts, so the total can exceed the memory used.
    正在读取… ⇒ Reading…
    后台运行的程序 ⇒ Apps running in the background
    本 app ⇒ This app
    关闭%1 ⇒ Quit %1
    确定关闭 ⇒ Quit
    正在关闭… ⇒ Quitting…
    算了 ⇒ Cancel
    强制关闭 ⇒ Force quit
    里面有 %1 个 AI 会话%2，会一起停掉 ⇒ It has %1 AI {1|session|sessions}%2, which will stop too
    ，%1 个正在运行 ⇒ , %1 running
    还没关掉，可能在等你保存。强制关闭会丢掉没保存的内容 ⇒ Still open. It may be waiting for you to save. Force quitting loses unsaved changes
    端口 %1 ⇒ Port %1
    开了 %1 ⇒ Open for %1
    含 %1 个 AI 会话，占 %2 ⇒ Includes %1 AI {1|session|sessions}, using %2
    只有后台部分在运行 ⇒ Only its background part is running
    双击新建 ⇒ Double-click to add an event
    还有 %1 ⇒ %1 more
    切到这个工作区 ⇒ Switch to this workspace
    其他打开的窗口 ⇒ Other open windows
    切到这个窗口 ⇒ Switch to this window
    %1 个会话 ⇒ %1 {1|session|sessions}
    简洁 ⇒ Plain
    圣诞 ⇒ Christmas
    切回日历 ⇒ Back to calendar
    日历现在在桌面图标下面，点这里把它放回上面 ⇒ The calendar is now below the desktop icons. Click here to bring it back above.
    查看这个月 ⇒ View this month
    """#

    /// 大窗口、菜单，还有示例内容
    private static let window = #"""
    待确认列表读取失败，旧文件已备份为 %1 ⇒ The “To confirm” list couldn't be read. The old file was backed up as %1.
    待确认列表读取失败，这次运行的结果不会保存 ⇒ The “To confirm” list couldn't be read. Nothing found this time will be saved.
    无法保存待确认列表：%1 ⇒ Couldn't save the “To confirm” list: %1
    准备扫描 ⇒ Getting ready to scan
    没有读取钥匙串的权限，这次没有扫描。系统询问时请点“始终允许”。 ⇒ No permission to read the Keychain, so this scan didn't run. When the system asks, click “Always Allow”.
    钥匙串里没有 Claude API key，请在设置里重新填写。 ⇒ No Claude API key in the Keychain. Enter it again in Settings.
    扫描意外中断，下次会重新扫描 ⇒ The scan was interrupted. It will run again next time.
    “%1”没能读取，已经跳过 ⇒ Couldn't read “%1”, so it was skipped.
    读了 %1 封新邮件、%2 个文件 ⇒ Read %1 new {1|email|emails} and %2 {2|file|files}
    ，自动加入 %1 条 ⇒ , added %1 {1|event|events} automatically
    ，改好 %1 条的名字 ⇒ , renamed %1 {1|event|events}
    ，撤回 %1 条随你去不去的 ⇒ , removed %1 optional {1|event|events}
    ，新增 %1 条待确认 ⇒ , %1 new to confirm
    ；还有 %1 份留到下次 ⇒ ; %1 {1|item|items} left for next time
    ；%1 份内容日期太多，只看了前面一部分 ⇒ ; %1 {1|item|items} had too many dates, so only the start was checked
    ……请于当天准时参加，具体安排如下…… ⇒ …Please be there on time. The details are as follows…
    活动组 <events@example.org> ⇒ Events team <events@example.org>
    各位好：\n\n兹定于%1 %2 召开线上说明会，请准时参加。\n\n会议链接会在当天上午发到各位的邮箱。 ⇒ Hello everyone,\n\nThe online briefing is on %1 at %2. Please be on time.\n\nYou will get the meeting link by email that morning.
    线上说明会 ⇒ Online briefing
    【通知】线上说明会安排 ⇒ [Notice] Online briefing schedule
    截止：报销材料提交 ⇒ Due: Submit the expense report
    报销说明.pdf ⇒ Expenses.pdf
    坐飞机去巴黎 ⇒ Fly to Paris
    伦敦希思罗机场 T5 ⇒ London Heathrow Airport T5
    XX0123  19:30 伦敦希思罗机场 T5 → 22:20 巴黎戴高乐机场 T2（都是当地时间） ⇒ XX0123  19:30 London Heathrow Airport T5 → 22:20 Paris Charles de Gaulle Airport T2 (both local time)
    机票订单确认（附件：行程单） ⇒ Your trip is confirmed (itinerary attached)
    示例旅行网 <noreply@example.com> ⇒ Example Travel <noreply@example.com>
    您的机票已经订好！\n\n1: 伦敦 - 巴黎 | %1\n19:30 LHR 希思罗机场 T5\n示例航空 XX0123 | 经济舱\n22:20 CDG 戴高乐机场 T2 ⇒ Your flight is booked!\n\n1: London - Paris | %1\n19:30 LHR Heathrow Airport T5\nExample Air XX0123 | Economy\n22:20 CDG Charles de Gaulle Airport T2
    读了 12 封新邮件、34 个文件，自动加入 1 条，新增 2 条待确认 ⇒ Read 12 new emails and 34 files, added 1 event automatically, 2 new to confirm
    登录失败：授权码不对，或者已经在网页上删掉了 ⇒ Sign-in failed: the authorization code is wrong, or it was deleted on the website
    无法读取文件夹：Documents ⇒ Couldn't read folder: Documents
    （只读日历） ⇒ ␣(read-only calendar)
    （无标题） ⇒ (No title)
    已移动“%1” ⇒ Moved “%1”
    这条日程已经在别处改动，请重新打开后再改。 ⇒ This event was changed elsewhere. Reopen it, then try again.
    没有可写入的日历。 ⇒ No calendar to write to.
    保存失败：%1 ⇒ Couldn't save: %1
    这条日程已经不存在。 ⇒ This event no longer exists.
    删除失败：%1 ⇒ Couldn't delete: %1
    工作 ⇒ Work
    个人 ⇒ Personal
    中国节假日 ⇒ Holidays in China
    日本の祝日 ⇒ Holidays in Japan
    组会 ⇒ Team meeting
    三楼会议室 ⇒ Room 301
    和小林过一遍方案 ⇒ Plan review with Alex
    录音棚预约 ⇒ Studio booking
    二号棚 ⇒ Studio 2
    晚饭 ⇒ Dinner
    车站北口 ⇒ North exit of the station
    客户视频会议 ⇒ Client video call
    逛家具店 ⇒ Furniture shopping
    项目进度汇报 ⇒ Team presentation
    牙医复诊 ⇒ Dentist follow-up
    截止：季度报告 ⇒ Due: Quarterly report
    读书会 ⇒ Book club
    短途旅行 ⇒ Short trip
    期末考试 ⇒ Final exam
    交房租 ⇒ Pay rent
    月度汇报 ⇒ Sales presentation
    行业大会 ⇒ Industry conference
    暑假旅行 ⇒ Summer trip
    元旦 ⇒ New Year's Day
    元旦（休） ⇒ New Year's Day (day off)
    劳动节 ⇒ Labor Day
    劳动节（休） ⇒ Labor Day (day off)
    国庆节 ⇒ National Day
    国庆节（休） ⇒ National Day (day off)
    圣诞节 ⇒ Christmas
    春节（班） ⇒ Spring Festival (workday)
    春节 ⇒ Spring Festival
    春节（休） ⇒ Spring Festival (day off)
    端午节 ⇒ Dragon Boat Festival
    中秋节 ⇒ Mid-Autumn Festival
    元日 ⇒ New Year's Day
    建国記念の日 ⇒ National Foundation Day
    天皇誕生日 ⇒ Emperor's Birthday
    昭和の日 ⇒ Showa Day
    憲法記念日 ⇒ Constitution Day
    みどりの日 ⇒ Greenery Day
    こどもの日 ⇒ Children's Day
    山の日 ⇒ Mountain Day
    文化の日 ⇒ Culture Day
    勤労感謝の日 ⇒ Labor Thanksgiving Day
    成人の日 ⇒ Coming of Age Day
    海の日 ⇒ Marine Day
    敬老の日 ⇒ Respect for the Aged Day
    スポーツの日 ⇒ Sports Day
    中期评审 ⇒ Midterm review
    证书考试 ⇒ Certificate exam
    体检 ⇒ Health checkup
    年度总结会 ⇒ Annual review meeting
    日 ⇒ Day
    周 ⇒ Week
    日历 ⇒ Calendar
    好 ⇒ OK
    上一页（⌘←） ⇒ Previous (⌘←)
    回到今天（⌘T） ⇒ Go to today (⌘T)
    下一页（⌘→） ⇒ Next (⌘→)
    时间轴高度 ⇒ Height of the timeline
    放大或缩小时间轴，也可以在触控板上双指捏合 ⇒ Zoom the timeline in or out, or pinch with two fingers on a trackpad
    显示或隐藏待确认 ⇒ Show or hide To confirm
    AI 助手（⌃⌥A） ⇒ Assistant (⌃⌥A)
    设置：外观、邮件和文件、AI 助手 ⇒ Settings: appearance, mail and files, assistant
    需要访问你的日历 ⇒ Desk Calendar needs your calendar
    日程保存在 macOS 自带的“日历”里，这里会显示并修改同一份日程。 ⇒ Events are stored in macOS Calendar, and this shows and edits the same events.
    日历权限没有打开，请在系统设置里把“桌面日程”设为“完全访问”。 ⇒ Calendar access is off. In System Settings, give “Desk Calendar” full access.
    待确认 ⇒ To confirm
    扫描 ⇒ Scan
    现在读一遍邮件和文件 ⇒ Read mail and files again now
    %1 连不上，点这里查看 ⇒ Can't connect to %1. Click to see why
    连接邮箱后，邮件里的日程会出现在这里。 ⇒ Once you connect a mailbox, events found in your mail show up here.
    没有待确认的日程。 ⇒ Nothing to confirm.
    已自动加入日历 ⇒ Added automatically
    要你来定 ⇒ For you to decide
    从日历里删掉 ⇒ Remove from calendar
    加入 ⇒ Add
    忽略 ⇒ Ignore
    看邮件 ⇒ Read email
    在访达中显示原文件 ⇒ Show original file in Finder
    打开原邮件或邮箱网页 ⇒ Open the original email or the mailbox website
    日历里是 %1 %2，加入后会改成新的时间 ⇒ The calendar has it at %1 %2. Adding it will change it to the new time
    这个时间日历里已经有“%1” ⇒ The calendar already has “%1” at this time
    按%1时间 %2 换算 ⇒ Converted from %2 %1 time
    在邮箱网页里打开 ⇒ Open on the website
    日程（只读） ⇒ Event (read-only)
    修改日程 ⇒ Edit event
    这是上次没存的内容，不要的话点“取消”。 ⇒ This is unsaved content from last time. If you don't want it, click “Cancel”.
    标题 ⇒ Title
    开始 ⇒ Start
    结束 ⇒ End
    地点 ⇒ Location
    备注 ⇒ Notes
    同时应用到以后的重复日程 ⇒ Also apply to future repeating events
    看文件 ⇒ Show file
    原文 ⇒ Original
    删除 ⇒ Delete
    关闭 ⇒ Close
    保存 ⇒ Save
    删除“%1”？ ⇒ Delete “%1”?
    删除这次和以后的重复日程 ⇒ Delete this and all later ones
    会同时从 macOS 日历和同步的账号里删除。 ⇒ It is also deleted from macOS Calendar and the accounts it syncs with.
    桌面日程 ⇒ Desk Calendar
    打开日程（⌃⌥D） ⇒ Open calendar (⌃⌥D)
    正在扫描… ⇒ Scanning…
    扫描邮件和文件 ⇒ Scan mail and files
    外观… ⇒ Appearance…
    设置… ⇒ Settings…
    退出（壁纸也会关掉） ⇒ Quit (also closes the wallpaper)
    收起窗口（壁纸保留） ⇒ Hide window (wallpaper stays)
    编辑 ⇒ Edit
    重做 ⇒ Redo
    剪切 ⇒ Cut
    拷贝 ⇒ Copy
    粘贴 ⇒ Paste
    全选 ⇒ Select all
    窗口 ⇒ Window
    最小化 ⇒ Minimize
    """#

    /// 管理邮箱
    private static let mail = #"""
    %1 读过，最近 %2 天有 %3 封 ⇒ Last read %1. %3 {3|email|emails} in the last %2 days
    正在读取 ⇒ Reading now
    第一次要多等一会儿 ⇒ The first time takes a little longer
    连不上 ⇒ Can't connect
    已直连 ⇒ Connected directly
    等待读取 ⇒ Waiting to read
    还没有读过 ⇒ Not read yet
    经 %1 转发 ⇒ Forwarded through %1
    新邮件会转到 %1， ⇒ New mail is forwarded to %1,␣
    已经收到 %1 封 ⇒ %1 {1|email|emails} received so far
    还没有收到过 ⇒ nothing received yet
    只读取最近 %1 天的收件箱，不会改动、标记或发送邮件。 ⇒ Reads only the inbox of the last %1 days. It never changes, marks or sends mail.
    立即读取 ⇒ Read now
    系统询问能不能访问桌面、文稿和下载时，点“允许”，就能一起找文件里的日程。 ⇒ When the system asks for access to Desktop, Documents and Downloads, click “Allow” to find events in your files too.
    添加邮箱 ⇒ Add mailbox
    现在只在本机识别日程，说得含糊的可能漏掉。填上 Claude API key 会更准。 ⇒ For now, events are only recognized on this Mac, so vague ones can be missed. A Claude API key makes it more accurate.
    去填写 ⇒ Enter it
    不再读取 %1？ ⇒ Stop reading %1?
    移除 ⇒ Remove
    只是从这里去掉。Outlook 里的自动转发要到网页上关。 ⇒ It is only removed here. Turn off automatic forwarding in Outlook on its website.
    保存在钥匙串里的登录信息会一起删除。已经找到的日程会保留。 ⇒ The sign-in saved in the Keychain is deleted too. Events already found are kept.
    重新连接 ⇒ Reconnect
    邮箱地址 ⇒ Email address
    类型 ⇒ Type
    正在查询… ⇒ Looking up…
    输入地址后自动识别 ⇒ Detected after you enter the address
    这个邮箱由 %1 提供 ⇒ This mailbox is provided by %1
    正在登录邮箱 ⇒ Signing in to mailbox
    等你在网页上登录 ⇒ Waiting for you to sign in on the website
    取消 ⇒ Cancel
    连接 ⇒ Connect
    登录后输入任意名称，例如“桌面日程”，再点“创建”。 ⇒ After signing in, enter any name, such as “Desk Calendar”, then click “Create”.
    打开网页 ⇒ Open website
    网页说不能使用时，要先开启两步验证。 ⇒ If the website says it can't be used, turn on 2-Step Verification first.
    学校或公司的账号也可能没有开放这项功能。 ⇒ School or work accounts may also not have this feature turned on.
    开启两步验证 ⇒ Turn on 2-Step Verification
    把得到的 16 位应用专用密码粘贴到这里，不要填登录密码。 ⇒ Paste the 16-character app password here, not your sign-in password.
    应用专用密码 ⇒ App password
    登录后点右上角头像，进入“设置 → 账号与安全 → 安全设置”，开启 POP3/IMAP/SMTP 服务，再点“生成授权码”。 ⇒ After signing in, click your avatar at the top right, go to “Settings → Account and Security → Security Settings”, turn on POP3/IMAP/SMTP, then click “Generate authorization code”.
    把 16 位授权码粘贴到这里。以后改了 QQ 密码，要重新生成。 ⇒ Paste the 16-character authorization code here. If you change your QQ password, generate a new one.
    授权码 ⇒ Authorization code
    登录后点上方的“设置 → POP3/SMTP/IMAP”，开启 IMAP/SMTP 服务，按提示用手机发短信验证。 ⇒ After signing in, click “Settings → POP3/SMTP/IMAP” above, turn on IMAP/SMTP, and follow the prompt to verify by text message on your phone.
    授权码只显示一次。复制后粘贴到这里。 ⇒ The authorization code is shown only once. Copy it and paste it here.
    IMAP 服务器 ⇒ IMAP server
    密码或授权码 ⇒ Password or authorization code
    登录不上时，先在邮箱网页的设置里开启 IMAP，并看看有没有“客户端专用密码”。 ⇒ If sign-in fails, first turn on IMAP in the mailbox website's settings, and check for a “client-specific password”.
    微软不让其他软件用密码读取邮件。最简单的办法是让 Outlook 把新邮件自动转发到已经连接的邮箱。 ⇒ Microsoft doesn't let other software read mail with a password. The simplest way is to have Outlook automatically forward new mail to a mailbox you've already connected.
    我有微软应用 ID，直接读取 ⇒ I have a Microsoft app ID: read directly
    改用自动转发 ⇒ Use automatic forwarding instead
    打开“转发和 IMAP”设置。网页要求登录并验证时，先完成验证。 ⇒ Open the “Forwarding and IMAP” settings. If the website asks you to sign in and verify, finish that first.
    打开“启用转发”，填上 %1，选中“保留转发邮件的副本”，再保存。之后的新邮件会从 %2 读到。 ⇒ Turn on “Enable forwarding”, enter %1, check “Keep a copy of forwarded mail”, then save. New mail from now on will be read from %2.
    拷贝地址 ⇒ Copy address
    我已经设好转发 ⇒ I've set up forwarding
    先在这里连接 Gmail、QQ 或 163 邮箱，再回来设置转发。 ⇒ Connect Gmail, QQ or 163 mail here first, then come back to set up forwarding.
    学校或公司的邮箱可能不允许转发。这时可以只同步日历：在系统设置的“互联网账户”里登录它，并打开“日历”。 ⇒ School or work mailboxes may not allow forwarding. In that case, sync just the calendar: sign in to it in System Settings under “Internet Accounts” and turn on “Calendars”.
    微软应用 ID ⇒ Microsoft app ID
    Azure 里的“应用程序(客户端) ID” ⇒ “Application (client) ID” in Azure
    在微软网页上粘贴代码 %1。 ⇒ Paste code %1 on the Microsoft website.
    拷贝代码并打开网页 ⇒ Copy code and open website
    登录 %1，同意读取邮件。完成后这里会自动继续。 ⇒ Sign in to %1 and allow reading mail. This will continue here automatically when done.
    点“连接”后会给出一个代码。在微软网页上输入它，登录，再同意读取邮件。只申请读取，不能改动或发送。 ⇒ After clicking “Connect” you'll get a code. Enter it on the Microsoft website, sign in, and allow reading mail. It only asks to read, and can't change or send mail.
    不支持这个地址。Outlook 要加上 --client-id ⇒ This address isn't supported. Outlook needs --client-id added
    网址 %1\n代码 %2 ⇒ URL %1\nCode %2
    ，最近 30 天有 %1 封 ⇒ , %1 {1|email|emails} in the last 30 days
    没有收到授权码 ⇒ No authorization code received
    已连接 %1 ⇒ Connected: %1
    地址不对，或者收件的邮箱还没有连接 ⇒ The address is wrong, or the mailbox you receive mail in isn't connected yet
    已记下转发 ⇒ Forwarding noted
    """#

    /// 设置
    private static let settings = #"""
    邮件和文件 ⇒ Mail and files
    语言 ⇒ Language
    界面的语言 ⇒ Interface language
    跟随系统 ⇒ Same as system
    界面、助手的回答和以后自动加入的日程都用它。日历里已经有的不改。 ⇒ Used for the interface, Assistant answers and events added automatically from now on. Events already in the calendar are not changed.
    主题 ⇒ Theme
    桌面卡片透明度 ⇒ Desktop card transparency
    毛玻璃让卡片后面的壁纸变模糊，字最清楚。色块平时跟着卡片一起变，也可以单独调。深浅选“自动”时，平时跟随系统；卡片比较透明时，改成跟着壁纸的深浅。弹出的窗口始终不透明。 ⇒ Frosted glass blurs the wallpaper behind the cards, so text is easiest to read. Tiles normally change together with the cards, but you can also set them on their own. In Auto mode, the cards follow the system; when they are quite transparent, they follow the wallpaper instead. Windows that open on top are never transparent.
    背景 ⇒ Background
    保留我的壁纸 ⇒ Keep my wallpaper
    纯色 ⇒ Solid color
    恢复默认外观 ⇒ Reset appearance to default
    桌面上显示什么 ⇒ What to show on the desktop
    在桌面显示日程 ⇒ Show the calendar on the desktop
    月历和年历 ⇒ Month and year
    点右边的桌面图标时，日历会让到图标下面；点“切回日历”，或切换到别的 app，它就会回来。 ⇒ When you click a desktop icon on the right, the calendar moves below the icons. Click “Back to calendar”, or switch to another app, and it comes back.
    AI 额度和工作区 ⇒ AI usage and workspaces
    只读 Claude Code 和 Codex 存在这台电脑上的数字，不读登录信息。 ⇒ Reads only the numbers that Claude Code and Codex keep on this Mac. It does not read sign-in information.
    在桌面上看哪些程序最占内存，点开可以关掉不用的。只看占了多少，不看程序在做什么。 ⇒ See which apps use the most memory, and quit the ones you don't need. Only the amount is read, not what an app is doing.
    农历 ⇒ Chinese lunar dates
    登录后自动显示 ⇒ Show after login
    先把 app 放进“应用程序”文件夹，才能自动显示。 ⇒ Put the app in the Applications folder first, so it can show automatically.
    邮箱（只读，不会改动或标记邮件） ⇒ Mailboxes (read only; never changes or marks mail)
    还没有连接邮箱 ⇒ No mailbox connected yet
    、 ⇒ ,␣
    管理邮箱… ⇒ Manage mailboxes…
    读取最近 %1 天的邮件 ⇒ Read mail from the last %1 days
    文件 ⇒ Files
    扫描文件夹里的 PDF、Word、Excel、文本和日历文件 ⇒ Scan the PDF, Word, Excel, text and calendar files in these folders
    添加文件夹… ⇒ Add folder…
    只看最近 %1 天改动过的文件 ⇒ Only files changed in the last %1 days
    读懂邮件和文件 ⇒ Understanding mail and files
    苹果本机大模型 ⇒ Apple on-device model
    可以使用 ⇒ Available
    邮件和文件由它在这台电脑上读，内容不会发到别处。用不了时只认机票和写得很清楚的日期。 ⇒ It reads mail and files on this Mac; nothing is sent anywhere. Without it, only flight tickets and clearly written dates are recognized.
    确定的日程自动加入日历 ⇒ Add clear events to the calendar automatically
    加进“%1”，也就是系统日历设置里的默认日历。你订好的、专门约你的，还有学校通知里要交的和要上的课，都会加；加错了可以在大窗口右边撤销。拿不准的和你自己笔记里的，由你来定。账单、续费和群发的活动不列。 ⇒ They go into “%1”, the default calendar in the system's Calendar settings. That covers what you booked, what you were personally invited to, and what school notices ask you to hand in or attend; you can undo mistakes on the right of the main window. Unclear ones, and those from your own notes, are left to you. Bills, renewals and mass invitations are not listed.
    平时按哪里的时间 ⇒ Your usual time zone
    邮件里没写是哪里的时间时，就按这个算。机票总是按机场当地的时间算。 ⇒ Used when an email does not say which time zone it means. Flights always use the airports' local time.
    Claude 识别 ⇒ Recognition with Claude
    用 Claude 识别日程 ⇒ Use Claude to recognize events
    会发送：日期附近的文字片段，以及邮件主题或文件名。关闭或没有 key 时只在本机识别。 ⇒ Sent: the text around dates, and email subjects or file names. When off or without a key, recognition happens only on this Mac.
    API key 已保存在钥匙串 ⇒ API key saved in Keychain
    模型 ⇒ Model
    每次扫描最多调用 %1 次 ⇒ At most %1 calls per scan
    累计费用（按标价估算） ⇒ Total cost (estimated at list price)
    自动扫描 ⇒ Scan automatically
    每 30 分钟 ⇒ Every 30 minutes
    每小时 ⇒ Every hour
    每 6 小时 ⇒ Every 6 hours
    重新识别全部内容 ⇒ Read everything again
    已忽略的不会再次出现 ⇒ Ignored items won't appear again
    你说的话和图片，还有前一周到后两个月的日程，以及你提到的那几条（名称、时间、地点）。 ⇒ what you say and your pictures, plus your events from one week back to two months ahead and the ones you mention (name, time, place).
    邮件和文件的内容不会发。 ⇒ The contents of mail and files are not sent.
    文件的内容不会发；邮件只在你问到时才发，见下面。 ⇒ The contents of files are not sent. Mail is sent only when you ask about it; see below.
    免费，内容不离开这台电脑。能听懂加日程、改时间、删除和查安排，也能认截图里的字。话说得比较绕时，联网的模型更准。 ⇒ Free, and nothing leaves this Mac. It can add, move and delete events, answer what is planned, and read the text in screenshots. For complicated sentences, an online model is more accurate.
    由这台电脑上官方的 %1 回答，算在你 %2 订阅的额度里，不用 API key。额度用完以后会不会另外计费，看你在 %3 账号里的设置。会发给 %4： ⇒ Answered by the official %1 on this Mac. It counts toward your %2 subscription, without an API key. Whether you are charged once that is used up depends on the settings of your %3 account. Sent to %4:␣
    模型在这台电脑上运行，内容不会发出去。先打开 Ollama，并下载好一个模型。 ⇒ The model runs on this Mac, and nothing is sent anywhere. Open Ollama first and download a model.
    会发给你填的地址： ⇒ Sent to the address you entered:␣
    会发给 %1 ： ⇒ Sent to %1:␣
    看不了图片的模型，会先在本机认出文字再发。 ⇒ For models that can't see pictures, the text is recognized on this Mac first and then sent.
    模型来源 ⇒ Model from
    本机（苹果自带） ⇒ This Mac (Apple's built-in model)
    用订阅的额度，登录账号就行 ⇒ Use a subscription; just sign in
    用 API key，或者自己的服务 ⇒ Use an API key or your own server
    示例订阅 ⇒ Sample subscription
    邮件 ⇒ Mail
    可以替你查邮件 ⇒ Can look things up in your mail
    还没有连接邮箱。在“管理邮箱”里添加以后，就能问它邮件里的事。 ⇒ No mailbox connected yet. Add one in “Manage mailboxes”, and you can ask about your mail.
    你问到邮件里的事时，由这个 app 直接到 %1 里找，只读，不会改动或标成已读。 ⇒ When you ask about mail, this app searches %1 directly. It only reads, and never changes mail or marks it as read.
    找到的内容不离开这台电脑。 ⇒ What it finds stays on this Mac.
    找到的那几封（最多 8 封，只取有关的部分）会发给 %1，由它来回答。 ⇒ The emails it finds (up to 8, only the relevant parts) are sent to %1 for the answer.
    怎么打开 ⇒ How to open
    点桌面左下角的“问 AI”，或在任何地方按 ⌃⌥A。对话不会保存，退出就没有了。 ⇒ Click “Ask AI” at the bottom left of the desktop, or press ⌃⌥A anywhere. The conversation is not saved; it is gone when you quit.
    默认（推荐） ⇒ Default (recommended)
    接口地址 ⇒ Server address
    填兼容 OpenAI 接口的地址，写到 /v1 为止。 ⇒ An address with an OpenAI-compatible API, up to and including /v1.
    API key（没有就不填） ⇒ API key (leave empty if there is none)
    和“邮件和文件”里用 Claude 识别日程的是同一个 key。 ⇒ The same key that “Mail and files” uses for recognition with Claude.
    去 %1 的网站拿 API key ⇒ Get an API key on the %1 website
    请选一个 ⇒ Choose one
    模型名 ⇒ Model name
    列出可用的 ⇒ List available
    试一下 ⇒ Test
    账号 ⇒ Account
    已登录 ·␣ ⇒ Signed in ·␣
    登录好以后，这里会自己变过来 ⇒ This changes by itself once you have signed in
    还没有登录 ⇒ Not signed in
    登录… ⇒ Sign in…
    没有找到 %1 ⇒ %1 not found
    去安装 ⇒ Install it
    点“登录…”会打开“终端”，由 %1 自己打开网页让你登录 %2 账号。 ⇒ “Sign in…” opens Terminal, where %1 opens the web page for signing in to your %2 account.
    """#

    /// AI 助手
    private static let assistant = #"""
    说的话不离开这台电脑。 ⇒ What you say stays on this Mac.
    你说的话、图片和近两个月的日程会发给 %1。 ⇒ What you say, your pictures and your events for about two months are sent to %1.
    你填的地址 ⇒ the address you entered
    问到邮件时，找到的那几封也会发过去。 ⇒ When you ask about mail, the emails it finds are sent too.
    已换成本机。 ⇒ Switched to this Mac.
    已换成 %1 。 ⇒ Switched to %1.
    钥匙串里没有找到 %1 的 API key，请在设置里重新填一次 ⇒ No API key for %1 in the Keychain. Enter it again in Settings.
    没有读取钥匙串的权限，打不开邮箱。系统询问时请点“始终允许”。 ⇒ No permission to read the Keychain, so the mailbox can't be opened. When the system asks, click “Always Allow”.
    对方没有给出模型列表，请自己填模型名 ⇒ The service didn't list any models. Enter the model name yourself.
    你好 ⇒ Hello
    可以用 ⇒ It works
    “%1”不是图片。截图和照片可以直接拖进来。 ⇒ “%1” is not a picture. You can drop screenshots and photos here.
    正在翻邮件… ⇒ Searching mail…
    已经停下。 ⇒ Stopped.
    等用户确认 ⇒ Waiting for the user to confirm.␣
    要不要加： ⇒ Add?␣
    要不要改成： ⇒ Change to?␣
    要不要删： ⇒ Delete?␣
    已加入日历： ⇒ Added to the calendar:␣
    已改成： ⇒ Changed to:␣
    已删除： ⇒ Deleted:␣
    用户撤销了： ⇒ The user undid:␣
    没有改动： ⇒ Not changed:␣
    日历里已经有： ⇒ Already in the calendar:␣
    （附了 %1 张图片） ⇒ ␣(with %1 {1|picture|pictures})
    （根据这些邮件：%1） ⇒ ␣(based on these emails: %1)
    ； ⇒ ;␣
    “%1”已经是这样了。 ⇒ “%1” is already like this.
    “%1”已经标成公共假期了。 ⇒ “%1” is already marked as a public holiday.
    这是重复的日程，只改这一次 ⇒ This is a repeating event, so change only this one
    这条在只读的日历里，改不了 ⇒ This is in a read-only calendar, so it can't be changed
    这是重复的日程，只删这一次 ⇒ This is a repeating event, so delete only this one
    这条在只读的日历里，删不了 ⇒ This is in a read-only calendar, so it can't be deleted
    没有看懂，换个说法试试？ ⇒ I didn't understand that. Could you put it another way?
    找到了这几封： ⇒ Found these emails:
    同一时间还有“%1”（%2） ⇒ At the same time: “%1” (%2)
    要先允许访问日历 ⇒ Allow access to the calendar first
    这个时间已经过去了，还要加吗？ ⇒ This time has already passed. Add it anyway?
    日历里已经有这一趟，时间不一样 ⇒ This trip is already in the calendar, with a different time
    这条已经不在日历里了 ⇒ This is no longer in the calendar
    没有存进日历 ⇒ Couldn't save to the calendar
    没有撤销成功 ⇒ Couldn't undo
    今天␣ ⇒ Today␣
    ␣· 从 ⇒ ␣· from␣
    ␣全天 ⇒ ␣all day
    每天 ⇒ Every day
    每两周的%1 ⇒ Every 2 weeks on %1
    每%1 ⇒ Every %1
    每月%1日 ⇒ Monthly on day %1
    每年%1 ⇒ Every year on %1
    ，到%1 ⇒ , until %1
    AI 助手 ⇒ Assistant
    清空 ⇒ Clear
    清空对话。已经加进日历的不受影响 ⇒ Clear the conversation. Events already added to the calendar are not affected
    收起（Esc） ⇒ Close (Esc)
    用哪个模型回答 ⇒ Which model answers
    本机 ⇒ This Mac
    本机（不联网） ⇒ This Mac (offline)
    （API key） ⇒ ␣(API key)
    登录订阅、换别的模型… ⇒ Sign in to a subscription, or use another model…
    换一个模型 ⇒ Change the model
    明天下午三点开组会 ⇒ Team meeting tomorrow at 3pm
    下周有什么安排？ ⇒ What's on next week?
    把组会改到四点 ⇒ Move the team meeting to 4pm
    查一下邮件里面试的时间 ⇒ Find the interview time in my mail
    要加什么日程？ ⇒ What would you like to add?
    直接说，或者把截图、海报、车票贴进来。\n%1回答， ⇒ Just say it, or paste a screenshot, a poster or a ticket.\nAnswers come from %1.␣
    先选好模型，填上 API key ⇒ Choose a model and enter an API key first
    正在看图… ⇒ Looking at the picture…
    正在想… ⇒ Thinking…
    全部加入日历（%1） ⇒ Add all (%1)
    再试一次 ⇒ Try again
    加入日历 ⇒ Add to calendar
    确认修改 ⇒ Confirm change
    确认删除 ⇒ Confirm delete
    不用 ⇒ Skip
    不改 ⇒ Don't change
    保留 ⇒ Keep
    已经不在日历里了 ⇒ No longer in the calendar
    已加入日历 ⇒ Added to the calendar
    已改好 ⇒ Changed
    已删除 ⇒ Deleted
    修改 ⇒ Edit
    撤销 ⇒ Undo
    已撤销 ⇒ Undone
    已改回原来的 ⇒ Changed back
    已放回日历 ⇒ Put back in the calendar
    没有改动 ⇒ Not changed
    日历里已经有了 ⇒ Already in the calendar
    查看 ⇒ View
    全天 ⇒ All day
    来自邮件 ⇒ From an email
    看原文 ⇒ Show the email
    不发这一张 ⇒ Leave this one out
    说一句话，或者粘贴截图 ⇒ Say something, or paste a screenshot
    可以补充一句，也可以直接发送 ⇒ Add a note, or just send
    选择图片。也可以粘贴或拖进来 ⇒ Choose a picture. You can also paste or drag one in
    停下 ⇒ Stop
    发送（回车） ⇒ Send (Return)
    选要交给助手看的图片 ⇒ Choose pictures for the assistant to see
    对助手说 ⇒ Talk to the assistant
    %1 订阅 ⇒ %1 subscription
    地址不对，例如 https://api.example.com/v1 ⇒ Address is wrong, for example https://api.example.com/v1
    地址要以 https:// 开头，不然 API key 会明着传出去 ⇒ The address must start with https://, or the API key will be sent in plain text
    找到 %1 封，正在看… ⇒ Found %1 {1|email|emails}, reading…
    助手中途停了，请再试一次 ⇒ The Assistant stopped partway. Try again.
    我可以加日程、改时间、删掉，也能查哪天有什么安排。比如“明天下午三点开会”“把周五的面试改到四点”“下周有什么安排”，或者直接贴一张截图。 ⇒ I can add events, change times, delete them, and tell you what's on a given day. For example, “Meeting tomorrow at 3pm”, “Move Friday's interview to 4pm”, “What's on next week?”, or paste a screenshot.
    你好。%1 ⇒ Hello. %1
    不客气。 ⇒ You're welcome.
    颜色和图标是看名字自动给的，不用设置：看病是绿色和医院，坐飞机是蓝色和飞机，取快递、理发这些也各有图标。没有图标的，把名字写具体些再试试。整个日历的颜色在“外观”里改。 ⇒ Colors and icons come from the title, so there is nothing to set: medical visits are green with a hospital, flights are blue with a plane, and parcels, haircuts and so on have icons of their own. If an event has none, try a more specific title. The colors of the whole calendar are under “Appearance”.
    现在不能查邮件：设置的“AI 助手”里关掉了。 ⇒ I can't look at your mail now: it is turned off in Settings under “Assistant”.
    还没有连接邮箱。在“管理邮箱”里添加以后，就能替你查邮件了。 ⇒ No mailbox connected yet. Add one in “Manage mailboxes”, and I can look things up in your mail.
    可以查 %1 里的邮件。要找什么？比如“查一下邮件里面试的时间”。 ⇒ I can look through the mail in %1. What are you looking for? For example “Find the interview time in my mail”.
    %1要做什么？ ⇒ What should I put down for %1?
    日历里没有找到这一条。可以告诉我它叫什么、在哪一天。 ⇒ I couldn't find it in the calendar. Tell me its name and day.
    有 %1 条都像，说的是哪一条？加上日期再说一遍就行。 ⇒ %1 events match. Which one do you mean? Say it again with the date.
    找到了这一条，要改成什么？比如“改到四点”“改到周六”“推迟半小时”。 ⇒ I found it. What should change? For example “move it to 4pm”, “move it to Saturday” or “push it back half an hour”.
    找到 %1 条，要删哪些？ ⇒ Found %1 {1|event|events}. Which ones should I delete?
    日历里没有找到“%1”。 ⇒ “%1” is not in the calendar.
    “%1”是哪一天？比如“3月5日”“明天下午三点”。 ⇒ On which day is “%1”? For example “March 5” or “tomorrow at 3pm”.
    要加什么？说一句“3月5日体检”就行。 ⇒ What should I add? For example “Dentist on March 5”.
    %1 个月 ⇒ %1 {1|month|months}
    %1 没有读到（%2）。 ⇒ %1 could not be read (%2).
    在 %1 最近 %2没有新的邮件。 ⇒ No new mail in %1 in the last %2.
    在 %1 最近 %2的邮件里没有找到“%3”。 ⇒ I found nothing about “%3” in %1 in the last %2.
    信要是在别的邮箱里，比如学校的邮箱，先在“管理邮箱”里添加它。 ⇒ If it is in another mailbox, such as your school mailbox, add that one in “Manage mailboxes” first.
    最近收到的： ⇒ Latest mail:
    找到 %1 封，里面没有写今后的日期： ⇒ Found %1 {1|email|emails}, but none gives a date to come:
    点名的邮箱里没有，在别的邮箱里找到了，最近的一次是%1。 ⇒ Not in the mailbox you named, but I found it in another one. The next date is %1.
    点名的邮箱里没有，在别的邮箱里找到了：%1。 ⇒ Not in the mailbox you named, but I found it in another one: %1.
    在邮件里找到了，最近的一次是%1。 ⇒ Found it in your mail. The next date is %1.
    在邮件里找到了：%1。 ⇒ Found it in your mail: %1.
    %1，还有 %2 天。 ⇒ %1, in %2 days.
    %1，就在明天。 ⇒ %1, tomorrow.
    %1，就在今天。 ⇒ %1, today.
    %1。 ⇒ %1.
    %1到%2 ⇒ %1 to %2
    %1没有安排。 ⇒ Nothing planned for %1.
    %1有 %2 个安排： ⇒ %1: %2 {2|event|events}
    %1： ⇒ %1:
    图里没有认出文字。换一张清楚一点的，或者直接告诉我时间和事情。 ⇒ I couldn't read any text in the picture. Try a clearer one, or just tell me what it is and when.
    图里的日期都已经过去了，没有要加的。 ⇒ All dates in the picture are in the past, so there is nothing to add.
    认出了文字，但没有找到日期。告诉我是哪一天，我来加。 ⇒ I could read the text, but found no date. Tell me the day, and I'll add it.
    这里说的是取消或退款，没有要加的。 ⇒ This is a cancellation or a refund, so there is nothing to add.
    3月5日下午3点体检 ⇒ Dentist on March 5 at 3pm
    还没有填 %1 的 API key，在设置的“AI 助手”里填上 ⇒ There is no API key for %1 yet. Enter it in Settings under “Assistant”.
    还没有选模型，在设置的“AI 助手”里选一个 ⇒ No model chosen yet. Choose one in Settings under “Assistant”.
    Claude 没有给出可以用的回答，请换个说法再试 ⇒ Claude gave no usable answer. Try rephrasing.
    没有连上 Ollama，先把它打开 ⇒ Couldn't connect to Ollama. Open it first.
    等了太久没有回答，请再试一次 ⇒ No answer after a long wait. Try again.
    没有连上 %1：%2 ⇒ Couldn't connect to %1: %2
    API key 不对，或者已经失效 ⇒ API key is wrong, or it has expired
    这个 API key 没有权限 ⇒ This API key doesn't have permission
    余额不够了 ⇒ The balance is too low
    没有这个模型，或者地址不对 ⇒ This model doesn't exist, or the address is wrong
    太频繁，或者额度用完了 ⇒ Too many requests, or the quota is used up
    对方的服务器暂时不可用 ⇒ The provider's server is temporarily unavailable
    地址不对，对方要转到别处 ⇒ Wrong address; the provider redirects elsewhere
    对方没有接受这次请求 ⇒ The provider did not accept this request
    %1：%2 ⇒ %1: %2
    %1 没有给出回答，请换个说法或换个模型 ⇒ %1 gave no answer. Try rephrasing or using another model.
    它的回答对不上日历里的内容，请换个说法再试。 ⇒ Its answer doesn't match the calendar. Try rephrasing.
    没有要改动的。 ⇒ Nothing to change.
    %1全天 ⇒ %1 all day
    Opus 5.6（最准确） ⇒ Opus 5.6 (most accurate)
    Sonnet 5.6（均衡） ⇒ Sonnet 5.6 (balanced)
    Haiku 5.5（最便宜） ⇒ Haiku 5.5 (cheapest)
    Claude API key 无效 ⇒ Claude API key is invalid
    Claude 调用失败：%1 ⇒ Claude call failed: %1
    Claude 暂时不可用，请稍后再试 ⇒ Claude is temporarily unavailable. Try again later.
    API key，按用量另外计费 ⇒ API key, billed separately by usage
    ChatGPT 账号 ⇒ ChatGPT account
    登录 %1 ⇒ Sign in to %1
    登录好以后，关掉这个窗口，回到“桌面日程”就行。 ⇒ After signing in, close this window and go back to Desk Calendar.
    %1 订阅的额度用完了。等它恢复，或者先换成“本机”。（%2） ⇒ %1 subscription usage is used up. Wait for it to reset, or switch to “This Mac” for now. (%2)
    %1 还没有登录，或者登录过期了。在设置的“AI 助手”里点“登录”。 ⇒ %1 isn't signed in, or the sign-in has expired. Click “Sign in…” in Settings under “Assistant”.
    %1 没有回答：%2 ⇒ %1 gave no answer: %2
    这台电脑上没有找到 Codex。装上 ChatGPT 或者 Codex，用你的 ChatGPT 账号登录一次就能用 ⇒ Codex not found on this Mac. Install ChatGPT or Codex, then sign in once with your ChatGPT account to use it.
    还不认识这个版本的 Codex，先换别的来源 ⇒ This version of Codex isn't recognized yet. Switch to another source for now.
    """#

    /// 读邮件和文件
    private static let reading = #"""
    每周 ⇒ Weekly
    %1 分钟 ⇒ %1 min
    Claude Code 没有给出额度 ⇒ Claude Code didn't report usage
    等你回答 ⇒ Waiting for your answer
    次日 ⇒ next day
    （都是当地时间） ⇒ ␣(both local time)
    会议链接：%1 ⇒ Meeting link: %1
    网页上登录的是 %1，和填的地址不一样。要连接的就是它的话，把地址改成它；不是的话，换个账号再登录一次。 ⇒ The web login is %1, which is not the address you entered. If that's the one to connect, change the address to it; if not, sign in again with another account.
    这个微软应用没有打开“允许公共客户端流”，请在 Azure 的“身份验证”里打开 ⇒ This Microsoft app doesn't allow public client flows. Turn it on under Authentication in Azure.
    微软找不到这个应用 ID，请检查有没有填错 ⇒ Microsoft can't find this app ID. Check whether it was entered correctly.
    微软登录已经失效，请重新连接 ⇒ Microsoft sign-in has expired. Connect again.
    网页上选了拒绝，没有连接 ⇒ Declined on the web page, so not connected
    登录代码过期了，请再点一次“连接” ⇒ The login code expired. Click “Connect” again.
    没有收到有效的回答 ⇒ No valid response received
    微软登录失败：%1 ⇒ Microsoft sign-in failed: %1
    读取 Outlook 邮件失败：没有收到邮件列表 ⇒ Couldn't read Outlook mail: no mail list received
    没有读取邮件的权限 ⇒ No permission to read mail
    错误 %1 ⇒ Error %1
    读取 Outlook 邮件失败：%1 ⇒ Couldn't read Outlook mail: %1
    （原邀请是重复日程，这里只取第一次） ⇒ (The original invitation repeats; only its first date is used here)
    连接邮箱服务器失败或超时 ⇒ Couldn't connect to the mail server, or it timed out
    连接邮箱服务器超时 ⇒ Connecting to the mail server timed out
    邮箱服务器断开了连接 ⇒ The mail server disconnected
    邮箱服务器返回的数据过大 ⇒ The mail server sent too much data
    账号或密码里有不允许的字符 ⇒ The account or password contains characters that aren't allowed
    登录失败，请检查授权码 ⇒ Sign-in failed. Check the authorization code.
    无法打开收件箱 ⇒ Couldn't open the inbox
    搜索邮件失败 ⇒ Mail search failed
    读取邮件失败 ⇒ Couldn't read mail
    没有读取钥匙串的权限 ⇒ No permission to read the Keychain
    无法读取钥匙串（错误 %1） ⇒ Couldn't read the Keychain (error %1)
    无法写入钥匙串（错误 %1） ⇒ Couldn't write to the Keychain (error %1)
    %1曜%2限，钟点按日本大学常见的作息算，请核对 ⇒ %1, period %2. The times follow the usual timetable of Japanese universities; please check
    按履修登记表推算：每周%1曜%2限，上课到%3。停课或者已经结课的话，删掉就行。 ⇒ Worked out from your course registration: %1, period %2, every week until %3. If a class is canceled or the course is over, just delete it.
    没有打开“Apple 智能” ⇒ “Apple Intelligence” is not turned on
    系统还在下载模型 ⇒ The system is still downloading the model
    这台电脑不支持 ⇒ This Mac doesn't support it
    要 macOS 26 或更新的系统 ⇒ Needs macOS 26 or later
    腾讯企业邮箱 ⇒ Tencent Exmail
    网易企业邮箱 ⇒ NetEase Enterprise Mail
    邮箱 ⇒ Mailbox
    （无主题） ⇒ (No subject)
    正在翻 %1 的邮件… ⇒ Searching the mail in %1…
    正在翻 %1 个邮箱的邮件… ⇒ Searching %1 mailboxes…
    等了太久没有回答 ⇒ No answer after waiting too long
    还没有登录微软账号 ⇒ Not signed in to a Microsoft account yet
    没有保存授权码 ⇒ No authorization code saved
    QQ 邮箱 ⇒ QQ Mail
    163 邮箱 ⇒ 163 Mail
    126 邮箱 ⇒ 126 Mail
    Outlook / 微软账号 ⇒ Outlook / Microsoft account
    其他 IMAP 邮箱 ⇒ Other IMAP mailbox
    正在读取 %1 ⇒ Reading %1
    %1：第 %2 / %3 封 ⇒ %1: email %2 of %3
    正在查找文件 ⇒ Looking for files
    无法读取文件夹：%1 ⇒ Couldn't read folder: %1
    文件：第 %1 / %2 个 ⇒ Files: %1 of %2
    正在读“%1” ⇒ Reading “%1”
    Claude 正在识别 %1 份内容 ⇒ Claude is recognizing %1 {1|item|items}
    “%1”没能识别，已跳过 ⇒ Couldn't recognize “%1”, so it was skipped.
    """#

    /// 显示的时候才翻译的：颜色、模型来源的名字，还有待确认的原因
    private static let names = #"""
    来源：%1 ⇒ Source: %1
    墨黑 ⇒ Ink black
    圣诞红 ⇒ Christmas red
    海蓝 ⇒ Sea blue
    湖青 ⇒ Lake teal
    松绿 ⇒ Pine green
    葡萄紫 ⇒ Grape purple
    玫红 ⇒ Rose
    陶土橙 ⇒ Terracotta
    通义千问 ⇒ Qwen
    智谱 ⇒ Zhipu AI
    豆包 ⇒ Doubao
    硅基流动 ⇒ SiliconFlow
    Ollama（本机） ⇒ Ollama (this Mac)
    自己填地址 ⇒ Own address
    来自日历邀请 ⇒ From a calendar invitation
    群发邮件里的日历附件 ⇒ Calendar attachment in a group email
    重复的日程，加入的只有第一次 ⇒ A repeating event; only its first date is added
    笔记里写的，要不要加由你定 ⇒ Written in your notes; up to you
    文件里提到的，要不要加由你定 ⇒ Mentioned in a file; up to you
    你忽略过这封邮件里的另一条 ⇒ You ignored another event from this email
    和日历里已经有的入职日期不一样 ⇒ Differs from the start date already in the calendar
    一封里有很多条，像是资讯 ⇒ Many dates in one email, probably a newsletter
    一份文件里有很多条，请看看是不是都要 ⇒ Many dates in one file; please check if you want them all
    这天不是平常上课的星期，几点上课请看看 ⇒ Not the usual weekday of this class; please check the time
    还没定下来，对方在问你 ⇒ Not settled yet; they are asking you
    通知里的日期 ⇒ A date in a notice
    通知里的截止日期 ⇒ A due date in a notice
    发给很多人的通知 ⇒ A notice sent to many people
    日期和时间隔得远，请核对 ⇒ Date and time are far apart in the text; please check
    名字没核对上，请看邮件 ⇒ The name could not be verified; see the email
    机场没能核对，请看邮件 ⇒ The airport could not be verified; see the email
    航班时间有变动 ⇒ The flight time has changed
    没看出是不是你订的 ⇒ Not clear whether you booked this
    没写几点 ⇒ No time given
    没写是哪里的时间 ⇒ Time zone not given
    还没定下来，或者是发给很多人的 ⇒ Not settled yet, or sent to many people
    时间没核对上，请看邮件 ⇒ The time could not be verified; see the email
    拿不准，请看邮件 ⇒ Not sure; see the email
    """#
}
