# Audio sharing

Share from the player toolbar or any lecture's action menu. The Android share
sheet sends an HTTPS `/listen?path=...` link, preserving the catalog path as the
lecture's stable identity. Installed, verified builds open that recording after
startup finishes; the normal playback code uses downloads when available and
otherwise streams. Unknown recordings and malformed links show a message.

## Configured production links

- Website: `https://shravanam-eight.vercel.app`
- Android application ID: `com.shravanam.app`
- Play App Signing SHA-256 supplied by the owner:
  `90:B4:3D:FA:EA:D4:6F:9D:A2:61:77:44:FD:06:00:A5:3C:CD:9B:E7:5D:4C:B4:5A:64:07:C3:F4:FB:21:A7:0C`

The Dart host, Android intent filter and `public/.well-known/assetlinks.json`
are configured consistently. Audio remains on its existing source server;
Vercel only serves the link fallback page and domain association.

## Release steps

1. Deploy the website changes. Verify
   `https://shravanam-eight.vercel.app/.well-known/assetlinks.json` returns HTTP
   200 JSON without authentication or redirects, and `/listen` serves
   `listen.html`. The Vercel config includes this route.
2. Build, test, and release the updated Android app via the usual Play workflow,
   increasing the version code as part of that release. The target listing is
   `https://play.google.com/store/apps/details?id=com.shravanam.app`.
3. Verify links using a Play-signed installation. A locally signed debug APK
   will not verify against the Play certificate unless its fingerprint is also
   configured for the host.

To change the host or certificate later, run
`python tool/configure_links.py --host YOUR_HOST --sha256 YOUR_SHA256`.
Repeat `--sha256` for additional legitimate signing certificates, then commit
and deploy the generated files. Use the App signing certificate, not the upload
key certificate. No private signing key is required for this configuration.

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
