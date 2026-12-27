import CoolapkKit
import Foundation

/// 仅负责阅读列表的派生结果，不修改原始回复数据或服务端排序。
struct ReplyPresentation {
    let visible: [ReplyItem]
    let normal: [ReplyItem]
    let coins: [ReplyItem]

    static func make(replies: [ReplyItem], pinned: [ReplyItem], pinFirst: Bool,
                     foldCoins: Bool, passesFilter: (ReplyItem) -> Bool) -> Self {
        let pinnedIDs = Set(pinned.map(\.id))
        let filtered = replies.filter(passesFilter).map { item -> ReplyItem in
            guard pinnedIDs.contains(item.id), !item.isTop else { return item }
            var copy = item
            copy.isTop = true
            return copy
        }

        // 只有“默认排序”将置顶搬至最前；其它模式保持服务端给出的顺序。
        var visible = filtered
        if pinFirst {
            let replyByID = Dictionary(filtered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            var pinnedReplies: [ReplyItem] = []
            var seen: Set<String> = []
            for item in pinned where passesFilter(item) {
                guard seen.insert(item.id).inserted else { continue }
                var copy = replyByID[item.id] ?? item
                copy.isTop = true
                pinnedReplies.append(copy)
            }
            for item in filtered where item.isTop {
                if seen.insert(item.id).inserted { pinnedReplies.append(item) }
            }
            visible = pinnedReplies + filtered.filter { !seen.contains($0.id) }
        }

        let coins = foldCoins
            ? visible.filter { !$0.isTop && FeedHTMLParser.isCoinOnlyReply(message: $0.message, pics: $0.pics) }
            : []
        let coinIDs = Set(coins.map(\.id))
        return Self(visible: visible, normal: visible.filter { !coinIDs.contains($0.id) }, coins: coins)
    }
}

/// 单个详情页面仅保留最近一个派生结果。数据版本由拥有数据的 ViewModel 管理；
/// 不能以 ReplyItem 的轻量 Equatable 实现作为缓存键，否则正文变化可能被忽略。
struct ReplyPresentationKey: Equatable {
    let dataRevision: UInt64
    let sort: String
    let authorOnly: Bool
    let foldCoins: Bool
    let blockedUsers: [String]
    let filterEnabled: Bool
    let filterRevision: Int
}

struct ReplyPresentationCache {
    private var key: ReplyPresentationKey?
    private var value: ReplyPresentation?

    mutating func resolve(_ key: ReplyPresentationKey, make: () -> ReplyPresentation) -> ReplyPresentation {
        if self.key == key, let value { return value }
        let fresh = make()
        self.key = key
        value = fresh
        return fresh
    }
}
