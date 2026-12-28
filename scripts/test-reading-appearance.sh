#!/bin/bash
# 仅提取真实持久化及配色模型；UIKit 原生颜色与页面集成由 iOS 离线工程验证。
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/coollens-appearance.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
printf 'import Foundation\nimport SwiftUI\n' > "$tmp/ReadingAppearance.swift"
awk '/^\/\/ MARK: - Reading appearance$/ { reading=1; next } /^public enum MediaDisplayStyle:/ { reading=0 } /    public func surfaceColor\(/ { ui=1 } /^public enum ReadingSurface:/ { ui=0; if (reading) print "}" } reading && !ui' C001APK/Services/SettingsStore.swift >> "$tmp/ReadingAppearance.swift"
swiftc -module-cache-path "$tmp/module-cache" "$tmp/ReadingAppearance.swift" tests/reading-appearance.swift -o "$tmp/appearance-tests"
"$tmp/appearance-tests"
