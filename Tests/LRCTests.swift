import XCTest

final class LRCTests: XCTestCase {
    func testParseSkipsTagsAndExpandsRepeatedTimestamps() {
        let lines = LRC.parse("[ar:Someone]\n[00:01.50]Hello\n[00:03.00][00:10.00]Again\n\n[01:00]Last")
        XCTAssertEqual(lines, [
            LyricLine(time: 1.5, text: "Hello"),
            LyricLine(time: 3, text: "Again"),
            LyricLine(time: 10, text: "Again"),
            LyricLine(time: 60, text: "Last"),
        ])
    }

    func testScheduleMidSong() {
        let start = Date(timeIntervalSince1970: 1000)
        let lines = [LyricLine(time: 1, text: "a"), LyricLine(time: 5, text: "b"), LyricLine(time: 9, text: "c")]
        let now = start.addingTimeInterval(6)
        let e = LRC.schedule(lines, songStart: start, now: now)
        XCTAssertEqual(e, [
            LyricEntry(date: now, line: "b", next: "c"),
            LyricEntry(date: start.addingTimeInterval(9), line: "c", next: ""),
        ])
    }

    func testScheduleBeforeFirstLine() {
        let start = Date(timeIntervalSince1970: 1000)
        let lines = [LyricLine(time: 1, text: "a"), LyricLine(time: 5, text: "b")]
        XCTAssertEqual(LRC.schedule(lines, songStart: start, now: start).map(\.line), ["♪", "a", "b"])
        XCTAssertTrue(LRC.schedule([], songStart: start, now: start).isEmpty)
    }
}
