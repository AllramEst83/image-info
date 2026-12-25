import '../../core/format_detector.dart';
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

/// Share of the image cropped, or of the paper left empty, that still counts as a normal print.
const _maxWaste = 25.0;

/// Largest paper (by area) that still reaches at least a "good" rating. Sizes that would crop
/// away much of the image are only suggested when nothing fits better.
PrintResult? bestPrint(ImageReport r, AppSettings s) {
  if (r.width == null || r.height == null) return null;
  PrintResult? best, wasteful;
  bool larger(PrintResult a, PrintResult? b) => b == null || a.widthMm * a.heightMm > b.widthMm * b.heightMm;
  for (final p in allPapers.where((p) => s.sets.contains(p.set))) {
    final res = evaluate(
      imgW: r.width!,
      imgH: r.height!,
      name: p.name,
      named: p.named,
      paperWmm: p.widthMm,
      paperHmm: p.heightMm,
      mode: s.fitMode,
      thresholds: s.thresholds,
    );
    if (res.rating.index > Rating.good.index) continue;
    if (res.cropPercent > _maxWaste || res.borderPercent > _maxWaste) {
      if (larger(res, wasteful)) wasteful = res;
    } else if (larger(res, best)) {
      best = res;
    }
  }
  return best ?? wasteful;
}

class OverviewTab extends ConsumerWidget {
  const OverviewTab({super.key, required this.report, this.showPreview = true, this.onShowPrint});
  final ImageReport report;

  /// False when the image is already on screen next to this tab.
  final bool showPreview;
  final VoidCallback? onShowPrint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;

    String? value(GroupId g, String id) {
      final grp = report.groups.where((x) => x.id == g).firstOrNull;
      final e = grp?.entries.where((x) => x.id == id).firstOrNull;
      return e?.value;
    }

    final warnings = <String>[
      for (final w in report.warnings)
        switch (w) {
          'damaged' => l.warnDamaged,
          'no_composite' => l.warnNoComposite,
          'psb' => l.warnPsb,
          'layers_failed' => l.warnLayersFailed,
          'preview_failed' => l.warnPreviewFailed,
          'preview_skipped' => l.warnPreviewSkipped,
          _ => w,
        }
    ];

    final best = bestPrint(report, s);
    final hasPrintTab = report.width != null && report.height != null;

    return ListView(
      padding: listPadding(context),
      children: [
        if (showPreview) ...[ReportPreview(report), const SizedBox(height: 12)],
        for (final w in warnings)
          Card(
            elevation: 0,
            color: cs.tertiaryContainer,
            child: ListTile(
              leading: Icon(Icons.info_outline, color: cs.onTertiaryContainer),
              title: Text(w, style: TextStyle(color: cs.onTertiaryContainer)),
            ),
          ),
        SectionCard(
          icon: Icons.info_outline,
          title: l.tabOverview,
          child: Column(children: [
            KvRow(entryLabel(l, 'format')!, report.format.label),
            if (value(GroupId.image, 'dimensions') != null)
              KvRow(entryLabel(l, 'dimensions')!, value(GroupId.image, 'dimensions')!),
            if (value(GroupId.image, 'megapixels') != null)
              KvRow(entryLabel(l, 'megapixels')!, l.valueMegapixels(value(GroupId.image, 'megapixels')!)),
            KvRow(entryLabel(l, 'file_size')!, formatBytesShort(report.size, l.localeName)),
            if (value(GroupId.resolution, 'dpi') != null)
              KvRow(entryLabel(l, 'dpi')!, l.valueDpi(value(GroupId.resolution, 'dpi')!)),
            if (value(GroupId.image, 'color_mode') != null)
              KvRow(entryLabel(l, 'color_mode')!, value(GroupId.image, 'color_mode')!),
            if (value(GroupId.image, 'bit_depth') != null)
              KvRow(entryLabel(l, 'bit_depth')!, l.valueBits(value(GroupId.image, 'bit_depth')!)),
            if (report.hasLayers)
              KvRow(entryLabel(l, 'layers')!, l.layerCount(int.tryParse(value(GroupId.image, 'layers') ?? '') ?? report.layerCount)),
            if (value(GroupId.authoring, 'software') != null)
              KvRow(entryLabel(l, 'software')!, value(GroupId.authoring, 'software')!),
          ]),
        ),
        if (hasPrintTab)
          SectionCard(
            icon: Icons.print_outlined,
            title: l.bestPrint,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (best == null)
                Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(l.bestPrintNone))
              else
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(paperTitle(l, best, s.units), style: Theme.of(context).textTheme.titleMedium),
                        Text(
                            [
                              if (best.named) formatSize(l, best.widthMm, best.heightMm, s.units),
                              l.printEffective(best.dpi.round().toString()),
                              fitNote(l, best),
                            ].join(' · '),
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    RatingChip(best.rating),
                  ]),
                ),
              TextButton.icon(
                icon: const Icon(Icons.arrow_forward),
                label: Text(l.viewPrintSizes),
                onPressed: onShowPrint,
              ),
            ]),
          ),
      ],
    );
  }
}
