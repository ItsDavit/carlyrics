# CarLyrics

An iPhone app with a lyrics widget. On iOS 26 and later, small widgets also appear on CarPlay's widget screen.

- **Sources:** Apple Music and Spotify. SoundCloud isn't supported (see below).
- **Lyrics:** synced lyrics from [LRCLIB](https://lrclib.net).
- **Settings:** text size, bold, text and background color, alignment, and whether to show the next line, with a live preview.

## Build (needs a Mac)

1. Install Xcode 26 and XcodeGen (`brew install xcodegen`), then run `xcodegen` in this folder.
2. Open `CarLyrics.xcodeproj`. Set your team, and change `com.example` / `group.com.example.carlyrics` to IDs you own. The App Group appears in `project.yml` and `Shared/Settings.swift`.
3. Spotify: create an app at developer.spotify.com (needs Premium), add the redirect URI `carlyrics://spotify`, tick Web API, and paste its Client ID into the CarLyrics app.
4. Run on an iPhone. Add the small **Lyrics** widget. In CarPlay, swipe to the widgets screen.
5. Tests: `Cmd+U` (LRC parsing and line scheduling).

## How it works

When the widget reloads, it asks what's playing (Apple Music through MediaPlayer, Spotify through the Web API), fetches the synced lyrics, and schedules every line of the song as a timeline entry. WidgetKit then switches lines on time by itself and reloads once at the end of the song.

## Security

- Spotify sign-in uses PKCE with a random `state` check, in a private browser sheet that keeps no cookies. It asks only for read access to the current song.
- Tokens are stored in the iOS Keychain (this device only, never backed up), shared with the widget through the App Group. "Disconnect Spotify" deletes them, and revoked tokens are cleared automatically.
- The app registers no URL scheme, so other apps and websites can't send it links.
- The cloud build runs with read-only repository access.

## Limits

- **SoundCloud:** iOS doesn't let one app read what another app is playing, and SoundCloud's API doesn't report it either. The only workaround is to play SoundCloud *inside* this app, which needs SoundCloud API approval.
- **Pause and seek:** the widget can't detect them, so lyrics drift until the next song or until you open the app and tap "Load what's playing now".
- **Refresh budget:** iOS allows a widget only a few dozen reloads a day, roughly one per song here. After hours of driving, the widget may lag a song behind.
- **Spotify:** a development-mode app works for its owner plus up to 5 users added in the dashboard, and the owner needs Premium. Public release needs Spotify's extended quota approval.
- **Sideloading:** if the tool renames the App Group, the app finds the new name by itself. If the tool removes it, the app says so, and the widget can't see your settings or Spotify sign-in.
- **App Store:** lyrics need a commercial license (for example Musixmatch) for a public app. Apple may also reject reading text on CarPlay as driver distraction. Personal sideloaded builds avoid both problems.
- **Unverified:** builds with Xcode 26.3 and passes its tests on an iOS 26 simulator, but hasn't run on a real iPhone or in CarPlay. Check that `MPMusicPlayerController` returns the current song inside the widget extension. If it doesn't, have the app save the track to the App Group instead.

## License

The code is under the [MIT License](LICENSE). It doesn't cover the lyrics, which belong to their owners.
