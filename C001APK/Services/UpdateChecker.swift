import Foundation

public struct AppReleaseInfo: Sendable, Equatable {
    public let tagName: String
    public let name: String
    public let body: String
    public let htmlURL: URL
    public let downloadURL: URL?
}

public enum UpdateChecker: Sendable {
    // 酷览独立版本号只与酷览仓库比较，不将上游 S001 的版本当作更新。
    public static let releasesAPIString = "https://api.github.com/repos/godmiracle/swift-c001apk/releases/latest"

    public static func fetchLatestRelease() async throws -> AppReleaseInfo? {
        try await fetchRelease(from: URL(string: releasesAPIString)!)
    }

    private static func fetchRelease(from url: URL) async throws -> AppReleaseInfo? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        if http.statusCode == 404 { return nil } // 尚无正式 Release。
        guard http.statusCode == 200 else { throw URLError(.badServerResponse) }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = object["tag_name"] as? String,
              InstalledAppVersion.releaseVersion(tag) != nil,
              let urlString = object["html_url"] as? String,
              let htmlURL = URL(string: urlString) else {
            return nil
        }

        var directDownloadURL: URL?
        if let assets = object["assets"] as? [[String: Any]] {
            for asset in assets {
                if let dlStr = asset["browser_download_url"] as? String,
                   let dlURL = URL(string: dlStr) {
                    directDownloadURL = dlURL
                    if dlStr.lowercased().hasSuffix(".ipa") {
                        break
                    }
                }
            }
        }

        return AppReleaseInfo(
            tagName: tag,
            name: (object["name"] as? String) ?? tag,
            body: (object["body"] as? String) ?? "",
            htmlURL: htmlURL,
            downloadURL: directDownloadURL
        )
    }

    public static func isNewerThanCurrent(_ remoteTag: String) -> Bool {
        InstalledAppVersion.current.isOlder(than: remoteTag)
    }
}
