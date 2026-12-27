#!/bin/bash
# 验证真实 ImageIO 解码及抽样逻辑；全部样本本机生成，不构建 App 或连接网络。
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "${TMPDIR:-/tmp}/coollens-gif.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
python3 - "$stage" <<'PY'
from pathlib import Path
import sys
s=Path("C001APK/Components/MediaGridView.swift").read_text()
start=s.index("// MARK: - Bounded GIF frame decoder")
end=s.index("// 单一 actor 串行执行",start)
Path(sys.argv[1]).joinpath("Decoder.swift").write_text("import Foundation\nimport CoreGraphics\nimport ImageIO\n"+s[start:end])
# 两个真实 UI 入口必须使用后台串行 worker；不能退回全分辨率 UIImage 解码。
worker=s[s.index("// 单一 actor 串行执行"):s.index("@MainActor\n@Observable\nfinal class ContextMenuPreviewBridge")]
assert "private actor GIFDecodeWorker" in worker
assert "await GIFDecodeWorker.shared.decode" in worker
assert "await Self.decodeAnimatedGIFInBackground" in worker
assert "Task.detached" not in worker
live=Path("C001APK/Features/MediaViewer/LivePhotoRepresentable.swift").read_text()
assert "await AnimatedGIFView.decodeAnimatedGIFInBackground" in live
assert "decodeAnimatedGIF(from: rawData" not in live
assert "UIImage(data:" not in s[start:end].replace("UIImage(data:)","")
assert "CGImageSourceCreateImageAtIndex" not in s[start:end]
PY
cat > "$stage/Tests.swift" <<'SWIFT'
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main
struct Tests {
    static func solidImage(side: Int, rgba: (CGFloat, CGFloat, CGFloat)) -> CGImage {
        let ctx = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: rgba.0, green: rgba.1, blue: rgba.2, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
        return ctx.makeImage()!
    }

    static func fixture(side: Int, durations: [TimeInterval]) -> Data {
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.gif.identifier as CFString, durations.count, nil)!
        CGImageDestinationSetProperties(destination, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(0.9, 0.1, 0.1), (0.1, 0.9, 0.1), (0.1, 0.1, 0.9)]
        let images = colors.map { solidImage(side: side, rgba: $0) }
        for (index, duration) in durations.enumerated() {
            let props = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: duration, kCGImagePropertyGIFUnclampedDelayTime: duration]] as CFDictionary
            CGImageDestinationAddImage(destination, images[index % images.count], props)
        }
        precondition(CGImageDestinationFinalize(destination))
        return data as Data
    }

    static func validate(_ sequence: BoundedGIFFrameDecoder.Sequence) -> (unique: Int, actual: Int) {
        var seen = Set<ObjectIdentifier>()
        var actual = 0
        for frame in sequence.frames where seen.insert(ObjectIdentifier(frame)).inserted {
            let cost = BoundedGIFFrameDecoder.decodedBytes(frame)!
            actual += cost
        }
        precondition(sequence.retainedBytes == actual)
        precondition(actual <= BoundedGIFFrameDecoder.maxRetainedBytes)
        precondition(sequence.frames.count <= BoundedGIFFrameDecoder.maxAnimationFrames)
        return (seen.count, actual)
    }

    static func main() {
        typealias Decoder = BoundedGIFFrameDecoder
        precondition(Decoder.normalizedDelay(nil) == 0.1)
        precondition(Decoder.normalizedDelay(.infinity) == 0.1)
        precondition(Decoder.normalizedDelay(0.01) == 0.08)
        precondition(Decoder.sourceDimensionsAreSafe(width: 4096, height: 4096))
        precondition(!Decoder.sourceDimensionsAreSafe(width: 4097, height: 4096))
        precondition(!Decoder.sourceDimensionsAreSafe(width: Int.max, height: 2))
        precondition(Decoder.thumbnailSide(width: 100, height: 100, requested: Int.max, perFrameBudget: 0) == 0)
        precondition(Decoder.thumbnailSide(width: 100, height: 100, requested: Int.max, perFrameBudget: Decoder.maxRetainedBytes) == 100)
        let mixed = Decoder.sampleIndices(durations: [0.05, 0.4, 0.05])
        precondition(mixed.count == 10, "equal-time sampling slot count")
        precondition(mixed.first == 0 && mixed.last == 2)
        precondition(mixed.filter { $0 == 1 }.count == 8, "longer frame should occupy its real time share")
        precondition(Decoder.sampleIndices(durations: Array(repeating: 0.1, count: 179)).count == 90)

        let delayPattern = [0.04, 0.11, 0.24]
        let durations = (0..<179).map { delayPattern[$0 % delayPattern.count] }
        let data = fixture(side: 320, durations: durations)
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        precondition(CGImageSourceGetCount(source) == 179)
        for maxSide in [900, 1400] {
            let start = DispatchTime.now().uptimeNanoseconds
            let result = autoreleasepool { Decoder.decode(from: data, maxPixelSize: maxSide, isCancelled: { false })! }
            let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            let (unique, actual) = validate(result)
            precondition(result.frames.count == 90 && unique > 1)
            precondition(abs(result.duration - durations.reduce(0, +)) < 0.01, "all original delays must be retained")
            print("179×320² maxSide=\(maxSide): slots=\(result.frames.count) unique=\(unique) retained=\(actual) bytes duration=\(String(format: "%.2f",result.duration))s decode=\(String(format: "%.2f",elapsed))ms side=\(result.frames[0].width)")
        }

        let preview = Decoder.decode(from: data, maxPixelSize: 160, firstFrameOnly: true, isCancelled: { false })!
        precondition(preview.frames.count == 1 && preview.duration == 0 && preview.frames[0].width <= 160)
        _ = validate(preview)
        let one = Decoder.decode(from: fixture(side: 500, durations: [0.1]), maxPixelSize: 120, isCancelled: { false })!
        precondition(one.frames.count == 1 && one.duration == 0 && one.frames[0].width <= 120)
        _ = validate(one)
        precondition(Decoder.decode(from: Data([1, 2, 3]), maxPixelSize: 900, isCancelled: { false }) == nil)
        precondition(Decoder.decode(from: Data(count: Decoder.maxInputBytes + 1), maxPixelSize: 900, isCancelled: { false }) == nil)
        precondition(Decoder.decode(from: data, maxPixelSize: 900, isCancelled: { true }) == nil)
        var calls = 0
        let midScan = Decoder.decode(from: data, maxPixelSize: 900, isCancelled: { calls += 1; return calls >= 8 })
        precondition(midScan == nil && calls == 8)
        var lateCalls = 0
        let midDecode = Decoder.decode(from: data, maxPixelSize: 900, isCancelled: { lateCalls += 1; return lateCalls >= 200 })
        precondition(midDecode == nil && lateCalls >= 200 && lateCalls <= 201)
        print("PASS: 2 real GIF budgets, variable timing, still fallback, invalid/oversize, overflow/source caps, early + metadata + frame-decode cancellation")
    }
}
SWIFT
swiftc -O -swift-version 6 -module-cache-path "$stage/module-cache" "$stage/Decoder.swift" "$stage/Tests.swift" -o "$stage/tests"
"$stage/tests"
