/// 阅读页默认最新发布；不得把最新回复误当成最新发布。
enum DiscussionSortDefaults {
    static let latestPostID = "dateline_desc"

    struct Option {
        let id: String
        let title: String
        let subtitle: String
    }

    static func preferredIndex(_ options: [Option]) -> Int? {
        options.firstIndex {
            $0.id == latestPostID || $0.subtitle == latestPostID || $0.title == "最新发布"
        } ?? options.indices.first
    }
}
