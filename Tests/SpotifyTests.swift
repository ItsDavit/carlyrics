import XCTest
@testable import CarLyrics

final class SpotifyTests: XCTestCase {
    func testClientIDCheck() {
        XCTAssertTrue(Spotify.isClientID(" 0123456789abcdef0123456789ABCDEF\n"))
        XCTAssertFalse(Spotify.isClientID(""))
        XCTAssertFalse(Spotify.isClientID("https://open.spotify.com/user/12345"))
    }

    func testFindsRenamedAppGroupInProfile() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>Entitlements</key><dict>\
        <key>com.apple.security.application-groups</key><array><string>group.com.example.carlyrics.TEAM</string></array>\
        </dict></dict></plist>
        """
        let signed = Data([0x30, 0x82, 0xFF]) + Data(xml.utf8) + Data([0x00, 0xA0])
        XCTAssertEqual(Shared.groups(inProfile: signed), ["group.com.example.carlyrics.TEAM"])
        XCTAssertEqual(Shared.groups(inProfile: Data()), [])
    }

    func testTokensSaveAndDeleteInSharedKeychain() throws {
        XCTAssertNotNil(Shared.appGroup)
        try Keychain.set("test", "one")
        try Keychain.set("test", "two")
        XCTAssertEqual(Keychain.get("test"), "two")
        try Keychain.set("test", nil)
        XCTAssertNil(Keychain.get("test"))
    }

    func testRejectsForgedLoginReply() async {
        do {
            try await Spotify.finishLogin(callback: URL(string: "carlyrics://spotify?code=x&state=wrong")!, verifier: "v", state: "right")
            XCTFail("accepted a reply with the wrong state")
        } catch { XCTAssertEqual((error as? URLError)?.code, .userAuthenticationRequired) }
    }
}
