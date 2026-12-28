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
        topicDestinationScenarios()
        try await emptyFirstPageScenarios()
    }

    static func topicDestinationScenarios() {
        typealias Policy = TopicReadingDestinationPolicy
        let fallback = HomeSection(id: "all_topic_feeds", title: "讨论", subtitle: "", url: "", style: "")
        let essence = HomeSection(id: "essence", title: "精华", subtitle: "e", url: "offline://e", style: "")
        let news = HomeSection(id: "news", title: "新机动态", subtitle: "n", url: "offline://n", style: "")
        let discussion = HomeSection(id: "all_topic_feeds", title: "讨论", subtitle: "", url: "offline://discussion", style: "")
        precondition(Policy.boundProductID("781234") == "781234")
        precondition(Policy.boundProductID(" 781234 ") == "781234")
        for invalid in ["", "0", "000", "iphoneAir", "-1", "123/456", "1.0", "１２３"] {
            precondition(Policy.boundProductID(invalid) == nil)
        }
        precondition(Policy.fallbackProductID("781234", initialPage: true, isEmpty: true) == "781234")
        precondition(Policy.fallbackProductID("781234", initialPage: true, isEmpty: false) == nil)
        precondition(Policy.fallbackProductID("781234", initialPage: false, isEmpty: true) == nil)
        precondition(Policy.fallbackProductID("0", initialPage: true, isEmpty: true) == nil)
        let tabs = [essence, news]
        precondition(Policy.resolvedTabs(tabs, selected: "新机动态", discussionOnly: true, fallback: fallback) == [news])
        precondition(Policy.resolvedTabs(tabs, selected: "offline://n", discussionOnly: true, fallback: fallback) == [news])
        precondition(Policy.resolvedTabs(tabs, selected: "n", discussionOnly: true, fallback: fallback) == [news])
        precondition(Policy.resolvedTabs(tabs, selected: "unknown", discussionOnly: true, fallback: fallback) == [essence])
        precondition(Policy.resolvedTabs(tabs, selected: "新机动态", discussionOnly: false, fallback: fallback) == tabs)
        precondition(Policy.resolvedTabs(tabs + [discussion], selected: "精华", discussionOnly: true, fallback: fallback) == [discussion])
        precondition(Policy.resolvedTabs([], selected: "", discussionOnly: true, fallback: fallback) == [fallback])
        precondition(Policy.canRevealOtherTabs(tabs))
        precondition(!Policy.canRevealOtherTabs([news]))
        precondition(!Policy.canRevealOtherTabs(tabs + [discussion]))
        precondition(Policy.replacingTop(["feed", "topic"], expected: "topic", replacement: "product", isSameDestination: { $0 == "product" }) == ["feed", "product"])
        precondition(Policy.replacingTop(["product", "topic"], expected: "topic", replacement: "product", isSameDestination: { $0 == "product" }) == ["product"])
        precondition(Policy.replacingTop(["feed", "other"], expected: "topic", replacement: "product", isSameDestination: { $0 == "product" }) == nil)
        precondition(Policy.replacingTop([String](), expected: "topic", replacement: "product", isSameDestination: { $0 == "product" }) == nil)
        print("PASS: 28 bound-product, actual-topic-tab, reveal and stack-replacement checks")
    }

    // 首次返回空、手动选择却有内容；真实菜单与已存在的讨论选项分别验收。
    @MainActor static func emptyFirstPageScenarios() async throws {
        let initial = HomeSection(id: "dateline_desc", title: "最新发布", subtitle: "", url: "", style: "")
        let reply = HomeSection(id: "lastupdate_desc", title: "最新回复", subtitle: "", url: "", style: "")
        let menuLatest = HomeSection(id: "opaque-latest", title: "最新", subtitle: "", url: "offline://latest", style: "")
        let menuReply = HomeSection(id: "opaque-reply", title: "最新回复", subtitle: "", url: "offline://reply", style: "")
        let menu = [menuLatest, menuReply]
        let empty = HomeFeedRow.linkBar(id: "sortbar-fixture-最新", links: menu)
        var calls: [HomeSection?] = []
        let recovered = try await DiscussionFirstPage.load(initial: initial, preference: .latest, applyPreference: true) { choice in
            calls.append(choice)
            return calls.count == 1 ? [empty] : [.row("recovered")]
        }
        precondition(calls == [initial, menuLatest] && recovered.selectedID == menuLatest.id && recovered.rows == [.row("recovered")])
        calls = []
        let sameMenu = try await DiscussionFirstPage.load(initial: menuLatest, preference: .latest, applyPreference: true) { choice in
            calls.append(choice); return calls.count == 1 ? [empty] : [.row("reply")]
        }
        precondition(calls == [menuLatest, menuReply] && sameMenu.selectedID == menuReply.id && sameMenu.rows == [.row("reply")])
        calls = []
        let known = try await DiscussionFirstPage.load(initial: initial, preference: .latest, applyPreference: true, emptyRecoveryOptions: [initial, reply]) { choice in
            calls.append(choice); return calls.count == 1 ? [] : [.row("reply")]
        }
        precondition(calls == [initial, reply] && known.selectedID == reply.id && known.rows == [.row("reply")])
        calls = []
        let unknown = try await DiscussionFirstPage.load(initial: nil, preference: .latest, applyPreference: true) { choice in
            calls.append(choice); return []
        }
        precondition(calls == [nil] && unknown.rows.isEmpty)
        calls = []
        let manual = try await DiscussionFirstPage.load(initial: menuLatest, preference: .latest, applyPreference: false, emptyRecoveryOptions: [initial, reply]) { choice in
            calls.append(choice); return [empty]
        }
        precondition(calls == [menuLatest] && manual.rows.isEmpty)
        calls = []
        let trulyEmpty = try await DiscussionFirstPage.load(initial: initial, preference: .latest, applyPreference: true) { choice in
            calls.append(choice); return [empty]
        }
        precondition(calls.count == 2 && trulyEmpty.rows.isEmpty && trulyEmpty.selectedID == menuLatest.id)
        calls = []
        let keepOld = try await DiscussionFirstPage.load(initial: initial, preference: .latest, applyPreference: true) { choice in
            calls.append(choice)
            return calls.count == 1 ? [.linkBar(id: "sortbar-fixture-最新回复", links: menu), .row("old")] : [empty]
        }
        precondition(calls == [initial, menuLatest] && keepOld.rows == [.row("old")] && keepOld.selectedID == menuReply.id)
        calls = []
        let error = try await DiscussionFirstPage.load(initial: initial, preference: .latest, applyPreference: true) { choice in
            calls.append(choice)
            if calls.count == 2 { throw FixtureError.failed }
            return [empty]
        }
        precondition(calls.count == 2 && error.rows.isEmpty && error.selectedID == menuLatest.id)
        print("PASS: 8 first-empty recovery, real menu, safe alternate and nonempty preservation checks")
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
