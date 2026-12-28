import CryptoKit
import Foundation
import MediaPlayer
import Security

struct Track: Codable {
    let title: String; let artist: String; let duration: TimeInterval; let position: TimeInterval; let isPlaying: Bool; let fetchedAt: Date
    var songStart: Date { fetchedAt.addingTimeInterval(-position) }

    /// True when the widget needs a new timeline: another song, play/pause, or a jump of over 2 s (seek or repeat).
    static func changed(_ a: Track?, _ b: Track?) -> Bool {
        guard let a, let b else { return (a == nil) != (b == nil) }
        return a.title != b.title || a.artist != b.artist || a.isPlaying != b.isPlaying
            || (b.isPlaying && abs(a.songStart.timeIntervalSince(b.songStart)) > 2)
    }
}

/// What the app last saw playing, handed to the widget so it doesn't have to ask the player itself.
struct Snapshot: Codable {
    let track: Track?; let lines: [LyricLine]; let savedAt: Date

    func save() { Shared.defaults.set(try? JSONEncoder().encode(self), forKey: "snapshot") }

    /// nil when the app has stopped updating it (it does so at least once a minute during a song).
    static func fresh() -> Snapshot? {
        guard let d = Shared.defaults.data(forKey: "snapshot"), let s = try? JSONDecoder().decode(Snapshot.self, from: d),
              Date.now.timeIntervalSince(s.savedAt) < 90 else { return nil }
        return s
    }
}

enum NowPlaying {
    static func current() async throws -> Track? {
        switch Shared.defaults.string(forKey: Key.source) ?? "apple" {
        case "spotify": return try await Spotify.currentlyPlaying()
        default: return await appleMusic()
        }
    }

    @MainActor static func appleMusic() -> Track? {
        let p = MPMusicPlayerController.systemMusicPlayer
        guard let item = p.nowPlayingItem else { return nil }
        let position = p.currentPlaybackTime // NaN when the player has no position yet
        return Track(title: item.title ?? "", artist: item.artist ?? "", duration: item.playbackDuration,
                     position: position.isFinite ? position : 0, isPlaying: p.playbackState == .playing, fetchedAt: .now)
    }
}

/// Spotify tokens live in the Keychain, shared with the widget through the App Group, readable only on this device.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "CarLyrics",
                                kSecAttrAccount as String: key]
        if let group = Shared.appGroup { q[kSecAttrAccessGroup as String] = group }
        return q
    }

    static func get(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func set(_ key: String, _ value: String?) throws {
        SecItemDelete(query(key) as CFDictionary)
        guard let value else { return }
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        // AfterFirstUnlock: the widget refreshes while the phone is locked in the car. ThisDeviceOnly: no backups or sync.
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

struct SpotifyError: LocalizedError { let errorDescription: String? }

enum Spotify {
    /// Pasted in by the user, from developer.spotify.com/dashboard. Not a secret.
    static var clientID: String { cleanID(Shared.defaults.string(forKey: Key.spotifyClientID) ?? "") }
    static let redirectURI = "carlyrics://spotify"  // add this exact URI in the Spotify dashboard
    static var isConnected: Bool { Keychain.get("spRefresh") != nil }

    static func cleanID(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    static func isClientID(_ s: String) -> Bool { cleanID(s).count == 32 && cleanID(s).allSatisfy(\.isHexDigit) }

    static func disconnect() {
        try? Keychain.set("spAccess", nil)
        try? Keychain.set("spRefresh", nil)
        Shared.defaults.removeObject(forKey: "spExpiry")
    }

    /// 32 random bytes, used for both the PKCE verifier and the anti-forgery `state`.
    static func random() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { fatalError("no secure randomness") }
        return base64url(Data(bytes))
    }

    static func authorizeURL(verifier: String, state: String) -> URL {
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "scope", value: "user-read-currently-playing"), // read-only: the app can't control or change your account
            .init(name: "state", value: state),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: base64url(Data(SHA256.hash(data: Data(verifier.utf8))))),
        ]
        return c.url!
    }

    static func finishLogin(callback: URL, verifier: String, state: String) async throws {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first(where: { $0.name == name })?.value }
        // Reject replies we didn't ask for, so nobody can sign this app into their own Spotify account.
        guard value("state") == state, let code = value("code") else { throw URLError(.userAuthenticationRequired) }
        try await token(["grant_type": "authorization_code", "code": code, "redirect_uri": redirectURI,
                         "client_id": clientID, "code_verifier": verifier])
    }

    static func currentlyPlaying() async throws -> Track? {
        let access = try await accessToken()
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!, timeoutInterval: 10)
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        switch (resp as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 204: return nil // nothing playing
        case 403: throw SpotifyError(errorDescription: "Spotify said no. The account that made the Client ID needs Premium, and any other account must be added under User Management on the developer page.")
        case let code: throw SpotifyError(errorDescription: "Spotify isn't answering properly (\(code)). Try again in a minute.")
        }
        struct R: Decodable {
            // Podcasts have no artists, so it's optional.
            struct Item: Decodable { struct A: Decodable { let name: String }; let name: String; let duration_ms: Double; let artists: [A]? }
            let is_playing: Bool; let progress_ms: Double?; let item: Item?
        }
        let r = try JSONDecoder().decode(R.self, from: data)
        guard let i = r.item else { return nil }
        return Track(title: i.name, artist: i.artists?.first?.name ?? "", duration: i.duration_ms / 1000,
                     position: (r.progress_ms ?? 0) / 1000, isPlaying: r.is_playing, fetchedAt: .now)
    }

    private static func accessToken() async throws -> String {
        if let a = Keychain.get("spAccess"), let exp = Shared.defaults.object(forKey: "spExpiry") as? Date, exp > .now { return a }
        guard let r = Keychain.get("spRefresh") else { throw URLError(.userAuthenticationRequired) }
        try await token(["grant_type": "refresh_token", "refresh_token": r, "client_id": clientID])
        guard let a = Keychain.get("spAccess") else { throw URLError(.userAuthenticationRequired) }
        return a
    }

    private static func token(_ form: [String: String]) async throws {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!, timeoutInterval: 10)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = c.percentEncodedQuery?.data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode
        // 400 on refresh = access revoked; forget the dead token so the app asks to reconnect.
        // Unless the app and widget refreshed at once and the other one already stored a newer token.
        if status == 400, let sent = form["refresh_token"], sent == Keychain.get("spRefresh") { disconnect() }
        guard status == 200 else { throw URLError(.userAuthenticationRequired) }
        struct T: Decodable { let access_token: String; let expires_in: Double; let refresh_token: String? }
        let t = try JSONDecoder().decode(T.self, from: data)
        try Keychain.set("spAccess", t.access_token)
        if let r = t.refresh_token { try Keychain.set("spRefresh", r) }
        Shared.defaults.set(Date.now.addingTimeInterval(t.expires_in - 60), forKey: "spExpiry")
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
