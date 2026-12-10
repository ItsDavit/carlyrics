import CryptoKit
import Foundation
import MediaPlayer

struct Track { let title: String; let artist: String; let duration: TimeInterval; let position: TimeInterval; let isPlaying: Bool; let fetchedAt: Date }

enum NowPlaying {
    static func current() async -> Track? {
        switch Shared.defaults.string(forKey: Key.source) ?? "apple" {
        case "spotify": return try? await Spotify.currentlyPlaying()
        default: return await appleMusic()
        }
    }

    @MainActor static func appleMusic() -> Track? {
        let p = MPMusicPlayerController.systemMusicPlayer
        guard let item = p.nowPlayingItem else { return nil }
        return Track(title: item.title ?? "", artist: item.artist ?? "", duration: item.playbackDuration,
                     position: p.currentPlaybackTime, isPlaying: p.playbackState == .playing, fetchedAt: .now)
    }
}

enum Spotify {
    static let clientID = "YOUR_SPOTIFY_CLIENT_ID" // from developer.spotify.com/dashboard
    static let redirectURI = "carlyrics://spotify"  // add this exact URI in the Spotify dashboard
    private static var d: UserDefaults { Shared.defaults }

    // shortcut: tokens sit in App Group UserDefaults; move them to a shared Keychain access group before shipping.
    static var isConnected: Bool { d.string(forKey: "spRefresh") != nil }

    static func newVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64url(Data(bytes))
    }

    static func authorizeURL(verifier: String) -> URL {
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            .init(name: "client_id", value: clientID),
            .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: redirectURI),
            .init(name: "scope", value: "user-read-currently-playing"),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: base64url(Data(SHA256.hash(data: Data(verifier.utf8))))),
        ]
        return c.url!
    }

    static func finishLogin(callback: URL, verifier: String) async throws {
        guard let code = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
            .queryItems?.first(where: { $0.name == "code" })?.value
        else { throw URLError(.userAuthenticationRequired) }
        try await token(["grant_type": "authorization_code", "code": code, "redirect_uri": redirectURI,
                         "client_id": clientID, "code_verifier": verifier])
    }

    static func currentlyPlaying() async throws -> Track? {
        let access = try await accessToken()
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil } // 204 = nothing playing
        struct R: Decodable {
            struct Item: Decodable { struct A: Decodable { let name: String }; let name: String; let duration_ms: Double; let artists: [A] }
            let is_playing: Bool; let progress_ms: Double?; let item: Item?
        }
        let r = try JSONDecoder().decode(R.self, from: data)
        guard let i = r.item else { return nil }
        return Track(title: i.name, artist: i.artists.first?.name ?? "", duration: i.duration_ms / 1000,
                     position: (r.progress_ms ?? 0) / 1000, isPlaying: r.is_playing, fetchedAt: .now)
    }

    private static func accessToken() async throws -> String {
        if let a = d.string(forKey: "spAccess"), let exp = d.object(forKey: "spExpiry") as? Date, exp > .now { return a }
        guard let r = d.string(forKey: "spRefresh") else { throw URLError(.userAuthenticationRequired) }
        try await token(["grant_type": "refresh_token", "refresh_token": r, "client_id": clientID])
        guard let a = d.string(forKey: "spAccess") else { throw URLError(.userAuthenticationRequired) }
        return a
    }

    private static func token(_ form: [String: String]) async throws {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var c = URLComponents()
        c.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
        req.httpBody = c.percentEncodedQuery?.data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.userAuthenticationRequired) }
        struct T: Decodable { let access_token: String; let expires_in: Double; let refresh_token: String? }
        let t = try JSONDecoder().decode(T.self, from: data)
        d.set(t.access_token, forKey: "spAccess")
        d.set(Date.now.addingTimeInterval(t.expires_in - 60), forKey: "spExpiry")
        if let r = t.refresh_token { d.set(r, forKey: "spRefresh") }
    }

    private static func base64url(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
