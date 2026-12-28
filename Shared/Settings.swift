import SwiftUI
import UIKit

enum Shared {
    /// Sideloading tools rename the App Group, so use the one this install was really signed with. nil = none granted.
    static let appGroup: String? = {
        let profile = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }
        let candidates = ["group.com.example.carlyrics"] + groups(inProfile: profile ?? Data()) // first one: both .entitlements files
        return candidates.first { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil }
    }()
    static let defaults = appGroup.flatMap { UserDefaults(suiteName: $0) } ?? .standard

    /// App Groups listed in a provisioning profile: a signed file with an XML plist inside.
    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: Data(data[start.lowerBound..<end.upperBound]), format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return (entitlements["com.apple.security.application-groups"] as? [String] ?? []).sorted() // app and widget must pick the same one
    }
}

enum Key {
    static let source = "source"        // "apple" | "spotify"
    static let spotifyClientID = "spotifyClientID"
    static let live = "live"            // keep running in the background to update the widget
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
