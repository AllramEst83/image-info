import 'dart:math';

import 'package:flutter/widgets.dart';

import 'widgets/common.dart';

/// How a screen divides its space. Based on the window and not the device, so a tablet in
/// split screen or an unfolded phone also gets the layout that fits.
enum PaneLayout {
  /// One thing at a time.
  single,

  /// Image above, details below (tablet held upright).
  stacked,

  /// Image and details next to each other.
  sideBySide;

  static PaneLayout of(BuildContext context) => forSize(MediaQuery.sizeOf(context));

  /// Whether both arrangements fit, so the user can choose.
  static bool canSwitch(Size s) => forSize(s) != single && s.width >= 720 && s.height >= 600;

  static PaneLayout forSize(Size s) {
    // The height limits keep a phone on its side in the single layout.
    if (s.width >= 840 && s.height >= 480 && (s.width > s.height || s.height < 840)) return sideBySide;
    if (s.width >= 600 && s.height >= 840) return stacked;
    return single;
  }
}

/// [listPadding] that also keeps lines of text and controls from stretching across a wide window.
EdgeInsets readablePadding(BuildContext context, EdgeInsets base, {double maxWidth = 720}) {
  final side = max(0.0, (MediaQuery.sizeOf(context).width - maxWidth) / 2);
  return listPadding(context, base + EdgeInsets.symmetric(horizontal: side));
}
