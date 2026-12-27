import CoolapkKit
import Foundation
import Observation
import SwiftUI

// MARK: - Home cache retention policy

/// 仅管理首页列表快照；按行数限制不可见分类而非截断当前阅读列表。
/// 行数是近似成本，不代表实际字节；图片仍由 ImagePipeline 独立管理。
struct HomeCacheRetention<Key: Hashable> {
    let maxInactiveTabs: Int
    let maxInactiveRows: Int
    private(set) var recentKeys: [Key] = []
    private var generations: [Key: UInt64] = [:]
    private var nextGeneration: UInt64 = 0

    init(maxInactiveTabs: Int = 4, maxInactiveRows: Int = 300) {
        precondition(maxInactiveTabs >= 0 && maxInactiveRows >= 0)
        self.maxInactiveTabs = maxInactiveTabs
        self.maxInactiveRows = maxInactiveRows
    }

    mutating func touch(_ key: Key) {
        recentKeys.removeAll { $0 == key }
        recentKeys.append(key)
    }

    mutating func begin(_ key: Key) -> UInt64 {
        touch(key)
        nextGeneration &+= 1
        generations[key] = nextGeneration
        return nextGeneration
    }

    func accepts(_ key: Key, generation: UInt64) -> Bool {
        generations[key] == generation
    }

    mutating func invalidate(_ key: Key) {
        generations.removeValue(forKey: key)
    }

    mutating func reset() {
        recentKeys.removeAll()
        generations.removeAll()
        // 单调序号不重置，避免清空后重新进入同一分类时接收旧结果。
    }

    mutating func evictions(rowCounts: [Key: Int], protected: Set<Key>) -> [Key] {
        var inactive = recentKeys.filter { !protected.contains($0) }
        var rowCount = inactive.reduce(0) { $0 + (rowCounts[$1] ?? 0) }
        var evicted: [Key] = []
        while inactive.count > maxInactiveTabs || rowCount > maxInactiveRows {
            let key = inactive.removeFirst()
            rowCount -= rowCounts[key] ?? 0
            evicted.append(key)
            invalidate(key)
        }
        if !evicted.isEmpty {
            let removed = Set(evicted)
            recentKeys.removeAll { removed.contains($0) }
        }
        return evicted
    }
}

// MARK: - Home feed view model

@MainActor
@Observable
public final class HomeFeedViewModel {
    public private(set) var rowsByTab: [HomeTabType: [HomeFeedRow]] = [:]
    public private(set) var subCategoriesByTab: [HomeTabType: [HomeSection]] = [:]
    public private(set) var selectedSubCategoryByTab: [HomeTabType: HomeSection] = [:]
    public private(set) var loadingTabs: Set<HomeTabType> = []
    public private(set) var loadedTabs: Set<HomeTabType> = []
    public private(set) var loadingMoreTabs: Set<HomeTabType> = []
    public private(set) var hasMoreByTab: [HomeTabType: Bool] = [:]
    public private(set) var errorByTab: [HomeTabType: String] = [:]

    public private(set) var serverRowsByID: [String: [HomeFeedRow]] = [:]
    public private(set) var loadingServerTabIDs: Set<String> = []
    public private(set) var loadedServerTabIDs: Set<String> = []
    public private(set) var loadingMoreServerTabIDs: Set<String> = []
    public private(set) var hasMoreByServerTabID: [String: Bool] = [:]
    public private(set) var errorByServerTabID: [String: String] = [:]
    private var pageByServerTabID: [String: Int] = [:]

    private var pageByTab: [HomeTabType: Int] = [:]
    private var sessionMarker = -1
    private var dynamicURLByTab: [HomeTabType: String] = [:]
    private var didLoadDynamicTabs = false
    private enum CacheKey: Hashable {
        case builtin(HomeTabType)
        case server(String)

        init(_ displayTab: HomeDisplayTab) {
            switch displayTab {
            case let .builtin(tab): self = .builtin(tab)
            case let .server(tab): self = .server(tab.id)
            }
        }
    }

    @ObservationIgnored private var cacheRetention = HomeCacheRetention<CacheKey>()
    @ObservationIgnored private var activeCacheKey: CacheKey?
    @ObservationIgnored private var protectedCacheKeys: Set<CacheKey> = []

    /// 首页横向分页器会保留当前页及前后各一页，不能在滑动时清空这些列表。
    public func updateVisibleTabs(active: HomeDisplayTab, in tabs: [HomeDisplayTab]) {
        let resolved = tabs.contains(active) ? active : (tabs.first ?? .builtin(.feed))
        let key = CacheKey(resolved)
        var protected = Set([key])
        if let index = tabs.firstIndex(of: resolved) {
            let start = max(0, index - 1)
            let end = min(tabs.count - 1, index + 1)
            protected.formUnion(tabs[start...end].map(CacheKey.init))
        }
        if let previous = activeCacheKey, previous != key {
            // 当前列表数据和页码继续保留；仅废弃旧的加载结果与完成回调。
            invalidatePending(previous)
        }
        activeCacheKey = key
        protectedCacheKeys = protected
        if cacheRetention.recentKeys.contains(key) { cacheRetention.touch(key) }
        trimInactiveCaches()
    }

    private func mayLoad(_ key: CacheKey) -> Bool {
        !Task.isCancelled && (activeCacheKey == nil || activeCacheKey == key)
    }

    private func current(_ key: CacheKey, generation: UInt64, session: Int, appState: AppState) -> Bool {
        session == appState.sessionVersion && cacheRetention.accepts(key, generation: generation)
    }

    private func canApply(_ key: CacheKey, generation: UInt64, session: Int, appState: AppState) -> Bool {
        !Task.isCancelled && current(key, generation: generation, session: session, appState: appState)
    }

    private func invalidatePending(_ key: CacheKey) {
        cacheRetention.invalidate(key)
        switch key {
        case let .builtin(tab):
            loadingTabs.remove(tab)
            loadingMoreTabs.remove(tab)
        case let .server(id):
            loadingServerTabIDs.remove(id)
            loadingMoreServerTabIDs.remove(id)
        }
    }

    private func trimInactiveCaches(alsoProtect key: CacheKey? = nil) {
        var counts: [CacheKey: Int] = [:]
        for (tab, rows) in rowsByTab { counts[.builtin(tab)] = rows.count }
        for (id, rows) in serverRowsByID { counts[.server(id)] = rows.count }
        var protected = protectedCacheKeys
        // 无视图的独立测试/调用者也不能在自身拉取时截断当前页。
        if activeCacheKey == nil, let key { protected.insert(key) }
        for key in cacheRetention.evictions(rowCounts: counts, protected: protected) {
            invalidatePending(key)
            switch key {
            case let .builtin(tab):
                rowsByTab.removeValue(forKey: tab)
                loadedTabs.remove(tab)
                pageByTab.removeValue(forKey: tab)
                hasMoreByTab.removeValue(forKey: tab)
                errorByTab.removeValue(forKey: tab)
            case let .server(id):
                serverRowsByID.removeValue(forKey: id)
                loadedServerTabIDs.remove(id)
                pageByServerTabID.removeValue(forKey: id)
                hasMoreByServerTabID.removeValue(forKey: id)
                errorByServerTabID.removeValue(forKey: id)
            }
        }
    }

    public init() {}

    public func syncSessionIfNeeded(appState: AppState) {
        if sessionMarker != appState.sessionVersion {
            sessionMarker = appState.sessionVersion
            rowsByTab.removeAll()
            subCategoriesByTab.removeAll()
            selectedSubCategoryByTab.removeAll()
            loadingTabs.removeAll()
            loadedTabs.removeAll()
            loadingMoreTabs.removeAll()
            hasMoreByTab.removeAll()
            errorByTab.removeAll()
            serverRowsByID.removeAll()
            loadingServerTabIDs.removeAll()
            loadedServerTabIDs.removeAll()
            loadingMoreServerTabIDs.removeAll()
            hasMoreByServerTabID.removeAll()
            errorByServerTabID.removeAll()
            pageByServerTabID.removeAll()
            pageByTab.removeAll()
            cacheRetention.reset()
        }
    }

    public func selectSubCategory(_ section: HomeSection, for tab: HomeTabType, appState: AppState) async {
        guard mayLoad(.builtin(tab)) else { return }
        selectedSubCategoryByTab[tab] = section
        invalidatePending(.builtin(tab))
        rowsByTab[tab] = []
        loadedTabs.remove(tab)
        pageByTab.removeValue(forKey: tab)
        hasMoreByTab.removeValue(forKey: tab)
        await loadInitial(tab: tab, appState: appState, force: true)
    }

    public func loadInitial(tab: HomeTabType, appState: AppState, force: Bool = false) async {
        syncSessionIfNeeded(appState: appState)
        let key = CacheKey.builtin(tab)
        guard mayLoad(key) else { return }
        cacheRetention.touch(key)
        trimInactiveCaches(alsoProtect: key)
        if !force, loadedTabs.contains(tab), let existing = rowsByTab[tab], !existing.isEmpty { return }
        if !force && loadingTabs.contains(tab) { return }

        let generation = cacheRetention.begin(key)
        loadingMoreTabs.remove(tab)
        loadingTabs.insert(tab)
        errorByTab[tab] = nil
        let expectedSession = appState.sessionVersion
        let succeeded = await fetch(tab: tab, page: 1, append: false, appState: appState,
                                    expectedSession: expectedSession, generation: generation)
        guard current(key, generation: generation, session: expectedSession, appState: appState) else { return }
        loadingTabs.remove(tab)
        if succeeded && !Task.isCancelled {
            loadedTabs.insert(tab)
        }
        trimInactiveCaches(alsoProtect: key)
    }

    public func loadMore(tab: HomeTabType, appState: AppState) async {
        let key = CacheKey.builtin(tab)
        guard sessionMarker == appState.sessionVersion, mayLoad(key), loadedTabs.contains(tab),
              !loadingTabs.contains(tab),
              !loadingMoreTabs.contains(tab),
              hasMoreByTab[tab] != false else { return }

        let generation = cacheRetention.begin(key)
        loadingMoreTabs.insert(tab)
        let nextPage = (pageByTab[tab] ?? 1) + 1
        let expectedSession = appState.sessionVersion
        _ = await fetch(tab: tab, page: nextPage, append: true, appState: appState,
                        expectedSession: expectedSession, generation: generation)
        guard current(key, generation: generation, session: expectedSession, appState: appState) else { return }
        loadingMoreTabs.remove(tab)
        trimInactiveCaches(alsoProtect: key)
    }

    public func loadInitialServerTab(_ tab: ServerHomeTab, appState: AppState, force: Bool = false) async {
        syncSessionIfNeeded(appState: appState)
        let key = CacheKey.server(tab.id)
        guard mayLoad(key) else { return }
        cacheRetention.touch(key)
        trimInactiveCaches(alsoProtect: key)
        if !force && (loadedServerTabIDs.contains(tab.id) || loadingServerTabIDs.contains(tab.id)) {
            return
        }
        let generation = cacheRetention.begin(key)
        loadingMoreServerTabIDs.remove(tab.id)
        loadingServerTabIDs.insert(tab.id)
        errorByServerTabID[tab.id] = nil
        let expectedSession = appState.sessionVersion
        defer {
            if current(key, generation: generation, session: expectedSession, appState: appState) {
                loadingServerTabIDs.remove(tab.id)
                if !Task.isCancelled { loadedServerTabIDs.insert(tab.id) }
                trimInactiveCaches(alsoProtect: key)
            }
        }
        do {
            let loaded = try await API.linkFeed(link: tab.url, page: 1)
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return }
            withAnimation(.smooth(duration: 0.24)) {
                serverRowsByID[tab.id] = loaded
            }
            pageByServerTabID[tab.id] = 1
            hasMoreByServerTabID[tab.id] = !loaded.isEmpty
        } catch {
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return }
            _ = await appState.handleAPIError(error)
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return }
            errorByServerTabID[tab.id] = error.localizedDescription
        }
    }

    public func loadMoreServerTab(_ tab: ServerHomeTab, appState: AppState) async {
        let key = CacheKey.server(tab.id)
        guard sessionMarker == appState.sessionVersion, mayLoad(key), loadedServerTabIDs.contains(tab.id),
              !loadingServerTabIDs.contains(tab.id),
              !loadingMoreServerTabIDs.contains(tab.id),
              hasMoreByServerTabID[tab.id] != false else { return }
        let generation = cacheRetention.begin(key)
        loadingMoreServerTabIDs.insert(tab.id)
        let expectedSession = appState.sessionVersion
        defer {
            if current(key, generation: generation, session: expectedSession, appState: appState) {
                loadingMoreServerTabIDs.remove(tab.id)
                trimInactiveCaches(alsoProtect: key)
            }
        }
        let nextPage = (pageByServerTabID[tab.id] ?? 1) + 1
        do {
            let loaded = try await API.linkFeed(link: tab.url, page: nextPage)
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return }
            var seen = Set((serverRowsByID[tab.id] ?? []).map(\.id))
            let unique = loaded.filter { seen.insert($0.id).inserted }
            if unique.isEmpty {
                hasMoreByServerTabID[tab.id] = false
                appState.showToast("没有更多新帖子了")
            } else {
                serverRowsByID[tab.id, default: []].append(contentsOf: unique)
                pageByServerTabID[tab.id] = nextPage
            }
        } catch {
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return }
            _ = await appState.handleAPIError(error)
        }
    }

    private func loadDynamicTabsIfNeeded() async {
        guard !didLoadDynamicTabs else { return }
        didLoadDynamicTabs = true
        guard let map = try? await API.homeTabLinks(), !map.isEmpty else { return }
        var resolved: [HomeTabType: String] = [:]
        for tab in HomeTabType.allCases where tab != .none {
            if let url = map[tab.label], !url.isEmpty {
                resolved[tab] = url
            }
        }
        dynamicURLByTab = resolved
    }

    private func fetch(tab: HomeTabType, page: Int, append: Bool, appState: AppState, expectedSession: Int, generation: UInt64) async -> Bool {
        let key = CacheKey.builtin(tab)
        await loadDynamicTabsIfNeeded()
        guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
        do {
            let loaded: [HomeFeedRow]
            if tab != .feed && tab != .follow && tab != .topic && tab != .product && tab != .none,
               let dynamicURL = dynamicURLByTab[tab], !dynamicURL.isEmpty,
               let dynamicRows = try? await API.linkFeed(link: dynamicURL, page: page),
               !dynamicRows.isEmpty {
                loaded = dynamicRows
            } else {
            switch tab {
            case .feed:
                loaded = try await API.homeFeed(page: page)
            case .hot:
                loaded = try await API.pageFeed(pageName: "V9_HOME_TAB_RANKING", page: page)
            case .headline:
                loaded = try await API.headlineFeed(page: page)
            case .question:
                if append {
                    loaded = try await API.pageFeed(pageName: "V9_HOME_TAB_WENDA", page: page)
                } else {
                    let wenda = (try? await API.pageFeed(pageName: "V9_HOME_TAB_WENDA", page: page)) ?? []
                    if !wenda.isEmpty {
                        loaded = wenda
                    } else {
                        let v11 = (try? await API.pageFeed(pageName: "V11_FIND_QUESTION", page: page)) ?? []
                        if !v11.isEmpty {
                            loaded = v11
                        } else {
                            loaded = try await API.linkFeed(link: "#/feed/questionList", page: page)
                        }
                    }
                }
            case .goods:
                loaded = try await API.goodsRecommendationFeed(page: page)
            case .topic:
                if subCategoriesByTab[.topic]?.isEmpty != false {
                    let categories = try await API.topicVerticalTabs()
                    guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
                    subCategoriesByTab[.topic] = categories
                    if selectedSubCategoryByTab[.topic] == nil {
                        selectedSubCategoryByTab[.topic] = categories.count > 1 ? categories[1] : categories.first
                    }
                }
                if let sub = selectedSubCategoryByTab[.topic], !sub.url.isEmpty {
                    loaded = try await API.linkFeed(link: sub.url, page: page)
                } else {
                    loaded = try await API.pageFeed(pageName: "V11_VERTICAL_TOPIC", page: page)
                }
            case .product:
                if subCategoriesByTab[.product]?.isEmpty != false {
                    let categories = try await API.productCategoryTabs()
                    guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
                    subCategoriesByTab[.product] = categories
                    if selectedSubCategoryByTab[.product] == nil {
                        selectedSubCategoryByTab[.product] = categories.first
                    }
                }
                if let sub = selectedSubCategoryByTab[.product], !sub.url.isEmpty {
                    loaded = try await API.linkFeed(link: sub.url, page: page)
                } else {
                    let json = try await CoolapkClient.shared.get("/v6/product/categoryList", ["page": String(page)])
                    loaded = API.rows(from: json.data.array)
                }
            case .dyh:
                loaded = try await API.dyhSubscribe(page: page)
            case .secondHand:
                loaded = try await API.pageFeed(pageName: "V11_FIND_GOOD_GOODS_HOME", page: page)
            case .review:
                loaded = try await API.reviewFeeds(page: page)
            case .game:
                loaded = try await API.appIndex(type: 2, page: page)
            case .coolpic:
                loaded = try await API.pageFeed(pageName: "V11_FIND_COOLPIC", page: page)
            case .app:
                loaded = try await API.appIndex(type: 1, page: page)
            case .album:
                loaded = try await API.albumList(page: page)
            case .follow:
                loaded = try await API.pageFeed(pageName: API.followPageName, page: page)
            case .none:
                loaded = []
            }
            }

            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
            if append {
                var seen = Set((rowsByTab[tab] ?? []).map(\.id))
                let unique = loaded.filter { seen.insert($0.id).inserted }
                if unique.isEmpty {
                    hasMoreByTab[tab] = false
                    appState.showToast("没有更多新帖子了")
                } else {
                    rowsByTab[tab, default: []].append(contentsOf: unique)
                    pageByTab[tab] = page
                }
            } else {
                withAnimation(.smooth(duration: 0.24)) {
                    rowsByTab[tab] = loaded
                }
                hasMoreByTab[tab] = !loaded.isEmpty
                pageByTab[tab] = page
            }
            return true
        } catch {
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
            if append, tab == .question, error.localizedDescription.contains("无法加载") {
                hasMoreByTab[tab] = false
                appState.showToast("没有更多新帖子了")
                return false
            }
            if case APIError.sessionChanged = error {
                if !append {
                    return await fetch(tab: tab, page: page, append: false, appState: appState, expectedSession: expectedSession, generation: generation)
                }
                return false
            }
            let retried = await appState.handleAPIError(error)
            guard canApply(key, generation: generation, session: expectedSession, appState: appState) else { return false }
            if retried && !append {
                return await fetch(tab: tab, page: page, append: false, appState: appState, expectedSession: expectedSession, generation: generation)
            }
            if !append {
                errorByTab[tab] = error.localizedDescription
            }
            return false
        }
    }
}
