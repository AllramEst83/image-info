import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'Image Info'**
  String get appName;

  /// No description provided for @openImage.
  ///
  /// In en, this message translates to:
  /// **'Open image'**
  String get openImage;

  /// No description provided for @openImageHint.
  ///
  /// In en, this message translates to:
  /// **'PNG, TIFF, PSD, JPEG, WebP, GIF, BMP and HEIC are supported.'**
  String get openImageHint;

  /// No description provided for @recentFiles.
  ///
  /// In en, this message translates to:
  /// **'Recent files'**
  String get recentFiles;

  /// No description provided for @clearRecents.
  ///
  /// In en, this message translates to:
  /// **'Clear recent files'**
  String get clearRecents;

  /// No description provided for @noRecents.
  ///
  /// In en, this message translates to:
  /// **'Images you open will show up here.'**
  String get noRecents;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share report'**
  String get share;

  /// No description provided for @copied.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get copied;

  /// No description provided for @openInMaps.
  ///
  /// In en, this message translates to:
  /// **'Open in Maps'**
  String get openInMaps;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Reading image…'**
  String get loading;

  /// No description provided for @incomingLoading.
  ///
  /// In en, this message translates to:
  /// **'Opening the shared file…'**
  String get incomingLoading;

  /// No description provided for @incomingFailed.
  ///
  /// In en, this message translates to:
  /// **'The shared file could not be read. Try opening it from inside the app.'**
  String get incomingFailed;

  /// No description provided for @tryAgain.
  ///
  /// In en, this message translates to:
  /// **'Try another file'**
  String get tryAgain;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'This file is not a supported image.'**
  String get errorUnknown;

  /// No description provided for @errorEmpty.
  ///
  /// In en, this message translates to:
  /// **'This file is empty.'**
  String get errorEmpty;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Could not read this file.'**
  String get errorGeneric;

  /// No description provided for @errorDamaged.
  ///
  /// In en, this message translates to:
  /// **'This file is damaged or incomplete.'**
  String get errorDamaged;

  /// No description provided for @warnDamaged.
  ///
  /// In en, this message translates to:
  /// **'This file is damaged or incomplete. Some information may be missing.'**
  String get warnDamaged;

  /// No description provided for @warnNoComposite.
  ///
  /// In en, this message translates to:
  /// **'This PSD was saved without a merged image, so there is no reliable preview and it cannot be converted. Save it again with the merged image included (in Photoshop: Maximize Compatibility).'**
  String get warnNoComposite;

  /// No description provided for @warnPsb.
  ///
  /// In en, this message translates to:
  /// **'Large Photoshop (PSB) files are not supported yet; only basic information is shown.'**
  String get warnPsb;

  /// No description provided for @warnLayersFailed.
  ///
  /// In en, this message translates to:
  /// **'The layer information in this file could not be fully read.'**
  String get warnLayersFailed;

  /// No description provided for @warnPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'A preview could not be generated for this file.'**
  String get warnPreviewFailed;

  /// No description provided for @warnPreviewSkipped.
  ///
  /// In en, this message translates to:
  /// **'The file is very large, so no preview was generated.'**
  String get warnPreviewSkipped;

  /// No description provided for @tabOverview.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get tabOverview;

  /// No description provided for @tabMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata'**
  String get tabMetadata;

  /// No description provided for @tabLayers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get tabLayers;

  /// No description provided for @tabPrint.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get tabPrint;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @infinite.
  ///
  /// In en, this message translates to:
  /// **'Infinite'**
  String get infinite;

  /// No description provided for @unitCm.
  ///
  /// In en, this message translates to:
  /// **'cm'**
  String get unitCm;

  /// No description provided for @unitIn.
  ///
  /// In en, this message translates to:
  /// **'in'**
  String get unitIn;

  /// No description provided for @unitMm.
  ///
  /// In en, this message translates to:
  /// **'mm'**
  String get unitMm;

  /// No description provided for @ratingExcellent.
  ///
  /// In en, this message translates to:
  /// **'Excellent'**
  String get ratingExcellent;

  /// No description provided for @ratingGood.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get ratingGood;

  /// No description provided for @ratingFair.
  ///
  /// In en, this message translates to:
  /// **'Fair'**
  String get ratingFair;

  /// No description provided for @ratingPoor.
  ///
  /// In en, this message translates to:
  /// **'Poor'**
  String get ratingPoor;

  /// No description provided for @bestPrint.
  ///
  /// In en, this message translates to:
  /// **'Largest good print'**
  String get bestPrint;

  /// No description provided for @bestPrintNone.
  ///
  /// In en, this message translates to:
  /// **'Too small for good prints at the current quality thresholds.'**
  String get bestPrintNone;

  /// No description provided for @viewPrintSizes.
  ///
  /// In en, this message translates to:
  /// **'View print sizes'**
  String get viewPrintSizes;

  /// No description provided for @printMaxSizes.
  ///
  /// In en, this message translates to:
  /// **'Largest print by quality'**
  String get printMaxSizes;

  /// No description provided for @printFill.
  ///
  /// In en, this message translates to:
  /// **'Fill the paper (crop)'**
  String get printFill;

  /// No description provided for @printFit.
  ///
  /// In en, this message translates to:
  /// **'Fit inside (borders)'**
  String get printFit;

  /// No description provided for @printExact.
  ///
  /// In en, this message translates to:
  /// **'Fits exactly'**
  String get printExact;

  /// No description provided for @printAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get printAll;

  /// No description provided for @printGoodOnly.
  ///
  /// In en, this message translates to:
  /// **'Good'**
  String get printGoodOnly;

  /// No description provided for @printPoorOnly.
  ///
  /// In en, this message translates to:
  /// **'Not recommended'**
  String get printPoorOnly;

  /// No description provided for @printCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom size'**
  String get printCustom;

  /// No description provided for @printCustomInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter numbers above zero, for example 21 or 29.7.'**
  String get printCustomInvalid;

  /// No description provided for @printWidth.
  ///
  /// In en, this message translates to:
  /// **'Width'**
  String get printWidth;

  /// No description provided for @printHeight.
  ///
  /// In en, this message translates to:
  /// **'Height'**
  String get printHeight;

  /// No description provided for @printEmpty.
  ///
  /// In en, this message translates to:
  /// **'No sizes match this filter.'**
  String get printEmpty;

  /// No description provided for @printNote.
  ///
  /// In en, this message translates to:
  /// **'Effective DPI is calculated from the pixel dimensions and the paper size. The resolution value stored in the file does not change print quality.'**
  String get printNote;

  /// No description provided for @layersEmpty.
  ///
  /// In en, this message translates to:
  /// **'No layers were found in this file.'**
  String get layersEmpty;

  /// No description provided for @layersThumbsLoading.
  ///
  /// In en, this message translates to:
  /// **'Rendering thumbnails…'**
  String get layersThumbsLoading;

  /// No description provided for @zoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get zoomIn;

  /// No description provided for @zoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get zoomOut;

  /// No description provided for @zoomFit.
  ///
  /// In en, this message translates to:
  /// **'Show whole image'**
  String get zoomFit;

  /// No description provided for @viewerImageOnly.
  ///
  /// In en, this message translates to:
  /// **'Show only the image'**
  String get viewerImageOnly;

  /// No description provided for @viewerShowDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get viewerShowDetails;

  /// No description provided for @viewerClear.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get viewerClear;

  /// No description provided for @paneResize.
  ///
  /// In en, this message translates to:
  /// **'Resize panels'**
  String get paneResize;

  /// No description provided for @layerEmpty.
  ///
  /// In en, this message translates to:
  /// **'Empty'**
  String get layerEmpty;

  /// No description provided for @layerTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a layer to see where it is on the image.'**
  String get layerTapHint;

  /// No description provided for @layerExpand.
  ///
  /// In en, this message translates to:
  /// **'Show layers in group'**
  String get layerExpand;

  /// No description provided for @layerCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide layers in group'**
  String get layerCollapse;

  /// No description provided for @layerEyeHint.
  ///
  /// In en, this message translates to:
  /// **'Tap the eye to hide or show it. The file is not changed.'**
  String get layerEyeHint;

  /// No description provided for @layerHide.
  ///
  /// In en, this message translates to:
  /// **'Hide layer'**
  String get layerHide;

  /// No description provided for @layerShow.
  ///
  /// In en, this message translates to:
  /// **'Show layer'**
  String get layerShow;

  /// No description provided for @layersAsSaved.
  ///
  /// In en, this message translates to:
  /// **'Show as saved'**
  String get layersAsSaved;

  /// No description provided for @layersApproximate.
  ///
  /// In en, this message translates to:
  /// **'This preview is approximate: the file uses effects, adjustments or blend modes that cannot be shown exactly.'**
  String get layersApproximate;

  /// No description provided for @layersPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'The layers in this file could not be drawn, so they cannot be hidden here.'**
  String get layersPreviewFailed;

  /// No description provided for @layoutAbove.
  ///
  /// In en, this message translates to:
  /// **'Put the image above'**
  String get layoutAbove;

  /// No description provided for @layoutBeside.
  ///
  /// In en, this message translates to:
  /// **'Put the image beside'**
  String get layoutBeside;

  /// No description provided for @printTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a size to see it on the image.'**
  String get printTapHint;

  /// No description provided for @layerVisible.
  ///
  /// In en, this message translates to:
  /// **'Visible'**
  String get layerVisible;

  /// No description provided for @layerHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get layerHidden;

  /// No description provided for @layerOpacity.
  ///
  /// In en, this message translates to:
  /// **'Opacity'**
  String get layerOpacity;

  /// No description provided for @layerFillOpacity.
  ///
  /// In en, this message translates to:
  /// **'Fill'**
  String get layerFillOpacity;

  /// No description provided for @layerBlend.
  ///
  /// In en, this message translates to:
  /// **'Blend mode'**
  String get layerBlend;

  /// No description provided for @layerBounds.
  ///
  /// In en, this message translates to:
  /// **'Bounds'**
  String get layerBounds;

  /// No description provided for @layerSize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get layerSize;

  /// No description provided for @layerType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get layerType;

  /// No description provided for @layerClipping.
  ///
  /// In en, this message translates to:
  /// **'Clipped to layer below'**
  String get layerClipping;

  /// No description provided for @layerMask.
  ///
  /// In en, this message translates to:
  /// **'Has mask'**
  String get layerMask;

  /// No description provided for @layerLockedAlpha.
  ///
  /// In en, this message translates to:
  /// **'Transparency locked'**
  String get layerLockedAlpha;

  /// No description provided for @layerChildren.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get layerChildren;

  /// No description provided for @kindPixel.
  ///
  /// In en, this message translates to:
  /// **'Pixel layer'**
  String get kindPixel;

  /// No description provided for @kindGroup.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get kindGroup;

  /// No description provided for @kindText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get kindText;

  /// No description provided for @kindAdjustment.
  ///
  /// In en, this message translates to:
  /// **'Adjustment'**
  String get kindAdjustment;

  /// No description provided for @kindSmartObject.
  ///
  /// In en, this message translates to:
  /// **'Smart object'**
  String get kindSmartObject;

  /// No description provided for @kindFill.
  ///
  /// In en, this message translates to:
  /// **'Fill layer'**
  String get kindFill;

  /// No description provided for @kindShape.
  ///
  /// In en, this message translates to:
  /// **'Shape'**
  String get kindShape;

  /// No description provided for @settingsUnits.
  ///
  /// In en, this message translates to:
  /// **'Units'**
  String get settingsUnits;

  /// No description provided for @unitsMetric.
  ///
  /// In en, this message translates to:
  /// **'Centimeters (cm)'**
  String get unitsMetric;

  /// No description provided for @unitsImperial.
  ///
  /// In en, this message translates to:
  /// **'Inches (in)'**
  String get unitsImperial;

  /// No description provided for @settingsQuality.
  ///
  /// In en, this message translates to:
  /// **'Print quality thresholds'**
  String get settingsQuality;

  /// No description provided for @settingsQualityHelp.
  ///
  /// In en, this message translates to:
  /// **'Minimum effective DPI for each rating. Below \"Fair\" a size is marked as not recommended.'**
  String get settingsQualityHelp;

  /// No description provided for @settingsPaperSets.
  ///
  /// In en, this message translates to:
  /// **'Paper sizes to show'**
  String get settingsPaperSets;

  /// No description provided for @setIso.
  ///
  /// In en, this message translates to:
  /// **'ISO (A series)'**
  String get setIso;

  /// No description provided for @setUs.
  ///
  /// In en, this message translates to:
  /// **'US sizes'**
  String get setUs;

  /// No description provided for @setPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photo sizes'**
  String get setPhoto;

  /// No description provided for @settingsDefaultFit.
  ///
  /// In en, this message translates to:
  /// **'Default print mode'**
  String get settingsDefaultFit;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @dynamicColor.
  ///
  /// In en, this message translates to:
  /// **'Dynamic color'**
  String get dynamicColor;

  /// No description provided for @dynamicColorHelp.
  ///
  /// In en, this message translates to:
  /// **'Use colors from your wallpaper (Android 12+).'**
  String get dynamicColorHelp;

  /// No description provided for @showRaw.
  ///
  /// In en, this message translates to:
  /// **'Expand raw tags'**
  String get showRaw;

  /// No description provided for @showRawHelp.
  ///
  /// In en, this message translates to:
  /// **'Show the Advanced group expanded by default.'**
  String get showRawHelp;

  /// No description provided for @keepRecents.
  ///
  /// In en, this message translates to:
  /// **'Remember recent files'**
  String get keepRecents;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacy;

  /// No description provided for @privacyText.
  ///
  /// In en, this message translates to:
  /// **'Image Info works fully offline. Your images are never uploaded.'**
  String get privacyText;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get licenses;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @languageHelp.
  ///
  /// In en, this message translates to:
  /// **'The app follows your system language. You can change it per app in Android settings.'**
  String get languageHelp;

  /// No description provided for @tabConvert.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get tabConvert;

  /// No description provided for @convTitle.
  ///
  /// In en, this message translates to:
  /// **'Convert to'**
  String get convTitle;

  /// No description provided for @convIntro.
  ///
  /// In en, this message translates to:
  /// **'Only lossless conversions are offered. After converting, the new file is read back and compared pixel by pixel with the original.'**
  String get convIntro;

  /// No description provided for @convLossless.
  ///
  /// In en, this message translates to:
  /// **'Lossless'**
  String get convLossless;

  /// No description provided for @convLosslessNotes.
  ///
  /// In en, this message translates to:
  /// **'Lossless, see notes'**
  String get convLosslessNotes;

  /// No description provided for @reasonSame.
  ///
  /// In en, this message translates to:
  /// **'This is already the format of the original file.'**
  String get reasonSame;

  /// No description provided for @reasonLossy.
  ///
  /// In en, this message translates to:
  /// **'A lossy format: a lossless conversion is not possible.'**
  String get reasonLossy;

  /// No description provided for @reasonCmyk.
  ///
  /// In en, this message translates to:
  /// **'CMYK images cannot be converted without changing their colors.'**
  String get reasonCmyk;

  /// No description provided for @reasonColorModel.
  ///
  /// In en, this message translates to:
  /// **'This color mode is not supported.'**
  String get reasonColorModel;

  /// No description provided for @reasonAnimated.
  ///
  /// In en, this message translates to:
  /// **'Animated and multi-page files are not supported yet.'**
  String get reasonAnimated;

  /// No description provided for @reasonDepthTooHigh.
  ///
  /// In en, this message translates to:
  /// **'16-bit images keep their precision only as PNG, TIFF or PSD.'**
  String get reasonDepthTooHigh;

  /// No description provided for @reasonUnsupportedDepth.
  ///
  /// In en, this message translates to:
  /// **'This bit depth is not supported.'**
  String get reasonUnsupportedDepth;

  /// No description provided for @reasonNoComposite.
  ///
  /// In en, this message translates to:
  /// **'This PSD was saved without a merged image, so there is nothing to convert.'**
  String get reasonNoComposite;

  /// No description provided for @reasonVariant.
  ///
  /// In en, this message translates to:
  /// **'This file is stored in a way that cannot be read exactly yet.'**
  String get reasonVariant;

  /// No description provided for @reasonTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The image is too large for this format, or to convert safely on a phone.'**
  String get reasonTooLarge;

  /// No description provided for @noteLossySource.
  ///
  /// In en, this message translates to:
  /// **'JPEG files are lossy, and apps decode them with tiny differences. The result keeps the pixels as decoded here.'**
  String get noteLossySource;

  /// No description provided for @notePlatformDecoded.
  ///
  /// In en, this message translates to:
  /// **'HEIC is read by Android, which may convert its colors to sRGB. The result keeps the pixels as decoded here.'**
  String get notePlatformDecoded;

  /// No description provided for @noteUnusedChannels.
  ///
  /// In en, this message translates to:
  /// **'Extra channels, such as saved selections, are not copied.'**
  String get noteUnusedChannels;

  /// No description provided for @noteSpecialColor.
  ///
  /// In en, this message translates to:
  /// **'This PNG has special color settings that are not copied, so colors may look slightly different.'**
  String get noteSpecialColor;

  /// No description provided for @noteFlattened.
  ///
  /// In en, this message translates to:
  /// **'Layers are flattened: the result contains the merged image only.'**
  String get noteFlattened;

  /// No description provided for @noteGifPalette.
  ///
  /// In en, this message translates to:
  /// **'Only possible if the image has 256 colors or fewer and no partly transparent pixels.'**
  String get noteGifPalette;

  /// No description provided for @noteBmpAlpha.
  ///
  /// In en, this message translates to:
  /// **'Transparency is stored, but some apps ignore it.'**
  String get noteBmpAlpha;

  /// No description provided for @noteDpiLost.
  ///
  /// In en, this message translates to:
  /// **'This format cannot store the resolution (DPI) setting.'**
  String get noteDpiLost;

  /// No description provided for @noteIccLost.
  ///
  /// In en, this message translates to:
  /// **'This format cannot store the embedded color profile.'**
  String get noteIccLost;

  /// No description provided for @noteMetaOther.
  ///
  /// In en, this message translates to:
  /// **'Camera (EXIF), XMP and text metadata are not copied.'**
  String get noteMetaOther;

  /// No description provided for @convertAction.
  ///
  /// In en, this message translates to:
  /// **'Convert'**
  String get convertAction;

  /// No description provided for @converting.
  ///
  /// In en, this message translates to:
  /// **'Converting and verifying…'**
  String get converting;

  /// No description provided for @convDone.
  ///
  /// In en, this message translates to:
  /// **'Converted'**
  String get convDone;

  /// No description provided for @convVerified.
  ///
  /// In en, this message translates to:
  /// **'Verified: read back, the new file shows exactly the same visible pixels as the original.'**
  String get convVerified;

  /// No description provided for @convSave.
  ///
  /// In en, this message translates to:
  /// **'Save to Pictures'**
  String get convSave;

  /// No description provided for @convSaveDownloads.
  ///
  /// In en, this message translates to:
  /// **'Save to Downloads'**
  String get convSaveDownloads;

  /// No description provided for @convSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get convSaving;

  /// No description provided for @convCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get convCancel;

  /// No description provided for @convShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get convShare;

  /// No description provided for @convInspect.
  ///
  /// In en, this message translates to:
  /// **'Inspect result'**
  String get convInspect;

  /// No description provided for @convSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the file. Check that there is free space.'**
  String get convSaveFailed;

  /// No description provided for @convSaveUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Saving needs Android 10 or newer. Use Share instead.'**
  String get convSaveUnsupported;

  /// No description provided for @convErrFailed.
  ///
  /// In en, this message translates to:
  /// **'The conversion failed.'**
  String get convErrFailed;

  /// No description provided for @convErrVerify.
  ///
  /// In en, this message translates to:
  /// **'The new file did not match the original, so it was discarded.'**
  String get convErrVerify;

  /// No description provided for @convErrTooManyColors.
  ///
  /// In en, this message translates to:
  /// **'This image has more than 256 colors, so it cannot be a GIF without losing quality.'**
  String get convErrTooManyColors;

  /// No description provided for @convErrSemiAlpha.
  ///
  /// In en, this message translates to:
  /// **'GIF only supports fully transparent or fully opaque pixels.'**
  String get convErrSemiAlpha;

  /// No description provided for @convErrDamaged.
  ///
  /// In en, this message translates to:
  /// **'This file is damaged or incomplete, so it was not converted.'**
  String get convErrDamaged;

  /// No description provided for @convErrWrite.
  ///
  /// In en, this message translates to:
  /// **'The new file could not be written. Check that there is free space.'**
  String get convErrWrite;

  /// No description provided for @convErrMemory.
  ///
  /// In en, this message translates to:
  /// **'The conversion stopped, probably because the image needs too much memory.'**
  String get convErrMemory;

  /// No description provided for @openLanguageSettings.
  ///
  /// In en, this message translates to:
  /// **'Open Android language settings'**
  String get openLanguageSettings;

  /// No description provided for @layerCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 layer} other{{count} layers}}'**
  String layerCount(int count);

  /// No description provided for @groupCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 group} other{{count} groups}}'**
  String groupCount(int count);

  /// No description provided for @printAtDpi.
  ///
  /// In en, this message translates to:
  /// **'At {dpi} DPI'**
  String printAtDpi(int dpi);

  /// No description provided for @printEffective.
  ///
  /// In en, this message translates to:
  /// **'{dpi} DPI'**
  String printEffective(String dpi);

  /// No description provided for @valueMegapixels.
  ///
  /// In en, this message translates to:
  /// **'{value} MP'**
  String valueMegapixels(String value);

  /// No description provided for @valueDpi.
  ///
  /// In en, this message translates to:
  /// **'{value} DPI'**
  String valueDpi(String value);

  /// No description provided for @valueBits.
  ///
  /// In en, this message translates to:
  /// **'{value} bit'**
  String valueBits(String value);

  /// No description provided for @printCrop.
  ///
  /// In en, this message translates to:
  /// **'{percent}% cropped'**
  String printCrop(String percent);

  /// No description provided for @printBorders.
  ///
  /// In en, this message translates to:
  /// **'{percent}% border'**
  String printBorders(String percent);

  /// No description provided for @embeddedPrint.
  ///
  /// In en, this message translates to:
  /// **'{dpi} DPI → {size}'**
  String embeddedPrint(String dpi, String size);

  /// No description provided for @sizeFmt.
  ///
  /// In en, this message translates to:
  /// **'{w} × {h} {unit}'**
  String sizeFmt(String w, String h, String unit);

  /// No description provided for @versionLabel.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String versionLabel(String version);

  /// No description provided for @thresholdLabel.
  ///
  /// In en, this message translates to:
  /// **'{rating}: {dpi} DPI and up'**
  String thresholdLabel(String rating, int dpi);

  /// No description provided for @convResultLine.
  ///
  /// In en, this message translates to:
  /// **'{name} · {size} · {seconds} s'**
  String convResultLine(String name, String size, String seconds);

  /// No description provided for @convSavedTo.
  ///
  /// In en, this message translates to:
  /// **'Saved to {location}'**
  String convSavedTo(String location);

  /// No description provided for @moreItems.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String moreItems(int count);

  /// No description provided for @label_file_name.
  ///
  /// In en, this message translates to:
  /// **'File name'**
  String get label_file_name;

  /// No description provided for @label_format.
  ///
  /// In en, this message translates to:
  /// **'Format'**
  String get label_format;

  /// No description provided for @label_mime.
  ///
  /// In en, this message translates to:
  /// **'MIME type'**
  String get label_mime;

  /// No description provided for @label_file_size.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get label_file_size;

  /// No description provided for @label_file_modified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get label_file_modified;

  /// No description provided for @label_dimensions.
  ///
  /// In en, this message translates to:
  /// **'Dimensions'**
  String get label_dimensions;

  /// No description provided for @label_megapixels.
  ///
  /// In en, this message translates to:
  /// **'Megapixels'**
  String get label_megapixels;

  /// No description provided for @label_aspect.
  ///
  /// In en, this message translates to:
  /// **'Aspect ratio'**
  String get label_aspect;

  /// No description provided for @label_bit_depth.
  ///
  /// In en, this message translates to:
  /// **'Bit depth'**
  String get label_bit_depth;

  /// No description provided for @label_channels.
  ///
  /// In en, this message translates to:
  /// **'Channels'**
  String get label_channels;

  /// No description provided for @label_color_mode.
  ///
  /// In en, this message translates to:
  /// **'Color mode'**
  String get label_color_mode;

  /// No description provided for @label_alpha.
  ///
  /// In en, this message translates to:
  /// **'Transparency'**
  String get label_alpha;

  /// No description provided for @label_compression.
  ///
  /// In en, this message translates to:
  /// **'Compression'**
  String get label_compression;

  /// No description provided for @label_interlace.
  ///
  /// In en, this message translates to:
  /// **'Interlacing / scan'**
  String get label_interlace;

  /// No description provided for @label_subsampling.
  ///
  /// In en, this message translates to:
  /// **'Chroma subsampling'**
  String get label_subsampling;

  /// No description provided for @label_palette.
  ///
  /// In en, this message translates to:
  /// **'Palette colors'**
  String get label_palette;

  /// No description provided for @label_version.
  ///
  /// In en, this message translates to:
  /// **'Version'**
  String get label_version;

  /// No description provided for @label_planar.
  ///
  /// In en, this message translates to:
  /// **'Planar layout'**
  String get label_planar;

  /// No description provided for @label_layout.
  ///
  /// In en, this message translates to:
  /// **'Data layout'**
  String get label_layout;

  /// No description provided for @label_predictor.
  ///
  /// In en, this message translates to:
  /// **'Predictor'**
  String get label_predictor;

  /// No description provided for @label_sample_format.
  ///
  /// In en, this message translates to:
  /// **'Sample format'**
  String get label_sample_format;

  /// No description provided for @label_pages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get label_pages;

  /// No description provided for @label_orientation.
  ///
  /// In en, this message translates to:
  /// **'Orientation'**
  String get label_orientation;

  /// No description provided for @label_layers.
  ///
  /// In en, this message translates to:
  /// **'Layers'**
  String get label_layers;

  /// No description provided for @label_groups.
  ///
  /// In en, this message translates to:
  /// **'Groups'**
  String get label_groups;

  /// No description provided for @label_animated.
  ///
  /// In en, this message translates to:
  /// **'Animated'**
  String get label_animated;

  /// No description provided for @label_row_order.
  ///
  /// In en, this message translates to:
  /// **'Row order'**
  String get label_row_order;

  /// No description provided for @label_dpi.
  ///
  /// In en, this message translates to:
  /// **'Embedded resolution'**
  String get label_dpi;

  /// No description provided for @label_print_size.
  ///
  /// In en, this message translates to:
  /// **'Size at embedded resolution'**
  String get label_print_size;

  /// No description provided for @label_icc_name.
  ///
  /// In en, this message translates to:
  /// **'ICC profile'**
  String get label_icc_name;

  /// No description provided for @label_icc_version.
  ///
  /// In en, this message translates to:
  /// **'Profile version'**
  String get label_icc_version;

  /// No description provided for @label_icc_class.
  ///
  /// In en, this message translates to:
  /// **'Profile class'**
  String get label_icc_class;

  /// No description provided for @label_icc_space.
  ///
  /// In en, this message translates to:
  /// **'Profile color space'**
  String get label_icc_space;

  /// No description provided for @label_icc_pcs.
  ///
  /// In en, this message translates to:
  /// **'Connection space'**
  String get label_icc_pcs;

  /// No description provided for @label_icc_copyright.
  ///
  /// In en, this message translates to:
  /// **'Profile copyright'**
  String get label_icc_copyright;

  /// No description provided for @label_gamma.
  ///
  /// In en, this message translates to:
  /// **'Gamma'**
  String get label_gamma;

  /// No description provided for @label_srgb.
  ///
  /// In en, this message translates to:
  /// **'sRGB rendering intent'**
  String get label_srgb;

  /// No description provided for @label_white_point.
  ///
  /// In en, this message translates to:
  /// **'White point'**
  String get label_white_point;

  /// No description provided for @label_primaries.
  ///
  /// In en, this message translates to:
  /// **'Primaries (xy)'**
  String get label_primaries;

  /// No description provided for @label_color_space.
  ///
  /// In en, this message translates to:
  /// **'Color space'**
  String get label_color_space;

  /// No description provided for @label_color_mode_xmp.
  ///
  /// In en, this message translates to:
  /// **'Color mode (XMP)'**
  String get label_color_mode_xmp;

  /// No description provided for @label_make.
  ///
  /// In en, this message translates to:
  /// **'Camera make'**
  String get label_make;

  /// No description provided for @label_model.
  ///
  /// In en, this message translates to:
  /// **'Camera model'**
  String get label_model;

  /// No description provided for @label_lens.
  ///
  /// In en, this message translates to:
  /// **'Lens'**
  String get label_lens;

  /// No description provided for @label_lens_make.
  ///
  /// In en, this message translates to:
  /// **'Lens make'**
  String get label_lens_make;

  /// No description provided for @label_exposure.
  ///
  /// In en, this message translates to:
  /// **'Exposure time'**
  String get label_exposure;

  /// No description provided for @label_aperture.
  ///
  /// In en, this message translates to:
  /// **'Aperture'**
  String get label_aperture;

  /// No description provided for @label_iso.
  ///
  /// In en, this message translates to:
  /// **'ISO'**
  String get label_iso;

  /// No description provided for @label_focal_length.
  ///
  /// In en, this message translates to:
  /// **'Focal length'**
  String get label_focal_length;

  /// No description provided for @label_focal_length_35.
  ///
  /// In en, this message translates to:
  /// **'Focal length (35 mm equiv.)'**
  String get label_focal_length_35;

  /// No description provided for @label_exposure_bias.
  ///
  /// In en, this message translates to:
  /// **'Exposure bias'**
  String get label_exposure_bias;

  /// No description provided for @label_flash.
  ///
  /// In en, this message translates to:
  /// **'Flash'**
  String get label_flash;

  /// No description provided for @label_metering.
  ///
  /// In en, this message translates to:
  /// **'Metering mode'**
  String get label_metering;

  /// No description provided for @label_exposure_program.
  ///
  /// In en, this message translates to:
  /// **'Exposure program'**
  String get label_exposure_program;

  /// No description provided for @label_white_balance.
  ///
  /// In en, this message translates to:
  /// **'White balance'**
  String get label_white_balance;

  /// No description provided for @label_date_taken.
  ///
  /// In en, this message translates to:
  /// **'Date taken'**
  String get label_date_taken;

  /// No description provided for @label_coordinates.
  ///
  /// In en, this message translates to:
  /// **'Coordinates'**
  String get label_coordinates;

  /// No description provided for @label_altitude.
  ///
  /// In en, this message translates to:
  /// **'Altitude'**
  String get label_altitude;

  /// No description provided for @label_title.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get label_title;

  /// No description provided for @label_creator.
  ///
  /// In en, this message translates to:
  /// **'Creator'**
  String get label_creator;

  /// No description provided for @label_description.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get label_description;

  /// No description provided for @label_copyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright'**
  String get label_copyright;

  /// No description provided for @label_software.
  ///
  /// In en, this message translates to:
  /// **'Software / app'**
  String get label_software;

  /// No description provided for @label_created.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get label_created;

  /// No description provided for @label_modified.
  ///
  /// In en, this message translates to:
  /// **'Last modified'**
  String get label_modified;

  /// No description provided for @label_keywords.
  ///
  /// In en, this message translates to:
  /// **'Keywords'**
  String get label_keywords;

  /// No description provided for @label_rating.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get label_rating;

  /// No description provided for @label_document_id.
  ///
  /// In en, this message translates to:
  /// **'Document ID'**
  String get label_document_id;

  /// No description provided for @label_history.
  ///
  /// In en, this message translates to:
  /// **'Edit history'**
  String get label_history;

  /// No description provided for @label_psd_writer.
  ///
  /// In en, this message translates to:
  /// **'Saved by'**
  String get label_psd_writer;

  /// No description provided for @label_psd_reader.
  ///
  /// In en, this message translates to:
  /// **'Minimum reader'**
  String get label_psd_reader;

  /// No description provided for @label_comment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get label_comment;

  /// No description provided for @label_frames.
  ///
  /// In en, this message translates to:
  /// **'Frames'**
  String get label_frames;

  /// No description provided for @label_duration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get label_duration;

  /// No description provided for @label_loops.
  ///
  /// In en, this message translates to:
  /// **'Loop count'**
  String get label_loops;

  /// No description provided for @label_page.
  ///
  /// In en, this message translates to:
  /// **'Page'**
  String get label_page;

  /// No description provided for @label_chunks.
  ///
  /// In en, this message translates to:
  /// **'Chunks'**
  String get label_chunks;

  /// No description provided for @group_file.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get group_file;

  /// No description provided for @group_image.
  ///
  /// In en, this message translates to:
  /// **'Image'**
  String get group_image;

  /// No description provided for @group_resolution.
  ///
  /// In en, this message translates to:
  /// **'Resolution & print'**
  String get group_resolution;

  /// No description provided for @group_color.
  ///
  /// In en, this message translates to:
  /// **'Color'**
  String get group_color;

  /// No description provided for @group_camera.
  ///
  /// In en, this message translates to:
  /// **'Camera & exposure'**
  String get group_camera;

  /// No description provided for @group_location.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get group_location;

  /// No description provided for @group_authoring.
  ///
  /// In en, this message translates to:
  /// **'Authoring'**
  String get group_authoring;

  /// No description provided for @group_text.
  ///
  /// In en, this message translates to:
  /// **'Text & comments'**
  String get group_text;

  /// No description provided for @group_animation.
  ///
  /// In en, this message translates to:
  /// **'Animation & pages'**
  String get group_animation;

  /// No description provided for @group_advanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced (raw tags)'**
  String get group_advanced;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
