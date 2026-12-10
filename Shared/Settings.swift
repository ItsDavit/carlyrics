import SwiftUI
import UIKit

enum Shared {
    static let appGroup = "group.com.example.carlyrics" // must match both .entitlements files
    static let defaults = UserDefaults(suiteName: appGroup)!
}

enum Key {
    static let source = "source"        // "apple" | "spotify"
    static let fontSize = "fontSize"
    static let bold = "bold"
    static let textHex = "textHex"
    static let bgHex = "bgHex"
    static let showNext = "showNext"
    static let align = "align"          // "leading" | "center" | "trailing"
}

extension Color {
    init(hex: String) {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0xFFFFFF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    var hex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        let c = { (x: CGFloat) in Int(min(max(x, 0), 1) * 255) }
        return String(format: "%02X%02X%02X", c(r), c(g), c(b))
    }
}
