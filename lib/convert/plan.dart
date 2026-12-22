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
  flattened,
  gifPalette,
  bmpAlpha,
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

TargetPlan planConversion(ImageReport r, ImageFormat target) {
  PlanStatus blocked(PlanReason why) => PlanStatus.blocked;
  List<PlanReason> one(PlanReason why) => [why];

  if (target == r.format) return TargetPlan(blocked(PlanReason.sameFormat), one(PlanReason.sameFormat));
  if (target == ImageFormat.jpeg || target == ImageFormat.heic) {
    return TargetPlan(PlanStatus.blocked, one(PlanReason.lossyTarget));
  }
  if (r.colorModel == ColorModel.cmyk) return TargetPlan(PlanStatus.blocked, one(PlanReason.cmyk));
  if (r.colorModel == ColorModel.other) return TargetPlan(PlanStatus.blocked, one(PlanReason.colorModel));
  if (r.frames > 1) return TargetPlan(PlanStatus.blocked, one(PlanReason.animated));
  final depth = r.bitDepth ?? 8;
  if (depth > 16) return TargetPlan(PlanStatus.blocked, one(PlanReason.unsupportedDepth));
  if (depth == 16 && target != ImageFormat.png && target != ImageFormat.tiff && target != ImageFormat.psd) {
    return TargetPlan(PlanStatus.blocked, one(PlanReason.depthTooHigh));
  }

  final notes = <PlanReason>[];
  if (r.hasLayers) notes.add(PlanReason.flattened);
  if (target == ImageFormat.gif) notes.add(PlanReason.gifPalette);
  if (target == ImageFormat.bmp && r.hasAlpha) notes.add(PlanReason.bmpAlpha);
  if ((r.dpiX ?? r.dpiY) != null && !targetKeepsDpi(target)) notes.add(PlanReason.metaDpiLost);
  if (!targetKeepsIcc(target)) notes.add(PlanReason.metaIccLost);
  return TargetPlan(notes.isEmpty ? PlanStatus.ok : PlanStatus.note, notes);
}
