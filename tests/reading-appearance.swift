import Foundation
import SwiftUI

@main
struct ReadingAppearanceTests {
    static func main() {
        let modes = AppearanceMode.allCases
        precondition(modes.map(\.rawValue) == [0, 1, 2, 3, 4, 5])
        let suite = "CoolLens.ReadingAppearanceTests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        precondition(AppearanceMode.load(from: defaults) == .system)
        for mode in modes {
            mode.save(to: defaults)
            precondition(AppearanceMode.load(from: defaults) == mode)
        }
        defaults.set(777, forKey: "settings.appearanceMode")
        precondition(AppearanceMode.load(from: defaults) == .system)
        precondition(AppearanceMode.system.colorScheme == nil)
        precondition(AppearanceMode.light.colorScheme == .light)
        precondition(AppearanceMode.dark.colorScheme == .dark)
        precondition(modes.filter(\.supportsOLED) == [.system, .dark])
        precondition(modes.prefix(3).allSatisfy { $0.readingPalette == nil })
        let custom = Array(modes.dropFirst(3))
        precondition(custom.map(\.label) == ["护眼绿", "羊皮纸", "雾灰"])
        precondition(Set(custom.compactMap { $0.readingPalette?.page }).count == 3)
        for mode in custom {
            precondition(mode.colorScheme == .light)
            let palette = mode.readingPalette!
            precondition(Set([palette.page, palette.card, palette.nested]).count == 3)
            precondition(palette.hex(for: .page) == palette.page)
            precondition(palette.hex(for: .card) == palette.card)
            precondition(palette.hex(for: .nested) == palette.nested)
            precondition(palette.hex(for: .inset) == palette.nested)
            for hex in [palette.page, palette.card, palette.nested] {
                // 默认浅色正文（黑色）和深灰正文均满足 4.5:1 的基础对比门槛。
                precondition(contrast(hex, 0x000000) >= 4.5)
                precondition(contrast(hex, 0x404040) >= 4.5)
            }
        }
        print("PASS: 6-mode persistence, legacy IDs, invalid fallback, OLED, 3 palettes, 18 text contrast pairs")
    }
    private static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ c: UInt32) -> Double {
            let channels = [16, 8, 0].map { shift -> Double in
                let x = Double((c >> shift) & 255) / 255
                return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let x = luminance(a), y = luminance(b)
        return (max(x,y) + 0.05) / (min(x,y) + 0.05)
    }
}
