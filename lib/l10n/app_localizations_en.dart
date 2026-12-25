// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'Image Info';

  @override
  String get openImage => 'Open image';

  @override
  String get openImageHint =>
      'PNG, TIFF, PSD, JPEG, WebP, GIF, BMP and HEIC are supported.';

  @override
  String get recentFiles => 'Recent files';

  @override
  String get clearRecents => 'Clear recent files';

  @override
  String get noRecents => 'Images you open will show up here.';

  @override
  String get settings => 'Settings';

  @override
  String get about => 'About';

  @override
  String get share => 'Share report';

  @override
  String get copied => 'Copied to clipboard';

  @override
  String get openInMaps => 'Open in Maps';

  @override
  String get loading => 'Reading image…';

  @override
  String get incomingLoading => 'Opening the shared file…';

  @override
  String get incomingFailed =>
      'The shared file could not be read. Try opening it from inside the app.';

  @override
  String get tryAgain => 'Try another file';

  @override
  String get errorUnknown => 'This file is not a supported image.';

  @override
  String get errorEmpty => 'This file is empty.';

  @override
  String get errorGeneric => 'Could not read this file.';

  @override
  String get errorDamaged => 'This file is damaged or incomplete.';

  @override
  String get warnDamaged =>
      'This file is damaged or incomplete. Some information may be missing.';

  @override
  String get warnNoComposite =>
      'This PSD was saved without a merged image, so there is no reliable preview and it cannot be converted. Save it again with the merged image included (in Photoshop: Maximize Compatibility).';

  @override
  String get warnPsb =>
      'Large Photoshop (PSB) files are not supported yet; only basic information is shown.';

  @override
  String get warnLayersFailed =>
      'The layer information in this file could not be fully read.';

  @override
  String get warnPreviewFailed =>
      'A preview could not be generated for this file.';

  @override
  String get warnPreviewSkipped =>
      'The file is very large, so no preview was generated.';

  @override
  String get tabOverview => 'Overview';

  @override
  String get tabMetadata => 'Metadata';

  @override
  String get tabLayers => 'Layers';

  @override
  String get tabPrint => 'Print';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get infinite => 'Infinite';

  @override
  String get unitCm => 'cm';

  @override
  String get unitIn => 'in';

  @override
  String get unitMm => 'mm';

  @override
  String get ratingExcellent => 'Excellent';

  @override
  String get ratingGood => 'Good';

  @override
  String get ratingFair => 'Fair';

  @override
  String get ratingPoor => 'Poor';

  @override
  String get bestPrint => 'Largest good print';

  @override
  String get bestPrintNone =>
      'Too small for good prints at the current quality thresholds.';

  @override
  String get viewPrintSizes => 'View print sizes';

  @override
  String get printMaxSizes => 'Largest print by quality';

  @override
  String get printFill => 'Fill the paper (crop)';

  @override
  String get printFit => 'Fit inside (borders)';

  @override
  String get printExact => 'Fits exactly';

  @override
  String get printAll => 'All';

  @override
  String get printGoodOnly => 'Good';

  @override
  String get printPoorOnly => 'Not recommended';

  @override
  String get printCustom => 'Custom size';

  @override
  String get printCustomInvalid =>
      'Enter numbers above zero, for example 21 or 29.7.';

  @override
  String get printWidth => 'Width';

  @override
  String get printHeight => 'Height';

  @override
  String get printEmpty => 'No sizes match this filter.';

  @override
  String get printNote =>
      'Effective DPI is calculated from the pixel dimensions and the paper size. The resolution value stored in the file does not change print quality.';

  @override
  String get layersEmpty => 'No layers were found in this file.';

  @override
  String get layersThumbsLoading => 'Rendering thumbnails…';

  @override
  String get zoomIn => 'Zoom in';

  @override
  String get zoomOut => 'Zoom out';

  @override
  String get zoomFit => 'Show whole image';

  @override
  String get viewerImageOnly => 'Show only the image';

  @override
  String get viewerShowDetails => 'Show details';

  @override
  String get viewerClear => 'Clear selection';

  @override
  String get paneResize => 'Resize panels';

  @override
  String get layerEmpty => 'Empty';

  @override
  String get layerTapHint => 'Tap a layer to see where it is on the image.';

  @override
  String get layerExpand => 'Show layers in group';

  @override
  String get layerCollapse => 'Hide layers in group';

  @override
  String get layerEyeHint =>
      'Tap the eye to hide or show it. The file is not changed.';

  @override
  String get layerHide => 'Hide layer';

  @override
  String get layerShow => 'Show layer';

  @override
  String get layersAsSaved => 'Show as saved';

  @override
  String get layersApproximate =>
      'This preview is approximate: the file uses effects, adjustments or blend modes that cannot be shown exactly.';

  @override
  String get layersPreviewFailed =>
      'The layers in this file could not be drawn, so they cannot be hidden here.';

  @override
  String get layoutAbove => 'Put the image above';

  @override
  String get layoutBeside => 'Put the image beside';

  @override
  String get printTapHint => 'Tap a size to see it on the image.';

  @override
  String get layerVisible => 'Visible';

  @override
  String get layerHidden => 'Hidden';

  @override
  String get layerOpacity => 'Opacity';

  @override
  String get layerFillOpacity => 'Fill';

  @override
  String get layerBlend => 'Blend mode';

  @override
  String get layerBounds => 'Bounds';

  @override
  String get layerSize => 'Size';

  @override
  String get layerType => 'Type';

  @override
  String get layerClipping => 'Clipped to layer below';

  @override
  String get layerMask => 'Has mask';

  @override
  String get layerLockedAlpha => 'Transparency locked';

  @override
  String get layerChildren => 'Contents';

  @override
  String get kindPixel => 'Pixel layer';

  @override
  String get kindGroup => 'Group';

  @override
  String get kindText => 'Text';

  @override
  String get kindAdjustment => 'Adjustment';

  @override
  String get kindSmartObject => 'Smart object';

  @override
  String get kindFill => 'Fill layer';

  @override
  String get kindShape => 'Shape';

  @override
  String get settingsUnits => 'Units';

  @override
  String get unitsMetric => 'Centimeters (cm)';

  @override
  String get unitsImperial => 'Inches (in)';

  @override
  String get settingsQuality => 'Print quality thresholds';

  @override
  String get settingsQualityHelp =>
      'Minimum effective DPI for each rating. Below \"Fair\" a size is marked as not recommended.';

  @override
  String get settingsPaperSets => 'Paper sizes to show';

  @override
  String get setIso => 'ISO (A series)';

  @override
  String get setUs => 'US sizes';

  @override
  String get setPhoto => 'Photo sizes';

  @override
  String get settingsDefaultFit => 'Default print mode';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get dynamicColor => 'Dynamic color';

  @override
  String get dynamicColorHelp =>
      'Use colors from your wallpaper (Android 12+).';

  @override
  String get showRaw => 'Expand raw tags';

  @override
  String get showRawHelp => 'Show the Advanced group expanded by default.';

  @override
  String get keepRecents => 'Remember recent files';

  @override
  String get settingsPrivacy => 'Privacy';

  @override
  String get privacyText =>
      'Image Info works fully offline. Your images are never uploaded.';

  @override
  String get licenses => 'Open-source licenses';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get languageHelp =>
      'The app follows your system language. You can change it per app in Android settings.';

  @override
  String get tabConvert => 'Convert';

  @override
  String get convTitle => 'Convert to';

  @override
  String get convIntro =>
      'Only lossless conversions are offered. After converting, the new file is read back and compared pixel by pixel with the original.';

  @override
  String get convLossless => 'Lossless';

  @override
  String get convLosslessNotes => 'Lossless, see notes';

  @override
  String get reasonSame => 'This is already the format of the original file.';

  @override
  String get reasonLossy =>
      'A lossy format: a lossless conversion is not possible.';

  @override
  String get reasonCmyk =>
      'CMYK images cannot be converted without changing their colors.';

  @override
  String get reasonColorModel => 'This color mode is not supported.';

  @override
  String get reasonAnimated =>
      'Animated and multi-page files are not supported yet.';

  @override
  String get reasonDepthTooHigh =>
      '16-bit images keep their precision only as PNG, TIFF or PSD.';

  @override
  String get reasonUnsupportedDepth => 'This bit depth is not supported.';

  @override
  String get reasonNoComposite =>
      'This PSD was saved without a merged image, so there is nothing to convert.';

  @override
  String get reasonVariant =>
      'This file is stored in a way that cannot be read exactly yet.';

  @override
  String get reasonTooLarge =>
      'The image is too large for this format, or to convert safely on a phone.';

  @override
  String get noteLossySource =>
      'JPEG files are lossy, and apps decode them with tiny differences. The result keeps the pixels as decoded here.';

  @override
  String get notePlatformDecoded =>
      'HEIC is read by Android, which may convert its colors to sRGB. The result keeps the pixels as decoded here.';

  @override
  String get noteUnusedChannels =>
      'Extra channels, such as saved selections, are not copied.';

  @override
  String get noteSpecialColor =>
      'This PNG has special color settings that are not copied, so colors may look slightly different.';

  @override
  String get noteFlattened =>
      'Layers are flattened: the result contains the merged image only.';

  @override
  String get noteGifPalette =>
      'Only possible if the image has 256 colors or fewer and no partly transparent pixels.';

  @override
  String get noteBmpAlpha => 'Transparency is stored, but some apps ignore it.';

  @override
  String get noteDpiLost =>
      'This format cannot store the resolution (DPI) setting.';

  @override
  String get noteIccLost =>
      'This format cannot store the embedded color profile.';

  @override
  String get noteMetaOther =>
      'Camera (EXIF), XMP and text metadata are not copied.';

  @override
  String get convertAction => 'Convert';

  @override
  String get converting => 'Converting and verifying…';

  @override
  String get convDone => 'Converted';

  @override
  String get convVerified =>
      'Verified: read back, the new file shows exactly the same visible pixels as the original.';

  @override
  String get convSave => 'Save to Pictures';

  @override
  String get convSaveDownloads => 'Save to Downloads';

  @override
  String get convSaving => 'Saving…';

  @override
  String get convCancel => 'Cancel';

  @override
  String get convShare => 'Share';

  @override
  String get convInspect => 'Inspect result';

  @override
  String get convSaveFailed =>
      'Could not save the file. Check that there is free space.';

  @override
  String get convSaveUnsupported =>
      'Saving needs Android 10 or newer. Use Share instead.';

  @override
  String get convErrFailed => 'The conversion failed.';

  @override
  String get convErrVerify =>
      'The new file did not match the original, so it was discarded.';

  @override
  String get convErrTooManyColors =>
      'This image has more than 256 colors, so it cannot be a GIF without losing quality.';

  @override
  String get convErrSemiAlpha =>
      'GIF only supports fully transparent or fully opaque pixels.';

  @override
  String get convErrDamaged =>
      'This file is damaged or incomplete, so it was not converted.';

  @override
  String get convErrWrite =>
      'The new file could not be written. Check that there is free space.';

  @override
  String get convErrMemory =>
      'The conversion stopped, probably because the image needs too much memory.';

  @override
  String get openLanguageSettings => 'Open Android language settings';

  @override
  String layerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count layers',
      one: '1 layer',
    );
    return '$_temp0';
  }

  @override
  String groupCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count groups',
      one: '1 group',
    );
    return '$_temp0';
  }

  @override
  String printAtDpi(int dpi) {
    return 'At $dpi DPI';
  }

  @override
  String printEffective(String dpi) {
    return '$dpi DPI';
  }

  @override
  String valueMegapixels(String value) {
    return '$value MP';
  }

  @override
  String valueDpi(String value) {
    return '$value DPI';
  }

  @override
  String valueBits(String value) {
    return '$value bit';
  }

  @override
  String printCrop(String percent) {
    return '$percent% cropped';
  }

  @override
  String printBorders(String percent) {
    return '$percent% border';
  }

  @override
  String embeddedPrint(String dpi, String size) {
    return '$dpi DPI → $size';
  }

  @override
  String sizeFmt(String w, String h, String unit) {
    return '$w × $h $unit';
  }

  @override
  String versionLabel(String version) {
    return 'Version $version';
  }

  @override
  String thresholdLabel(String rating, int dpi) {
    return '$rating: $dpi DPI and up';
  }

  @override
  String convResultLine(String name, String size, String seconds) {
    return '$name · $size · $seconds s';
  }

  @override
  String convSavedTo(String location) {
    return 'Saved to $location';
  }

  @override
  String moreItems(int count) {
    return '+$count more';
  }

  @override
  String get label_file_name => 'File name';

  @override
  String get label_format => 'Format';

  @override
  String get label_mime => 'MIME type';

  @override
  String get label_file_size => 'File size';

  @override
  String get label_file_modified => 'Modified';

  @override
  String get label_dimensions => 'Dimensions';

  @override
  String get label_megapixels => 'Megapixels';

  @override
  String get label_aspect => 'Aspect ratio';

  @override
  String get label_bit_depth => 'Bit depth';

  @override
  String get label_channels => 'Channels';

  @override
  String get label_color_mode => 'Color mode';

  @override
  String get label_alpha => 'Transparency';

  @override
  String get label_compression => 'Compression';

  @override
  String get label_interlace => 'Interlacing / scan';

  @override
  String get label_subsampling => 'Chroma subsampling';

  @override
  String get label_palette => 'Palette colors';

  @override
  String get label_version => 'Version';

  @override
  String get label_planar => 'Planar layout';

  @override
  String get label_layout => 'Data layout';

  @override
  String get label_predictor => 'Predictor';

  @override
  String get label_sample_format => 'Sample format';

  @override
  String get label_pages => 'Pages';

  @override
  String get label_orientation => 'Orientation';

  @override
  String get label_layers => 'Layers';

  @override
  String get label_groups => 'Groups';

  @override
  String get label_animated => 'Animated';

  @override
  String get label_row_order => 'Row order';

  @override
  String get label_dpi => 'Embedded resolution';

  @override
  String get label_print_size => 'Size at embedded resolution';

  @override
  String get label_icc_name => 'ICC profile';

  @override
  String get label_icc_version => 'Profile version';

  @override
  String get label_icc_class => 'Profile class';

  @override
  String get label_icc_space => 'Profile color space';

  @override
  String get label_icc_pcs => 'Connection space';

  @override
  String get label_icc_copyright => 'Profile copyright';

  @override
  String get label_gamma => 'Gamma';

  @override
  String get label_srgb => 'sRGB rendering intent';

  @override
  String get label_white_point => 'White point';

  @override
  String get label_primaries => 'Primaries (xy)';

  @override
  String get label_color_space => 'Color space';

  @override
  String get label_color_mode_xmp => 'Color mode (XMP)';

  @override
  String get label_make => 'Camera make';

  @override
  String get label_model => 'Camera model';

  @override
  String get label_lens => 'Lens';

  @override
  String get label_lens_make => 'Lens make';

  @override
  String get label_exposure => 'Exposure time';

  @override
  String get label_aperture => 'Aperture';

  @override
  String get label_iso => 'ISO';

  @override
  String get label_focal_length => 'Focal length';

  @override
  String get label_focal_length_35 => 'Focal length (35 mm equiv.)';

  @override
  String get label_exposure_bias => 'Exposure bias';

  @override
  String get label_flash => 'Flash';

  @override
  String get label_metering => 'Metering mode';

  @override
  String get label_exposure_program => 'Exposure program';

  @override
  String get label_white_balance => 'White balance';

  @override
  String get label_date_taken => 'Date taken';

  @override
  String get label_coordinates => 'Coordinates';

  @override
  String get label_altitude => 'Altitude';

  @override
  String get label_title => 'Title';

  @override
  String get label_creator => 'Creator';

  @override
  String get label_description => 'Description';

  @override
  String get label_copyright => 'Copyright';

  @override
  String get label_software => 'Software / app';

  @override
  String get label_created => 'Created';

  @override
  String get label_modified => 'Last modified';

  @override
  String get label_keywords => 'Keywords';

  @override
  String get label_rating => 'Rating';

  @override
  String get label_document_id => 'Document ID';

  @override
  String get label_history => 'Edit history';

  @override
  String get label_psd_writer => 'Saved by';

  @override
  String get label_psd_reader => 'Minimum reader';

  @override
  String get label_comment => 'Comment';

  @override
  String get label_frames => 'Frames';

  @override
  String get label_duration => 'Duration';

  @override
  String get label_loops => 'Loop count';

  @override
  String get label_page => 'Page';

  @override
  String get label_chunks => 'Chunks';

  @override
  String get group_file => 'File';

  @override
  String get group_image => 'Image';

  @override
  String get group_resolution => 'Resolution & print';

  @override
  String get group_color => 'Color';

  @override
  String get group_camera => 'Camera & exposure';

  @override
  String get group_location => 'Location';

  @override
  String get group_authoring => 'Authoring';

  @override
  String get group_text => 'Text & comments';

  @override
  String get group_animation => 'Animation & pages';

  @override
  String get group_advanced => 'Advanced (raw tags)';
}
