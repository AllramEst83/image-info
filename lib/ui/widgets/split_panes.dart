import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';

/// Two panes with a divider that can be dragged, by touch or mouse. Double-tap resets it.
class SplitPanes extends StatefulWidget {
  const SplitPanes({
    super.key,
    required this.axis,
    required this.first,
    required this.second,
    required this.initial,
    required this.fallback,
    required this.onChanged,
    this.firstOnly = false,
  });

  final Axis axis;
  final Widget first, second;

  /// Share of the space for [first], from 0 to 1.
  final double initial, fallback;
  final ValueChanged<double> onChanged;

  /// Hides [second] without disposing it, so running work and scroll positions survive.
  final bool firstOnly;

  @override
  State<SplitPanes> createState() => _SplitPanesState();
}

class _SplitPanesState extends State<SplitPanes> {
  static const _handle = 24.0;
  late double _share = widget.initial;

  @override
  void didUpdateWidget(SplitPanes old) {
    super.didUpdateWidget(old);
    if (old.axis != widget.axis) _share = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sideways = widget.axis == Axis.horizontal;
    return LayoutBuilder(builder: (context, box) {
      final space = max(0.0, (sideways ? box.maxWidth : box.maxHeight) - _handle);
      // Neither pane may become too small to use. An open keyboard can leave less than both
      // minimums; then they simply share.
      final least = min(sideways ? 340.0 : 220.0, space / 2);
      final size = (space * _share).clamp(least, space - least);

      void moveTo(double px, {bool done = false}) {
        if (space <= 0) return;
        setState(() => _share = px.clamp(least, space - least) / space);
        if (done) widget.onChanged(_share);
      }

      void drag(DragUpdateDetails d) {
        final rtl = sideways && Directionality.of(context) == TextDirection.rtl;
        moveTo(size + (rtl ? -d.primaryDelta! : d.primaryDelta!));
      }

      void end(DragEndDetails _) => widget.onChanged(_share);

      final divider = Semantics(
        label: AppLocalizations.of(context).paneResize,
        slider: true,
        value: '${(size / max(space, 1) * 100).round()}%',
        increasedValue: '${((size + 48) / max(space, 1) * 100).round()}%',
        decreasedValue: '${((size - 48) / max(space, 1) * 100).round()}%',
        onIncrease: () => moveTo(size + 48, done: true),
        onDecrease: () => moveTo(size - 48, done: true),
        child: MouseRegion(
          cursor: sideways ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
          child: GestureDetector(
            key: const Key('pane-divider'),
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: sideways ? drag : null,
            onHorizontalDragEnd: sideways ? end : null,
            onVerticalDragUpdate: sideways ? null : drag,
            onVerticalDragEnd: sideways ? null : end,
            onDoubleTap: () => moveTo(space * widget.fallback, done: true),
            child: SizedBox(
              width: sideways ? _handle : null,
              height: sideways ? null : _handle,
              child: Center(
                child: Container(
                  width: sideways ? 4 : 48,
                  height: sideways ? 48 : 4,
                  decoration: BoxDecoration(color: cs.outline, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            ),
          ),
        ),
      );

      final full = widget.firstOnly;
      final extent = full ? space + _handle : size;
      return Flex(direction: widget.axis, children: [
        SizedBox(width: sideways ? extent : null, height: sideways ? null : extent, child: widget.first),
        if (!full) divider,
        Offstage(
          key: const Key('second-pane'),
          offstage: full,
          child: TickerMode(
            enabled: !full,
            child: SizedBox(
              width: sideways ? space - size : box.maxWidth,
              height: sideways ? box.maxHeight : space - size,
              child: widget.second,
            ),
          ),
        ),
      ]);
    });
  }
}
