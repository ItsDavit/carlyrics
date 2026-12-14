import AuthenticationServices
import MediaPlayer
import SwiftUI
import WidgetKit

@main
struct CarLyricsApp: App {
    var body: some Scene { WindowGroup { SettingsView() } }
}

struct SettingsView: View {
    @Environment(\.webAuthenticationSession) private var webAuth
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Key.source, store: Shared.defaults) private var source = "apple"
    @AppStorage(Key.fontSize, store: Shared.defaults) private var fontSize = 18.0
    @AppStorage(Key.bold, store: Shared.defaults) private var bold = true
    @AppStorage(Key.textHex, store: Shared.defaults) private var textHex = "FFFFFF"
    @AppStorage(Key.bgHex, store: Shared.defaults) private var bgHex = "000000"
    @AppStorage(Key.showNext, store: Shared.defaults) private var showNext = true
    @AppStorage(Key.align, store: Shared.defaults) private var align = "center"
    @State private var spotifyConnected = Spotify.isConnected
    @State private var status = ""
    @State private var preview = LyricEntry(date: .now, line: "Your lyrics appear here", next: "and the next line here")

    var body: some View {
        NavigationStack {
            Form {
                Section("Preview") {
                    LyricsView(entry: preview)
                        .frame(height: 150)
                        .background(Color(hex: bgHex), in: RoundedRectangle(cornerRadius: 20))
                    Button("Load what's playing now") { Task { await loadNowPlaying() } }
                    if !status.isEmpty { Text(status).font(.footnote).foregroundStyle(.secondary) }
                }

                Section("Music source") {
                    Picker("Source", selection: $source) {
                        Text("Apple Music").tag("apple")
                        Text("Spotify").tag("spotify")
                    }
                    .pickerStyle(.segmented)
                    if source == "spotify" {
                        Button(spotifyConnected ? "Reconnect Spotify" : "Connect Spotify") { Task { await connectSpotify() } }
                        if spotifyConnected {
                            Button("Disconnect Spotify", role: .destructive) {
                                Spotify.disconnect()
                                spotifyConnected = false
                                WidgetCenter.shared.reloadAllTimelines()
                            }
                        }
                    }
                }

                Section("Look") {
                    LabeledContent("Text size \(Int(fontSize))") { Slider(value: $fontSize, in: 12...40, step: 1) }
                    Toggle("Bold", isOn: $bold)
                    Toggle("Show next line", isOn: $showNext)
                    Picker("Alignment", selection: $align) {
                        Text("Left").tag("leading")
                        Text("Center").tag("center")
                        Text("Right").tag("trailing")
                    }
                    ColorPicker("Text color", selection: Binding(get: { Color(hex: textHex) }, set: { textHex = $0.hex }), supportsOpacity: false)
                    ColorPicker("Background", selection: Binding(get: { Color(hex: bgHex) }, set: { bgHex = $0.hex }), supportsOpacity: false)
                }

                Section {
                    Text("Add the Lyrics widget (small) to your Home Screen. On iOS 26 it also shows on CarPlay's widget screen.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("CarLyrics")
        }
        .task { MPMediaLibrary.requestAuthorization { _ in } } // Apple Music now-playing needs this
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { WidgetCenter.shared.reloadAllTimelines() } // push new settings to the widget
        }
    }

    private func connectSpotify() async {
        guard Spotify.hasClientID else { status = "Add your Spotify Client ID in Shared/NowPlaying.swift first"; return }
        do {
            let verifier = Spotify.random(), state = Spotify.random()
            // Ephemeral: no cookies kept in the login browser, so the Spotify session isn't left behind.
            let callback = try await webAuth.authenticate(using: Spotify.authorizeURL(verifier: verifier, state: state),
                                                          callbackURLScheme: "carlyrics", preferredBrowserSession: .ephemeral)
            try await Spotify.finishLogin(callback: callback, verifier: verifier, state: state)
            spotifyConnected = true
            status = "Spotify connected"
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            status = "Spotify login failed: \(error.localizedDescription)"
        }
    }

    private func loadNowPlaying() async {
        WidgetCenter.shared.reloadAllTimelines() // also resyncs the widget after a pause or seek
        guard let t = await NowPlaying.current() else { status = "Nothing playing"; return }
        let lines = (try? await Lyrics.fetch(title: t.title, artist: t.artist, duration: t.duration)) ?? []
        let now = Date.now
        preview = LRC.schedule(lines, songStart: t.fetchedAt.addingTimeInterval(-t.position), now: now).first
            ?? LyricEntry(date: now, line: t.title, next: t.artist)
        status = lines.isEmpty ? "\(t.title) — no synced lyrics found" : "\(t.title) — \(t.artist)"
    }
}
