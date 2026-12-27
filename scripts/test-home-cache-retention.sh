#!/bin/bash
# 纯 UI 缓存策略 + Mock VM 测试均在本地，不编译联网应用。
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d "${TMPDIR:-/tmp}/coollens-home-retention.XXXXXX")"
trap 'rm -rf "$out"' EXIT
awk '/^\/\/ MARK: - Home cache retention policy$/ { reading=1; next }; /^\/\/ MARK: - Home feed view model$/ { reading=0 } reading' C001APK/Features/Home/HomeFeedViewModel.swift > "$out/HomeCacheRetention.swift"
swiftc -swift-version 6 -module-cache-path "$out/module-cache" "$out/HomeCacheRetention.swift" tests/home-cache-retention.swift -o "$out/home-cache-test"
"$out/home-cache-test"
# 真实首页 VM 使用无网络同形 fixture，再验收交错异步响应。
swiftc -swift-version 6 -module-cache-path "$out/module-cache" -emit-module -emit-library -static \
    -module-name CoolapkKit -emit-module-path "$out/CoolapkKit.swiftmodule" \
    tests/home-cache-fixtures/CoolapkKit.swift -o "$out/libCoolapkKit.a"
swiftc -swift-version 6 -module-cache-path "$out/module-cache" -I "$out" -L "$out" -lCoolapkKit \
    C001APK/Features/Home/HomeFeedViewModel.swift tests/home-cache-fixtures/HomeVMTests.swift -o "$out/home-vm-test"
"$out/home-vm-test"
