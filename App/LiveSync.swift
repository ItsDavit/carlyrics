import AVFoundation
import WidgetKit

/// Watches the player from the background and pushes every song change, pause and seek to the widget.
/// Silent audio keeps the app awake, and WidgetKit doesn't budget reloads from an app with an active audio session.
@MainActor final class LiveSync {
    static let shared = LiveSync()
    private var loop: Task<Void, Never>?
    private var player: AVAudioPlayer?
    private var last: Snapshot?
    private var lyricsFailed = false

    private init() {
        // A phone call stops the silent audio; pick it up again afterwards.
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { _ in
            Task { @MainActor in if LiveSync.shared.loop != nil { LiveSync.shared.keepAwake() } }
        }
    }

    func set(_ on: Bool) {
        if on, loop == nil {
            loop = Task {
                while !Task.isCancelled {
                    keepAwake()
                    try? await Task.sleep(for: .seconds(await tick()))
                }
            }
        } else if !on {
            loop?.cancel()
            loop = nil
            player?.stop()
            player = nil
            try? AVAudioSession.sharedInstance().setActive(false)
        }
    }

    private func keepAwake() {
        if player?.isPlaying == true { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: .mixWithOthers) // mix: never pauses the user's music
        try? session.setActive(true)
        player = try? AVAudioPlayer(data: Self.silence)
        player?.numberOfLoops = -1
        player?.play()
    }

    /// Checks the player once and returns the seconds to wait before the next check.
    private func tick() async -> Double {
        let spotify = Shared.defaults.string(forKey: Key.source) == "spotify"
        let track: Track?
        do { track = try await NowPlaying.current() } catch {
            // Offline or rate limited: the widget keeps running through the song it has.
            if spotify, !Spotify.isConnected, last?.track != nil { publish(Snapshot(track: nil, lines: [], savedAt: .now)) }
            return 30
        }
        let old = last?.track
        let playing = track?.isPlaying == true
        let stale = playing && Date.now.timeIntervalSince(last?.savedAt ?? .distantPast) > 60
        let newSong = track?.title != old?.title || track?.artist != old?.artist
        var lines = newSong ? [] : last?.lines ?? []
        if let track, newSong || (lyricsFailed && stale) {
            let found = try? await Lyrics.fetch(title: track.title, artist: track.artist, duration: track.duration)
            lyricsFailed = found == nil
            lines = found ?? []
        }
        if last == nil || stale || Track.changed(old, track) { publish(Snapshot(track: track, lines: lines, savedAt: .now)) }
        return playing ? (spotify ? 5 : 2) : 10 // Spotify limits how often we may ask
    }

    private func publish(_ s: Snapshot) {
        last = s
        s.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Ten seconds of silence as an 8-bit mono WAV.
    static let silence: Data = {
        let rate: UInt32 = 8000, count = rate * 10
        func le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
        var d = Data("RIFF".utf8) + le(36 + count) + Data("WAVEfmt ".utf8)
        d += le(UInt32(16)) + le(UInt16(1)) + le(UInt16(1))
        d += le(rate) + le(rate) + le(UInt16(1)) + le(UInt16(8))
        d += Data("data".utf8) + le(count)
        return d + Data(repeating: 128, count: Int(count))
    }()
}
