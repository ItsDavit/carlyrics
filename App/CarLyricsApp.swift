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
    @AppStorage(Key.spotifyClientID, store: Shared.defaults) private var clientID = ""
    @AppStorage(Key.live, store: Shared.defaults) private var live = true
    @State private var spotifyConnected = Spotify.isConnected
    @State private var spotifyStatus = ""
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
                    if source == "spotify" { spotifyRows }
                }

                Section {
                    Toggle("Update lyrics automatically", isOn: $live)
                } footer: {
                    Text("Keeps CarLyrics running in the background. Open it once after restarting your phone, and don't swipe it away.")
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
                    Text("For CarPlay: on your iPhone, open Settings > General > CarPlay > your car > Widgets > Add Widgets, then pick Lyrics. In the car it's on the widgets screen, not with the app icons.")
                        .font(.footnote).foregroundStyle(.secondary)
                    if Shared.appGroup == nil {
                        Text("The tool that installed this app turned off App Groups, so the widget can't see these settings. Reinstall with App Groups allowed.")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("CarLyrics")
        }
        .task { MPMediaLibrary.requestAuthorization { _ in } } // Apple Music now-playing needs this
        .onChange(of: live) { LiveSync.shared.set(live) }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { LiveSync.shared.set(live) }
            if phase == .active { spotifyConnected = Spotify.isConnected } // the widget may have dropped a revoked login
            else { WidgetCenter.shared.reloadAllTimelines() } // push new settings to the widget
        }
    }

    @ViewBuilder private var spotifyRows: some View {
        if spotifyConnected {
            Label("Spotify connected", systemImage: "checkmark.circle.fill")
            Button("Disconnect Spotify", role: .destructive) {
                Spotify.disconnect()
                spotifyConnected = false
                spotifyStatus = ""
                WidgetCenter.shared.reloadAllTimelines()
            }
        } else {
            Text("One-time setup: create an app on Spotify's developer page (needs Premium), paste in the redirect address, tick Web API, then paste its Client ID here.")
                .font(.footnote).foregroundStyle(.secondary)
            Link("1. Open Spotify developer page", destination: URL(string: "https://developer.spotify.com/dashboard")!)
            Button("2. Copy redirect address") {
                UIPasteboard.general.string = Spotify.redirectURI
                spotifyStatus = "Copied \(Spotify.redirectURI)"
            }
            TextField("3. Paste Client ID", text: $clientID)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("4. Connect Spotify") { Task { await connectSpotify() } }
                .disabled(!Spotify.isClientID(clientID))
            if !clientID.isEmpty && !Spotify.isClientID(clientID) {
                Text("A Client ID is 32 letters and numbers.").font(.footnote).foregroundStyle(.red)
            }
        }
        if !spotifyStatus.isEmpty { Text(spotifyStatus).font(.footnote).foregroundStyle(.secondary) }
    }

    private func connectSpotify() async {
        spotifyStatus = ""
        do {
            let verifier = Spotify.random(), state = Spotify.random()
            // Ephemeral: no cookies kept in the login browser, so the Spotify session isn't left behind.
            let callback = try await webAuth.authenticate(using: Spotify.authorizeURL(verifier: verifier, state: state),
                                                          callbackURLScheme: "carlyrics", preferredBrowserSession: .ephemeral)
            try await Spotify.finishLogin(callback: callback, verifier: verifier, state: state)
            spotifyConnected = true
            _ = try await Spotify.currentlyPlaying() // proves the account is really allowed in, not just signed in
            await loadNowPlaying()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Closing the login page isn't an error.
        } catch {
            spotifyStatus = error.localizedDescription
        }
    }

    private func loadNowPlaying() async {
        WidgetCenter.shared.reloadAllTimelines() // also resyncs the widget after a pause or seek
        guard let t = try? await NowPlaying.current() else { status = "Nothing playing"; return }
        let lines = (try? await Lyrics.fetch(title: t.title, artist: t.artist, duration: t.duration)) ?? []
        let now = Date.now
        preview = LRC.schedule(lines, songStart: t.songStart, now: now).first
            ?? LyricEntry(date: now, line: t.title, next: t.artist)
        status = lines.isEmpty ? "\(t.title) — no synced lyrics found" : "\(t.title) — \(t.artist)"
    }
}
