#!/bin/bash
# 从真实源码提取平台无关解析器，对比修改前基线；不运行任何联网代码。
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/coollens-richtext-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
ref="${BASELINE_REF:-9d66d577439d7a902685191659beb35c3b470b0b}"
path="Packages/CoolapkKit/Sources/CoolapkKit/Content/FeedHTMLParser.swift"
git show "$ref:$path" > "$work/BaselineRaw.txt"
python3 - "$work" "$path" <<'PY'
from pathlib import Path
import sys
dst, path=Path(sys.argv[1]), Path(sys.argv[2])
current=path.read_text()
baseline=dst.joinpath("BaselineRaw.txt").read_text()
dst.joinpath("Current.swift").write_text("import Foundation\n"+current[current.index("public enum RichTextToken"):])
dst.joinpath("Baseline.swift").write_text("import Foundation\n"+baseline[baseline.index("public enum FeedHTMLParser:"):].replace("FeedHTMLParser","BaselineParser"))
model=Path("Packages/CoolapkKit/Sources/CoolapkKit/Models/FeedModels.swift").read_text()
start=model.index("    public var hasVisibleContent: Bool", model.index("public struct ReplyItem:"))
end=model.index("\n    }",start)+len("\n    }")
dst.joinpath("ReplyVisibility.swift").write_text("struct ReplyVisibilityFixture {\n    let message: String\n    let mediaItems: [Int]\n"+model[start:end]+"\n}\n")
PY
cat > "$work/Tests.swift" <<'SWIFT'
import Foundation

@main enum Tests {
    static func signature(_ tokens: [RichTextToken]) -> [String] {
        // Swift String 相等可能忽略 Unicode 规范形式，验收按原文字节比较。
        func bytes(_ string: String) -> String { string.utf8.map(String.init).joined(separator: ",") }
        return tokens.map { token in
            switch token {
            case let .text(s, b, i, x, link):
                return "t|\(bytes(s))|\(b)|\(i)|\(x)|\(link.map(bytes) ?? "<nil>")"
            case let .emoji(name): return "e|\(bytes(name))"
            case .newline: return "n"
            }
        }
    }

    static func baselineVisible(_ input: String) -> Bool {
        !BaselineParser.plainText(input)
            .replacingOccurrences(of: "\u{200B}", with: "")
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func parity(_ input: String) {
        let old = signature(BaselineParser.tokenize(input))
        let cold = signature(FeedHTMLParser.tokenize(input))
        precondition(baselineVisible(input) == FeedHTMLParser.containsVisibleText(input), "visibility mismatch: \(input.debugDescription)")
        precondition(ReplyVisibilityFixture(message: input, mediaItems: []).hasVisibleContent == baselineVisible(input))
        precondition(ReplyVisibilityFixture(message: input, mediaItems: [1]).hasVisibleContent)
        let warm = signature(FeedHTMLParser.tokenize(input))
        precondition(BaselineParser.isCoinOnlyReply(message: input, pics: []) == FeedHTMLParser.isCoinOnlyReply(message: input, pics: []))
        precondition(BaselineParser.isCoinOnlyReply(message: input, pics: ["", "image"]) == FeedHTMLParser.isCoinOnlyReply(message: input, pics: ["", "image"]))
        guard old == cold && cold == warm else {
            fatalError("解析输出差异：\(input.prefix(120)) old=\(old.prefix(5)) cold=\(cold.prefix(5)) warm=\(warm.prefix(5))")
        }
    }

    static func median(_ inputs: [String], baseline: Bool, purge: Bool) -> (Double, Int) {
        var times = [Double]()
        var checksum = 0
        for _ in 0..<5 {
            if purge { FeedHTMLParser.purgeTokenCache() }
            let begin = DispatchTime.now().uptimeNanoseconds
            for input in inputs {
                checksum += (baseline ? BaselineParser.tokenize(input) : FeedHTMLParser.tokenize(input)).count
            }
            times.append(Double(DispatchTime.now().uptimeNanoseconds - begin)/1_000_000)
        }
        return (times.sorted()[2], checksum)
    }

    static func main() {
        let pieces = [
            "中a", "👨‍👩‍👧‍👦", "e\u{301}", "é", " ", "\r\n", "\u{200B}", "\u{FEFF}", "\u{00A0}", "\u{2028}", "\u{202F}", "\u{3000}", "\u{200D}", "\u{0000}", "&nbsp;", "<br>",
            "&#91;酷币&#93;", "&lbrack;酷币&rbrack;", "&#40;酷币&#41;", "[酷币]", "[新币1分]", "&amp;", "&#39;", "&nbsp;", "&lt;b&gt;", "[", "]", "(", ")",
            "[酷币]", "(滑稽)", "(未知)", "[未收录]", "[<a>]", "[\n]",
            "[1234567890123456789]", "[12345678901234567890]",
            "<b>", "</b>", "<strong>", "</strong>", "<i>", "</i>", "<s>", "</s>",
            "<br>", "<br/>", "</p>", "</div>", "<unknown>", "</unknown>", "<",
            "<a href='/page/test?x=1&amp;y=2'>", "</a>", "<a HREF=\"/topic\">",
            "<a href='e\u{301}'>", "<a href='é'>", "<ignored key='>not'>"
        ]
        FeedHTMLParser.purgeTokenCache()
        for p in pieces { parity(p) }
        for sample in ["", "x<q>y</q>z", "abc[\n]xyz", "a<b></b>b", "<b>a</b>b", "<i>abc[滑稽]xyz</i>",
                       "[1234567890123456789]end", String(repeating:"([x",count:1800),
                       String(repeating:"<s>文字&amp;[滑稽]</s><br>",count:200),
                       "\u{200B}\u{FEFF}\u{00A0}\u{3000}", "\u{FEFF}\u{301}", "\u{200B}\u{301}",
                       "<b>\u{200B}</b>", "<br>&nbsp;", "&lt;", "[酷币]", "    中文<br>", "  &nbsp;中文"] { parity(sample) }
        var rng: UInt64 = 20261227
        for _ in 0..<1500 {
            rng = rng &* 6364136223846793005 &+ 1
            let count = 1 + Int(rng % 48)
            var html = ""
            for _ in 0..<count {
                rng = rng &* 6364136223846793005 &+ 1
                html += pieces[Int(rng % UInt64(pieces.count))]
            }
            parity(html)
        }
        // 规范等价的文本不能被相同缓存键替换字节。
        parity("e\u{301}")
        parity("é")

        FileHandle.standardError.write(Data("阶段1：解析语义一致\n".utf8))
        var budget = RichTextWarmBudget(itemLimit: 2, byteLimit: 10)
        let a = Data([1,2,3,4]), b = Data([5,6,7,8,9,10]), c = Data([42])
        let old = budget.reserve(a)!
        precondition(budget.reserve(a) == nil)
        precondition(budget.reserve(b) == old)
        precondition(budget.reserve(c) == nil && budget.count == 2 && budget.byteCount == 10)
        budget.cancelPending()
        precondition(budget.generation != old && budget.reserve(c) == nil)
        budget.release(a, generation: old)
        let next = budget.reserve(a)!
        precondition(next != old)
        budget.release(a, generation: old)
        precondition(budget.count == 2 && budget.byteCount == 10)
        budget.release(a, generation: next)
        budget.release(b, generation: old)
        precondition(budget.count == 0 && budget.byteCount == 0)
        precondition(budget.reserve(Data(repeating: 0, count: 11)) == nil)

        FileHandle.standardError.write(Data("阶段2：容量逻辑一致\n".utf8))
        FeedHTMLParser.purgeTokenCache()
        FeedHTMLParser.waitForTokenPreheatForTests()
        let warm = (0..<12).map { "<b>本地预热 \($0)</b>[滑稽]<br>" }
        precondition(FeedHTMLParser.preheatTokens(warm+["超额窗口"]) == 12)
        precondition(FeedHTMLParser.preheatTokens(warm) == 0)
        let snapshot = FeedHTMLParser.tokenPendingForTests()
        precondition(snapshot.0 <= 12 && snapshot.1 <= 192*1024)
        FeedHTMLParser.waitForTokenPreheatForTests()
        precondition(warm.allSatisfy(FeedHTMLParser.isTokenCachedForTests))
        precondition(FeedHTMLParser.tokenPendingForTests().0 == 0)
        let long = String(repeating: "x", count: 32 * 1024 + 1)
        precondition(FeedHTMLParser.preheatTokens([long]) == 0 && !FeedHTMLParser.isTokenCachedForTests(long))
        _ = FeedHTMLParser.preheatTokens((0..<12).map { "已取消 \($0)"+String(repeating:"<i>文本</i>",count:300) })
        FeedHTMLParser.purgeTokenCache()
        FeedHTMLParser.waitForTokenPreheatForTests()
        precondition(FeedHTMLParser.tokenPendingForTests().0 == 0)
        precondition(!FeedHTMLParser.isTokenCachedForTests("已取消 0"+String(repeating:"<i>文本</i>",count:300)))
        precondition(!FeedHTMLParser.isTokenCachedForTests(warm[0]))

        FileHandle.standardError.write(Data("阶段3：预热取消一致\n".utf8))
        let short = (0..<200).map {"短回复\($0) 这是一个纯文本回复。"}
        let rich = (0..<24).map {"\($0) "+String(repeating:"<b>标题</b><br>阅读[滑稽] <a href='/sample?x=1&amp;y=2'>链接</a> &nbsp;<i>斜体</i>",count:24)}
        let malformed = (0..<8).map {"中文\($0) "+String(repeating:"([x",count:1800)}
        for (name, samples) in [("短回复200",short),("富文本24",rich),("未闭合表情括号8",malformed)] {
            let old = median(samples, baseline:true,purge:false)
            let cold = median(samples, baseline:false,purge:true)
            // warm cache（包括 UI/投影复用或后台预热的纯 token），不是 UIKit 排版耗时。
            for html in samples { _ = FeedHTMLParser.tokenize(html) }
            let warmed = median(samples, baseline:false,purge:false)
            precondition(old.1 == cold.1 && old.1 == warmed.1)
            print(String(format:"%@ baseline %.3fms / current cold %.3fms / current warm %.3fms, checksum %d",
                         name, old.0, cold.0, warmed.0, old.1))
        }
        // 普通回复不含表情起始符，对每轮新的 500 条比较冷分类成本。
        func coinMedian(_ baseline: Bool) -> Double {
            var times: [Double] = []
            for round in 0..<5 {
                let inputs = (0..<500).map { "普通回复 \(round)-\($0) 这是一条没有表情的文本。" }
                let start = DispatchTime.now().uptimeNanoseconds
                for message in inputs {
                    precondition(!(baseline
                        ? BaselineParser.isCoinOnlyReply(message: message, pics: [])
                        : FeedHTMLParser.isCoinOnlyReply(message: message, pics: [])))
                }
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }
            return times.sorted()[2]
        }
        print(String(format: "普通回复500 冷酷币分类 baseline %.3fms / current %.3fms", coinMedian(true), coinMedian(false)))
        func visibilityMedian(_ baseline: Bool) -> Double {
            var times: [Double] = []
            for round in 0..<5 {
                let inputs = (0..<500).map { "可见回复 \(round)-\($0) 这是一条可见文本。<br>" }
                let start = DispatchTime.now().uptimeNanoseconds
                for message in inputs {
                    precondition(baseline ? baselineVisible(message) : FeedHTMLParser.containsVisibleText(message))
                }
                times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            }
            return times.sorted()[2]
        }
        print(String(format: "普通回复500 冷可见性 baseline %.3fms / current %.3fms", visibilityMedian(true), visibilityMedian(false)))
        print("PASS: exact cold/warm parity (1500 deterministic mixed cases + edge fixtures); bounded warm budget/dedup/cancellation/cache")
    }
}
SWIFT
swiftc -O -swift-version 6 -D READING_TOKEN_TESTING "$work/Current.swift" "$work/Baseline.swift" "$work/ReplyVisibility.swift" "$work/Tests.swift" -o "$work/tests"
"$work/tests"
