#!/bin/bash
# 验证真实 Bundle 元数据解析与 XcodeGen 版本来源，不构建联网目标。
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d "${TMPDIR:-/tmp}/coollens-version.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
printf 'import Foundation\n' > "$tmp/InstalledAppVersion.swift"
awk '/^\/\/ MARK: - Installed version$/ { reading=1; next } /^\/\/ MARK: - About view$/ { reading=0 } reading' C001APK/Features/Settings/AboutView.swift >> "$tmp/InstalledAppVersion.swift"
swiftc -module-cache-path "$tmp/module-cache" "$tmp/InstalledAppVersion.swift" tests/installed-version.swift -o "$tmp/version-tests"
"$tmp/version-tests"
# 编译独立 GitHub 更新检查器，仅类型检查，不发请求。
swiftc -typecheck -module-cache-path "$tmp/module-cache" "$tmp/InstalledAppVersion.swift" C001APK/Services/UpdateChecker.swift
python3 - <<'PY'
import plistlib,re
from pathlib import Path
spec=Path("project.yml").read_text()
ver=re.search(r'MARKETING_VERSION: "([^"]+)"',spec).group(1)
build=re.search(r'CURRENT_PROJECT_VERSION: "([^"]+)"',spec).group(1)
assert re.fullmatch(r"0\.[0-9]+\.[0-9]+", ver) and int(build)>0
info=plistlib.loads(Path("C001APK/Resources/Info.plist").read_bytes())
assert info["CFBundleShortVersionString"]=="$(MARKETING_VERSION)"
assert info["CFBundleVersion"]=="$(CURRENT_PROJECT_VERSION)"
assert "com.godmiracle.coollens" in spec
print("XcodeGen / Info.plist version sources verified")
PY
