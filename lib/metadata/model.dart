import 'dart:typed_data';

import '../core/format_detector.dart';

enum ColorModel { rgb, gray, cmyk, other }

enum GroupId { file, image, resolution, color, camera, location, authoring, text, animation, advanced }

enum EntryKind { text, bool, bytes, dateTime, mono }

/// One label/value row. [id] is a stable key the UI maps to a localized label;
/// when [label] is set (raw tags such as PNG text keys) it is shown as-is.
class MetadataEntry {
  const MetadataEntry(this.id, this.value, {this.label, this.kind = EntryKind.text, this.raw});
  final String id;
  final String value;
  final String? label;
  final EntryKind kind;
  final String? raw;
}

class MetadataGroup {
  MetadataGroup(this.id);
  final GroupId id;
  final List<MetadataEntry> entries = [];
  void add(String id, Object? value, {String? label, EntryKind kind = EntryKind.text}) {
    if (value == null) return;
    final s = value.toString().trim();
    if (s.isEmpty) return;
    entries.add(MetadataEntry(id, s, label: label, kind: kind));
  }
}

enum LayerKind { pixel, group, text, adjustment, smartObject, fill, shape }

class ChannelRef {
  const ChannelRef(this.id, this.offset, this.length);
  final int id;
  final int offset; // absolute file offset of the 2-byte compression field
  final int length;
}

/// A layer's painted mask: where it lies and what counts outside of it (0 hides, 255 shows).
class LayerMask {
  const LayerMask(this.left, this.top, this.right, this.bottom, this.outside);
  final int left, top, right, bottom, outside;
}

class LayerNode {
  LayerNode({
    required this.index,
    required this.name,
    required this.kind,
    required this.visible,
    required this.opacity,
    required this.blendMode,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.clipping = false,
    this.fillOpacity,
    this.hasMask = false,
    this.mask,
    this.inexact = false,
    this.transparencyLocked = false,
    this.open = true,
    this.channels = const [],
    List<LayerNode>? children,
  }) : children = children ?? [];

  /// Position in the file's layer list; used to look up thumbnails. -1 for groups' dividers.
  final int index;
  final String name;
  final LayerKind kind;
  final bool visible;
  final int opacity; // 0-255
  final String blendMode;
  final int left, top, right, bottom;
  final bool clipping;
  final int? fillOpacity; // 0-255
  final bool hasMask;

  /// Null when there is no painted mask, or it is switched off.
  final LayerMask? mask;

  /// Has effects or a vector mask, which only the app that made it can draw.
  final bool inexact;
  final bool transparencyLocked;
  final bool open;
  final List<ChannelRef> channels;
  final List<LayerNode> children;

  int get width => right - left;
  int get height => bottom - top;
  int get opacityPercent => (opacity * 100 / 255).round();

  int get totalCount => children.fold(1, (n, c) => n + c.totalCount);
}

class ImageReport {
  ImageReport({
    required this.path,
    required this.name,
    required this.size,
    required this.format,
    this.modified,
    this.width,
    this.height,
    this.dpiX,
    this.dpiY,
    required this.groups,
    this.layers = const [],
    this.previewPng,
    this.warnings = const [],
    this.psdDepth,
    this.psdMode,
    this.bitDepth,
    this.hasAlpha = false,
    this.colorModel = ColorModel.rgb,
    this.frames = 1,
    this.orientation = 1,
    this.noComposite = false,
    this.unsupportedVariant = false,
    this.unusedChannels = false,
    this.specialColor = false,
  });

  final String path;
  final String name;
  final int size;
  final ImageFormat format;
  final DateTime? modified;
  final int? width, height;
  final double? dpiX, dpiY;
  final List<MetadataGroup> groups;
  final List<LayerNode> layers; // top-level, top to bottom
  /// Decoded preview for formats Flutter cannot show itself (TIFF, PSD).
  final Uint8List? previewPng;
  final List<String> warnings;
  final int? psdDepth;
  final int? psdMode;
  final int? bitDepth;
  final bool hasAlpha;
  final ColorModel colorModel;
  final int frames;

  /// EXIF/TIFF orientation (1-8). [width] and [height] are already the upright size.
  final int orientation;
  final bool noComposite, unsupportedVariant, unusedChannels, specialColor;

  bool get hasIcc => groups.any((g) => g.id == GroupId.color && g.entries.any((e) => e.id == 'icc_version'));
  bool get hasLayers => layers.isNotEmpty;
  int get layerCount => layers.fold(0, (n, l) => n + l.totalCount);
  double? get dpi => dpiX ?? dpiY;
}

/// Partial output of one extractor, merged by the service.
class Extraction {
  final Map<GroupId, MetadataGroup> groups = {};
  int? width, height;
  double? dpiX, dpiY;
  final List<String> warnings = [];

  /// Facts the converter needs to decide which targets are possible.
  int? bitDepth;
  bool hasAlpha = false;
  ColorModel colorModel = ColorModel.rgb;
  int frames = 1;
  int orientation = 1;

  /// PSD saved without a usable merged image.
  bool noComposite = false;

  /// A valid file, but stored in a way the converter can't read exactly.
  bool unsupportedVariant = false;

  /// Has channels that are neither colour nor transparency (saved selections, spot colours).
  bool unusedChannels = false;

  /// Colours depend on gamma/primaries tags that conversion can't carry over.
  bool specialColor = false;

  /// Replaces an entry that a later part of the file corrects.
  void replace(GroupId g, String id, String value, {EntryKind kind = EntryKind.text}) {
    final list = group(g).entries;
    final i = list.indexWhere((e) => e.id == id);
    final entry = MetadataEntry(id, value, kind: kind);
    i < 0 ? list.add(entry) : list[i] = entry;
  }

  MetadataGroup group(GroupId id) => groups.putIfAbsent(id, () => MetadataGroup(id));
}
