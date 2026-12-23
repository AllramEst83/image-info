import '../core/format_detector.dart';
import '../metadata/model.dart';

enum PlanStatus { ok, note, blocked }

/// Why a target is blocked, or something the user should know about it.
enum PlanReason {
  sameFormat,
  lossyTarget,
  cmyk,
  colorModel,
  animated,
  depthTooHigh,
  unsupportedDepth,
  noComposite,
  unsupportedVariant,
  tooLarge,
  flattened,
  gifPalette,
  bmpAlpha,
  lossySource,
  platformDecoded,
  unusedChannels,
  specialColor,
  metaDpiLost,
  metaIccLost,
}

class TargetPlan {
  const TargetPlan(this.status, this.reasons);
  final PlanStatus status;
  final List<PlanReason> reasons;
  bool get canConvert => status != PlanStatus.blocked;
}

/// Formats we can write. JPEG and HEIC are lossy by nature, so they are listed but blocked.
const conversionTargets = [
  ImageFormat.png,
  ImageFormat.tiff,
  ImageFormat.psd,
  ImageFormat.webp,
  ImageFormat.bmp,
  ImageFormat.gif,
  ImageFormat.jpeg,
  ImageFormat.heic,
];

bool targetKeepsDpi(ImageFormat t) =>
    t == ImageFormat.png || t == ImageFormat.tiff || t == ImageFormat.psd || t == ImageFormat.bmp;

bool targetKeepsIcc(ImageFormat t) =>
    t == ImageFormat.png || t == ImageFormat.tiff || t == ImageFormat.psd || t == ImageFormat.webp;

/// Uncompressed size above which Android is likely to stop the app for using too much memory.
const maxRasterBytes = 400 * 1024 * 1024;

bool _tooLarge(ImageReport r, ImageFormat target) {
  final w = r.width ?? 0, h = r.height ?? 0;
  final channels = (r.colorModel == ColorModel.gray ? 1 : 3) + (r.hasAlpha ? 1 : 0);
  if (w * h * channels * ((r.bitDepth ?? 8) > 8 ? 2 : 1) > maxRasterBytes) return true;
  return switch (target) {
    ImageFormat.webp => w > 16383 || h > 16383 || w * h > 40000000, // the encoder needs a lot of memory
    ImageFormat.psd => w > 30000 || h > 30000,
    ImageFormat.gif => w > 65535 || h > 65535,
    _ => false,
  };
}

TargetPlan planConversion(ImageReport r, ImageFormat target) {
  TargetPlan blocked(PlanReason why) => TargetPlan(PlanStatus.blocked, [why]);

  if (target == r.format) return blocked(PlanReason.sameFormat);
  if (target == ImageFormat.jpeg || target == ImageFormat.heic) return blocked(PlanReason.lossyTarget);
  if (r.colorModel == ColorModel.cmyk) return blocked(PlanReason.cmyk);
  if (r.colorModel == ColorModel.other) return blocked(PlanReason.colorModel);
  if (r.noComposite) return blocked(PlanReason.noComposite);
  if (r.frames > 1) return blocked(PlanReason.animated);
  final depth = r.bitDepth ?? 8;
  if (depth > 16 || (depth > 8 && depth < 16)) return blocked(PlanReason.unsupportedDepth);
  if (r.unsupportedVariant) return blocked(PlanReason.unsupportedVariant);
  if (depth == 16 && target != ImageFormat.png && target != ImageFormat.tiff && target != ImageFormat.psd) {
    return blocked(PlanReason.depthTooHigh);
  }
  if (_tooLarge(r, target)) return blocked(PlanReason.tooLarge);

  final grayIccInRgb = r.colorModel == ColorModel.gray && target == ImageFormat.webp;
  final notes = <PlanReason>[
    if (r.hasLayers) PlanReason.flattened,
    if (target == ImageFormat.gif) PlanReason.gifPalette,
    if (target == ImageFormat.bmp && r.hasAlpha) PlanReason.bmpAlpha,
    if (r.format == ImageFormat.jpeg) PlanReason.lossySource,
    if (r.format == ImageFormat.heic) PlanReason.platformDecoded,
    if (r.unusedChannels) PlanReason.unusedChannels,
    if (r.specialColor) PlanReason.specialColor,
    if (r.dpi != null && !targetKeepsDpi(target)) PlanReason.metaDpiLost,
    if (r.hasIcc && (!targetKeepsIcc(target) || grayIccInRgb)) PlanReason.metaIccLost,
  ];
  return TargetPlan(notes.isEmpty ? PlanStatus.ok : PlanStatus.note, notes);
}
