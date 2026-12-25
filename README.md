# Image Info

Android app (Flutter) that shows all the metadata of an image in grouped, readable cards,
PSD layer trees with thumbnails, and which print sizes the image is good (or not good) for.

- Package: `se.codedbykay.imageinfo` (Android only)
- Formats: PNG, TIFF, PSD, JPEG, WebP, GIF, BMP; HEIC (metadata and conversion source; Android decodes the pixels)
- Not supported: PSB, KRA, ORA. Not converted yet: CMYK and animated/multi-page files; JPEG and HEIC are never a conversion target (lossy)
- Fully offline: no INTERNET permission, nothing is uploaded

## Features
- **Overview**: preview, key facts, largest "good" print size
- **Metadata**: grouped cards (File, Image, Resolution, Color, Camera, Location, Authoring, Text, Animation, Advanced raw tags); long-press a row to copy; share the report as text
- **Layers** (PSD): group tree, per-layer thumbnails, blend mode, opacity, visibility, bounds
- **Print**: effective DPI and rating per paper size (ISO, US, photo), fill/fit modes, custom size
- **Convert**: lossless conversion between PNG, TIFF, PSD, WebP, BMP and GIF (sources also JPEG and HEIC). Every result is read back from storage and compared pixel by pixel; if the visible pixels are not identical the file is discarded. Files that cannot be read exactly (damaged, unusual variants, PSD without a merged image) are refused with an explanation. Save to `Pictures/Image Info` (PSD to `Download/Image Info`), share, or inspect the result. One file at a time
- **Tablets and large windows**: the image stays visible beside the details (landscape) or above them (portrait), with a divider you can drag and a button to switch between the two. Zoom by pinch, double-tap, buttons or `Ctrl` `+`/`-`/`0`. Tap a layer to see where it is on the image, tap its eye to hide or show it (the file is not changed); tap a paper size to see the crop or borders. `Ctrl+O` opens a file, `Ctrl+F` shows only the image
- **Settings**: centimeters (default) or inches, DPI thresholds, paper sets, theme/dynamic color, raw tags, recent files
- Opens files from the picker or via "Open with" / Share from other apps

## Develop
Requires Flutter 3.50+ and the Android SDK (NDK 28.2.13676358, which Gradle needs).
```
flutter pub get
flutter gen-l10n          # after changing strings
flutter analyze
flutter test
flutter run
flutter build apk --debug
```
This Flutter version uses `package:material_ui/material_ui.dart` instead of the deprecated `flutter/material.dart`.

## Layout
```
lib/core/       byte reader, format detection (magic bytes), cancellable background worker, capped inflate, resampling
lib/metadata/   model, metadata_service (runs in an isolate), extractors/ per format
lib/print/      paper sizes and DPI/rating math
lib/convert/    lossless conversion: raster model, readers (tiff_reader, psd_reader), writers (TIFF, PSD, PNG, WebP, BMP, GIF), plan (what is possible), convert_service
lib/settings/   settings + Riverpod controller (SharedPreferences)
lib/recents/    recent files
lib/platform/   MethodChannel for incoming Android intents
lib/ui/         layout.dart (when to use one or two panes), screens/ (home, details tabs, settings) and widgets/ (image viewer, split panes, ...)
android/.../MainActivity.kt   VIEW/SEND intent handling, copies content:// URIs to cache
tool/           gen_l10n.py (ARB generator), make_samples.dart (sample files)
test/           parsers, conversion matrix, TIFF variants, files as other apps write them, damaged files, screens, tablet layout
```

## Strings / languages
`lib/l10n/app_en.arb` and `lib/l10n/labels.dart` are **generated** by `tool/gen_l10n.py`.
Edit the tables there, then run `python tool/gen_l10n.py && flutter gen-l10n`.
To add a language: add `lib/l10n/app_xx.arb` (translating the generated English keys) and add the
locale to `android/app/src/main/res/xml/locales_config.xml`.

## Sample files
`dart run tool/make_samples.dart <outDir>` writes a synthetic PNG/TIFF/PSD for manual testing.
To push to an emulator from Git Bash use `MSYS_NO_PATHCONV=1 adb push ... /sdcard/Download/`.
