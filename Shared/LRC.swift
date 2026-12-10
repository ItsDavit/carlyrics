import Foundation

struct LyricLine: Equatable { let time: TimeInterval; let text: String }
struct LyricEntry: Equatable { let date: Date; let line: String; let next: String }

enum LRC {
    /// Parses "[mm:ss.xx]text" lines. A line may carry several timestamps; tags like [ar:...] are skipped.
    static func parse(_ lrc: String) -> [LyricLine] {
        let regex = try! NSRegularExpression(pattern: #"\[(\d+):(\d+(?:\.\d+)?)\]"#)
        var out: [LyricLine] = []
        for raw in lrc.components(separatedBy: .newlines) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            guard let last = matches.last else { continue }
            let text = ns.substring(from: last.range.upperBound).trimmingCharacters(in: .whitespaces)
            for m in matches {
                let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2))) ?? 0
                out.append(LyricLine(time: min * 60 + sec, text: text))
            }
        }
        return out.sorted { $0.time < $1.time }
    }

    /// One entry per line at the wall-clock time it is sung. Lines already past collapse into one entry at `now`.
    static func schedule(_ lines: [LyricLine], songStart: Date, now: Date) -> [LyricEntry] {
        var out: [LyricEntry] = []
        for (i, l) in lines.enumerated() {
            let date = songStart.addingTimeInterval(l.time)
            let next = i + 1 < lines.count ? lines[i + 1].text : ""
            if date <= now { out = [LyricEntry(date: now, line: l.text, next: next)] }
            else { out.append(LyricEntry(date: date, line: l.text, next: next)) }
        }
        if let first = out.first, first.date > now, let firstLine = lines.first {
            out.insert(LyricEntry(date: now, line: "♪", next: firstLine.text), at: 0)
        }
        return out
    }
}

enum Lyrics {
    /// Synced lyrics from LRCLIB (free, community-run). Returns [] when the song has none.
    static func fetch(title: String, artist: String, duration: TimeInterval) async throws -> [LyricLine] {
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [
            .init(name: "track_name", value: title),
            .init(name: "artist_name", value: artist),
            .init(name: "duration", value: String(Int(duration.rounded()))),
        ]
        var req = URLRequest(url: c.url!)
        req.setValue("CarLyrics/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        struct R: Decodable { let syncedLyrics: String? }
        return LRC.parse(try JSONDecoder().decode(R.self, from: data).syncedLyrics ?? "")
    }
}
