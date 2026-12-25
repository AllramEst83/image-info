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
- Extractors are pure Dart over `Uint8List`, return an `Extraction`, and run inside a `Worker` (`lib/core/worker.dart`: an isolate with timeout and `cancel()`; `startAnalysis` in `metadata_service.dart`). Keep results to sendable types. Wrap risky parsing in try/catch so a bad chunk never fails the whole report.
- PSD: layers are parsed in `psd_extractor.dart`; pixel decoding in `psd_pixels.dart`. Thumbnails are rendered lazily in a second isolate by reading channel byte ranges (`ChannelRef`) straight from the file. Supports 8/16-bit RGB, grayscale, CMYK; RAW, RLE and ZIP compression. PSB is intentionally unsupported.
- Extractors fill the `Extraction` they are given, so a damaged file still reports what was read (warning `damaged`). Always inflate through `inflateLimited`.
- PSD resolution is always stored per inch; the unit field is only for display.
- Sizes are shown in one unit only, the one from Settings (cm by default). Show a paper through `paperTitle()`, never `name`: a `PaperSize.bySize` has a unit in its name ("4×6 in").
- Print rating rounds DPI before comparing so A4 at 2480 px counts as 300.
- Dart `exif` package is used via `readExifFromBytes`; its `Ratio` type isn't exported, so values are read dynamically.
- Privacy: no INTERNET permission. Don't add one or any network calls.

## Conversion (lib/convert/)
- Everything goes through `Raster` (interleaved 8/16-bit, 16-bit samples big-endian, 1-4 channels, plus ICC and DPI). `decodeRaster` reads, `encode*Bytes` in `writers.dart` write, `pixelsEqual` compares.
- `convertImage` decodes the source, encodes, **decodes its own output and requires identical pixels** (RGB under alpha 0 ignored), otherwise throws `verify_failed`. It writes a `.part` file and renames it after the check. The check compares with *our own decoding*, so it cannot catch a wrong reader: readers need tests with known pixels. Never skip this step: it is what makes "lossless" true.
- `plan.dart` decides per target: ok / note / blocked. Blocked: same format, JPEG/HEIC target, CMYK or odd color modes, animated/multi-page, PSD without merged image, unsupported variants, too large, 16-bit to a format without 16-bit, bit depth > 16. Extractors feed it via `bitDepth`, `hasAlpha`, `colorModel`, `frames` on `Extraction`/`ImageReport`.
- Own writers: TIFF (little-endian, Adobe Deflate, ICC + DPI) and PSD (one "Layer 1" plus merged image, RLE; 16-bit layers go in an `Lr16` block). PNG/WebP/BMP/GIF use the `image` package. WebP is the package's pure-Dart lossless VP8L encoder (`exact: true`).
- TIFF is read by our own `tiff_reader.dart`, not the `image` package (which silently gets predictor, planar and big-endian 16-bit files wrong). Unknown variants throw rather than guess.
- Photoshop blends soft edges in the merged image onto white; `removeWhiteMatte` undoes it, only for files written by Photoshop.
- `ConvertException` codes: too_many_colors, semi_alpha, depth, damaged, unsupported, no_composite, write_failed, verify_failed, failed.
- `image` package quirks we work around: its 8-bit gray BMP palette path is wrong for index 255 (gray goes out as RGB); GIF only works for <=256 colors with binary alpha (we build the palette ourselves and throw `too_many_colors`/`semi_alpha`).
- HEIC is decoded through `dart:ui` on the main isolate (Android codec); everything else runs in a `Worker` (`Conversion.cancel()` stops it).
- EXIF/XMP/text metadata are not copied; DPI and ICC are, where the target can hold them.
- Saving: `FilesChannel.saveImage` -> `MainActivity.saveImage` -> MediaStore (Pictures/Image Info, PSD to Download/Image Info). Needs Android 10+. MediaStore numbers duplicates itself, and keeps the extension last only when the MIME type is the one Android knows for it (PSD has none, so it goes in as `application/octet-stream`).
- Tests: `test/convert_test.dart` round-trips every writer and every source/target pair; add a case there for any new writer.

## Layouts (lib/ui/)
- An upright window gets the image above, a wide one beside. The app bar button switches (`PaneLayout.canSwitch`); the choice is saved per window shape in prefs `layout_upright` / `layout_wide`.
- `LayerComposer` (`layer_composer.dart`) hides/shows PSD layers: pixels come from `renderLayerPixels` (`psd_layers.dart`, worker, preview size, shared memory budget), the picture is drawn on a `dart:ui` canvas (blend modes, clipping, masks, groups). Only a view on the Layers tab: Print and Convert use the saved picture. Whatever can't be drawn exactly must make `approximate` true. While nothing is changed, the file's merged image is shown.
- The pane's `TabBar` is wrapped in a larger `touchSlop`: Android's 8 dp made taps on a big tablet fail. Don't do this for anything that scrolls.
- In the Layers tab, rows must not move when an eye is tapped (the next tap would hit another layer).
- `PaneLayout` in `layout.dart` picks single / stacked / sideBySide from the *window* size (`MediaQuery.sizeOf`), never from the device type, so split screen and foldables work.
- `ReportView` in `details_screen.dart` owns the `TabController`, the `ViewerSelection` and the panes. The tabs sit under a `GlobalKey` and `SplitPanes` hides its second pane with `Offstage`, so rotating or "image only" never disposes them (a running conversion would be cancelled).
- `LayersTab` and `PrintTab` take a nullable `selection`: null means single pane (bottom sheet for layers, sizes not tappable), non-null means the image is on screen and shows what is selected.
- Keyboard shortcuts all use Ctrl, so they don't interfere with typing a custom size.
- Tablet check on the phone emulator: `adb shell "wm size 2560x1600; wm density 320"`, portrait `wm size 1600x2560`; afterwards `wm size reset; wm density reset`.

## Android specifics
- Emulator tips: after a cold boot wait for `sys.boot_completed`; if adb shows `offline`, kill `qemu-system-x86_64.exe`/`emulator.exe` and relaunch. Quote paths with spaces: `adb shell "ls '/sdcard/Pictures/Image Info/'"`.
- `MainActivity.kt` handles `ACTION_VIEW`/`ACTION_SEND`, copies the `content://` URI into `cacheDir/incoming/` and hands the path to Dart over the `imageinfo/incoming` channel (`getInitial` for cold start, `incoming` for warm). Dart pushes the route in a post-frame callback because the Navigator may not exist yet.
- Recents and the startup cleanup only delete files whose resolved path is inside the app's real cache folder (`cacheDirProvider`), never user originals.
- Intents are skipped when the activity is restored or reopened from history. Dart gets `state: loading/error` messages as well as files.
- `flutter_deeplinking_enabled` is false on purpose: otherwise Flutter also tries to open the content:// URI as a route and throws.
- Testing intents on the emulator needs a `content://` URI, e.g. `adb shell am start -a android.intent.action.VIEW -t image/tiff --grant-read-uri-permission -d 'content://com.android.externalstorage.documents/document/primary%3ADownload%2Fsample.tif' -n se.codedbykay.imageinfo/.MainActivity`. `file://` URIs are denied. Debug cold start is slow; wait ~10 s.

## Testing
Run the suite as one `flutter test` (about 10 s; it runs files in parallel itself). Several `flutter test` processes at once share a compiler cache file and can hang.

`test/helpers.dart` builds synthetic PNG and PSD files byte by byte; `test/parsers_test.dart` runs them through `analyzeImage`. `buildTiff` writes any TIFF variant, `foreign_files_test.dart` covers files as other apps write them, and `ui_test.dart` covers screens and recents, `tablet_test.dart` the large-window layouts, `layers_test.dart` the drawn layer pictures (known pixels). Add a fixture builder there when supporting a new structure. Real Krita/Infinite Painter/Photoshop exports and real HEIC photos have not been tested yet.

## Not done / ideas
Bulk conversion (engine is per file; add a multi-file picker and a loop), animated/multi-page conversion, copying EXIF/XMP, CMYK handling, release signing config, PSB/KRA/ORA, Lab/indexed PSD thumbnails, 32-bit PSD layers, an in-app language picker button.
