import SwiftUI

/// Used by the widget and by the live preview in the app, so what you tweak is what you get.
struct LyricsView: View {
    let entry: LyricEntry
    @AppStorage(Key.fontSize, store: Shared.defaults) private var fontSize = 18.0
    @AppStorage(Key.bold, store: Shared.defaults) private var bold = true
    @AppStorage(Key.textHex, store: Shared.defaults) private var textHex = "FFFFFF"
    @AppStorage(Key.bgHex, store: Shared.defaults) private var bgHex = "000000"
    @AppStorage(Key.showNext, store: Shared.defaults) private var showNext = true
    @AppStorage(Key.align, store: Shared.defaults) private var align = "center"

    var body: some View {
        VStack(alignment: align == "leading" ? .leading : align == "trailing" ? .trailing : .center, spacing: 4) {
            Text(entry.line).font(.system(size: fontSize, weight: bold ? .bold : .regular))
            if showNext && !entry.next.isEmpty {
                Text(entry.next).font(.system(size: fontSize * 0.75)).opacity(0.5)
            }
        }
        .multilineTextAlignment(align == "leading" ? .leading : align == "trailing" ? .trailing : .center)
        .minimumScaleFactor(0.5)
        .foregroundStyle(Color(hex: textHex))
        .frame(maxWidth: .infinity, maxHeight: .infinity,
               alignment: align == "leading" ? .leading : align == "trailing" ? .trailing : .center)
        .containerBackground(Color(hex: bgHex), for: .widget) // ignored outside a widget; the app preview adds its own
    }
}
