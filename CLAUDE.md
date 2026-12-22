# Image Info: notes for Claude

Flutter, Android-only app (`se.codedbykay.imageinfo`) that displays image metadata, PSD layers and print-size suitability. See README.md for the overview and layout.

## Commands
- `flutter analyze` (must stay clean), `flutter test`, `flutter build apk --debug`
- After touching strings: `python tool/gen_l10n.py && flutter gen-l10n`
- Windows + Git Bash: set `MSYS_NO_PATHCONV=1` for `adb` paths. Don't run `dart format` over `lib/l10n` generated files unnecessarily.
- Android NDK 28.2.13676358 must be installed (`android sdk install "ndk;28.2.13676358"`; the old sdkmanager.bat splits on `;`).

## Conventions
- UI imports `package:material_ui/material_ui.dart`, not `flutter/material.dart` (deprecated in this Flutter version).
- `AppLocalizations.of(context)` is non-nullable (`nullable-getter: false`). Never hard-code user-visible strings: add them to the tables in `tool/gen_l10n.py`. `app_en.arb` and `labels.dart` are generated; don't edit them by hand.
- Metadata entries carry a stable `id`; `entryLabel()` in `labels.dart` maps it to a localized label. Raw tags (PNG text keys, EXIF names) use `MetadataEntry.label` instead. New entry ids need a label added in `gen_l10n.py`.
- Extractors are pure Dart over `Uint8List`, return an `Extraction`, and run inside `Isolate.run` (`metadata_service.dart`). Keep results to sendable types. Wrap risky parsing in try/catch so a bad chunk never fails the whole report.
- PSD: layers are parsed in `psd_extractor.dart`; pixel decoding in `psd_pixels.dart`. Thumbnails are rendered lazily in a second isolate by reading channel byte ranges (`ChannelRef`) straight from the file. Supports 8/16-bit RGB, grayscale, CMYK; RAW, RLE and ZIP compression. PSB is intentionally unsupported.
- Print rating rounds DPI before comparing so A4 at 2480 px counts as 300.
- Dart `exif` package is used via `readExifFromBytes`; its `Ratio` type isn't exported, so values are read dynamically.
- Privacy: no INTERNET permission. Don't add one or any network calls.

## Android specifics
- `MainActivity.kt` handles `ACTION_VIEW`/`ACTION_SEND`, copies the `content://` URI into `cacheDir/incoming/` and hands the path to Dart over the `imageinfo/incoming` channel (`getInitial` for cold start, `incoming` for warm). Dart pushes the route in a post-frame callback because the Navigator may not exist yet.
- Recents only delete files whose path contains `/cache/`, never user originals.
- Testing intents on the emulator needs a `content://` URI, e.g. `adb shell am start -a android.intent.action.VIEW -t image/tiff --grant-read-uri-permission -d 'content://com.android.externalstorage.documents/document/primary%3ADownload%2Fsample.tif' -n se.codedbykay.imageinfo/.MainActivity`. `file://` URIs are denied. Debug cold start is slow; wait ~10 s.

## Testing
`test/helpers.dart` builds synthetic PNG and PSD files byte by byte; `test/parsers_test.dart` runs them through `analyzeImage`. Add a fixture builder there when supporting a new structure. Real Krita/Infinite Painter exports have not been tested yet.

## Not done / ideas
Release signing config, PSB/KRA/ORA, Lab/indexed PSD thumbnails, 32-bit PSD layers, an in-app language picker button.
