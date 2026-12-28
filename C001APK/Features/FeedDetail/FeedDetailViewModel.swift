import CoolapkKit
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
public final class FeedDetailViewModel {
    public let feedID: String
    public var feed: FeedItem? {
        didSet { replyPresentationRevision &+= 1 }
    }
    public var replies: [ReplyItem] = [] {
        didSet { replyPresentationRevision &+= 1 }
    }
    private var replyPresentationRevision: UInt64 = 0
    @ObservationIgnored private var replyPresentationCache = ReplyPresentationCache()
    public var answers: [HomeFeedRow] = []
    public var sortMode: ReplySortMode = .datelineDesc {
        didSet { if oldValue != sortMode { cancelReplyReads() } }
    }
    public var answerSortMode: AnswerSortMode = .defaultSort
    public var authorOnly = false {
        didSet { if oldValue != authorOnly { cancelReplyReads() } }
    }
    public var isCoinRepliesExpanded = false
    public var temporarilyRevealedFilter = false
    public private(set) var repliesDeferred = false

    public private(set) var isLoadingFeed = false
    public private(set) var isRefreshingDetail = false
    public private(set) var isResolvingInitialDetail = false
    public private(set) var isLoadingReplies = false
    public private(set) var isLoadingMoreReplies = false
    public private(set) var isLoadingAnswers = false
    public private(set) var isLoadingMoreAnswers = false
    public private(set) var isTogglingAuthorFollow = false
    public private(set) var isTogglingPinReply = false
    public private(set) var hasMoreReplies = true
    public private(set) var hasMoreAnswers = true
    public private(set) var errorMessage: String?
    public private(set) var isDeletedOrUnavailable = false
    public private(set) var didCheckScrollDetail = false

    @ObservationIgnored private var replyRead = ReplyReadLifecycle()
    @ObservationIgnored private var replyReadTask: Task<Void, Never>?
    private var currentAnswerPage = 1

    func replyPresentation(for feed: FeedItem, appState: AppState) -> ReplyPresentation {
        let key = ReplyPresentationKey(
            dataRevision: replyPresentationRevision,
            sort: sortMode.rawValue,
            authorOnly: authorOnly,
            foldCoins: appState.settings.foldCoinReplies,
            blockedUsers: appState.blacklist.blockedUsers,
            filterEnabled: appState.contentFilter.enabled,
            filterRevision: appState.contentFilter.presentationRevision
        )
        // 读取依赖后再调用缓存；闭包只使用本轮快照及原有过滤规则。
        let currentReplies = replies
        let blocked = Set(key.blockedUsers)
        let filter = appState.contentFilter
        return replyPresentationCache.resolve(key) {
            ReplyPresentation.make(replies: currentReplies, pinned: feed.topReplyRows,
                                   pinFirst: key.sort == ReplySortMode.lastUpdateDesc.rawValue,
                                   foldCoins: key.foldCoins) { reply in
                reply.hasVisibleContent
                    && !blocked.contains(reply.uid)
                    && filter.match(reply: reply) == nil
                    && (!key.authorOnly || reply.uid == feed.uid || reply.isAuthor)
            }
        }
    }

    public enum AnswerSortMode: String, CaseIterable, Identifiable, Sendable {
        case defaultSort = "default"
        case dateline = "dateline"
        case like = "like"

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .defaultSort: return "默认排序"
            case .dateline: return "最新发布"
            case .like: return "最多点赞"
            }
        }
    }

    public enum ReplySortMode: String, CaseIterable, Identifiable, Sendable {
        case lastUpdateDesc = "lastupdate_desc"
        case datelineDesc = "dateline_desc"
        case popular = "popular"

        public var id: String { rawValue }

        public var label: String {
            switch self {
            case .lastUpdateDesc: return "默认排序"
            case .datelineDesc: return "最新发布"
            case .popular: return "热门评论"
            }
        }
    }

    public init(feedID: String, initialFeed: FeedItem? = nil) {
        self.feedID = feedID
        self.sortMode = ReplySortMode(rawValue: ReadingSortPreference.load(.reply).sortID) ?? .datelineDesc
        self.feed = initialFeed
        self.isRefreshingDetail = false
        self.isResolvingInitialDetail = (initialFeed == nil) || (initialFeed?.needsDetailRefresh == true)
    }

    public func loadAll(appState: AppState, forceRefreshDetail: Bool = false) async {
        isDeletedOrUnavailable = false
        guard !feedID.isEmpty, feedID != "0", !feedID.hasPrefix("deleted-") else {
            isLoadingFeed = false
            isRefreshingDetail = false
            isResolvingInitialDetail = false
            cancelReplyReads()
            feed = nil
            isDeletedOrUnavailable = true
            errorMessage = "该动态已被删除或不存在"
            return
        }

        if feed?.isDeleted == true {
            isLoadingFeed = false
            isRefreshingDetail = false
            isResolvingInitialDetail = false
            cancelReplyReads()
            feed = nil
            isDeletedOrUnavailable = true
            errorMessage = "该动态已被删除或不存在"
            appState.invalidateFeedDetailCache(id: feedID)
            return
        }

        if appState.deletedFeedIDs.contains(feedID) {
            isLoadingFeed = false
            isRefreshingDetail = false
            isResolvingInitialDetail = false
            cancelReplyReads()
            feed = nil
            isDeletedOrUnavailable = true
            errorMessage = "该动态已被删除或不存在"
            appState.invalidateFeedDetailCache(id: feedID)
            return
        }

        if !forceRefreshDetail,
           let cached = appState.cachedFeedDetail(id: feedID),
           !cached.isDeleted,
           feed == nil || appState.verifiedDetailIDs.contains(feedID) {
            feed = cached
        }

        if let existingFeed = feed {
            preheatFeedMedia(existingFeed)
        }

        let initialFeed = feed
        let hadInitialFeed = (initialFeed != nil)
        let alreadyVerified = !forceRefreshDetail && appState.verifiedDetailIDs.contains(feedID)
        let shouldFetchImmediately = forceRefreshDetail || initialFeed == nil
        didCheckScrollDetail = shouldFetchImmediately || alreadyVerified || (initialFeed?.needsDetailRefresh == false)
        let hasSzlm = !appState.settings.protocolParameters.szlmID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        repliesDeferred = !hasSzlm && replies.isEmpty

        isLoadingFeed = !hadInitialFeed
        isRefreshingDetail = false
        isResolvingInitialDetail = true
        errorMessage = nil
        // 在任何 suspension 前创建请求快照；不能由稍后启动的 async let 抢占新排序。
        let initialRepliesTask: Task<Void, Never>?
        if repliesDeferred {
            cancelReplyReads()
            hasMoreReplies = true
            initialRepliesTask = nil
        } else {
            initialRepliesTask = beginReplyRefresh(appState: appState, showLoading: replies.isEmpty)
        }

        if let initialFeed, !shouldFetchImmediately {
            let hasProductRelation = initialFeed.relationEntities.contains {
                $0.entityType.lowercased() == "product" || $0.url.contains("/product/")
            }
            let shouldRefreshProductMeta = !alreadyVerified && initialFeed.priceText.isEmpty && (initialFeed.subTabID == "6" || hasProductRelation)
            let shouldFetchPinnedRepliesMeta = hasSzlm && !alreadyVerified && initialFeed.topReplyRows.isEmpty && initialFeed.replyNum > 0
            let willResolveRemote = initialFeed.needsDetailRefresh || shouldRefreshProductMeta || shouldFetchPinnedRepliesMeta
            let shouldReloadAnswers = initialFeed.kind == .question && (answers.isEmpty || forceRefreshDetail)
            isResolvingInitialDetail = initialFeed.needsDetailRefresh || shouldReloadAnswers
            appState.cacheFeedDetail(
                initialFeed,
                verified: (!initialFeed.needsDetailRefresh && !shouldRefreshProductMeta && !shouldFetchPinnedRepliesMeta) || alreadyVerified
            )
            appState.historyAndFav.recordVisit(initialFeed, enabled: appState.settings.recordHistory)
            async let answersTask: Void = shouldReloadAnswers
                ? reloadAnswers(appState: appState)
                : ()
            async let detailTask: FeedItem? = willResolveRemote
                ? fetchFeedDetail(appState: appState)
                : nil
            let (loadedDetail, _) = await (detailTask, answersTask)
            if var loaded = loadedDetail,
               !loaded.isDeleted,
               !loaded.effectiveFeedID.isEmpty,
               (loaded.id == feedID || loaded.effectiveFeedID == feedID) {
                loaded.mergePreservedMetadata(from: initialFeed)
                preheatFeedMedia(loaded)
                if !Self.isBodyEquivalent(initialFeed, loaded) {
                    var tx = Transaction(animation: nil)
                    tx.disablesAnimations = true
                    withTransaction(tx) {
                        feed = loaded
                    }
                    appState.cacheFeedDetail(loaded, verified: true)
                } else if feed?.topReplyRows != loaded.topReplyRows {
                    feed?.topReplyRows = loaded.topReplyRows
                    appState.cacheFeedDetail(feed ?? loaded, verified: true)
                } else {
                    appState.cacheFeedDetail(loaded, verified: true)
                }
            }
            isResolvingInitialDetail = false
            isLoadingFeed = false
            await waitForReplyRead(initialRepliesTask)
            return
        }

        async let loadedFeed = fetchFeedDetail(appState: appState)

        if var loaded = await loadedFeed,
           !loaded.isDeleted,
           !loaded.effectiveFeedID.isEmpty,
           (loaded.id == feedID || loaded.effectiveFeedID == feedID) {
            if let initialFeed {
                loaded.mergePreservedMetadata(from: initialFeed)
            }
            preheatFeedMedia(loaded)
            if hadInitialFeed {
                var tx = Transaction(animation: nil)
                tx.disablesAnimations = true
                withTransaction(tx) {
                    feed = loaded
                }
            } else {
                feed = loaded
            }
            appState.cacheFeedDetail(loaded, verified: true)
            appState.historyAndFav.recordVisit(loaded, enabled: appState.settings.recordHistory)
            if loaded.kind == .question {
                await reloadAnswers(appState: appState)
            }
        }
        isRefreshingDetail = false
        isResolvingInitialDetail = false
        isLoadingFeed = false

        await waitForReplyRead(initialRepliesTask)
    }

    public func loadDeferredReplies(appState: AppState) async {
        guard !Task.isCancelled else { return }
        repliesDeferred = false
        let task = beginReplyRefresh(appState: appState, showLoading: true, restoreDeferredOnEmpty: true)
        await waitForReplyRead(task)
    }

    /// Quietly checks on scroll whether a potentially truncated/collapsed feed needs updating,
    /// skipping network requests when the initial card is already complete and skipping UI updates if identical.
    public func checkDetailConsistencyOnScrollIfNeeded(appState: AppState) async {
        guard !didCheckScrollDetail, let current = feed else { return }
        didCheckScrollDetail = true
        if appState.verifiedDetailIDs.contains(feedID) { return }
        guard current.needsDetailRefresh else {
            appState.cacheFeedDetail(current, verified: true)
            return
        }
        guard var loaded = await fetchFeedDetail(appState: appState),
              !loaded.isDeleted,
              !loaded.effectiveFeedID.isEmpty,
              (loaded.id == feedID || loaded.effectiveFeedID == feedID) else { return }
        loaded.mergePreservedMetadata(from: current)
        preheatFeedMedia(loaded)
        guard !Self.isBodyEquivalent(current, loaded) else {
            if current.topReplyRows != loaded.topReplyRows {
                var synced = current
                synced.topReplyRows = loaded.topReplyRows
                feed = synced
                appState.cacheFeedDetail(synced, verified: true)
            } else {
                appState.cacheFeedDetail(current, verified: true)
            }
            return
        }

        var tx = Transaction(animation: nil)
        tx.disablesAnimations = true
        withTransaction(tx) {
            feed = loaded
        }
        appState.cacheFeedDetail(loaded, verified: true)
        appState.historyAndFav.recordVisit(loaded, enabled: appState.settings.recordHistory)
        if loaded.kind == .question, answers.isEmpty {
            await reloadAnswers(appState: appState)
        }
    }

    private func preheatFeedMedia(_ item: FeedItem) {
        var urls: [String] = []
        if !item.cover.isEmpty {
            urls.append(FeedMedia(sourceUrl: item.cover).thumbnailUrl)
        }
        for part in item.articleParts where part.type == "image" && !part.url.isEmpty {
            urls.append(FeedMedia(sourceUrl: part.url).thumbnailUrl)
        }
        for media in item.mediaItems where !media.sourceUrl.isEmpty {
            urls.append(media.thumbnailUrl)
        }
        guard !urls.isEmpty else { return }
        let maxSize: CGFloat? = (item.kind == .feedArticle || !item.articleParts.isEmpty) ? 1400 : 1080
        Task(priority: .background) {
            await ImagePipeline.shared.preheat(urls: Array(urls.prefix(8)), maxPixelSize: maxSize)
        }
    }

    public func reloadAnswers(appState: AppState) async {
        currentAnswerPage = 1
        hasMoreAnswers = true
        isLoadingAnswers = true
        defer { isLoadingAnswers = false }
        await fetchAnswers(page: 1, append: false, appState: appState)
    }

    public func loadMoreAnswers(appState: AppState) async {
        guard !isLoadingAnswers, !isLoadingMoreAnswers, hasMoreAnswers else { return }
        isLoadingMoreAnswers = true
        defer { isLoadingMoreAnswers = false }
        await fetchAnswers(page: currentAnswerPage + 1, append: true, appState: appState)
    }

    private func fetchAnswers(page: Int, append: Bool, appState: AppState) async {
        do {
            let fetched = try await API.questionAnswers(
                id: feedID,
                page: page,
                sort: answerSortMode.rawValue
            )
            if !fetched.isEmpty {
                ImagePipeline.shared.preheatRows(fetched, from: -1)
            }
            if append {
                var seen = Set(answers.map(\.id))
                let unique = fetched.filter { seen.insert($0.id).inserted }
                answers.append(contentsOf: unique)
                hasMoreAnswers = !unique.isEmpty
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    answers = fetched
                }
                hasMoreAnswers = !fetched.isEmpty
            }
            currentAnswerPage = page
        } catch {
            _ = await appState.handleAPIError(error)
        }
    }

    private static func isBodyEquivalent(_ lhs: FeedItem, _ rhs: FeedItem) -> Bool {
        lhs.messageTitle == rhs.messageTitle
            && lhs.message.utf16.count == rhs.message.utf16.count
            && lhs.message == rhs.message
            && lhs.articleParts.count == rhs.articleParts.count
            && lhs.mediaItems.count == rhs.mediaItems.count
            && lhs.isTruncated == rhs.isTruncated
            && (lhs.vote == nil) == (rhs.vote == nil)
            && lhs.priceText == rhs.priceText
            && lhs.dealStatusText == rhs.dealStatusText
            && lhs.extraURL == rhs.extraURL
            && lhs.subTabBadgeText == rhs.subTabBadgeText
            && lhs.ratingInfo == rhs.ratingInfo
            && lhs.videoInfo == rhs.videoInfo
    }

    private func fetchFeedDetail(appState: AppState) async -> FeedItem? {
        do {
            return try await API.feedDetail(id: feedID)
        } catch {
            if let apiErr = error as? APIError, apiErr.isUnavailableOrDeletedFeedError {
                isDeletedOrUnavailable = true
                errorMessage = "该动态已被删除或不存在"
                feed = nil
                appState.invalidateFeedDetailCache(id: feedID)
                return nil
            }
            // If we already have the feed card summary from timeline, do not block
            // the user with an extra captcha popup just for refreshing detail metadata.
            if feed != nil, case APIError.captchaRequired = error {
                return nil
            }
            let retried = await appState.handleAPIError(error)
            if retried {
                do {
                    return try await API.feedDetail(id: feedID)
                } catch {
                    if let apiErr = error as? APIError, apiErr.isUnavailableOrDeletedFeedError {
                        isDeletedOrUnavailable = true
                        errorMessage = "该动态已被删除或不存在"
                        feed = nil
                        appState.invalidateFeedDetailCache(id: feedID)
                    }
                    return nil
                }
            } else if feed == nil {
                errorMessage = error.localizedDescription
            }
            return nil
        }
    }

    // MARK: - Reply read lifecycle

    private var replyQuery: ReplyReadLifecycle.Query {
        .init(sort: sortMode.rawValue, authorOnly: authorOnly)
    }

    /// 退出阅读页或查询条件变化时立即失效；即使底层没响应取消，也不能写回旧结果。
    public func cancelReplyReads(preservingCommittedPage: Bool = false) {
        replyRead.invalidate(preservingCommittedPage: preservingCommittedPage)
        replyReadTask?.cancel()
        replyReadTask = nil
        isLoadingReplies = false
        isLoadingMoreReplies = false
    }

    public func reloadReplies(appState: AppState) async {
        let task = beginReplyRefresh(appState: appState, showLoading: true)
        await waitForReplyRead(task)
    }

    public func loadMoreReplies(appState: AppState) async {
        guard !Task.isCancelled, hasMoreReplies,
              let request = replyRead.beginMore(query: replyQuery) else { return }
        let task = startReplyRead(request, appState: appState, showLoading: true)
        await waitForReplyRead(task)
    }

    private func beginReplyRefresh(
        appState: AppState,
        showLoading: Bool,
        restoreDeferredOnEmpty: Bool = false
    ) -> Task<Void, Never>? {
        guard !Task.isCancelled else { return nil }
        let request = replyRead.beginFirst(query: replyQuery)
        hasMoreReplies = true
        return startReplyRead(request, appState: appState, showLoading: showLoading,
                              restoreDeferredOnEmpty: restoreDeferredOnEmpty)
    }

    private func startReplyRead(
        _ request: ReplyReadLifecycle.Request,
        appState: AppState,
        showLoading: Bool,
        restoreDeferredOnEmpty: Bool = false
    ) -> Task<Void, Never> {
        replyReadTask?.cancel()
        isLoadingReplies = !request.appends && showLoading
        isLoadingMoreReplies = request.appends
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                // 只允许本轮清理本轮 spinner，旧 defer 不会清掉新请求的状态。
                if self.replyRead.finish(request) {
                    self.replyReadTask = nil
                    self.isLoadingReplies = false
                    self.isLoadingMoreReplies = false
                    if restoreDeferredOnEmpty && !Task.isCancelled {
                        let hasSzlm = !appState.settings.protocolParameters.szlmID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        if self.replies.isEmpty && !hasSzlm {
                            self.repliesDeferred = true
                        }
                    }
                }
            }
            await self.fetchReplies(request, appState: appState)
        }
        replyReadTask = task
        return task
    }

    private func waitForReplyRead(_ task: Task<Void, Never>?) async {
        guard let task else { return }
        // Task 是当前读取的取消句柄；SwiftUI 外层 task 取消时显式向内传递。
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func acceptsReplyRead(_ request: ReplyReadLifecycle.Request) -> Bool {
        !Task.isCancelled && !isDeletedOrUnavailable && replyRead.accepts(request, query: replyQuery)
    }

    private func fetchReplies(_ request: ReplyReadLifecycle.Request, appState: AppState) async {
        guard acceptsReplyRead(request) else { return }
        do {
            let fetched = try await API.replies(
                feedID: feedID,
                page: request.page,
                listType: request.query.sort,
                authorOnly: request.query.authorOnly
            )
            // 先验收归属再预取/提交，避免滚动离开后或旧排序返回后做无用工作。
            guard acceptsReplyRead(request) else { return }
            if !fetched.isEmpty {
                ImagePipeline.shared.preheatReplies(fetched, from: -1)
            }
            if request.appends {
                var seen = Set(replies.map(\.id))
                let unique = fetched.filter { seen.insert($0.id).inserted }
                withAnimation(.easeInOut(duration: 0.2)) {
                    replies.append(contentsOf: unique)
                }
                hasMoreReplies = !unique.isEmpty
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    replies = fetched
                }
                hasMoreReplies = !fetched.isEmpty
            }
            replyRead.markSuccess(request)
        } catch {
            guard !(error is CancellationError), acceptsReplyRead(request) else { return }
            let retried = await appState.handleAPIError(error)
            if retried && !request.appends && acceptsReplyRead(request) {
                await fetchReplies(request, appState: appState)
            }
        }
    }

    public func toggleLike(appState: AppState) async {
        guard var current = feed else { return }
        guard appState.accounts.isLoggedIn else {
            appState.showLoginSheet = true
            return
        }
        let target = !current.isLiked
        current.isLiked = target
        current.likeNum = max(0, current.likeNum + (target ? 1 : -1))
        feed = current
        do {
            try await API.likeFeed(id: current.id, liked: target)
        } catch {
            current.isLiked = !target
            current.likeNum = max(0, current.likeNum + (target ? -1 : 1))
            feed = current
            _ = await appState.handleAPIError(error)
        }
    }

    public func toggleCollect(appState: AppState) async {
        guard let current = feed else { return }
        appState.favoritePickerFeed = current
    }

    public func toggleAuthorFollow(appState: AppState) async {
        guard var current = feed, !current.uid.isEmpty else { return }
        let shouldWriteCloud = appState.accounts.isLoggedIn && appState.settings.defaultFollowTarget == .cloud
        if !shouldWriteCloud {
            if appState.localFollow.contains(uid: current.uid) {
                appState.localFollow.unfollow(uid: current.uid)
                appState.showToast("已取消本机关注")
            } else {
                appState.localFollow.follow(uid: current.uid, username: current.username, avatar: current.avatar)
                appState.showToast("已加入本机关注")
            }
            return
        }
        guard !isTogglingAuthorFollow else { return }
        isTogglingAuthorFollow = true
        defer { isTogglingAuthorFollow = false }

        let target = !current.isAuthorFollowed
        current.isAuthorFollowed = target
        feed = current
        do {
            try await API.followUser(uid: current.uid, follow: target)
            if !target && appState.localFollow.contains(uid: current.uid) {
                appState.localFollow.unfollow(uid: current.uid)
            }
            appState.showToast(target ? "已同步关注至云端" : "已取消关注")
        } catch {
            current.isAuthorFollowed = !target
            feed = current
            _ = await appState.handleAPIError(error)
        }
    }

    public func toggleReplyLike(_ reply: ReplyItem, appState: AppState) async {
        guard appState.accounts.isLoggedIn else {
            appState.showLoginSheet = true
            return
        }
        let replyIdx = replies.firstIndex(where: { $0.id == reply.id })
        let topIdx = feed?.topReplyRows.firstIndex(where: { $0.id == reply.id })
        guard replyIdx != nil || topIdx != nil else { return }

        let currentLiked: Bool
        if let replyIdx {
            currentLiked = replies[replyIdx].isLiked
        } else if let topIdx, let currentFeed = feed {
            currentLiked = currentFeed.topReplyRows[topIdx].isLiked
        } else {
            return
        }

        let target = !currentLiked
        if let replyIdx {
            replies[replyIdx].isLiked = target
            replies[replyIdx].likeNum = max(0, replies[replyIdx].likeNum + (target ? 1 : -1))
        }
        if let topIdx, var currentFeed = feed {
            currentFeed.topReplyRows[topIdx].isLiked = target
            currentFeed.topReplyRows[topIdx].likeNum = max(0, currentFeed.topReplyRows[topIdx].likeNum + (target ? 1 : -1))
            feed = currentFeed
        }

        do {
            try await API.likeReply(id: reply.id, liked: target)
            if let currentFeed = feed, topIdx != nil {
                appState.cacheFeedDetail(currentFeed, verified: appState.verifiedDetailIDs.contains(feedID))
            }
        } catch {
            if let replyIdx, replies.indices.contains(replyIdx) {
                replies[replyIdx].isLiked = currentLiked
                replies[replyIdx].likeNum = max(0, replies[replyIdx].likeNum + (target ? -1 : 1))
            }
            if let topIdx, var currentFeed = feed, currentFeed.topReplyRows.indices.contains(topIdx) {
                currentFeed.topReplyRows[topIdx].isLiked = currentLiked
                currentFeed.topReplyRows[topIdx].likeNum = max(0, currentFeed.topReplyRows[topIdx].likeNum + (target ? -1 : 1))
                feed = currentFeed
            }
            _ = await appState.handleAPIError(error)
        }
    }

    public func togglePinReply(_ reply: ReplyItem, appState: AppState) async {
        guard !isTogglingPinReply else { return }
        isTogglingPinReply = true
        defer { isTogglingPinReply = false }

        let shouldUnpin = reply.isTop
        do {
            try await API.pinReply(feedID: feedID, replyID: shouldUnpin ? nil : reply.id)
            withAnimation(.snappy(duration: 0.24)) {
                for idx in replies.indices {
                    replies[idx].isTop = (!shouldUnpin && replies[idx].id == reply.id)
                }
                if var currentFeed = feed {
                    if shouldUnpin {
                        currentFeed.topReplyRows.removeAll()
                    } else {
                        var pinnedCopy = reply
                        pinnedCopy.isTop = true
                        currentFeed.topReplyRows = [pinnedCopy]
                    }
                    feed = currentFeed
                }
            }
            if let updatedFeed = feed {
                appState.cacheFeedDetail(updatedFeed, verified: appState.verifiedDetailIDs.contains(feedID))
            }
            appState.showToast(shouldUnpin ? "已取消置顶" : "已置顶评论")
        } catch {
            _ = await appState.handleAPIError(error)
        }
    }

    public func deleteReply(_ reply: ReplyItem, appState: AppState) async {
        do {
            try await API.deleteReply(id: reply.id)
            replies.removeAll { $0.id == reply.id }
            if var currentFeed = feed {
                currentFeed.topReplyRows.removeAll { $0.id == reply.id }
                currentFeed.replyNum = max(0, currentFeed.replyNum - 1)
                feed = currentFeed
                appState.cacheFeedDetail(currentFeed, verified: appState.verifiedDetailIDs.contains(feedID))
            }
            appState.showToast("已删除评论")
        } catch {
            _ = await appState.handleAPIError(error)
        }
    }

    public func deleteFeed(appState: AppState) async -> Bool {
        do {
            try await API.deleteFeed(id: feedID)
            appState.markFeedDeleted(id: feedID)
            appState.showToast("已删除动态")
            return true
        } catch {
            _ = await appState.handleAPIError(error)
            return false
        }
    }
}

// MARK: - Reply read request ownership

/// 纯读状态：快照包含查询和请求序号；只有成功首屏才能开始该查询的下一页。
/// 无服务、视图或认证依赖，便于以延迟替身验证跨 await 竞态。
struct ReplyReadLifecycle {
    struct Query: Equatable, Sendable {
        let sort: String
        let authorOnly: Bool
    }

    struct Request: Equatable, Sendable {
        let sequence: UInt64
        let query: Query
        let page: Int

        var appends: Bool { page > 1 }
    }

    private var sequence: UInt64 = 0
    private var active: Request?
    private var committedQuery: Query?
    private var committedPage = 0

    mutating func beginFirst(query: Query) -> Request {
        committedQuery = nil
        committedPage = 0
        return begin(query: query, page: 1)
    }

    mutating func beginMore(query: Query) -> Request? {
        guard active == nil, committedQuery == query, committedPage > 0 else { return nil }
        return begin(query: query, page: committedPage + 1)
    }

    private mutating func begin(query: Query, page: Int) -> Request {
        sequence &+= 1
        let request = Request(sequence: sequence, query: query, page: page)
        active = request
        return request
    }

    func accepts(_ request: Request, query: Query) -> Bool {
        active == request && request.query == query
    }

    mutating func markSuccess(_ request: Request) {
        guard active == request else { return }
        committedQuery = request.query
        committedPage = request.page
    }

    @discardableResult
    mutating func finish(_ request: Request) -> Bool {
        guard active == request else { return false }
        active = nil
        return true
    }

    mutating func invalidate(preservingCommittedPage: Bool = false) {
        sequence &+= 1
        active = nil
        // 暂时进入图片/下一级页面，可保留已完整提交的分页位置。
        // 筛选改变、错误详情或新首屏则必须重新取得第一页。
        if !preservingCommittedPage {
            committedQuery = nil
            committedPage = 0
        }
    }
}
