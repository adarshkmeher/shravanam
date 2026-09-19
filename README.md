# Shravanam

A personal Śrīla Prabhupāda hearing companion for Android.

It indexes the English lecture library published by
[ISKCON Desire Tree](https://audio.iskcondesiretree.com) and builds a real
listening app around it: discover → listen → continue → remember.

**6,160 lectures** (1966–1977) are indexed and playable.

---

## Install

The signed release APK is at:

```
build/app/outputs/flutter-apk/app-release.apk
```

Copy it to an Android phone (Android 7.0 / API 24 or newer) and open it. You
will need to allow installation from unknown sources. No account, no sign-in,
no ads, no analytics.

## Build from source

```bash
flutter pub get
flutter analyze          # expect: No issues found
flutter test             # expect: All tests passed (63 tests)
flutter build apk --release
```

Built and verified with:

| Component | Version |
|---|---|
| Flutter | 3.47.3 (stable) |
| Dart | 3.13.3 |
| Android Gradle Plugin | 9.1.0 |
| Gradle | 9.3.1 |
| compileSdk / targetSdk | 36 |
| minSdk | 24 |
| JDK | 21 |

### Signing

`android/key.properties` points at the Play **upload key**, kept outside the
project at `~/.android-keystores/shravanam-upload.jks`. Both files are
git-ignored. Back up the keystore and its password; with Play App Signing a
lost upload key can be reset, but it takes days. If `key.properties` is absent,
the build falls back to debug signing, which Play rejects.

For Google Play, build a bundle rather than an APK:

```bash
flutter build appbundle --release   # build/app/outputs/bundle/release/app-release.aab
```

Bump `version:` in `pubspec.yaml` (and `kAppVersion` in
`lib/core/app_info.dart`) for every upload; Play refuses a repeated build
number.

### Brand assets

The launcher icon (adaptive + themed + legacy PNGs), notification icon,
splash screen, in-app logo and the Play Store icon and feature graphic are all
generated from one geometry definition:

```bash
python3 tool/brand/generate_brand_assets.py   # needs Pillow
```

Store listing text, the privacy policy and questionnaire answers are in
`play_store/`.

### Build traps worth knowing

Three things cost real time on a clean machine:

- **`path_provider_android` 2.3.x pulls in `jni`**, which makes Gradle download
  a 2.1 GB NDK even though this app contains no native code. It is pinned to
  `>=2.2.0 <2.3.0` in `pubspec.yaml` for exactly this reason.
- **`flutter_local_notifications` 22.x needs core library desugaring**, already
  enabled in `android/app/build.gradle.kts`.
- **Gradle daemons cache the JDK toolchain they first saw.** If you install a
  JDK after a failed build, run `./gradlew --stop` or the next build still
  reports `does not provide the required capabilities: [JAVA_COMPILER]`.

The Gradle template also requests 8 GB of heap; `android/gradle.properties`
lowers this so the build completes on a small machine.

---

## What it does

**Home** answers one question: what should I hear now?
Continue Listening with exact remaining time, today's goal ring, and a few
transparent suggestions — a lecture spoken on today's calendar date, more of
whatever you last heard, something short.

**Player** — play/pause, scrub, configurable skip back/forward, speed
0.75×–2×, queue, next/previous, sleep timer (fixed duration or end of
lecture), timestamped bookmarks with notes, background playback, lock-screen
and notification controls, headset and Bluetooth buttons.

**Tracking** — per lecture: position, completion, number of sessions, total
time heard, last played. Overall: today, this week, this month, all time,
lectures completed, current and longest run of days, most-heard categories,
and a 14-day bar chart.

Listening time is measured from actual playback ticks and capped per tick, so
seeking forward never inflates your statistics.

**Daily hearing goal** — optional (15/30/45/60/90 minutes, or none). On
reaching it: "Today's hearing complete." Streaks are optional, can be switched
off entirely, and a missed day simply starts a new run. There is no guilt
messaging and no gamification.

**Browse** — Topic-wise (16 topics; Bhagavad-gītā split by chapter,
Śrīmad-Bhāgavatam by canto) and Month-wise (calendar day, across all years).

**Search** — local and instant across title, place, date, scripture reference
and topic. Diacritics are normalised, so `srimad bhagavatam` matches
*Śrīmad-Bhāgavatam*; `SB 1.2.6`, `Bombay 1974` and `Morning Walk` all work.

**Library** — Continue listening, Favourites, Downloads, History, Completed,
Playlists and Bookmarks in one place.

**Downloads** — one at a time, resumable via HTTP Range, pausable,
cancellable, Wi-Fi-only by default, with storage accounting. Nothing is ever
downloaded automatically or in bulk.

**Offline** — the lecture index ships inside the APK, so the app opens and
browses with no connection. Downloaded lectures play offline.

---

## Attribution

All audio is streamed directly from **audio.iskcondesiretree.com**, which
publishes these lectures of His Divine Grace A. C. Bhaktivedanta Swami
Prabhupāda as a free service. No audio is bundled in this APK. The app stores
only a metadata index: paths, file sizes, and what can be read from filenames.

The lectures are the property of their respective rights holders, including
the Bhaktivedanta Book Trust. This app is a personal listening companion and is
not affiliated with, endorsed by, or operated by ISKCON Desire Tree or ISKCON.
The in-app About section carries this attribution and links to the source site
and its donation page.

The index refresh is deliberately polite: one page at a time, ~250 ms apart,
around 425 small HTML pages, and only when the user asks for it.

---

## Known limitations

Read this before judging what works.

1. **Not verified on a physical device.** It was built in a Linux container
   with no emulator, no KVM and no phone. Static analysis, 63 unit tests, APK
   signing and live stream-URL checks all pass; end-to-end playback,
   lock-screen controls and resume-after-kill have not been exercised on real
   hardware. Test those first.
2. **No durations until first play.** The source exposes file size but not
   duration, so rows show an estimate derived from size (~4 KB/s) until a
   lecture has been played once, after which the real duration is stored.
3. **Metadata is only as good as the filenames.** Two naming conventions are
   parsed, with city codes (`BOM`, `MAY`, `LA`) expanded. Unusual names fall
   back to a readable title without inventing a place or date. Nothing is
   guessed.
4. **The source misfiles some lectures.** The April folder, for instance,
   contains August recordings. The app shows the site's structure as it is
   rather than silently "correcting" it.
5. **The bundled index is a snapshot** (12 September 2026). Settings →
   *Update lecture index* re-crawls the source; this takes a few minutes.
6. **One download at a time**, by design.
7. **Reminders are best-effort.** Exact alarms are not requested, so Doze may
   delay a reminder by a few minutes.
8. **arm64, arm32 and x86_64** are all included, so release builds also run
   on emulators.

## Layout

```
lib/
  core/format.dart            durations, dates, sizes
  data/
    lecture_meta.dart         filename → metadata parser
    models.dart               Lecture, Progress, Stats, downloads, playlists
    database.dart             SQLite schema and queries
    source_client.dart        HTTP + tolerant HTML parser for the source site
    catalog.dart              index: load, refresh, search, suggestions
    download_manager.dart     resumable offline downloads
    settings.dart             preferences
    app_controller.dart       playback ↔ tracking ↔ library
  audio/audio_handler.dart    background audio (audio_service + just_audio)
  ui/                         screens and shared widgets
  main.dart                   startup, navigation shell, reminders
assets/catalog.json           bundled index of 6,160 lectures
test/                         63 tests, including real HTML fixtures
```

See `ARCHITECTURE.md` for how the pieces fit together and why.
