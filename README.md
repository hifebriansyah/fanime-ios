# fanime for iOS

The native iPhone and iPad app of [fanime](https://github.com/hifebriansyah/fanime-web) (project `../fanime-web`; the Android app is
`../fanime-android`): browse anime, have the server download episodes, and watch them. Swift and SwiftUI, no WebView; iOS 17 and later.

## What it does

- **List, Today and Week**, like the web page, with how full the server's disk is. Search for anime.
- **An anime**: its episodes and the state of each one. Tap one to download it on the server, or to play it, also while it is still downloading. Download all missing
  episodes or only the latest, turn the order around, add it to or remove it from My List.
- **Player**: turns to landscape. Tap for the controls, double-tap a side for 5 seconds back or forward, pinch to fill the screen. Previous and next
  episode, six speeds, Skip Intro and Skip Outro, and a countdown to the next episode. Picture in picture where the device has it.
  While the episode is downloading you can jump as far as the downloaded part goes.
- **Remote control** for the web page: tap the cast icon and scan the QR code the page shows, or type its six digits (the simulator has no
  camera). A downloaded episode then plays on the web page.
- **Downloads**: what is queued and running, and the history.
- **Settings**: the server's address, and the server's own settings (AniList user, speed limit, automatic downloads). The latter count for everyone.

## Server address

It starts with `mf-asus.local:3002`. Change it in the settings. Without a port, 3002 is used. iOS asks once whether fanime may use the local network;
without that it finds nothing (Settings › Privacy & Security › Local Network).

There is no login and the connection is plain HTTP, like the web page: use it on a trusted network only.

## Build

Needs Xcode 16 or later with an iOS simulator runtime. Open `Fanime.xcodeproj` and press Run, or:

```bash
xcodebuild -project Fanime.xcodeproj -scheme Fanime -destination 'platform=iOS Simulator,name=iPhone 16' test
```

For a real iPhone, choose your team in Xcode under Signing & Capabilities. No other packages are needed. The folders are synchronized: a new file
in them is part of the app without a change to the project file.

To try it without touching the real list and videos, run a copy of the server on this computer: change `defaultPort` and the
`/home/mf/...` paths in the copy's `main.go`, start it, and give the app in the simulator that address, e.g. `127.0.0.1:3902`.

## Files

| File | What it is |
|---|---|
| `Fanime/Anime.swift` | An anime, its episodes and downloads, as the server sends them |
| `Fanime/Api.swift` | The server's API |
| `Fanime/Playback.swift` | The player's state: skip times, next episode, speeds |
| `Fanime/Remote.swift` | The connection to the web page this phone controls |
| `Fanime/Server.swift` | The server's address |
| `Fanime/Pictures.swift` | Loading and keeping covers |
| `Fanime/UI/` | The lists, an anime, downloads, settings, the player, the remote control and its scanner, colours |
| `tools/make_icons.py` | Writes `Assets.xcassets`: the icons ([Lucide](https://lucide.dev), ISC License), the logo and the app icon (needs Pillow) |
