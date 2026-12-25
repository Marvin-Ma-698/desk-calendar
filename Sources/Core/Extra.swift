/// 只在自己电脑上用、不放进仓库的部分：写在 Sources/Core/Local 里，那个文件夹不进 git。
/// 里面要有 enum Local，写着多出来的几个用订阅回答的工具、它们的英文，和自己学校的作息；没有那个文件夹时用这里的
enum Extra {
    #if LOCAL
    static let plans = Local.plans, english = Local.english, school = Local.school
    #else
    static let plans: [Plan] = [], english = "", school = School.usual
    #endif
}
