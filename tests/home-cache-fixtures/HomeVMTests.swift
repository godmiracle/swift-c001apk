import Foundation
import CoolapkKit
import SwiftUI

@MainActor
public final class AppState {
    public var sessionVersion = 1
    public private(set) var errors = 0
    public private(set) var toasts: [String] = []
    public func handleAPIError(_ error: Error) async -> Bool { errors += 1; return false }
    public func showToast(_ message: String) { toasts.append(message) }
}

@main
@MainActor
enum HomeVMTests {
    static func main() async {
        let vm = HomeFeedViewModel()
        let app = AppState()
        let fixture = HomeResponseFixture.shared
        let feed = HomeDisplayTab.builtin(.feed)
        let hot = HomeDisplayTab.builtin(.hot)
        let server = ServerHomeTab(id: "mockserver")
        let far = HomeDisplayTab.server(server)
        let tabs: [HomeDisplayTab] = [feed, hot, .builtin(.headline), .builtin(.question),
                                     far, .builtin(.goods)]
        vm.updateVisibleTabs(active: feed, in: tabs)
        await vm.loadInitial(tab: .feed, appState: app)
        await vm.loadMore(tab: .feed, appState: app)
        precondition(vm.rowsByTab[.feed]?.count == 480)
        let savedIDs = vm.rowsByTab[.feed]?.map(\.id)

        vm.updateVisibleTabs(active: hot, in: tabs)
        precondition(vm.rowsByTab[.feed]?.map(\.id) == savedIDs, "邻页不得丢失阅读数据")
        await vm.loadInitial(tab: .hot, appState: app)
        await vm.loadMore(tab: .feed, appState: app)
        let inactiveRequests = await fixture.requested("feed|3")
        precondition(inactiveRequests == 0, "相邻页不可误触发分页")
        vm.updateVisibleTabs(active: feed, in: tabs)
        precondition(vm.rowsByTab[.feed]?.map(\.id) == savedIDs, "返回保留邻页原顺序")

        // 旧分页晚于淘汰与重新加载，不能追加旧行或清除新加载标记。
        await fixture.hold("feed|3")
        let oldPage = Task { await vm.loadMore(tab: .feed, appState: app) }
        await fixture.waitForPending("feed|3")
        vm.updateVisibleTabs(active: far, in: tabs)
        precondition(vm.rowsByTab[.feed] == nil && !vm.loadedTabs.contains(.feed))
        precondition(!vm.loadingMoreTabs.contains(.feed))
        await vm.loadInitialServerTab(server, appState: app)
        vm.updateVisibleTabs(active: feed, in: tabs)
        await fixture.hold("feed|1")
        let newPage = Task { await vm.loadInitial(tab: .feed, appState: app) }
        await fixture.waitForPending("feed|1")
        await fixture.complete("feed|3", marker: "stale")
        await oldPage.value
        precondition(vm.rowsByTab[.feed] == nil && vm.loadingTabs.contains(.feed))
        await fixture.complete("feed|1", marker: "current")
        await newPage.value
        precondition(vm.rowsByTab[.feed]?.count == 240 && vm.loadedTabs.contains(.feed))
        precondition(vm.rowsByTab[.feed]?.allSatisfy { $0.id.contains("|current") } == true)
        precondition(!vm.loadingTabs.contains(.feed))

        // 服务端分类旧错误晚到；不能覆盖新请求的错误/加载状态。
        vm.updateVisibleTabs(active: far, in: tabs)
        await fixture.hold("server:mockserver|1")
        let staleServer = Task { await vm.loadInitialServerTab(server, appState: app, force: true) }
        await fixture.waitForPending("server:mockserver|1")
        vm.updateVisibleTabs(active: feed, in: tabs)
        vm.updateVisibleTabs(active: far, in: tabs)
        await fixture.hold("server:mockserver|1")
        let currentServer = Task { await vm.loadInitialServerTab(server, appState: app, force: true) }
        await fixture.waitForPending("server:mockserver|1", count: 2)
        await fixture.complete("server:mockserver|1", failed: true)
        await staleServer.value
        precondition(vm.loadingServerTabIDs.contains(server.id))
        precondition(vm.errorByServerTabID[server.id] == nil && app.errors == 0)
        await fixture.complete("server:mockserver|1", marker: "new")
        await currentServer.value
        precondition(vm.serverRowsByID[server.id]?.allSatisfy { $0.id.contains("|new") } == true)
        precondition(!vm.loadingServerTabIDs.contains(server.id))

        // 快速强制刷新覆盖同分类首次请求，旧完成不能覆盖新数据。
        vm.updateVisibleTabs(active: feed, in: tabs)
        await fixture.hold("feed|1")
        let firstRefresh = Task { await vm.loadInitial(tab: .feed, appState: app, force: true) }
        await fixture.waitForPending("feed|1")
        await fixture.hold("feed|1")
        let secondRefresh = Task { await vm.loadInitial(tab: .feed, appState: app, force: true) }
        await fixture.waitForPending("feed|1", count: 2)
        await fixture.complete("feed|1", marker: "old-refresh")
        await firstRefresh.value
        precondition(vm.loadingTabs.contains(.feed))
        await fixture.complete("feed|1", marker: "new-refresh")
        await secondRefresh.value
        precondition(vm.rowsByTab[.feed]?.allSatisfy { $0.id.contains("|new-refresh") } == true)
        precondition(!vm.loadingTabs.contains(.feed))
        print("真实 HomeFeedViewModel + 离线 Mock：活动/邻页完整、非活动分页拦截、淘汰晚到追加、服务端晚到错误、双刷新通过")
    }
}
