import SwiftUI
import WidgetKit

extension LyricEntry: TimelineEntry {}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> LyricEntry { LyricEntry(date: .now, line: "♪ Lyrics", next: "") }
    func getSnapshot(in context: Context, completion: @escaping (LyricEntry) -> Void) { completion(placeholder(in: context)) }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LyricEntry>) -> Void) {
        Task { completion(await makeTimeline()) }
    }

    // The whole song is scheduled up front: WidgetKit flips lines on time without spending refresh budget.
    // The app (LiveSync) reloads it on song change, pause and seek. If the app isn't running, it only reloads once per song end.
    private func makeTimeline() async -> Timeline<LyricEntry> {
        let now = Date.now
        if Shared.defaults.string(forKey: Key.source) == "spotify", !Spotify.isConnected {
            return Timeline(entries: [LyricEntry(date: now, line: "Open CarLyrics", next: "to connect Spotify")], policy: .never)
        }
        let saved = Snapshot.fresh()
        let track: Track?
        if let saved { track = saved.track } else { track = try? await NowPlaying.current() }
        guard let t = track else {
            return Timeline(entries: [LyricEntry(date: now, line: "Nothing playing", next: "")], policy: .after(now.addingTimeInterval(10 * 60)))
        }
        guard t.isPlaying else {
            return Timeline(entries: [LyricEntry(date: now, line: "Paused", next: t.title)], policy: .after(now.addingTimeInterval(5 * 60)))
        }
        // At least 30 s out: a zero-length or stale track would otherwise reload in a loop and burn the daily budget.
        let songEnd = max(t.songStart.addingTimeInterval(t.duration + 1), now.addingTimeInterval(30))
        let lines: [LyricLine]
        if let saved { lines = saved.lines }
        else { lines = (try? await Lyrics.fetch(title: t.title, artist: t.artist, duration: t.duration)) ?? [] }
        let entries = LRC.schedule(lines, songStart: t.songStart, now: now)
        return Timeline(entries: entries.isEmpty ? [LyricEntry(date: now, line: t.title, next: t.artist)] : entries,
                        policy: .after(songEnd))
    }
}

@main
struct LyricsWidget: Widget {
    var body: some WidgetConfiguration {
        // systemSmall is the size CarPlay (iOS 26+) shows on its widget screen.
        StaticConfiguration(kind: "Lyrics", provider: Provider()) { LyricsView(entry: $0) }
            .configurationDisplayName("Lyrics")
            .description("The line being sung right now.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
