import Foundation

@main
enum DiscussionSortDefaultsTests {
    static func main() {
        typealias Policy = DiscussionSortDefaults
        let reply = Policy.Option(id: "lastupdate_desc", title: "最新回复", subtitle: "")
        let latest = Policy.Option(id: Policy.latestPostID, title: "最新发布", subtitle: "")
        let hot = Policy.Option(id: "popular", title: "热门", subtitle: "")
        let serverLatest = Policy.Option(id: "other", title: "最新发布", subtitle: "")
        let subtitleLatest = Policy.Option(id: "dynamic", title: "发布时间", subtitle: Policy.latestPostID)
        precondition(Policy.preferredIndex([reply, latest, hot]) == 1)
        precondition(Policy.preferredIndex([hot, serverLatest, reply]) == 1)
        precondition(Policy.preferredIndex([reply, hot, subtitleLatest]) == 2)
        precondition(Policy.preferredIndex([reply, hot]) == 0)
        precondition(Policy.preferredIndex([]) == nil)
        // 默认排序随本机偏好改变；候选菜单没有该项时保留真实的首项。
        precondition(Policy.preferredIndex([latest, reply, hot], preference: .original) == 1)
        precondition(Policy.preferredIndex([latest, reply, hot], preference: .popular) == 2)
        precondition(Policy.preferredIndex([latest, hot], preference: .original) == 0)
        precondition(Policy.preferredIndex([latest, .init(id: "custom", title: "最近回复", subtitle: "")], preference: .original) == 1)
        precondition(Policy.preferredIndex([latest, .init(id: "custom", title: "热门讨论", subtitle: "")], preference: .popular) == 1)
        precondition(Policy.preferredIndex([], preference: .popular) == nil)

        // 独立 suite，不读写真实应用设置。
        let suiteName = "coollens.reading-tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        precondition(ReadingSortPreference.load(.reply, from: defaults) == .latest)
        precondition(ReadingSortPreference.load(.discussion, from: defaults) == .latest)
        ReadingSortPreference.original.save(.reply, to: defaults)
        ReadingSortPreference.popular.save(.discussion, to: defaults)
        let restored = UserDefaults(suiteName: suiteName)!
        precondition(ReadingSortPreference.load(.reply, from: restored) == .original)
        precondition(ReadingSortPreference.load(.discussion, from: restored) == .popular)
        precondition(ReadingSortPreference.load(.reply, from: restored).sortID == reply.id)
        defaults.set("unsupported-value", forKey: ReadingSortPreference.Scope.reply.rawValue)
        precondition(ReadingSortPreference.load(.reply, from: defaults) == .latest)
        precondition(!ProductReadingPreference.load(from: defaults))
        defaults.set(true, forKey: ProductReadingPreference.key)
        precondition(ProductReadingPreference.load(from: restored))
        defaults.set(false, forKey: ProductReadingPreference.key)
        precondition(!ProductReadingPreference.load(from: restored))

        // 仅保留明确的实际讨论栏目：参数和点评不能冒充讨论。
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["param", "price", "talk"], titles: ["参数", "到手价", "讨论"]) == 2)
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["price", "all_product_feeds"], titles: ["到手价", "动态"]) == 1)
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["a", "b"], titles: ["参数", "点评"]) == nil)
        precondition(ProductDiscussionTabs.discussionIndex(ids: [], titles: []) == nil)
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["a"], titles: []) == nil)
        print("25/25 reading preference and discussion tab policy checks passed")
    }
}
