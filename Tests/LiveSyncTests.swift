import AVFoundation
import XCTest
@testable import CarLyrics

final class LiveSyncTests: XCTestCase {
    private func track(_ title: String = "Song", at position: Double, playing: Bool = true, seen: Double) -> Track {
        Track(title: title, artist: "A", duration: 200, position: position, isPlaying: playing, fetchedAt: Date(timeIntervalSince1970: seen))
    }

    func testChangedOnlyWhenWidgetNeedsNewLyrics() {
        let a = track(at: 10, seen: 1000)
        XCTAssertFalse(Track.changed(a, track(at: 15.5, seen: 1005)), "normal playback")
        XCTAssertTrue(Track.changed(a, track("Other", at: 15, seen: 1005)), "next song")
        XCTAssertTrue(Track.changed(a, track(at: 60, seen: 1005)), "seek")
        XCTAssertTrue(Track.changed(a, track(at: 0, seen: 1190)), "repeat")
        XCTAssertTrue(Track.changed(a, track(at: 15, playing: false, seen: 1005)), "pause")
        XCTAssertFalse(Track.changed(track(at: 10, playing: false, seen: 1000), track(at: 10, playing: false, seen: 1500)), "still paused")
        XCTAssertTrue(Track.changed(nil, a))
        XCTAssertTrue(Track.changed(a, nil))
        XCTAssertFalse(Track.changed(nil, nil))
    }

    func testSnapshotSurvivesEncoding() throws {
        let s = Snapshot(track: track(at: 10, seen: 1000), lines: [LyricLine(time: 1, text: "Hi")], savedAt: .now)
        let back = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.lines, s.lines)
        XCTAssertEqual(back.track?.songStart, s.track?.songStart)
    }

    @MainActor func testSilenceIsPlayable() throws {
        XCTAssertEqual(try AVAudioPlayer(data: LiveSync.silence).duration, 10, accuracy: 0.1)
    }
}
