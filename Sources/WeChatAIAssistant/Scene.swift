import Foundation

enum SceneCategory: String {
    case work = "工作"
    case social = "社交"
    case general = "通用"
}

struct ChatScene: Identifiable, Hashable {
    let id: String
    let title: String
    let category: SceneCategory
    let styles: [String]
}

enum SceneCatalog {
    // Scene list mirrors README「预设场景」. Each scene binds default style dimensions.
    static let all: [ChatScene] = [
        ChatScene(id: "work.client",   title: "客户/甲方沟通", category: .work,    styles: ["正式", "委婉", "简短干练"]),
        ChatScene(id: "work.peer",     title: "同事协作",       category: .work,    styles: ["友好", "直接", "简短"]),
        ChatScene(id: "work.report",   title: "汇报请示",       category: .work,    styles: ["正式", "谦逊", "要点式"]),
        ChatScene(id: "work.decline",  title: "拒绝/婉拒",      category: .work,    styles: ["委婉", "坚定", "给台阶"]),
        ChatScene(id: "work.followup", title: "催办/跟进",      category: .work,    styles: ["客气", "中性", "稍强硬"]),
        ChatScene(id: "social.icebreak", title: "初识/破冰",    category: .social,  styles: ["轻松", "好奇", "幽默"]),
        ChatScene(id: "social.flirt",    title: "暧昧期",        category: .social,  styles: ["暧昧", "真诚", "幽默"]),
        ChatScene(id: "social.revive",   title: "冷场救场",      category: .social,  styles: ["换话题", "调侃", "走心"]),
        ChatScene(id: "social.daily",    title: "日常关系维护",  category: .social,  styles: ["自然", "关心", "简短"]),
        ChatScene(id: "general",         title: "通用",          category: .general, styles: ["幽默", "真诚", "简短"]),
    ]

    static func grouped() -> [(SceneCategory, [ChatScene])] {
        let order: [SceneCategory] = [.work, .social, .general]
        return order.map { category in (category, all.filter { $0.category == category }) }
    }
}
