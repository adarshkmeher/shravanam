# Audio sharing

Share from the player toolbar or any lecture's action menu. The Android share
sheet sends an HTTPS `/listen?path=...` link, preserving the catalog path as the
lecture's stable identity. Installed, verified builds open that recording after
startup finishes; the normal playback code uses downloads when available and
otherwise streams. Unknown recordings and malformed links show a message.

## Release configuration (required)

The repository does not currently specify a public website hostname or Play App
Signing SHA-256 fingerprint. Sharing deliberately refuses to generate links for
the reserved `unconfigured.invalid` placeholder. Do not release this branch with
that placeholder. No signing secret is needed, only the public fingerprint.

1. Obtain the production HTTPS hostname serving this repository's `public/`
   directory, and the **App signing key certificate SHA-256** from Play Console
   (not the upload key certificate).
2. Run `python tool/configure_links.py --host YOUR_HOST --sha256 YOUR_SHA256`.
   Repeat `--sha256` for each legitimate signing certificate if needed. This
   updates the Dart host, Android intent filter, and website `assetlinks.json`
   together. Commit those generated changes.
3. Deploy the website. Verify `https://YOUR_HOST/.well-known/assetlinks.json`
   returns HTTP 200 JSON without authentication or redirects, and `/listen`
   serves `listen.html`. The existing Vercel config includes the route.
4. Build, test, and release the updated Android app via the usual Play workflow,
   increasing the version code as part of that release. The target listing is
   `https://play.google.com/store/apps/details?id=com.shravanam.app`, matching
   the existing website and Gradle application ID. Confirm it is published.

Verified Android App Links are what make installed-app opening automatic. If the
app is absent, Android opens the website and the page redirects to Google Play.
Browsers that ignore App Links or users who disable supported links can also
reach Play despite an installed app; the fallback page has an explicit “Open in
Shravanam” intent button for browsers that block automatic navigation. That
button has its own Play Store fallback. Desktop users see the buttons without
an automatic redirect. Browser behavior cannot universally prove installation.
After a new install, tap the original shared link again; deferred deep linking
through installation is not implemented.

## Verification

- `flutter analyze`
- `flutter test test/lecture_links_test.dart`
- `node --test test/listen_test.cjs`
- Install a build signed by a certificate listed in `assetlinks.json`, then run
  `adb shell pm verify-app-links --re-verify com.shravanam.app` and inspect
  `adb shell pm get-app-links com.shravanam.app`.
- Tap a shared link from another app with Shravanam stopped, in the background,
  and already playing another lecture. Confirm it opens the requested recording
  once and that startup restoration does not overwrite it.
- Test a downloaded recording offline, an undownloaded recording offline,
  unknown catalog paths, repeated taps, Unicode/space/ampersand filenames, and
  a device without Shravanam (Play listing fallback).
- Check sharing from the player and the lecture menu on a small screen.

The implementation adds no package dependencies. Android platform channels
handle native sharing and incoming intents while retaining AudioServiceActivity.

References:
- https://developer.android.com/training/app-links/configure-assetlinks
- https://developer.chrome.com/docs/android/intents
- https://docs.flutter.dev/platform-integration/platform-channels
