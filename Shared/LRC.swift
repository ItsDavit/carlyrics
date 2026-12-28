import Foundation

struct LyricLine: Equatable, Codable { let time: TimeInterval; let text: String }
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
            let sung = ns.substring(from: last.range.upperBound).trimmingCharacters(in: .whitespaces)
            let text = sung.isEmpty ? "♪" : sung // empty lines mark instrumental breaks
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

struct LrclibTrack: Decodable { let syncedLyrics: String?; let duration: Double? }

enum Lyrics {
    /// Synced lyrics from LRCLIB (free, community-run). Returns [] when the song has none.
    static func fetch(title: String, artist: String, duration: TimeInterval) async throws -> [LyricLine] {
        let exact: LrclibTrack? = try await get("get", ["track_name": title, "artist_name": artist,
                                                        "duration": String(Int(duration.rounded()))])
        if let s = exact?.syncedLyrics { return LRC.parse(s) }
        // The exact lookup misses titles like "Song - Remastered 2011", so search the cleaned title instead.
        let hits: [LrclibTrack] = try await get("search", ["track_name": cleanTitle(title), "artist_name": artist]) ?? []
        return LRC.parse(pick(hits, duration: duration) ?? "")
    }

    static func cleanTitle(_ title: String) -> String {
        var s = title.components(separatedBy: " - ")[0]
        while let r = s.range(of: #"\s*[\(\[](feat\.?\s|ft\.?\s|with\s|remaster)[^\)\]]*[\)\]]"#, options: [.regularExpression, .caseInsensitive]) {
            s.removeSubrange(r)
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    /// Closest-length synced result within 3 s, so a live or extended version isn't mistaken for the song.
    static func pick(_ hits: [LrclibTrack], duration: TimeInterval) -> String? {
        let gap = { (t: LrclibTrack) in abs((t.duration ?? -100) - duration) }
        return hits.filter { $0.syncedLyrics != nil && gap($0) <= 3 }.min { gap($0) < gap($1) }?.syncedLyrics
    }

    private static func get<T: Decodable>(_ path: String, _ query: [String: String]) async throws -> T? {
        var c = URLComponents(string: "https://lrclib.net/api/" + path)!
        c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: c.url!, timeoutInterval: 10) // widgets get only seconds to build a timeline
        req.setValue("CarLyrics/1.0 (https://github.com/ItsDavit/carlyrics)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
