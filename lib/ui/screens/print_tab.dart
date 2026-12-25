import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/labels.dart';
import '../../metadata/model.dart';
import '../../print/print_calculator.dart';
import '../../settings/settings.dart';
import '../format.dart';
import '../widgets/common.dart';
import '../widgets/image_viewer.dart';
import '../widgets/kv_row.dart';

enum _Filter { all, good, poor }

class PrintTab extends ConsumerStatefulWidget {
  const PrintTab({super.key, required this.report, this.selection});
  final ImageReport report;

  /// Set when the image is on screen too, so a tapped size can be shown on it.
  final ViewerSelection? selection;

  @override
  ConsumerState<PrintTab> createState() => _PrintTabState();
}

class _PrintTabState extends ConsumerState<PrintTab> with AutomaticKeepAliveClientMixin {
  FitMode? _mode;
  _Filter _filter = _Filter.all;
  final _cw = TextEditingController();
  final _ch = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  void _toggle(PrintResult r) {
    final s = widget.selection!;
    s.print = _isSelected(r) ? null : r;
  }

  bool _isSelected(PrintResult r) => widget.selection?.print?.name == r.name;

  /// The selected size was calculated for another fit mode or custom size: work it out again.
  void _refreshSelection() {
    final old = widget.selection?.print;
    if (old == null) return;
    final custom = old.name == AppLocalizations.of(context).printCustom;
    widget.selection!.print = custom ? _custom() : _evaluate(old.name, old.widthMm, old.heightMm, named: old.named);
  }

  PrintResult _evaluate(String name, double wMm, double hMm, {bool named = true}) {
    final s = ref.read(settingsProvider);
    return evaluate(
        imgW: widget.report.width!,
        imgH: widget.report.height!,
        name: name,
        named: named,
        paperWmm: wMm,
        paperHmm: hMm,
        mode: _mode ?? s.fitMode,
        thresholds: s.thresholds);
  }

  /// Custom size, entered in the selected unit. Null while it isn't valid.
  PrintResult? _custom() {
    final w = double.tryParse(_cw.text.replaceAll(',', '.')), h = double.tryParse(_ch.text.replaceAll(',', '.'));
    if (w == null || h == null || w <= 0 || h <= 0 || !w.isFinite || !h.isFinite) return null;
    final f = ref.read(settingsProvider).units == Units.metric ? 10.0 : 25.4;
    return _evaluate(AppLocalizations.of(context).printCustom, w * f, h * f);
  }

  @override
  void dispose() {
    _cw.dispose();
    _ch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final selection = widget.selection;
    if (selection == null) return _content(context);
    return ListenableBuilder(listenable: selection, builder: (context, _) => _content(context));
  }

  Widget _content(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;
    final mode = _mode ?? s.fitMode;
    final w = widget.report.width!, h = widget.report.height!;
    final results = [
      for (final p in allPapers.where((p) => s.sets.contains(p.set)))
        _evaluate(p.name, p.widthMm, p.heightMm, named: p.named)
    ]..sort((a, b) => (a.widthMm * a.heightMm).compareTo(b.widthMm * b.heightMm));
    final shown = results.where((r) => switch (_filter) {
          _Filter.all => true,
          _Filter.good => r.rating.index <= Rating.good.index,
          _Filter.poor => r.rating == Rating.poor,
        }).toList();

    final custom = _custom();
    // Speak up only once both fields are filled in.
    final customInvalid = custom == null && _cw.text.trim().isNotEmpty && _ch.text.trim().isNotEmpty;
    final unit = s.units == Units.metric ? l.unitCm : l.unitIn;

    Widget maxRow(Rating r, int dpi) {
      final (wm, hm) = maxSizeMm(w, h, dpi);
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 112),
            child: Align(alignment: Alignment.centerLeft, widthFactor: 1, child: RatingChip(r)),
          ),
          const SizedBox(width: 8),
          Expanded(
            // Side by side when there is room, below each other with large text.
            child: Wrap(alignment: WrapAlignment.spaceBetween, spacing: 8, children: [
              Text(formatSize(l, wm, hm, s.units), style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(l.printAtDpi(dpi), style: TextStyle(color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
      );
    }

    return ListView(
      padding: listPadding(context),
      children: [
        SectionCard(
          icon: Icons.straighten,
          title: l.printMaxSizes,
          child: Column(children: [
            KvRow(entryLabel(l, 'dimensions')!, '$w × $h px'),
            maxRow(Rating.excellent, s.excellent),
            maxRow(Rating.good, s.good),
            maxRow(Rating.fair, s.fair),
            const SizedBox(height: 8),
            Text(l.printNote, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        SegmentedButton<FitMode>(
          segments: [
            ButtonSegment(value: FitMode.fill, label: Text(l.printFill), icon: const Icon(Icons.crop)),
            ButtonSegment(value: FitMode.fit, label: Text(l.printFit), icon: const Icon(Icons.fit_screen_outlined)),
          ],
          selected: {mode},
          onSelectionChanged: (v) {
            setState(() => _mode = v.first);
            _refreshSelection();
          },
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          for (final f in _Filter.values)
            ChoiceChip(
              label: Text(switch (f) {
                _Filter.all => l.printAll,
                _Filter.good => l.printGoodOnly,
                _Filter.poor => l.printPoorOnly,
              }),
              selected: _filter == f,
              onSelected: (_) => setState(() => _filter = f),
            ),
        ]),
        const SizedBox(height: 8),
        if (widget.selection != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(l.printTapHint, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
        if (shown.isEmpty)
          Padding(padding: const EdgeInsets.all(24), child: Center(child: Text(l.printEmpty))),
        for (final r in shown) _tile(context, l, s, r),
        const SizedBox(height: 8),
        SectionCard(
          icon: Icons.edit_outlined,
          title: l.printCustom,
          child: Column(children: [
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _cw,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '${l.printWidth} ($unit)'),
                  onChanged: (_) {
                    setState(() {});
                    if (widget.selection?.print?.name == l.printCustom) _refreshSelection();
                  },
                ),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('×')),
              Expanded(
                child: TextField(
                  controller: _ch,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '${l.printHeight} ($unit)'),
                  onChanged: (_) {
                    setState(() {});
                    if (widget.selection?.print?.name == l.printCustom) _refreshSelection();
                  },
                ),
              ),
            ]),
            if (customInvalid)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(l.printCustomInvalid, style: TextStyle(color: cs.error)),
              ),
            if (custom != null) ...[const SizedBox(height: 8), _tile(context, l, s, custom, card: false)],
          ]),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, AppLocalizations l, AppSettings s, PrintResult r, {bool card = true}) {
    final cs = Theme.of(context).colorScheme;
    final note = fitNote(l, r);
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(paperTitle(l, r, s.units), style: Theme.of(context).textTheme.titleSmall),
            if (r.named)
              Text(formatSize(l, r.widthMm, r.heightMm, s.units),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            Text('${l.printEffective(r.dpi.round().toString())} · $note',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        RatingChip(r.rating),
      ]),
    );
    final selected = _isSelected(r);
    final tappable = widget.selection == null
        ? content
        : Semantics(selected: selected, button: true, child: InkWell(onTap: () => _toggle(r), child: content));
    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: selected ? cs.secondaryContainer : (card ? cs.surfaceContainer : Colors.transparent),
      margin: EdgeInsets.only(bottom: card ? 8 : 0),
      child: tappable,
    );
  }
}
