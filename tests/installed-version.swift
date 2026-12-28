import Foundation

@main
enum InstalledVersionTests {
    static func main() {
        let current = InstalledAppVersion(info: ["CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "6"])
        precondition(current.label == "0.1.0 (6)")
        precondition(current.isKnown)
        precondition(InstalledAppVersion(info: [:]).label == "未知 (未知)")
        precondition(InstalledAppVersion(info: ["CFBundleShortVersionString": "$(MARKETING_VERSION)", "CFBundleVersion": "0"]).label == "未知 (未知)")
        precondition(InstalledAppVersion(info: ["CFBundleShortVersionString": "3.0.0", "CFBundleVersion": "1"]).label == "3.0.0 (1)")
        precondition(current.isOlder(than: "v0.1.1"))
        precondition(current.isOlder(than: "V0.2.0"))
        precondition(!current.isOlder(than: "v0.1.0"))
        precondition(!current.isOlder(than: "0.0.9"))
        precondition(!current.isOlder(than: "v0.2.0-beta"))
        precondition(!InstalledAppVersion(info: [:]).isOlder(than: "v1.0.0"))
        precondition(InstalledAppVersion.releaseVersion("v0.1.0") == [0, 1, 0])
        precondition(InstalledAppVersion.releaseVersion("v0..1") == nil)
        print("13/13 installed version cases passed")
    }
}
