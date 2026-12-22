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

## Conversion (lib/convert/)
- Everything goes through `Raster` (interleaved 8/16-bit, 16-bit samples big-endian, 1-4 channels, plus ICC and DPI). `decodeRaster` reads, `encode*Bytes` in `writers.dart` write, `pixelsEqual` compares.
- `convertImage` decodes the source, encodes, **decodes its own output and requires identical pixels** (RGB under alpha 0 ignored), otherwise deletes nothing/throws `verify_failed`. Never skip this step: it is what makes "lossless" true.
- `plan.dart` decides per target: ok / note / blocked. Blocked: same format, JPEG/HEIC target, CMYK or odd color modes, animated/multi-page, 16-bit to a format without 16-bit, bit depth > 16. Extractors feed it via `bitDepth`, `hasAlpha`, `colorModel`, `frames` on `Extraction`/`ImageReport`.
- Own writers: TIFF (little-endian, Adobe Deflate, ICC + DPI) and PSD (one "Layer 1" plus merged image, RLE). PNG/WebP/BMP/GIF use the `image` package. WebP is the package's pure-Dart lossless VP8L encoder (`exact: true`).
- `image` package quirks we work around: its TIFF decoder does not byte-swap big-endian 16-bit data (we refuse those files with `tiff_be16`); its 8-bit gray BMP palette path is wrong for index 255 (gray goes out as RGB); GIF only works for <=256 colors with binary alpha (we build the palette ourselves and throw `too_many_colors`/`semi_alpha`).
- HEIC is decoded through `dart:ui` on the main isolate (Android codec); everything else runs in `Isolate.run`.
- EXIF/XMP/text metadata are not copied; DPI and ICC are, where the target can hold them.
- Saving: `FilesChannel.saveImage` -> `MainActivity.saveImage` -> MediaStore (Pictures/Image Info, PSD to Download/Image Info). Needs Android 10+.
- Tests: `test/convert_test.dart` round-trips every writer and every source/target pair; add a case there for any new writer.

## Android specifics
- Emulator tips: after a cold boot wait for `sys.boot_completed`; if adb shows `offline`, kill `qemu-system-x86_64.exe`/`emulator.exe` and relaunch. Quote paths with spaces: `adb shell "ls '/sdcard/Pictures/Image Info/'"`.
- `MainActivity.kt` handles `ACTION_VIEW`/`ACTION_SEND`, copies the `content://` URI into `cacheDir/incoming/` and hands the path to Dart over the `imageinfo/incoming` channel (`getInitial` for cold start, `incoming` for warm). Dart pushes the route in a post-frame callback because the Navigator may not exist yet.
- Recents only delete files whose path contains `/cache/`, never user originals.
- Testing intents on the emulator needs a `content://` URI, e.g. `adb shell am start -a android.intent.action.VIEW -t image/tiff --grant-read-uri-permission -d 'content://com.android.externalstorage.documents/document/primary%3ADownload%2Fsample.tif' -n se.codedbykay.imageinfo/.MainActivity`. `file://` URIs are denied. Debug cold start is slow; wait ~10 s.

## Testing
`test/helpers.dart` builds synthetic PNG and PSD files byte by byte; `test/parsers_test.dart` runs them through `analyzeImage`. Add a fixture builder there when supporting a new structure. Real Krita/Infinite Painter exports have not been tested yet.

## Not done / ideas
Bulk conversion (engine is per file; add a multi-file picker and a loop), animated/multi-page conversion, copying EXIF/XMP, CMYK handling, release signing config, PSB/KRA/ORA, Lab/indexed PSD thumbnails, 32-bit PSD layers, an in-app language picker button.
