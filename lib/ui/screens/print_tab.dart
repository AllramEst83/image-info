import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/labels.dart';
import '../../metadata/model.dart';
import '../../print/print_calculator.dart';
import '../../settings/settings.dart';
import '../format.dart';
import '../widgets/common.dart';
import '../widgets/kv_row.dart';

enum _Filter { all, good, poor }

class PrintTab extends ConsumerStatefulWidget {
  const PrintTab({super.key, required this.report});
  final ImageReport report;

  @override
  ConsumerState<PrintTab> createState() => _PrintTabState();
}

class _PrintTabState extends ConsumerState<PrintTab> {
  FitMode? _mode;
  _Filter _filter = _Filter.all;
  final _cw = TextEditingController();
  final _ch = TextEditingController();

  @override
  void dispose() {
    _cw.dispose();
    _ch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;
    final mode = _mode ?? s.fitMode;
    final w = widget.report.width!, h = widget.report.height!;
    final t = s.thresholds;

    final results = [
      for (final p in allPapers.where((p) => s.sets.contains(p.set)))
        evaluate(imgW: w, imgH: h, name: p.name, paperWmm: p.widthMm, paperHmm: p.heightMm, mode: mode, thresholds: t)
    ]..sort((a, b) => (a.widthMm * a.heightMm).compareTo(b.widthMm * b.heightMm));
    final shown = results.where((r) => switch (_filter) {
          _Filter.all => true,
          _Filter.good => r.rating.index <= Rating.good.index,
          _Filter.poor => r.rating == Rating.poor,
        }).toList();

    // Custom size (entered in the selected unit).
    PrintResult? custom;
    final cwv = double.tryParse(_cw.text.replaceAll(',', '.'));
    final chv = double.tryParse(_ch.text.replaceAll(',', '.'));
    if (cwv != null && chv != null && cwv > 0 && chv > 0) {
      final f = s.units == Units.metric ? 10.0 : 25.4;
      custom = evaluate(
          imgW: w, imgH: h, name: l.printCustom, paperWmm: cwv * f, paperHmm: chv * f, mode: mode, thresholds: t);
    }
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
          onSelectionChanged: (v) => setState(() => _mode = v.first),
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
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('×')),
              Expanded(
                child: TextField(
                  controller: _ch,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: '${l.printHeight} ($unit)'),
                  onChanged: (_) => setState(() {}),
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
            Text(r.name, style: Theme.of(context).textTheme.titleSmall),
            Text(formatSize(l, r.widthMm, r.heightMm, s.units),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            Text('${l.printEffective(r.dpi.round().toString())} · $note',
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          ]),
        ),
        RatingChip(r.rating),
      ]),
    );
    if (!card) return content;
    return Card(elevation: 0, color: cs.surfaceContainer, margin: const EdgeInsets.only(bottom: 8), child: content);
  }
}
