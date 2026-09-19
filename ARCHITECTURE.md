# Architecture

## The source, as it actually is

Before any code was written, the source site was inspected. What it turns out
to be shapes every decision below.

`audio.iskcondesiretree.com` is a PHP directory browser rendering 1990s HTML
tables. There is no API, no JSON, no RSS.

| Question | Finding |
|---|---|
| Correct root URL | `index.php?q=f&f=%2F01_-_Srila_Prabhupada%2F01_-_Lectures%2F01_-_English` (paths use underscores around the `-`; the version without them returns "File not found") |
| Folder links | `index.php?q=f&f=<url-encoded path>` |
| File links | direct static paths, so audio is `https://audio.iskcondesiretree.com/<path>.mp3` |
| Range requests | supported (`accept-ranges: bytes`), verified — seeking and resumable downloads work |
| Content type | `audio/mpeg`, with `content-length` matching the listed size |
| robots.txt | empty — nothing disallowed |
| Site search | covers all ~300,000 files site-wide, not just Prabhupāda's English lectures |
| Site "play" link | `index.php?q=m&m=…` returns an `.m3u` pointing at `http://…:443/…` — a broken scheme/port pair. Unusable. |
| Structure | Topic-wise: 16 topics, 2,260 files. Month-wise: 12 months → day folders, 3,900 files. 425 folder pages, 6,160 files, ~77 GB total, averaging 12.8 MB each |
| Duplicates | none — no filename appears in both views |
| Metadata | filenames only; no ID3 fetch without downloading the file |

Three consequences:

1. **Don't use the site's search or play endpoints.** Both are wrong for this
   purpose. Build a local index instead.
2. **Stream the static `.mp3` URLs directly.** They behave like a well-mannered
   file server.
3. **Parse metadata from filenames**, because there is nothing else.

## Startup path

Cold start never blocks on the network:

```
main()
  ├─ await SettingsStore.load()      SharedPreferences
  ├─ await AppDatabase.open()        SQLite
  ├─ await AudioService.init()       media session
  ├─ runApp()                        ← first frame here
  └─ (unawaited) catalog.load() → downloads.load() → controller.init()
```

`CatalogRepository.load()` reads the cached index from SQLite. If the cache is
empty — first launch — it loads `assets/catalog.json`, the 980 KB index bundled
in the APK, and writes it to SQLite in the background. So the library is fully
browsable and searchable offline on first open, with no network call.

## Layers

```
        ┌──────────────────── UI ────────────────────┐
        │ home  browse  search  library  player      │
        └───────────────────┬────────────────────────┘
                            │ listens to
        ┌───────────────────▼────────────────────────┐
        │ AppController                              │
        │ where playback, tracking and library meet  │
        └──┬──────────┬───────────┬─────────────┬────┘
           │          │           │             │
  ┌────────▼───┐ ┌────▼─────┐ ┌───▼────────┐ ┌──▼──────────┐
  │AudioHandler│ │ Catalog  │ │ Downloads  │ │ Settings    │
  │just_audio +│ │ index +  │ │ resumable  │ │ prefs       │
  │audio_svc   │ │ search   │ │ HTTP Range │ │             │
  └────────────┘ └────┬─────┘ └───┬────────┘ └─────────────┘
                      │           │
                 ┌────▼───────────▼────┐   ┌──────────────┐
                 │ AppDatabase (SQLite)│   │ SourceClient │
                 └─────────────────────┘   │ HTTP + parse │
                                           └──────────────┘
```

Dependencies point inward. The UI knows about `AppController`; nothing in
`data/` imports anything from `ui/`. `SourceClient` is the only thing that
speaks HTTP to the source site, so a change to the site's markup is a
one-file change.

## Metadata parsing

`lecture_meta.dart` turns filenames into structured data. Two conventions
exist in the wild:

```
Topic-wise:  SP_SB_3-25-37_Bombay_1974-12-06_The_Devotional_Position.mp3
             → Śrīmad-Bhāgavatam · 3.25.37 · Bombay · 6 Dec 1974
               "The Devotional Position"

Month-wise:  SB-03-26-23-24_1975-01-01-BOMBAY.MP3
             → Śrīmad-Bhāgavatam · 3.26.23-24 · Bombay · 1 Jan 1975
             Conv_1977-01-28_R2-BHUBANESWAR.MP3
             → Conversation · Bhubaneswar · "Conversation 2"
```

The parser finds the date first (constrained to 1940–1979, so stray digits are
not mistaken for one), then reads the prefix for scripture and reference and
the remainder for place and title. City codes (`BOM`, `MAY`, `LA`, `TOK`, …)
are expanded from a table. `--etc` becomes an ellipsis; `_-_` becomes an em
dash.

**When something cannot be determined, it stays null.** A morning walk with no
title displays as "Morning Walk · Rome · 27 May 1974" rather than a fabricated
one. Unrecognised filenames fall back to the topic folder for their category.

Each lecture also gets a normalised `searchBlob` — diacritics folded, scripture
aliases added — so `srimad bhagavatam`, `Śrīmad`, `SB` and `december` all hit
the same record.

## Tracking

The single most important rule: **listening time comes from playback ticks,
not from position deltas.**

A 5-second timer runs while playing. Each tick computes the position change,
discards anything over 12 seconds (that means a seek, not listening), and adds
the remainder to `progress.listened_ms`, `daily.listened_ms` and
`daily_kind.listened_ms`. Scrubbing to the end of a lecture therefore does not
award an hour of hearing.

`position_ms` is written on every tick and force-written whenever the app is
paused, backgrounded or detached, so the exact position survives a swipe-away
or a kill. Completion is sticky: a lecture finished once stays completed even
if you re-hear the first minute.

Streaks are computed from the `daily` table, not stored. A day counts when it
reaches the goal. Today not yet being heard does not break yesterday's run —
the run is only broken by a completed day that fell short.

## Playback

`LectureAudioHandler` extends `BaseAudioHandler` and owns one `AudioPlayer`.
It mirrors state into the system media session, which is what makes
lock-screen, notification, headset and Bluetooth controls work and lets
playback continue with the UI gone. `MainActivity` extends
`AudioServiceActivity` so the service and the UI share a Flutter engine.

Playback source is chosen per lecture: a local file when downloaded, otherwise
the stream URL. Errors are translated into plain sentences ("Could not reach
the audio server…") rather than surfacing `PlayerException` codes.

## Downloads

One transfer at a time, appended to a `.part` file, requested with
`Range: bytes=<already>-`. If the server ignores the range and returns 200, the
partial file is discarded rather than corrupted. The `.part` is renamed only on
success, so a completed download is always a complete file. Transfers
interrupted by process death are marked paused, never silently resumed —
nothing uses mobile data without the user asking.

## Index refresh

`Settings → Update lecture index` re-crawls the source breadth-first, one page
at a time with a delay. The new index replaces the old in a single transaction
only after the crawl succeeds, so a failure mid-way leaves the existing library
untouched.

## Testing

63 tests, no mocks where a real thing will do.

- **`lecture_meta_test.dart`** — both filename conventions, city codes,
  uppercase extensions, Hindi flagging, graceful degradation, URL encoding of
  paths containing spaces and apostrophes.
- **`database_test.dart`** — runs against real in-memory SQLite via
  `sqflite_common_ffi`: session counting, sticky completion, seek-proof time
  accounting, streak arithmetic including the gap and not-yet-today cases,
  playlists, bookmarks, atomic catalog swaps.
- **`source_client_test.dart`** — runs against **real HTML saved from the
  source site**, plus deliberately mangled variants (changed quoting, changed
  casing, missing size labels) to prove the parser degrades instead of
  breaking.

Two genuine bugs were caught this way: playlist deletion leaving orphaned rows
when the foreign-key pragma was off, and a file-link regex too brittle to
survive a cosmetic markup change.

## Deliberate omissions

- **No accounts and no cloud.** Everything is local. The data layer is flat and
  keyed by path, so a sync layer could be added later without reshaping it.
- **No WebView.** The site is a content source, not the interface.
- **No recommendation model.** Suggestions are three transparent rules the user
  can read off the screen: this calendar day, more of the same category,
  something short.
- **No bulk download.** Never fetch 77 GB from a free, donation-supported
  server.
