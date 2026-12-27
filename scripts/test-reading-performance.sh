#!/bin/bash
# 离线验证实际解析与预取代码，不访问网络、账号或其它服务。
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/s001-reading-test.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT
python3 - "$scratch" <<'PY'
from pathlib import Path
import sys
dst = Path(sys.argv[1])
parser = Path("Packages/CoolapkKit/Sources/CoolapkKit/Content/FeedHTMLParser.swift").read_text()
dst.joinpath("Parser.swift").write_text("import Foundation\n" + parser[parser.index("public enum RichTextToken"):])
image = Path("C001APK/Services/ImagePipeline.swift").read_text()
budget = image[image.index("private struct ImagePrefetchBudget"):image.index("public actor ImagePipeline")]
preheat = image[image.index("    public func preheat(urls:"):image.index("    public nonisolated func preheatRows")]
# 用本地延迟替身验证实际预取入口：无 URLSession，无服务器连接。
dst.joinpath("Prefetch.swift").write_text("import Foundation\n"+budget+"""
actor TestPipeline {
    private var inFlightTasks: [String: Task<Int?, Never>] = [:]
    private var prefetchBudget = ImagePrefetchBudget(limit: 3)
    private var memoryCache = NSCache<NSString, NSNumber>()
    private var running = 0
    private var peak = 0
    private var started = [String]()
    private func normalizedURL(_ raw: String, preserveHTTP: Bool) -> URL? { URL(string: raw) }
    private func makeKey(url: String, maxPixelSize: CGFloat?, preferHDR: Bool) -> String { "\\(url)|\\(maxPixelSize ?? 0)" }
    private func loadImage(urlString: String, maxPixelSize: CGFloat?, preferHDR: Bool) async -> Int? {
        running += 1
        peak = max(peak, running)
        started.append(urlString)
        try? await Task.sleep(for: .milliseconds(50))
        running -= 1
        return 1
    }
    func state() -> (Int, Int, [String]) { (peak, prefetchBudget.count, started) }
""" + preheat + "}\n")
PY
cat > "$scratch/Main.swift" <<'SWIFT'
import Foundation

@main
struct ReadingTests {
    static func main() async {
        let inputs = ["", "  <br>  ", "[酷币]\n[酷币5毛]", "[新币1分]", "[酷币]普通回复",
            "[酷币][滑稽]", "(滑稽) [新币1分]", "(未知)", "<b>A &amp; B</b><br><i>中文</i>",
            "<a href='/example'>链接</a>", "缺失标签<", "e\u{301}", "é",
            String(repeating:"长文 [滑稽] ",count:3000)]
        for _ in 0..<3 {
            for raw in inputs {
                let tokens = FeedHTMLParser.tokenize(raw)
                var text = ""
                var coin = false
                var valid = true
                for token in tokens {
                    switch token {
                    case let .text(value,_,_,_,_):
                        text += value
                        if !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { valid = false }
                    case let .emoji(name):
                        text += name
                        if name.contains("酷币") || name == "[新币1分]" { coin = true } else { valid = false }
                    case .newline: text += "\n"
                    }
                }
                precondition(Array(FeedHTMLParser.plainText(raw).utf8) == Array(text.trimmingCharacters(in:.whitespacesAndNewlines).utf8))
                precondition(FeedHTMLParser.isCoinOnlyReply(message:raw,pics:[]) == (valid && coin))
                precondition(FeedHTMLParser.isCoinOnlyReply(message:raw,pics:[""]) == (valid && coin))
                precondition(!FeedHTMLParser.isCoinOnlyReply(message:raw,pics:["fixture"]))
            }
        }
        await withTaskGroup(of: Bool.self) { group in
            for i in 0..<2000 {
                group.addTask {
                    let message = "回复" + String(i % 700)
                    return FeedHTMLParser.plainText(message) == message && !FeedHTMLParser.isCoinOnlyReply(message:message,pics:[])
                }
            }
            for await result in group { precondition(result) }
        }
        let pipeline = TestPipeline()
        let a = "https://fixture.invalid/a"
        let b = "https://fixture.invalid/b"
        let c = "https://fixture.invalid/c"
        await pipeline.preheat(urls:[a,a,b],maxPixelSize:240)
        await pipeline.preheat(urls:[c,c],maxPixelSize:720)
        for _ in 0..<20 { await pipeline.preheat(urls:[a,b,c],maxPixelSize:240) }
        try? await Task.sleep(for:.milliseconds(250))
        let (peak, reservations, started) = await pipeline.state()
        precondition(peak <= 3 && peak > 0)
        precondition(reservations == 0)
        precondition(started.count == 3 && Set(started).count == 3)
        await pipeline.preheat(urls:[a],maxPixelSize:240)
        try? await Task.sleep(for:.milliseconds(100))
        let after = await pipeline.state()
        precondition(after.1 == 0 && after.2.count == 4)
        print("PASS: 14 fixtures × 3 cold/warm rounds, 2000 concurrent projections; background prefetch peak=\(peak), duplicate/overflow dropped and slot released")
    }
}
SWIFT
swiftc -O -swift-version 6 "$scratch/Parser.swift" "$scratch/Prefetch.swift" "$scratch/Main.swift" -o "$scratch/tests"
"$scratch/tests"
