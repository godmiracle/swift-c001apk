// 完全离线的同形 fixture：没有 URLSession、认证、真实服务器或用户数据。
import Foundation

public enum HomeTabType: String, CaseIterable, Hashable, Sendable {
    case feed, hot, headline, question, goods, topic, product, dyh, secondHand, review, game, coolpic, app, album, follow, none
    public var label: String { rawValue }
}

public struct HomeSection: Sendable {
    public let url: String
    public init(url: String) { self.url = url }
}

public struct ServerHomeTab: Hashable, Sendable {
    public let id: String
    public let url: String
    public init(id: String) { self.id = id; self.url = id }
}

public enum HomeDisplayTab: Hashable, Sendable {
    case builtin(HomeTabType), server(ServerHomeTab)
}

public struct HomeFeedRow: Sendable {
    public let id: String
    public init(id: String) { self.id = id }
}

public enum APIError: Error, Sendable { case sessionChanged, fixtureFailure }

public actor HomeResponseFixture {
    public static let shared = HomeResponseFixture()
    private var armed: Set<String> = []
    private var pending: [String: [CheckedContinuation<[HomeFeedRow], any Error>]] = [:]
    private var requestCounts: [String: Int] = [:]

    public func hold(_ key: String) { armed.insert(key) }
    public func requested(_ key: String) -> Int { requestCounts[key] ?? 0 }

    public func rows(_ key: String) async throws -> [HomeFeedRow] {
        requestCounts[key, default: 0] += 1
        if armed.remove(key) != nil {
            // 不主动取消：模拟底层请求在分类切换后仍完成，验证迟到回调不会写入。
            return try await withCheckedThrowingContinuation { continuation in
                pending[key, default: []].append(continuation)
            }
        }
        return makeRows(key)
    }

    public func waitForPending(_ key: String, count: Int = 1) async {
        for _ in 0..<500 {
            if (pending[key]?.count ?? 0) >= count { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        preconditionFailure("fixture expected pending: \(key)")
    }

    public func complete(_ key: String, failed: Bool = false, marker: String = "delayed") {
        guard var queue = pending[key], !queue.isEmpty else { preconditionFailure("fixture has no pending request") }
        let continuation = queue.removeFirst()
        pending[key] = queue
        if failed {
            continuation.resume(throwing: APIError.fixtureFailure)
        } else {
            continuation.resume(returning: makeRows(key + "|" + marker))
        }
    }

    private func makeRows(_ key: String) -> [HomeFeedRow] {
        (0..<240).map { HomeFeedRow(id: "\(key):\($0)") }
    }
}

public enum API {
    public static let followPageName = "fixture-follow"
    public static func homeTabLinks() async throws -> [String: String] { [:] }
    public static func linkFeed(link: String, page: Int) async throws -> [HomeFeedRow] {
        try await HomeResponseFixture.shared.rows("server:\(link)|\(page)")
    }
    public static func homeFeed(page: Int) async throws -> [HomeFeedRow] {
        try await HomeResponseFixture.shared.rows("feed|\(page)")
    }
    public static func pageFeed(pageName: String, page: Int) async throws -> [HomeFeedRow] {
        try await HomeResponseFixture.shared.rows("section:\(pageName)|\(page)")
    }
    public static func headlineFeed(page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-headline", page: page) }
    public static func goodsRecommendationFeed(page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-goods", page: page) }
    public static func dyhSubscribe(page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-dyh", page: page) }
    public static func reviewFeeds(page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-review", page: page) }
    public static func appIndex(type: Int, page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-app-\(type)", page: page) }
    public static func albumList(page: Int) async throws -> [HomeFeedRow] { try await pageFeed(pageName: "fixture-album", page: page) }
    public static func topicVerticalTabs() async throws -> [HomeSection] { [] }
    public static func productCategoryTabs() async throws -> [HomeSection] { [] }
    public static func rows(from array: [HomeFeedRow]) -> [HomeFeedRow] { array }
}

public struct FixtureJSON: Sendable {
    public struct Payload: Sendable { public var array: [HomeFeedRow] }
    public var data: Payload
}

public struct CoolapkClient: Sendable {
    public static let shared = CoolapkClient()
    public func get(_ ignoredPath: String, _ parameters: [String: String]) async throws -> FixtureJSON {
        let rows = try await API.pageFeed(pageName: "fixture-product", page: Int(parameters["page"] ?? "") ?? 1)
        return FixtureJSON(data: .init(array: rows))
    }
}
