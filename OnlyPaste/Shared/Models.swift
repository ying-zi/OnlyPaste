import Foundation

struct HistoryItem: Codable, Identifiable, Hashable {
    let id: UUID
    var content: String
    let createdAt: Date

    init(id: UUID = UUID(), content: String, createdAt: Date = Date()) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
    }
}

struct AppData: Codable {
    /// 最近剪贴板历史，最多 200 条
    var history: [HistoryItem] = []
    /// 长期收藏的条目，不受 history 的 200 条上限影响
    var favorites: [HistoryItem] = []

    enum CodingKeys: String, CodingKey {
        case history, favorites
    }

    init(history: [HistoryItem] = [], favorites: [HistoryItem] = []) {
        self.history = history
        self.favorites = favorites
    }

    /// 兼容旧版 appdata.json：缺失字段时补默认值，避免升级后数据被清空
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        history = try c.decodeIfPresent([HistoryItem].self, forKey: .history) ?? []
        favorites = try c.decodeIfPresent([HistoryItem].self, forKey: .favorites) ?? []
    }
}
