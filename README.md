# CarLyrics

An iPhone app with a lyrics widget. On iOS 26 and later, small widgets also appear on CarPlay's widget screen.

- **Sources:** Apple Music and Spotify. SoundCloud isn't supported (see below).
- **Lyrics:** synced lyrics from [LRCLIB](https://lrclib.net).
- **Settings:** text size, bold, text and background color, alignment, and whether to show the next line, with a live preview.

## Build (needs a Mac)

1. Install Xcode 26 and XcodeGen (`brew install xcodegen`), then run `xcodegen` in this folder.
2. Open `CarLyrics.xcodeproj`. Set your team, and change `com.example` / `group.com.example.carlyrics` to IDs you own. The App Group appears in `project.yml` and `Shared/Settings.swift`.
3. Spotify: create an app at developer.spotify.com, add the redirect URI `carlyrics://spotify`, and paste the client ID into `Shared/NowPlaying.swift`.
4. Run on an iPhone. Add the small **Lyrics** widget. In CarPlay, swipe to the widgets screen.
5. Tests: `Cmd+U` (LRC parsing and line scheduling).

## How it works

When the widget reloads, it asks what's playing (Apple Music through MediaPlayer, Spotify through the Web API), fetches the synced lyrics, and schedules every line of the song as a timeline entry. WidgetKit then switches lines on time by itself and reloads once at the end of the song.

## Limits

- **SoundCloud:** iOS doesn't let one app read what another app is playing, and SoundCloud's API doesn't report it either. The only workaround is to play SoundCloud *inside* this app, which needs SoundCloud API approval.
- **Pause and seek:** the widget can't detect them, so lyrics drift until the next song or until you open the app and tap "Load what's playing now".
- **Refresh budget:** iOS allows a widget only a few dozen reloads a day, roughly one per song here. After hours of driving, the widget may lag a song behind.
- **Spotify:** an app in development mode works only for the few accounts you add in the dashboard. Public release needs Spotify's extended quota approval.
- **App Store:** lyrics need a commercial license (for example Musixmatch) for a public app. Apple may also reject reading text on CarPlay as driver distraction. Personal sideloaded builds avoid both problems.
- **Unverified:** written on Windows and never compiled. Expect small Xcode fixes. Also check that `MPMusicPlayerController` returns the current song inside the widget extension. If it doesn't, have the app save the track to the App Group instead.
