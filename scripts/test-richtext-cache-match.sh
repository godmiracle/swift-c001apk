#!/bin/bash
# 对比真实渲染缓存匹配函数，不依赖 UIKit、不联网。
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d "${TMPDIR:-/tmp}/coollens-richtext-match.XXXXXX")"
trap 'rm -rf "$work"' EXIT
python3 - "$work" <<'PY'
from pathlib import Path
import sys
src=Path("C001APK/Services/RichTextRenderer.swift").read_text()
Path(sys.argv[1],"main.swift").write_text("import Foundation\n"+src[src.index("private func exactUTF8Equal"):src.index("@MainActor\npublic enum RichTextRenderer")])
PY
cat >> "$work/main.swift" <<'SWIFT'

func check(_ a: String, _ b: String) {
    precondition(exactUTF8Equal(a,b) == a.utf8.elementsEqual(b.utf8))
}
let cases = ["", "x", "\u{0}", "é", "e\u{301}", "中文", "👨‍👩‍👧‍👦", "a\u{0}b",
             String(repeating:"中aé👩‍👧",count:819)]
let texts = cases + cases.map { NSString(string: $0) as String }
for a in texts { for b in texts { check(a,b) } }
var rng: UInt64 = 91
for _ in 0..<1000 {
    rng = rng &* 6364136223846793005 &+ 1
    let a = String(repeating: cases[Int(rng % UInt64(cases.count - 1))], count: 1+Int(rng % 160))
    check(a,a)
    check(a,a+"x")
    check(a,String(a.dropLast())+"z")
}
let pairs = (0..<120).map { i -> (String,String) in
    let s = String(repeating:"<a>中文e\u{301}👩‍👧[滑稽]</a>",count:25)+" \(i)"
    return (s, String(decoding: Array(s.utf8), as: UTF8.self))
}
func run(_ compare: (String,String)->Bool) -> (Double,Int) {
    var all=[Double]()
    var hits=0
    for _ in 0..<5 {
        let start=DispatchTime.now().uptimeNanoseconds
        for _ in 0..<20 {
            for (a,b) in pairs { if compare(a,b) { hits += 1 } }
        }
        all.append(Double(DispatchTime.now().uptimeNanoseconds-start)/1_000_000)
    }
    return (all.sorted()[2],hits)
}
let baseline=run { $0.utf8.elementsEqual($1.utf8) }
let current=run(exactUTF8Equal)
precondition(current.1 == baseline.1 && current.1 == 12000)
print(String(format:"2400 comparisons median: baseline %.3fms, contiguous %.3fms; hits %d",baseline.0,current.0,current.1))
print("PASS: byte identity, canonical differences, empty/NUL/non-ASCII/bridged/large values, deterministic mixed cases")
SWIFT
for mode in -Onone -O; do
    swiftc "$mode" -swift-version 6 "$work/main.swift" -o "$work/test"
    echo "$mode"
    "$work/test"
done
