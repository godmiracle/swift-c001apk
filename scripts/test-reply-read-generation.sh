#!/bin/bash
# 直接提取生产方法，替换为可控延迟的本地读取；不构建整应用、不访问网络。
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "${TMPDIR:-/tmp}/coollens-reply-generation.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
python3 - "$stage" <<'PY'
from pathlib import Path
import sys
dst = Path(sys.argv[1])
vm = Path("C001APK/Features/FeedDetail/FeedDetailViewModel.swift").read_text()
# 连同实际的查询条件 didSet、取消句柄、请求方法和纯状态机编译；
# 仅与其它无关页面能力切割。
props = [
    vm[vm.index("    public var sortMode:"):vm.index("    public var answerSortMode:")],
    vm[vm.index("    public var authorOnly ="):vm.index("    public var isCoinRepliesExpanded")],
    vm[vm.index("    @ObservationIgnored private var replyRead ="):vm.index("    private var currentAnswerPage")],
    vm[vm.index("    public enum ReplySortMode:"):vm.index("    public init(feedID:")],
]
methods = vm[vm.index("    // MARK: - Reply read lifecycle"):vm.index("    public func toggleLike(")]
deferred = vm[vm.index("    public func loadDeferredReplies("):vm.index("    /// Quietly checks")]
lifecycle = vm[vm.index("// MARK: - Reply read request ownership"):]
dst.joinpath("FixtureModel.swift").write_text("""import Foundation
import Observation

@MainActor @Observable public final class FixtureModel {
    public let feedID = "fixture"
    public var replies: [ReplyItem] = []
    public private(set) var isLoadingReplies = false
    public private(set) var isLoadingMoreReplies = false
    public private(set) var repliesDeferred = false
    public private(set) var hasMoreReplies = true
    public var isDeletedOrUnavailable = false
"""+"\n".join(props)+methods+deferred+"""
    // 精确使用 loadAll 同一入口和非显示 spinner 模式。
    public func startInitialFixture(appState: AppState) async {
        let task = beginReplyRefresh(appState: appState, showLoading: replies.isEmpty)
        await waitForReplyRead(task)
    }
}
"""+lifecycle)

load_all = vm[vm.index("    public func loadAll("):vm.index("    public func loadDeferredReplies(")]
assert load_all.index("beginReplyRefresh(") < load_all.index("async let answersTask")
assert load_all.count("await waitForReplyRead(initialRepliesTask)") == 2
assert "isLoadingReplies = false" not in load_all
assert "fetchReplies(" not in load_all
view = Path("C001APK/Features/FeedDetail/FeedDetailView.swift").read_text()
assert ".onDisappear {\n            viewModel.cancelReplyReads(preservingCommittedPage: true)" in view
PY
cat > "$stage/Tests.swift" <<'SWIFT'
import Foundation

public struct ReplyItem: Sendable { let id: String }
enum FixtureError: Error { case failed }
struct Animation { static func easeInOut(duration: Double) -> Self { .init() } }
@MainActor func withAnimation(_ animation: Animation, _ body: () -> Void) { body() }

@MainActor public final class AppState {
    // 仅为原有退出 loading 时的本地条件判断提供等价替身。
    struct Settings { var protocolParameters = ProtocolParameters() }
    struct ProtocolParameters { var szlmID = "" }
    var settings = Settings()
    var errors = 0
    var shouldRetry = false
    var pauseErrorHandler = false
    private var pendingError: CheckedContinuation<Bool, Never>?
    private var waitingForError: CheckedContinuation<Void, Never>?
    func handleAPIError(_ error: any Error) async -> Bool {
        errors += 1
        if pauseErrorHandler {
            return await withCheckedContinuation { pending in
                pendingError = pending
                waitingForError?.resume()
                waitingForError = nil
            }
        }
        return shouldRetry
    }
    func waitForPausedError() async {
        if pendingError != nil { return }
        await withCheckedContinuation { waitingForError = $0 }
    }
    func releaseError(_ retry: Bool) {
        pauseErrorHandler = false
        pendingError!.resume(returning: retry)
        pendingError = nil
    }
}

@MainActor final class ImagePipeline {
    static let shared = ImagePipeline()
    var preheatIDs: [[String]] = []
    func preheatReplies(_ replies: [ReplyItem], from: Int) {
        preheatIDs.append(replies.map(\.id))
    }
}

actor Transport {
    struct Call: Sendable, Equatable { let id: Int; let page: Int; let sort: String; let author: Bool }
    var calls: [Call] = []
    private var pending: [Int: CheckedContinuation<[ReplyItem], any Error>] = [:]
    private var waiters: [CheckedContinuation<Call, Never>] = []
    private var unread: [Call] = []
    private var cancellations: Set<Int> = []
    func request(page: Int, sort: String, author: Bool) async throws -> [ReplyItem] {
        let call = Call(id: calls.count, page: page, sort: sort, author: author)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                calls.append(call)
                pending[call.id] = continuation
                if waiters.isEmpty { unread.append(call) }
                else { waiters.removeFirst().resume(returning: call) }
            }
        } onCancel: {
            // 故意不响应取消，继续允许模拟旧服务结果；仅记录取消意图。
            Task { await self.noteCancellation(call.id) }
        }
    }
    private func noteCancellation(_ id: Int) { cancellations.insert(id) }
    func wasCancelled(_ call: Call) -> Bool { cancellations.contains(call.id) }
    func nextCall() async -> Call {
        if !unread.isEmpty { return unread.removeFirst() }
        return await withCheckedContinuation { waiters.append($0) }
    }
    func complete(_ call: Call, _ ids: [String]) {
        pending.removeValue(forKey: call.id)!.resume(returning: ids.map { ReplyItem(id: $0) })
    }
    func fail(_ call: Call) {
        pending.removeValue(forKey: call.id)!.resume(throwing: FixtureError.failed)
    }
}

enum API {
    static let transport = Transport()
    static func replies(feedID: String, page: Int, listType: String, authorOnly: Bool) async throws -> [ReplyItem] {
        try await transport.request(page: page, sort: listType, author: authorOnly)
    }
}

@main struct Tests {
    @MainActor static func main() async {
        let vm = FixtureModel(), app = AppState(), transport = API.transport
        // 启动时旧请求在排序切换前就拥有快照；旧 success 和旧 defer 均不能写回。
        let loadAll = Task { await vm.startInitialFixture(appState: app) }
        let old = await transport.nextCall()
        precondition(old.page == 1 && old.sort == "dateline_desc" && !old.author)
        vm.sortMode = .popular
        precondition(!vm.isLoadingReplies)
        let reload = Task { await vm.reloadReplies(appState: app) }
        let current = await transport.nextCall()
        precondition(current.sort == "popular" && current.page == 1 && vm.isLoadingReplies)
        await transport.complete(old, ["old-startup"])
        await loadAll.value
        precondition(vm.replies.isEmpty && vm.isLoadingReplies)
        precondition(ImagePipeline.shared.preheatIDs.isEmpty)
        await transport.complete(current, ["new"])
        await reload.value
        precondition(vm.replies.map(\.id) == ["new"] && !vm.isLoadingReplies)

        // 分页去重 + 同时触发只允许一条请求；切换筛选后旧分页失败不触发错误处理。
        let page = Task { await vm.loadMoreReplies(appState: app) }
        let p2 = await transport.nextCall()
        let callCount = await transport.calls.count
        await vm.loadMoreReplies(appState: app)
        let afterDuplicate = await transport.calls.count
        precondition(p2.page == 2 && afterDuplicate == callCount && vm.isLoadingMoreReplies)
        vm.authorOnly = true
        let author = Task { await vm.reloadReplies(appState: app) }
        let authorCall = await transport.nextCall()
        precondition(authorCall.author && authorCall.page == 1)
        await transport.fail(p2)
        await page.value
        precondition(app.errors == 0 && vm.isLoadingReplies && !vm.isLoadingMoreReplies)
        await transport.complete(authorCall, ["a"])
        await author.value
        precondition(vm.replies.map(\.id) == ["a"])

        // 同一排序的刷新仍然有新序号：旧分页不能覆盖新首屏或清理 spinner。
        let pendingPage = Task { await vm.loadMoreReplies(appState: app) }
        let pendingCall = await transport.nextCall()
        let refresh = Task { await vm.reloadReplies(appState: app) }
        let refreshCall = await transport.nextCall()
        await transport.complete(refreshCall, ["r"])
        await refresh.value
        await transport.complete(pendingCall, ["stale-page"])
        await pendingPage.value
        precondition(vm.replies.map(\.id) == ["r"] && !vm.isLoadingReplies)
        let freshPage = Task { await vm.loadMoreReplies(appState: app) }
        let freshPageCall = await transport.nextCall()
        precondition(freshPageCall.page == 2 && freshPageCall.author)
        await transport.complete(freshPageCall, ["r", "page2"])
        await freshPage.value
        precondition(vm.replies.map(\.id) == ["r", "page2"])

        // 进入其它页面时取消活跃读取，保留已成功分页位置，返回后可以继续。
        let page3 = Task { await vm.loadMoreReplies(appState: app) }
        let page3Call = await transport.nextCall()
        precondition(page3Call.page == 3)
        vm.cancelReplyReads(preservingCommittedPage: true)
        await transport.complete(page3Call, ["unwanted"])
        await page3.value
        precondition(!vm.isLoadingMoreReplies && vm.replies.map(\.id) == ["r", "page2"])
        let resumed = Task { await vm.loadMoreReplies(appState: app) }
        let resumedCall = await transport.nextCall()
        precondition(resumedCall.page == 3)
        await transport.complete(resumedCall, ["page2"])
        await resumed.value
        precondition(!vm.hasMoreReplies)

        // 新首屏失败不跳第二页，当前错误处理仍执行；后续首屏可恢复。
        let failed = Task { await vm.reloadReplies(appState: app) }
        let failedCall = await transport.nextCall()
        await transport.fail(failedCall)
        await failed.value
        let failedCount = await transport.calls.count
        await vm.loadMoreReplies(appState: app)
        let afterFailed = await transport.calls.count
        precondition(app.errors == 1 && afterFailed == failedCount)
        let recover = Task { await vm.reloadReplies(appState: app) }
        let recoverCall = await transport.nextCall()
        await transport.complete(recoverCall, ["recovered"])
        await recover.value

        // 取消外层 SwiftUI task 应传到读取，忽略返回值并清理当前 spinner。
        let cancelled = Task { await vm.reloadReplies(appState: app) }
        let cancelCall = await transport.nextCall()
        cancelled.cancel()
        await transport.complete(cancelCall, ["cancelled"])
        await cancelled.value
        precondition(vm.replies.map(\.id) == ["recovered"] && !vm.isLoadingReplies)
        // 错误处理已合法进入时，处理中途切换条件也必须使旧的重试结果失效。
        app.pauseErrorHandler = true
        let staleError = Task { await vm.reloadReplies(appState: app) }
        let staleErrorCall = await transport.nextCall()
        await transport.fail(staleErrorCall)
        await app.waitForPausedError()
        vm.sortMode = .datelineDesc
        let latest = Task { await vm.reloadReplies(appState: app) }
        let latestCall = await transport.nextCall()
        let beforeStaleRetry = await transport.calls.count
        app.releaseError(true)
        await staleError.value
        let afterStaleRetry = await transport.calls.count
        precondition(beforeStaleRetry == afterStaleRetry && vm.isLoadingReplies)
        await transport.complete(latestCall, ["latest"])
        await latest.value
        precondition(vm.replies.map(\.id) == ["latest"])

        // 只对依然有效的首屏保留原重试决策；重试仍使用该轮快照。
        app.shouldRetry = true
        let retrying = Task { await vm.reloadReplies(appState: app) }
        let retryStart = await transport.nextCall()
        await transport.fail(retryStart)
        let retryCall = await transport.nextCall()
        precondition(retryCall.page == retryStart.page && retryCall.sort == retryStart.sort && retryCall.author == retryStart.author)
        app.shouldRetry = false
        await transport.complete(retryCall, ["retried"])
        await retrying.value
        precondition(vm.replies.map(\.id) == ["retried"])

        // 详情已不存在时，不把仍在途的评论渲染回来。
        let deleted = Task { await vm.reloadReplies(appState: app) }
        let deletedCall = await transport.nextCall()
        vm.isDeletedOrUnavailable = true
        await transport.complete(deletedCall, ["deleted-post"])
        await deleted.value
        precondition(vm.replies.map(\.id) == ["retried"] && !vm.isLoadingReplies)
        vm.isDeletedOrUnavailable = false

        // 所有被替换的任务都发出取消；异步记录可在有限时钟内完成。
        for _ in 0..<100 {
            if await transport.wasCancelled(old), await transport.wasCancelled(p2),
               await transport.wasCancelled(pendingCall), await transport.wasCancelled(page3Call),
               await transport.wasCancelled(cancelCall) { break }
            try? await Task.sleep(for: .milliseconds(1))
        }
        for call in [old, p2, pendingCall, page3Call, cancelCall] {
            let cancelledFlag = await transport.wasCancelled(call)
            precondition(cancelledFlag, "missing cancellation: \(call.id)")
        }
        precondition(!ImagePipeline.shared.preheatIDs.flatMap { $0 }.contains("old-startup"))
        precondition(!ImagePipeline.shared.preheatIDs.flatMap { $0 }.contains("stale-page"))
        precondition(!ImagePipeline.shared.preheatIDs.flatMap { $0 }.contains("unwanted"))
        precondition(!ImagePipeline.shared.preheatIDs.flatMap { $0 }.contains("cancelled"))
        precondition(!ImagePipeline.shared.preheatIDs.flatMap { $0 }.contains("deleted-post"))
        print("PASS: 9 deterministic production-method race scenarios; query snapshots, stale errors/finally, deduplication, bounded cancellation, pagination and refresh preserved")
    }
}
SWIFT
swiftc -swift-version 6 -O "$stage/FixtureModel.swift" "$stage/Tests.swift" -o "$stage/tests"
"$stage/tests"
