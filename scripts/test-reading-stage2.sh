#!/bin/bash
# 验证应用源中的派生和预算逻辑；使用本地数据与替身，不访问任何服务。
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "${TMPDIR:-/tmp}/coollens-stage2.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
python3 - "$stage" <<'PY'
from pathlib import Path
import sys
dst=Path(sys.argv[1])
parser=Path("Packages/CoolapkKit/Sources/CoolapkKit/Content/FeedHTMLParser.swift").read_text()
dst.joinpath("Parser.swift").write_text("import Foundation\n"+parser[parser.index("public enum RichTextToken"):])
image=Path("C001APK/Services/ImagePipeline.swift").read_text()
cost=image[image.index("private enum DecodedImageCacheCost"):image.index("public actor ImagePipeline")]
dst.joinpath("Cost.swift").write_text("import Foundation\n"+cost.replace("private enum","enum",1))
presentation=Path("C001APK/Features/FeedDetail/ReplyPresentation.swift").read_text()
dst.joinpath("Presentation.swift").write_text(presentation.replace("import CoolapkKit\n",""))
vm=Path("C001APK/Features/FeedDetail/FeedDetailViewModel.swift").read_text()
properties=vm[vm.index("    public var feed:"):vm.index("    public var answers:")]
dst.joinpath("ObservationFixture.swift").write_text("import Foundation\nimport Observation\n@Observable final class FixtureModel {\n"+properties+"\nvar revision: UInt64 { replyPresentationRevision }\n}\n")
home=Path("C001APK/Features/Home/HomeView.swift").read_text()
row=Path("C001APK/Components/FeedRowView.swift").read_text()
assert home.count("HomeRowRenderer(row: row, useNativeLazyLifecycle: true)")==2
assert "if useNativeLazyLifecycle {\n            cardBody" in row
assert row.count("onGeometryChange(for:") == 2
PY
cat > "$stage/Tests.swift" <<'SWIFT'
import Foundation
import Observation

// 模型的轻量 Equatable 只看标识和点赞等状态，模拟实际的正文同 ID 更新。
struct ReplyItem: Equatable {
    let id: String
    var message: String
    var isTop = false
    var pics: [String] = []
    var likes = 0
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id && lhs.isTop == rhs.isTop && lhs.likes == rhs.likes }
}
struct FeedItem: Equatable { var topReplyRows: [ReplyItem] = [] }

@main struct Tests {
    static func main() {
        func cost(_ row:Int?, _ height:Int?, width:Double=1, points:Double=1, hdr:Bool=false) -> Int? {
            DecodedImageCacheCost.admittedCost(bytesPerRow:row,height:height,widthPoints:width,heightPoints:points,scale:1,isHDR:hdr)
        }
        precondition(cost(4096, 512) == 2_097_152)
        precondition(cost(16384, 4000) == nil)
        precondition(cost(Int.max, 2) == nil)
        precondition(cost(nil,nil,width:3000,points:2000) == 24_000_000)
        precondition(cost(nil,nil,width:3000,points:2000,hdr:true) == 48_000_000)
        precondition(cost(nil,nil,width:4000,points:3000,hdr:true) == nil)
        precondition(cost(nil,nil,width:Double.infinity,points:1) == nil)
        let normal = ReplyItem(id:"n",message:"正文")
        let coin = ReplyItem(id:"c",message:"[酷币]")
        let pinnedCoin = ReplyItem(id:"p",message:"[酷币]")
        let oldPin = ReplyItem(id:"o",message:"置顶")
        let blocked = ReplyItem(id:"x",message:"屏蔽")
        let replies = [normal,coin,pinnedCoin,blocked]
        let pinned = [oldPin,pinnedCoin,blocked,oldPin]
        let newest = ReplyPresentation.make(replies:replies,pinned:pinned,pinFirst:false,foldCoins:true) { $0.id != "x" }
        precondition(newest.visible.map(\.id) == ["n","c","p"])
        precondition(newest.normal.map(\.id) == ["n","p"] && newest.coins.map(\.id) == ["c"])
        precondition(newest.normal.last?.isTop == true)
        let pinnedFirst = ReplyPresentation.make(replies:replies,pinned:pinned,pinFirst:true,foldCoins:true) { $0.id != "x" }
        precondition(pinnedFirst.visible.map(\.id) == ["o","p","n","c"])
        let unfolded = ReplyPresentation.make(replies:replies,pinned:pinned,pinFirst:true,foldCoins:false) { _ in true }
        precondition(unfolded.coins.isEmpty && unfolded.normal.map(\.id) == ["o","p","x","n","c"])
        var cache = ReplyPresentationCache()
        var calls = 0
        let base = ReplyPresentationKey(dataRevision:0,sort:"latest",authorOnly:false,foldCoins:true,blockedUsers:[],filterEnabled:true,filterRevision:0)
        _ = cache.resolve(base) { calls += 1; return newest }
        _ = cache.resolve(base) { calls += 1; return pinnedFirst }
        precondition(calls == 1)
        let variants = [
            ReplyPresentationKey(dataRevision:1,sort:"latest",authorOnly:false,foldCoins:true,blockedUsers:[],filterEnabled:true,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:false,foldCoins:true,blockedUsers:[],filterEnabled:true,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:true,foldCoins:true,blockedUsers:[],filterEnabled:true,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:true,foldCoins:false,blockedUsers:[],filterEnabled:true,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:true,foldCoins:false,blockedUsers:["x"],filterEnabled:true,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:true,foldCoins:false,blockedUsers:["x"],filterEnabled:false,filterRevision:0),
            ReplyPresentationKey(dataRevision:1,sort:"default",authorOnly:true,foldCoins:false,blockedUsers:["x"],filterEnabled:false,filterRevision:1)
        ]
        for key in variants { _ = cache.resolve(key) { calls += 1; return pinnedFirst } }
        precondition(calls == 8)
        let vm = FixtureModel()
        vm.replies = [normal]
        let rev = vm.revision
        vm.replies[0].message = "更新正文"
        precondition(vm.revision > rev, "同标识正文更新必须失效")
        let rev2 = vm.revision
        vm.feed = FeedItem(topReplyRows: [pinnedCoin])
        vm.feed?.topReplyRows[0].message = "置顶正文更新"
        precondition(vm.revision > rev2 + 1, "嵌套置顶正文更新必须失效")
        print("PASS: 7 image-cost cases; reply filter/order/coins preserved; 7 cache invalidation inputs; same-ID Observation mutations; two home lazy paths")
    }
}
SWIFT
swiftc -O -swift-version 6 "$stage/Parser.swift" "$stage/Cost.swift" "$stage/Presentation.swift" "$stage/ObservationFixture.swift" "$stage/Tests.swift" -o "$stage/tests"
"$stage/tests"
