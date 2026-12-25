> **Segue DJ · Windows preview** — Local fork of Segue v0.3.45. Read [СТАРТ.md](СТАРТ.md) for the new offline mixer and build options. The original download links below point to upstream Segue.

<p align="center">
  <a href="https://segue-app.github.io/segue/"><img src="assets/readme/en/hero.webp" width="100%" alt="Segue: one player for all your music, on desktop and phone"></a>
</p>

<p align="center">
  <a href="https://github.com/segue-app/segue/releases/latest"><img src="https://img.shields.io/github/v/release/segue-app/segue?label=release&color=ff9a76" alt="Latest release"></a>
  <a href="https://github.com/segue-app/segue/releases"><img src="https://img.shields.io/github/downloads/segue-app/segue/total?color=7b5cff" alt="Downloads"></a>
  <a href="https://github.com/segue-app/segue/actions/workflows/ci.yml"><img src="https://github.com/segue-app/segue/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/platforms-Android%20%7C%20Android%20Auto%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux-2b2b33" alt="Platforms">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/segue-app/segue?color=2b2b33" alt="License: GPL-3.0"></a>
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#all-features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="https://segue-app.github.io/segue/">Website</a> ·
  <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <a href="https://github.com/segue-app/segue/releases/latest/download/segue-android-arm64.apk"><img src="assets/readme/en/btn-android.webp" width="196" alt="Download for Android"></a>
  <a href="https://github.com/segue-app/segue/releases/latest/download/segue-windows-x64.zip"><img src="assets/readme/en/btn-windows.webp" width="196" alt="Download for Windows"></a>
  <a href="https://github.com/segue-app/segue/releases/latest/download/segue-macos.zip"><img src="assets/readme/en/btn-macos.webp" width="196" alt="Download for macOS"></a>
  <a href="https://github.com/segue-app/segue/releases/latest/download/segue-linux-x64.tar.gz"><img src="assets/readme/en/btn-linux.webp" width="196" alt="Download for Linux"></a>
</p>

<p align="center"><sub>Free · open source · no account, no ads · updates itself</sub></p>

## Highlights

<p align="center">
  <img src="assets/readme/en/wave.webp" width="49%" alt="My wave: a mix that learns from you">
  <img src="assets/readme/en/import.webp" width="49%" alt="Import from Spotify, Yandex Music, Apple Music and Deezer">
</p>

<p align="center">
  <img src="assets/readme/en/lyrics.webp" width="49%" alt="Word-by-word karaoke lyrics with translation">
  <img src="assets/readme/en/devices.webp" width="49%" alt="Laptop and phone as one player, end-to-end encrypted">
</p>

<p align="center">
  <img src="assets/readme/en/sound.webp" width="49%" alt="Tempo-matched crossfades and an equalizer">
  <img src="assets/readme/en/auto.webp" width="49%" alt="Android Auto: wave, likes and playlists in the car">
</p>

<p align="center">
  <img src="assets/readme/en/dj.webp" width="49%" alt="DJ screen: two decks mixed on the beat">
  <img src="assets/readme/en/lights.webp" width="49%" alt="LED strips and keyboard RGB flashing on the beat">
</p>

<p align="center">
  <img src="assets/readme/en/listen.webp" width="49%" alt="What's playing? Recognise a song from the room or from another app">
  <img src="assets/readme/en/story.webp" width="49%" alt="Story cards with the cover and a code that opens the song">
</p>

## Why Segue

- **Everything in one place.** One search across YouTube, SoundCloud and
  Audius, and your playlists and likes from Spotify, Yandex Music, Apple
  Music and Deezer. Paste a link to a song from any of them and it plays.
  A song YouTube won't play here comes from SoundCloud or Audius instead.
- **What's playing?** Segue names a song from the room through the
  microphone, or one playing in another app on your computer or phone.
- **Yours, not a service's.** No account, no subscription, no Segue server.
  Your library is a file on your device.
- **All your devices as one player.** Start on the laptop, continue on the
  phone at the same second, or use the phone as a remote.
- **A DJ in the app.** Songs are mixed on the beat, like a real set, and
  Auto DJ plays a whole playlist that way. LED strips and keyboard RGB can
  flash along.
- **In the car too.** Android Auto puts My wave, your likes and playlists
  on the car screen, with voice search.
- **In your language.** English and Russian, switched in Settings.
- **Light.** About 0.3% CPU when paused and no drawing at all while its window is
  hidden (measured on an Apple Silicon MacBook). On a phone with no other
  devices paired, sync sleeps and keeps no connection open.

## Download

Get the latest build from **[Releases](https://github.com/segue-app/segue/releases/latest)**.
After the first install, Segue updates itself: **Settings → Update**.

| Platform | File | Notes |
| --- | --- | --- |
| **Android** | `segue-android-arm64.apk` | Most phones. Older ones: `-armv7`; emulators: `-x86_64`. Works with [Android Auto](#all-features). "App not installed"? Versions before 0.3.4 used another signing key: save a backup, remove the old Segue and install again |
| **Windows** | `segue-windows-x64.zip` | Unzip anywhere and run `segue.exe` |
| **macOS** | `segue-macos.zip` | Unzip and move to Applications. The app isn't notarized: the first time, right-click → **Open**. Recognizing the Mac's own sound needs macOS 13+ and the "Screen & System Audio Recording" permission. Every release is signed with the same certificate, so permissions you give stay after updates (since 0.3.37; macOS asks once more when coming from an older version) |
| **Linux** | `segue-linux-x64.tar.gz` | Needs libmpv: `sudo apt install libmpv2` |

iOS has no prebuilt app (it needs Apple signing); you can
[build it from source](#build-from-source).

## A closer look

<p align="center">
  <img src="docs/screenshots/en/lyrics.jpg" width="100%" alt="Synced lyrics next to the cover on a desktop">
</p>

<p align="center">
  <img src="docs/screenshots/en/phone-home.jpg" width="24%" alt="Home on a phone">
  <img src="docs/screenshots/en/phone-player.jpg" width="24%" alt="Now playing on a phone">
  <img src="docs/screenshots/en/phone-cover.jpg" width="24%" alt="The full-screen cover look of the player">
  <img src="docs/screenshots/en/phone-lyrics.jpg" width="24%" alt="Synced lyrics on a phone">
</p>

## All features

<details open>
<summary><b>Listen</b></summary>

- **One search** across YouTube, SoundCloud and Audius, with source
  filters. An empty search shows what you searched and opened before
- **What's playing?**: the microphone button in search names the song
  around you, the way Shazam does, and keeps a list of what it found. It
  can also listen to what plays on the device itself (a browser, a video,
  another player), without the microphone: on macOS 13+, Windows and
  Android 10+ (Android asks each time; apps that forbid recording, such as
  some streaming apps, stay silent). When it hears nothing it says so, and
  on a Mac without the permission it opens the right Settings page and
  restarts itself in one tap
- Artist and album pages, charts by genre, similar artists, and
  **collections** for a workout, an evening, the road, studying, sleep…
- **Your library**: liked songs, playlists, **albums** (♥ on an album
  page), downloads, your own files and a **listening history** by day,
  with search inside every list
- **My wave**: an endless mix that learns from you, made of YouTube's
  mixes of the songs you like and play, so it knows small artists too.
  It reacts at once: skip a song and that artist leaves the queue, skip
  two in a row and the rest is picked anew, like a song or play it
  through and more like it comes next. It doesn't repeat itself, now and
  then brings back your own songs, and 👎 removes a song for good. Tune
  it by activity, mood, character and language
- **Home that changes every day**: **Continue** from the very second you
  stopped, **new releases** of your artists, **your artists** one tap
  away, **Discoveries of the week** (artists new to you, close to yours)
- **Radios** by genre and mood, a **radio from any song**, and **smart
  playlists** that fill themselves: On repeat, Not heard in a while, This
  month's likes, Discoveries of the week
- **Links**: paste a link to a song from Spotify, Yandex Music, Apple
  Music, Deezer, YouTube or SoundCloud and it plays at once
- **Import** playlists and albums by link from the same services, or your whole library (a Yandex Music profile, Spotify via
  Exportify or your data export). Imported songs are matched to the right
  version automatically, and you can pick another one by hand
- **Offline**: download what you want, and the songs you played recently are
  kept on the device by themselves (they start at once and play without
  internet)
- **No waiting between songs**: once a song has played for 20 seconds, the
  next one in the queue is downloaded whole, so it starts at once (flicking
  through songs downloads nothing)
- Your own music folders
- **Share a song** as a short link: it opens in Segue, or on a web page
  with the cover and a YouTube player for anyone without the app. Or as a
  **story card**: the cover, a line of the lyrics you pick and a QR code,
  ready for Instagram or Telegram stories
- **When a service is blocked** on your network: a song YouTube won't play
  comes from SoundCloud or Audius, search falls back to public YouTube mirrors, and
  **Settings → About → Connection check** shows what your network reaches
  and sends a problem report in one tap

</details>

<details>
<summary><b>Sound</b></summary>

- **Gapless playback**: live albums and mixes flow without a pause
- **DJ-style mixing**: overlapping crossfades, the next song brought to the
  current tempo when the two are close, spoken intros and end skits of
  music videos skipped. The old song is handed between players to a
  fraction of a millisecond, so there's no stutter or click
- **Beat-matched mixes**: Segue finds each song's beats itself and brings
  the next one in on the first beat of a bar, kept in step through the fade
- **DJ screen**: two turning decks with tempo and beat lights, a crossfader
  and "Mix now"
- **Auto DJ**: orders the playlist by tempo and energy and downloads the
  next songs ahead, so a set keeps going without internet
- **Lights in time**: LED strips (WLED), Govee lamps and PC/keyboard RGB
  (OpenRGB) flash on the beat
- **High quality**: YouTube in Opus (~130–160 kbps, the best it serves)
  instead of AAC 128, about the same data; downloads are always Opus
- **Even loudness**: quiet and loud tracks play at the same level, from
  any source (YouTube says how loud a song is; SoundCloud, Audius and your
  files are measured once by BS.1770 and remembered)
- 10-band equalizer with presets, speed and pitch
- Trim any track to the part you want
- Sleep timer that fades out

</details>

<details>
<summary><b>Lyrics</b></summary>

- **Word-by-word** highlighting, karaoke style, when timing is available;
  line-by-line otherwise
- Line-by-line translation
- A 3D side-by-side layout on wide screens; animation, size and glow are
  adjustable
- Two player looks: Segue's own, or the cover over the whole screen with
  the lyrics inside it

</details>

<details>
<summary><b>Your devices</b></summary>

- **Pair** with an 8-character code or a QR, on any network (Wi-Fi or
  mobile data)
- **Sync**: likes, playlists with their order, and history
- **Connect**: see what plays where, move the music with one tap and it
  continues at the same moment; the player on one device is the remote for
  another
- **Listen together**: share a code and friends hear the same song at the
  same second on their own devices, and add to the shared queue
- **Shared playlists**: invite friends to a playlist and everyone's edits
  appear for all. Invites are ordinary links that work in any messenger
- **Settings follow you** to your other devices; switch that off on any
  device that should keep its own
- **Backup**: save your whole library (likes, playlists, history,
  settings and what My wave learnt) to a file and restore it on any device

</details>

<details>
<summary><b>Desktop and home screen</b></summary>

- MacBook **living notch**: now playing around the camera; hover for
  controls, scroll for volume, swipe to skip
- Made for a mouse too: rows of albums and artists scroll with ‹ › arrows
  or by dragging, the volume pops up on hover
- Desktop now-playing card on macOS, the media overlay and media keys on
  Windows, home-screen widget on Android
- Keyboard shortcuts:

  | Key | Action |
  | --- | --- |
  | `Space` | Play / pause |
  | `←` `→` | Seek 5 seconds |
  | `⌘/Ctrl` + `←` `→` | Previous / next track |
  | `⌘/Ctrl` + `↑` `↓` | Volume |
  | `M` | Mute |
  | `L` | Like |
  | `⌘/Ctrl` + `F` | Search |

</details>

<details>
<summary><b>In the car (Android Auto)</b></summary>

- My wave, liked songs, playlists and recent plays on the car screen
- A song you pick plays with the rest of its list
- Search and voice: "play … on Segue" looks in your library first, then
  on YouTube; "play Segue" starts My wave. The same works with Google
  Assistant on the phone, even when Segue is closed

Android Auto shows apps from Google Play only, so allow Segue once: in
Android Auto's settings on the phone, tap **Version** 10 times, then
**⋮ → Developer settings → Unknown sources**.

</details>

<details>
<summary><b>Integrations</b></summary>

- Last.fm scrobbling (with your own API key)
- Discord "Listening to" status (Windows, Linux)
- In-app updates from GitHub releases

</details>

## Privacy

- **No account and no Segue server.** The app talks to the music services
  directly from your device.
- **No analytics, no ads, no tracking.**
- **Song recognition sends no recording.** Segue turns a few seconds of
  sound into a fingerprint on the device and sends only that to Shazam's
  service; the microphone is on only while the recognition screen
  listens.
- **Sync is end-to-end encrypted.** Across networks it goes through public
  MQTT brokers, which only see random topic names and AES-256-GCM
  ciphertext; the key exists only on your devices. On the same Wi-Fi the
  devices talk to each other directly.

## How it works

<p align="center">
  <img src="assets/readme/en/arch.webp" width="100%" alt="Diagram: music sources, the Segue app (player, matching, library) and sync with your other devices">
</p>

| Part | How |
| --- | --- |
| **Playback** | [media_kit](https://github.com/media-kit/media-kit) (libmpv) on every platform, so the equalizer and effects are the same FFmpeg filters everywhere. A loopback proxy keeps HLS streams on one connection and preloads the next track; the next song is queued inside mpv for gapless playback. Opus files are read in ranges and written to disk as they play, so the offline cache takes them without a second download |
| **Sources** | YouTube through its player API, SoundCloud through its public web API, Audius through its open API. My wave and song radios are built from YouTube's mixes. The catalogue, charts, collections, new releases, genre and mood radios and album covers come from Deezer's public API; those songs are matched on YouTube when they play. If YouTube doesn't answer, search goes through public Invidious/Piped mirrors and the song plays from SoundCloud or Audius when the same recording is there |
| **Matching** | An imported song is found by title, artist and length, preferring the artist's own channel and rejecting covers, live versions and remixes. The chosen version travels with the song when playback moves to another device |
| **Recognition** | Shazam's audio fingerprint, computed on the device (a Dart port of [SongRec](https://github.com/marin-m/SongRec)'s algorithm: FFT peaks in four frequency bands), sent to Shazam's public endpoint. Sound comes from the built-in microphone, or from the device's own output: ScreenCaptureKit on macOS 13+, WASAPI loopback on Windows, AudioPlaybackCapture on Android 10+ |
| **Lyrics** | Word timing from NetEase Cloud Music when it has the song, line timing from [LRCLIB](https://lrclib.net) otherwise; both are checked against title, artist and length |
| **Library** | SQLite on the device. Sync merges per item; the newest change wins |
| **Sync** | Bonjour/mDNS on the local network; across networks, two public MQTT brokers at once (HiveMQ and EMQX), so either can be down. Nothing connects until a second device is paired; edits go out within seconds, plays every few minutes, encoded off the UI thread. Invite codes are stretched with PBKDF2 and expire after 10 minutes |
| **Beats** | Segue analyses songs itself: a short stretch is decoded by a silent second libmpv, then spectral flux, autocorrelation for the tempo and a comb search for the bar give a beat grid (in a background isolate, kept between sessions). A mix starts the next song on a bar at the old song's tempo and nudges its speed by up to 2.5% to keep the beats within a few milliseconds. For the crossfade the old song moves to a second player, which first catches up with the first one in silence (matched on mpv's `audio-pts`, to under a millisecond) |
| **Lights** | The beat grid is known ahead, so the lights are sent a little early and land with the beat: WLED over its UDP realtime protocol, Govee over LAN, OpenRGB over its SDK. 30 small packets a second, only while music plays |
| **Performance** | Decorative motion runs on one shared 30 fps beat and stops when paused or out of sight; the full player hides the screens behind it; big blurs are drawn once per song on a small copy; covers are cached on disk and fetched at the size shown; each library list refreshes only on its own kind of change |

### Code layout

A modular monolith: one app, split into modules with fixed boundaries.
There's no server, so no microservices; each part can still be changed and
tested on its own.

```
packages/                 the lowest layers, separate packages: they can't import the app
  segue_core/             the Track model and translations
  segue_sources/          YouTube, SoundCloud, Audius, matching imported songs, stand-ins
  segue_beats/            beat grids and loudness, analysed on the device
lib/
  main.dart               starts the app, nothing else
  app/                    the composition root: every service is made and wired here
    bootstrap.dart        step by step: sources, storage, matching, listening, network, DJ
    background_jobs.dart  work after launch (sync, covers, discoveries), each failing on its own
  core/                   one folder per module
    library/              SQLite store, split by area: likes, playlists, history, files
    player/               the audio engine, split by concern: queue, loading, gapless, mix,
                          DJ deck, volume, handoff, remote; plus sleep timer, gain, remote clock
    catalog/ sync/ lyrics/ recognize/ dj/ lights/ downloads/ integrations/ …
  ui/                     screens (each split into parts), widgets, theme
test/                     unit tests, including the architecture test
integration_test/         real playback (muted) and screenshot runs on a desktop
```

Rules the tests hold:

- **Modules depend downwards only.** `test/architecture_test.dart` lists what
  each module may import; a new arrow or a cycle fails the build.
- **Services are plain classes.** Riverpod lives only in each module's facade
  (`core/<module>/<module>.dart`) and a few UI-state notifiers; services are
  created once in `bootstrap()` and reach each other only through it.
- **Small keyed stores are typed.** Every namespace and its size limit is one
  entry of the `Kv` enum, not a string at the call site.

## Build from source

Requirements: [Flutter](https://flutter.dev) 3.47 or newer.

```sh
git clone https://github.com/segue-app/segue.git
cd segue
flutter pub get
flutter run                  # on a connected device or this computer
```

Release builds:

```sh
flutter build apk --release --split-per-abi   # Android
flutter build windows --release               # Windows
flutter build linux --release                 # Linux (apt install libmpv-dev)
flutter build macos --release                 # macOS (needs CocoaPods)
flutter build ios --release                   # iOS (needs signing)
```

<details>
<summary>Optional build settings</summary>

**Discord status** needs an application id from
[discord.com/developers](https://discord.com/developers/applications):

```sh
flutter build windows --release --dart-define=DISCORD_CLIENT_ID=<your id>
```

**macOS signing.** `flutter build macos` signs ad hoc, and macOS then treats
every build as a new app (the microphone and system audio permissions are
asked again). To keep them, sign with one certificate of your own:

```sh
macos/sign.sh build/macos/Build/Products/Release/Segue.app [keychain]
```

The release workflow does this with the `MACOS_CERT_P12` and
`MACOS_CERT_PASSWORD` secrets.

**Android signing.** Without a key the APK is signed with debug keys. For
your own permanent key, create `android/key.properties`:

```properties
storeFile=/path/to/your.jks
storePassword=...
keyAlias=...
keyPassword=...
```

</details>

## Tests

```sh
flutter test --exclude-tags live            # fast, offline
flutter test --tags live                    # talks to the real services
flutter test integration_test/playback_test.dart -d macos   # real playback, muted
```

`integration_test/` also covers the DJ screen, lights, beat analysis and a
handoff from a "phone" to the Mac's real player (`connect_test.dart`).

## Support Segue

Segue is free, with no ads and no subscriptions. If you like it, you can
support its author: **[Support Segue](https://segue-app.github.io/segue/donate/)**
(bank QR for Kyrgyzstan, or [Boosty](https://boosty.to/akjol_kan/donate) from
anywhere). A ⭐ on GitHub helps too: it lets others find the app.

## Contributing

Issues and pull requests are welcome. Before opening a pull request, please
run `flutter analyze` and `flutter test --exclude-tags live`; both must be
clean. The architecture test is part of that: if a new import breaks a module
boundary, change the code or, if the arrow is right, add it to
`test/architecture_test.dart` on purpose. For a bug, say which platform and version you're on and what you did
right before it happened.

## Disclaimer

Segue is a client for content that is publicly available on the services it
connects to. It does not host, store or redistribute any media. Respect the
terms of those services and the rights of artists in your country.

## License

[GPL-3.0](LICENSE)

<br>

<p align="center">
  <img src="assets/brand/segue_mark.svg" width="40" alt=""><br>
  <sub>Made with Flutter · <a href="https://segue-app.github.io/segue/">segue-app.github.io/segue</a></sub>
</p>
