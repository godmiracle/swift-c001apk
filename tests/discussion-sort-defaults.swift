import Foundation

@main
enum DiscussionSortDefaultsTests {
    @MainActor static func main() async throws {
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
        precondition(Policy.matchingIndex([.init(id: "opaque", title: "最新", subtitle: "")], preference: .latest) == 0)
        precondition(Policy.matchingIndex([.init(id: "lastupdate_desc", title: "最新", subtitle: "")], preference: .latest) == nil)
        precondition(Policy.matchingIndex([.init(id: "opaque", title: "默认", subtitle: "")], preference: .original) == 0)
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["hot", "all_topic_feeds"], titles: ["热门", "动态"]) == 1)
        precondition(ProductDiscussionTabs.discussionIndex(ids: ["essence", "talk"], titles: ["精华", "话题讨论"]) == 1)
        precondition(!TopicReadingPreference.load(from: defaults))
        defaults.set(true, forKey: TopicReadingPreference.key)
        precondition(TopicReadingPreference.load(from: restored))
        precondition(!ProductReadingPreference.load(from: restored))
        print("33/33 reading preference and discussion tab policy checks passed")
        try await firstPageScenarios()
    }

    // 用脚本抽取的真实 DiscussionFirstPage 编排器执行；数据和链接全部为离线样例。
    @MainActor static func firstPageScenarios() async throws {
        let original = HomeSection(id: "opaque0", title: "默认", subtitle: "", url: "offline://default", style: "")
        let latest = HomeSection(id: "opaque1", title: "最新", subtitle: "", url: "offline://latest", style: "")
        let fallbackLatest = HomeSection(id: "dateline_desc", title: "最新发布", subtitle: "", url: "", style: "")
        let options = [original, latest]
        func rows(_ title: String, _ body: String, _ menu: [HomeSection]? = nil) -> [HomeFeedRow] {
            [.linkBar(id: "sortbar-fixture-" + title, links: menu ?? options), .row(body)]
        }
        var calls: [String] = []
        let fixed = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none")
            if calls.count == 1 { return rows("默认", "old") }
            return rows("最新", "new")
        }
        precondition(calls == ["dateline_desc", "opaque1"] && fixed.selectedID == latest.id && fixed.rows == [.row("new")])
        calls = []
        let already = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none"); return rows("最新", "new")
        }
        precondition(calls.count == 1 && already.selectedID == latest.id)
        calls = []
        let manual = try await DiscussionFirstPage.load(initial: original, preference: .latest, applyPreference: false) { selection in
            calls.append(selection?.id ?? "none"); return rows("默认", "old")
        }
        precondition(calls == ["opaque0"] && manual.selectedID == original.id)
        calls = []
        let refused = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none"); return rows("默认", "still-default")
        }
        precondition(calls.count == 2 && refused.selectedID == original.id)
        calls = []
        let failed = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none")
            if calls.count == 2 { throw FixtureError.failed }
            return rows("默认", "old")
        }
        precondition(calls.count == 2 && failed.selectedID == original.id && failed.rows == [.row("old")])
        calls = []
        let unavailable = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none"); return rows("默认", "old", [original])
        }
        precondition(calls.count == 1 && unavailable.selectedID == original.id)
        calls = []
        let emptyBar = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none")
            if calls.count == 1 { return rows("默认", "old") }
            return [.row("new")]
        }
        precondition(calls.count == 2 && emptyBar.selectedID == latest.id && emptyBar.options == options && emptyBar.rows == [.row("new")])
        calls = []
        let alias = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
            calls.append(selection?.id ?? "none")
            if calls.count == 1 { return rows("默认排序", "old") }
            return rows("最新发布", "new")
        }
        precondition(calls.count == 2 && alias.selectedID == latest.id)
        calls = []
        do {
            _ = try await DiscussionFirstPage.load(initial: fallbackLatest, preference: .latest, applyPreference: true) { selection in
                calls.append(selection?.id ?? "none")
                if calls.count == 2 { throw CancellationError() }
                return rows("默认", "old")
            }
            preconditionFailure("取消不能被当成正常回退")
        } catch is CancellationError { precondition(calls.count == 2) }
        print("9/9 first-page reconciliation scenarios passed")
    }
}

// 最小合成数据结构，仅用于编译真实编排器；不依赖 App 或联网。
enum FixtureError: Error { case failed }
struct HomeSection: Equatable {
    let id: String
    let title: String
    let subtitle: String
    let url: String
    let style: String
}
enum HomeFeedRow: Equatable {
    case linkBar(id: String, links: [HomeSection])
    case row(String)
}
