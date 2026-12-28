#!/bin/bash
# 从真实页面中取出独立排序策略，避免为纯逻辑测试构建整应用。
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/coollens-sort.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
printf 'import Foundation\n' > "$tmp/ReadingSortPreference.swift"
awk '/^\/\/ MARK: - Reading preferences$/ { reading=1; next } /^\/\/ MARK: - Settings store$/ { reading=0 } reading' C001APK/Services/SettingsStore.swift >> "$tmp/ReadingSortPreference.swift"
awk '/^\/\/ MARK: - Discussion sort policy$/ { reading=1; next } /^\/\/ MARK: - Choice chips$/ { reading=0 } reading' C001APK/Features/Discover/DiscoverViews.swift > "$tmp/DiscussionSortDefaults.swift"
printf 'import Foundation\n' > "$tmp/DiscussionFirstPage.swift"
awk '/^private enum SortBarExtractor / { reading=1 } /^\/\/ MARK: - Topic Detail$/ { reading=0 } reading' C001APK/Features/Discover/DiscoverViews.swift >> "$tmp/DiscussionFirstPage.swift"
test -s "$tmp/DiscussionSortDefaults.swift"
swiftc -module-cache-path "$tmp/module-cache" "$tmp/ReadingSortPreference.swift" "$tmp/DiscussionSortDefaults.swift" "$tmp/DiscussionFirstPage.swift" tests/discussion-sort-defaults.swift -o "$tmp/discussion-sort-tests"
"$tmp/discussion-sort-tests"
