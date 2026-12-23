import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/labels.dart';
import '../../metadata/model.dart';
import '../../print/print_calculator.dart';
import '../../settings/settings.dart';
import '../format.dart';
import '../widgets/common.dart';
import '../widgets/entry_text.dart';
import '../widgets/kv_row.dart';

IconData groupIcon(GroupId id) => switch (id) {
      GroupId.file => Icons.insert_drive_file_outlined,
      GroupId.image => Icons.image_outlined,
      GroupId.resolution => Icons.print_outlined,
      GroupId.color => Icons.palette_outlined,
      GroupId.camera => Icons.photo_camera_outlined,
      GroupId.location => Icons.place_outlined,
      GroupId.authoring => Icons.brush_outlined,
      GroupId.text => Icons.notes,
      GroupId.animation => Icons.burst_mode_outlined,
      GroupId.advanced => Icons.code,
    };

class MetadataTab extends ConsumerWidget {
  const MetadataTab({super.key, required this.report});
  final ImageReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    return ListView(
      padding: listPadding(context),
      children: [for (final g in report.groups) _group(context, l, s, g)],
    );
  }

  Widget _group(BuildContext context, AppLocalizations l, AppSettings s, MetadataGroup g) {
    final rows = <Widget>[];
    var entries = g.entries;
    if (g.id == GroupId.resolution && report.dpi != null && report.width != null) {
      final dpi = report.dpi!;
      final (wMm, hMm) = maxSizeMm(report.width!, report.height!, dpi.round().clamp(1, 100000));
      entries = [...entries, MetadataEntry('print_size', formatSize(l, wMm, hMm, s.units))];
    }
    for (final e in entries) {
      rows.add(KvRow(
        e.label ?? entryLabel(l, e.id) ?? e.id,
        displayValue(l, e),
        mono: e.kind == EntryKind.mono,
      ));
    }
    if (g.id == GroupId.location) {
      final c = g.entries.where((e) => e.id == 'coordinates').firstOrNull;
      if (c != null) {
        rows.add(Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: Text(l.openInMaps),
            onPressed: () async {
              final uri = Uri.parse('geo:${c.value.replaceAll(' ', '')}?q=${c.value.replaceAll(' ', '')}');
              try {
                await launchUrl(uri);
              } catch (_) {}
            },
          ),
        ));
      }
    }
    final title = groupTitle(l, g.id.name);
    if (g.id == GroupId.advanced) {
      final cs = Theme.of(context).colorScheme;
      return Card(
        elevation: 0,
        color: cs.surfaceContainer,
        margin: const EdgeInsets.only(bottom: 12),
        child: ExpansionTile(
          key: PageStorageKey('adv-${s.showRawKeys}'),
          initiallyExpanded: s.showRawKeys,
          shape: const Border(),
          collapsedShape: const Border(),
          leading: Icon(groupIcon(g.id), color: cs.primary),
          title: Text(title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: rows,
        ),
      );
    }
    return SectionCard(
      icon: groupIcon(g.id),
      title: title,
      child: Column(children: rows),
    );
  }
}
