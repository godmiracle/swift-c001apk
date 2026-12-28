import Foundation
import SwiftUI

// MARK: - Installed version
/// 读取实际安装包，而不是显示写死的开发版本；不把未知字段当作有效版本。
struct InstalledAppVersion: Equatable, Sendable {
    let version: String?
    let build: String?

    init(info: [String: Any]) {
        let rawVersion = info["CFBundleShortVersionString"] as? String
        version = rawVersion.flatMap { Self.components($0) == nil ? nil : $0 }
        let rawBuild = info["CFBundleVersion"] as? String
        build = rawBuild.flatMap { value in
            guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }),
                  let number = Int(value), number > 0 else { return nil }
            return value
        }
    }

    static var current: Self { Self(info: Bundle.main.infoDictionary ?? [:]) }

    var label: String { "\(version ?? "未知") (\(build ?? "未知"))" }
    var isKnown: Bool { version != nil && build != nil }

    private static func components(_ value: String) -> [Int]? {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        var result: [Int] = []
        for part in parts {
            guard !part.isEmpty, part.utf8.allSatisfy({ (48...57).contains($0) }),
                  let number = Int(part) else { return nil }
            result.append(number)
        }
        return result
    }

    static func releaseVersion(_ tag: String) -> [Int]? {
        var value = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.first == "v" || value.first == "V" { value.removeFirst() }
        return components(value)
    }

    func isOlder(than tag: String) -> Bool {
        guard isKnown, let version,
              let local = Self.components(version),
              let remote = Self.releaseVersion(tag) else { return false }
        return local.lexicographicallyPrecedes(remote)
    }
}

// MARK: - About view
public struct AboutView: View {
    public init() {}

    public var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(Color.accentColor)
                    Text("酷览 CoolLens")
                        .font(.title2.weight(.bold))
                    Text("版本 \(InstalledAppVersion.current.label) · 原生 SwiftUI")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            Section("当前安装版本") {
                LabeledContent("版本与构建号", value: InstalledAppVersion.current.label)
                    .textSelection(.enabled)
                Link("酷览项目仓库", destination: URL(string: "https://github.com/godmiracle/swift-c001apk")!)
            }

            Section("作者与交流") {
                LabeledContent("分支维护", value: "godmiracle")
                LabeledContent("原作者", value: "AsrielXuwu")
                Link(destination: URL(string: "mailto:asrielxuwu@outlook.com")!) {
                    LabeledContent("邮箱", value: "asrielxuwu@outlook.com")
                }
                Link(destination: URL(string: "https://t.me/swift_c001apk")!) {
                    LabeledContent("Telegram 群组", value: "t.me/swift_c001apk")
                }
                Link("GitHub 仓库 (AsrielXuwu/swift-c001apk)", destination: URL(string: "https://github.com/AsrielXuwu/swift-c001apk")!)
            }

            Section("项目与致谢") {
                Link("TG-Twilight/c001apk (功能原仓库)", destination: URL(string: "https://github.com/TG-Twilight/c001apk")!)
                Link("frisk1127/c001apk-Revived (协议与功能参考)", destination: URL(string: "https://github.com/frisk1127/c001apk-Revived")!)
                Link("Mora-han/coolapk-for-mac (Swift 协议参考)", destination: URL(string: "https://github.com/Mora-han/coolapk-for-mac")!)
                Link("bggRGjQaUbCoE/c001apk-flutter (上游项目)", destination: URL(string: "https://github.com/bggRGjQaUbCoE/c001apk-flutter")!)
            }

            Section {
                Text("本应用为非官方开源酷安第三方客户端，遵循 GNU AGPL v3 许可，与酷安官方无隶属关系。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("关于")
        .navigationBarTitleDisplayMode(.inline)
    }
}
