#!/usr/bin/env python3
"""验证阅读路由、栏目容器与媒体转场的静态契约；不执行联网代码。"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parent.parent
router = (ROOT / "C001APK/App/RootTabView.swift").read_text()
destination = router.split("public struct AppRouteDestinationView: View {", 1)[1].split("public var body: some View {", 1)[1]
for kind, view in (("feed", "FeedDetailView"), ("topic", "TopicDetailView"),
                   ("product", "ProductDetailView"), ("app", "AppDetailView")):
    route = re.search(r"case let \." + kind + r"\(.*?(?=\n        case )", destination, re.S)
    assert route, kind
    assert view + "(" in route[0] and ".c001NativeTopBar()" in route[0], kind
    assert ".applyZoomTransition" not in route[0] and ".navigationTransition" not in route[0], kind
print("PASS: four reading destinations use native navigation")

discover = (ROOT / "C001APK/Features/Discover/DiscoverViews.swift").read_text()
for kind, view, tabs, page in (
    ("topic", "TopicDetailView", "activeTabs", "topicFeedScrollPage"),
    ("product", "ProductDetailView", "activeChips", "productFeedPage"),
):
    body = discover.split("public struct " + view + ": View {", 1)[1].split("public struct ", 1)[0]
    assert re.search(r"if " + tabs + r"\.count <= 1 \{.*?" + page + r"\(.*?\} else \{.*?ScrollView\(\.horizontal", body, re.S), kind
    assert "isVisible: " + tabs + ".count > 1" in body, kind
    assert "isActive: isCurrentTab," in body and ".scrollTargetBehavior(.paging)" in body, kind
assert ".refreshable {" in discover.split("public struct AppDetailView: View {", 1)[1].split("public struct ", 1)[0]
feed = (ROOT / "C001APK/Features/FeedDetail/FeedDetailView.swift").read_text()
assert ".refreshable {" in feed
binder = (ROOT / "C001APK/Components/FloatingTabStrip.swift").read_text()
assert "scrollView.refreshControl = control" in binder and "sender?.endRefreshing()" in binder
assert "gestureRecognizerShouldBegin" in binder and "dx > abs(velocity.y) * 1.6" in binder
assert "await refreshTopicFeeds(for: tabItem)" in discover
assert "await reloadAll(refreshContent: true)" in discover
assert "refreshContent && resolved.contains(where:" in discover
assert "await reloadFeeds(for: activeTabID, force: refreshContent)" in discover
print("PASS: vertical refresh and multi-column paging retained; single-column paging removed")
assert ".fullScreenCover(item: $state.mediaViewer)" in router
assert ".applyZoomTransition(sourceID: presentation.sourceID" in router
print("PASS: media navigation remains separate")
