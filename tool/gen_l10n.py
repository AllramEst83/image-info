"""Generates lib/l10n/app_en.arb and lib/l10n/labels.dart from one table.
Run: python tool/gen_l10n.py   (then `flutter gen-l10n`)."""
import json

labels = {
 'file_name':'File name','format':'Format','mime':'MIME type','file_size':'File size','file_modified':'Modified',
 'dimensions':'Dimensions','megapixels':'Megapixels','aspect':'Aspect ratio','bit_depth':'Bit depth','channels':'Channels',
 'color_mode':'Color mode','alpha':'Transparency','compression':'Compression','interlace':'Interlacing / scan',
 'subsampling':'Chroma subsampling','palette':'Palette colors','version':'Version','planar':'Planar layout',
 'layout':'Data layout','predictor':'Predictor','sample_format':'Sample format','pages':'Pages','orientation':'Orientation',
 'layers':'Layers','groups':'Groups','animated':'Animated','row_order':'Row order',
 'dpi':'Embedded resolution','print_size':'Size at embedded resolution',
 'icc_name':'ICC profile','icc_version':'Profile version','icc_class':'Profile class','icc_space':'Profile color space',
 'icc_pcs':'Connection space','icc_copyright':'Profile copyright','gamma':'Gamma','srgb':'sRGB rendering intent',
 'white_point':'White point','primaries':'Primaries (xy)','color_space':'Color space','color_mode_xmp':'Color mode (XMP)',
 'make':'Camera make','model':'Camera model','lens':'Lens','lens_make':'Lens make','exposure':'Exposure time','aperture':'Aperture',
 'iso':'ISO','focal_length':'Focal length','focal_length_35':'Focal length (35 mm equiv.)','exposure_bias':'Exposure bias',
 'flash':'Flash','metering':'Metering mode','exposure_program':'Exposure program','white_balance':'White balance','date_taken':'Date taken',
 'coordinates':'Coordinates','altitude':'Altitude',
 'title':'Title','creator':'Creator','description':'Description','copyright':'Copyright','software':'Software / app',
 'created':'Created','modified':'Last modified','keywords':'Keywords','rating':'Rating','document_id':'Document ID',
 'history':'Edit history','psd_writer':'Saved by','psd_reader':'Minimum reader',
 'comment':'Comment','frames':'Frames','duration':'Duration','loops':'Loop count','page':'Page','chunks':'Chunks',
}
groups = {'file':'File','image':'Image','resolution':'Resolution & print','color':'Color','camera':'Camera & exposure',
 'location':'Location','authoring':'Authoring','text':'Text & comments','animation':'Animation & pages','advanced':'Advanced (raw tags)'}

S = {  # plain strings
 'appName':'Image Info','openImage':'Open image','openImageHint':'PNG, TIFF, PSD, JPEG, WebP, GIF, BMP and HEIC are supported.',
 'recentFiles':'Recent files','clearRecents':'Clear recent files','noRecents':'Images you open will show up here.',
 'settings':'Settings','about':'About','share':'Share report','copied':'Copied to clipboard','openInMaps':'Open in Maps',
 'loading':'Reading image…','incomingLoading':'Opening the shared file…','incomingFailed':'The shared file could not be read. Try opening it from inside the app.','tryAgain':'Try another file',
 'errorUnknown':'This file is not a supported image.','errorEmpty':'This file is empty.','errorGeneric':'Could not read this file.','errorDamaged':'This file is damaged or incomplete.',
 'warnDamaged':'This file is damaged or incomplete. Some information may be missing.',
 'warnNoComposite':'This PSD was saved without a merged image, so there is no reliable preview and it cannot be converted. Save it again with the merged image included (in Photoshop: Maximize Compatibility).',
 'warnPsb':'Large Photoshop (PSB) files are not supported yet; only basic information is shown.',
 'warnLayersFailed':'The layer information in this file could not be fully read.',
 'warnPreviewFailed':'A preview could not be generated for this file.',
 'warnPreviewSkipped':'The file is very large, so no preview was generated.',
 'tabOverview':'Overview','tabMetadata':'Metadata','tabLayers':'Layers','tabPrint':'Print',
 'yes':'Yes','no':'No','infinite':'Infinite',
 'unitCm':'cm','unitIn':'in','unitMm':'mm',
 'ratingExcellent':'Excellent','ratingGood':'Good','ratingFair':'Fair','ratingPoor':'Poor',
 'bestPrint':'Largest good print','bestPrintNone':'Too small for good prints at the current quality thresholds.',
 'viewPrintSizes':'View print sizes',
 'printMaxSizes':'Largest print by quality','printFill':'Fill the paper (crop)','printFit':'Fit inside (borders)',
 'printExact':'Fits exactly','printAll':'All','printGoodOnly':'Good','printPoorOnly':'Not recommended',
 'printCustom':'Custom size','printCustomInvalid':'Enter numbers above zero, for example 21 or 29.7.','printWidth':'Width','printHeight':'Height','printEmpty':'No sizes match this filter.',
 'printNote':'Effective DPI is calculated from the pixel dimensions and the paper size. The resolution value stored in the file does not change print quality.',
 'layersEmpty':'No layers were found in this file.','layersThumbsLoading':'Rendering thumbnails…',
 'zoomIn':'Zoom in','zoomOut':'Zoom out','zoomFit':'Show whole image','viewerImageOnly':'Show only the image',
 'viewerShowDetails':'Show details','viewerClear':'Clear selection','paneResize':'Resize panels',
 'layerEmpty':'Empty','layerTapHint':'Tap a layer to see where it is on the image.','layerExpand':'Show layers in group','layerCollapse':'Hide layers in group',
 'printTapHint':'Tap a size to see it on the image.',
 'layerVisible':'Visible','layerHidden':'Hidden','layerOpacity':'Opacity','layerFillOpacity':'Fill','layerBlend':'Blend mode',
 'layerBounds':'Bounds','layerSize':'Size','layerType':'Type','layerClipping':'Clipped to layer below','layerMask':'Has mask',
 'layerLockedAlpha':'Transparency locked','layerChildren':'Contents',
 'kindPixel':'Pixel layer','kindGroup':'Group','kindText':'Text','kindAdjustment':'Adjustment','kindSmartObject':'Smart object',
 'kindFill':'Fill layer','kindShape':'Shape',
 'settingsUnits':'Units','unitsMetric':'Metric (cm)','unitsImperial':'Imperial (inches)',
 'settingsQuality':'Print quality thresholds','settingsQualityHelp':'Minimum effective DPI for each rating. Below "Fair" a size is marked as not recommended.',
 'settingsPaperSets':'Paper sizes to show','setIso':'ISO (A series)','setUs':'US sizes','setPhoto':'Photo sizes (cm)',
 'settingsDefaultFit':'Default print mode','settingsAppearance':'Appearance','themeSystem':'System','themeLight':'Light','themeDark':'Dark',
 'dynamicColor':'Dynamic color','dynamicColorHelp':'Use colors from your wallpaper (Android 12+).',
 'showRaw':'Expand raw tags','showRawHelp':'Show the Advanced group expanded by default.',
 'keepRecents':'Remember recent files','settingsPrivacy':'Privacy','privacyText':'Image Info works fully offline. Your images are never uploaded.',
 'licenses':'Open-source licenses','settingsLanguage':'Language','languageHelp':'The app follows your system language. You can change it per app in Android settings.',
 'tabConvert':'Convert',
 'convTitle':'Convert to','convIntro':'Only lossless conversions are offered. After converting, the new file is read back and compared pixel by pixel with the original.',
 'convLossless':'Lossless','convLosslessNotes':'Lossless, see notes',
 'reasonSame':'This is already the format of the original file.',
 'reasonLossy':'A lossy format: a lossless conversion is not possible.',
 'reasonCmyk':'CMYK images cannot be converted without changing their colors.',
 'reasonColorModel':'This color mode is not supported.',
 'reasonAnimated':'Animated and multi-page files are not supported yet.',
 'reasonDepthTooHigh':'16-bit images keep their precision only as PNG, TIFF or PSD.',
 'reasonUnsupportedDepth':'This bit depth is not supported.',
 'reasonNoComposite':'This PSD was saved without a merged image, so there is nothing to convert.',
 'reasonVariant':'This file is stored in a way that cannot be read exactly yet.',
 'reasonTooLarge':'The image is too large for this format, or to convert safely on a phone.',
 'noteLossySource':'JPEG files are lossy, and apps decode them with tiny differences. The result keeps the pixels as decoded here.',
 'notePlatformDecoded':'HEIC is read by Android, which may convert its colors to sRGB. The result keeps the pixels as decoded here.',
 'noteUnusedChannels':'Extra channels, such as saved selections, are not copied.',
 'noteSpecialColor':'This PNG has special color settings that are not copied, so colors may look slightly different.',
 'noteFlattened':'Layers are flattened: the result contains the merged image only.',
 'noteGifPalette':'Only possible if the image has 256 colors or fewer and no partly transparent pixels.',
 'noteBmpAlpha':'Transparency is stored, but some apps ignore it.',
 'noteDpiLost':'This format cannot store the resolution (DPI) setting.',
 'noteIccLost':'This format cannot store the embedded color profile.',
 'noteMetaOther':'Camera (EXIF), XMP and text metadata are not copied.',
 'convertAction':'Convert','converting':'Converting and verifying…',
 'convDone':'Converted','convVerified':'Verified: read back, the new file shows exactly the same visible pixels as the original.',
 'convSave':'Save to Pictures','convSaveDownloads':'Save to Downloads','convSaving':'Saving…','convCancel':'Cancel','convShare':'Share','convInspect':'Inspect result',
 'convSaveFailed':'Could not save the file. Check that there is free space.',
 'convSaveUnsupported':'Saving needs Android 10 or newer. Use Share instead.',
 'convErrFailed':'The conversion failed.',
 'convErrVerify':'The new file did not match the original, so it was discarded.',
 'convErrTooManyColors':'This image has more than 256 colors, so it cannot be a GIF without losing quality.',
 'convErrSemiAlpha':'GIF only supports fully transparent or fully opaque pixels.',
 'convErrDamaged':'This file is damaged or incomplete, so it was not converted.',
 'convErrWrite':'The new file could not be written. Check that there is free space.',
 'convErrMemory':'The conversion stopped, probably because the image needs too much memory.',
 'openLanguageSettings':'Open Android language settings',
}
P = {  # strings with placeholders: key -> (text, {name: type})
 'layerCount':('{count, plural, =1{1 layer} other{{count} layers}}',{'count':'int'}),
 'groupCount':('{count, plural, =1{1 group} other{{count} groups}}',{'count':'int'}),
 'printAtDpi':('At {dpi} DPI',{'dpi':'int'}),
 'printEffective':('{dpi} DPI',{'dpi':'String'}),
 'valueMegapixels':('{value} MP',{'value':'String'}),
 'valueDpi':('{value} DPI',{'value':'String'}),
 'valueBits':('{value} bit',{'value':'String'}),
 'printCrop':('{percent}% cropped',{'percent':'String'}),
 'printBorders':('{percent}% border',{'percent':'String'}),
 'embeddedPrint':('{dpi} DPI → {size}',{'dpi':'String','size':'String'}),
 'sizeFmt':('{w} × {h} {unit}',{'w':'String','h':'String','unit':'String'}),
 'versionLabel':('Version {version}',{'version':'String'}),
 'thresholdLabel':('{rating}: {dpi} DPI and up',{'rating':'String','dpi':'int'}),
 'convResultLine':('{name} · {size} · {seconds} s',{'name':'String','size':'String','seconds':'String'}),
 'convSavedTo':('Saved to {location}',{'location':'String'}),
 'moreItems':('+{count} more',{'count':'int'}),
}
arb = {'@@locale':'en'}
for k,v in S.items(): arb[k]=v
for k,(t,ph) in P.items():
    arb[k]=t
    arb['@'+k]={'placeholders':{n:{'type':ty} for n,ty in ph.items()}}
for k,v in labels.items(): arb['label_'+k]=v
for k,v in groups.items(): arb['group_'+k]=v
json.dump(arb, open('lib/l10n/app_en.arb','w',encoding='utf-8'), indent=2, ensure_ascii=False)

dart = ["// GENERATED by tool/gen_l10n.py - do not edit.","import 'app_localizations.dart';","",
"String? entryLabel(AppLocalizations l, String id) => switch (id) {"]
for k in labels: dart.append(f"      '{k}' => l.label_{k},")
dart += ["      _ => null,","    };","","String groupTitle(AppLocalizations l, String id) => switch (id) {"]
for k in groups: dart.append(f"      '{k}' => l.group_{k},")
dart += ["      _ => id,","    };",""]
open('lib/l10n/labels.dart','w',encoding='utf-8').write('\n'.join(dart))
