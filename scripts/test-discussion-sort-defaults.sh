#!/bin/bash
# 从真实页面中取出独立排序策略，避免为纯逻辑测试构建整应用。
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/coollens-sort.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
awk '/^\/\/ MARK: - Discussion sort policy$/ { reading=1; next } /^\/\/ MARK: - Choice chips$/ { reading=0 } reading' C001APK/Features/Discover/DiscoverViews.swift > "$tmp/DiscussionSortDefaults.swift"
test -s "$tmp/DiscussionSortDefaults.swift"
swiftc -module-cache-path "$tmp/module-cache" "$tmp/DiscussionSortDefaults.swift" tests/discussion-sort-defaults.swift -o "$tmp/discussion-sort-tests"
"$tmp/discussion-sort-tests"
