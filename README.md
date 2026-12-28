# CarLyrics

An iPhone app with a lyrics widget. On iOS 26 and later, small widgets also appear on CarPlay's widget screen.

- **Sources:** Apple Music and Spotify. SoundCloud isn't supported (see below).
- **Lyrics:** synced lyrics from [LRCLIB](https://lrclib.net).
- **Settings:** text size, bold, text and background color, alignment, and whether to show the next line, with a live preview.

## Build (needs a Mac)

1. Install Xcode 26 and XcodeGen (`brew install xcodegen`), then run `xcodegen` in this folder.
2. Open `CarLyrics.xcodeproj`. Set your team, and change `com.example` / `group.com.example.carlyrics` to IDs you own. The App Group appears in `project.yml` and `Shared/Settings.swift`.
3. Spotify: create an app at developer.spotify.com (needs Premium), add the redirect URI `carlyrics://spotify`, tick Web API, and paste its Client ID into the CarLyrics app.
4. Run on an iPhone. For CarPlay, open **Settings > General > CarPlay > your car > Widgets > Add Widgets** on the iPhone and pick **Lyrics**. It shows on the widgets screen, left of the CarPlay Dashboard, not as an app icon.
5. Tests: `Cmd+U` (LRC parsing and line scheduling).

## How it works

The app keeps running in the background by playing silent audio. It checks what's playing (Apple Music through MediaPlayer, Spotify through the Web API), fetches the synced lyrics, and reloads the widget when the song changes, pauses or jumps. The widget schedules every line of the song as a timeline entry, so WidgetKit switches lines on time by itself. If the app isn't running, the widget looks up the song on its own when it reloads.

## Security

- Spotify sign-in uses PKCE with a random `state` check, in a private browser sheet that keeps no cookies. It asks only for read access to the current song.
- Tokens are stored in the iOS Keychain (this device only, never backed up), shared with the widget through the App Group. "Disconnect Spotify" deletes them, and revoked tokens are cleared automatically.
- The app registers no URL scheme, so other apps and websites can't send it links.
- The cloud build runs with read-only repository access.

## Limits

- **SoundCloud:** iOS doesn't let one app read what another app is playing, and SoundCloud's API doesn't report it either. The only workaround is to play SoundCloud *inside* this app, which needs SoundCloud API approval.
- **Keep the app running:** automatic updates stop if you swipe the app away or restart the phone, until you open it again. The silent audio uses some battery. You can turn this off with "Update lyrics automatically".
- **Refresh budget:** iOS doesn't count reloads while the app has an active audio session. With automatic updates off, the widget only gets a few dozen reloads a day.
- **Spotify:** a development-mode app works for its owner plus up to 5 users added in the dashboard, and the owner needs Premium. Public release needs Spotify's extended quota approval.
- **Sideloading:** if the tool renames the App Group, the app finds the new name by itself. If the tool removes it, the app says so, and the widget can't see your settings or Spotify sign-in.
- **App Store:** lyrics need a commercial license (for example Musixmatch) for a public app. Apple may also reject reading text on CarPlay as driver distraction. Personal sideloaded builds avoid both problems.
- **Unverified:** builds with Xcode 26.3 and is tested on an iOS 26 simulator. Automatic updates haven't been confirmed on a real iPhone or in CarPlay, and neither has whether the silent audio interrupts the car's own radio.

## License

The code is under the [MIT License](LICENSE). It doesn't cover the lyrics, which belong to their owners.
