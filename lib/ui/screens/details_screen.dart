import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/labels.dart';
import '../../metadata/metadata_service.dart';
import '../../metadata/model.dart';
import '../../settings/settings.dart';
import '../widgets/entry_text.dart';
import 'convert_tab.dart';
import 'layers_tab.dart';
import 'metadata_tab.dart';
import 'overview_tab.dart';
import 'print_tab.dart';

typedef FileKey = ({String path, String name});

final reportProvider = FutureProvider.autoDispose.family<ImageReport, FileKey>(
  (ref, key) {
    final job = startAnalysis(key.path, key.name);
    ref.onDispose(job.cancel);
    return job.result;
  },
  // A file that can't be read won't get better: show the error at once.
  retry: (_, _) => null,
);

class DetailsScreen extends ConsumerWidget {
  const DetailsScreen({super.key, required this.path, required this.name});
  final String path, name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final report = ref.watch(reportProvider((path: path, name: name)));
    return report.when(
      loading: () => Scaffold(
        appBar: AppBar(title: Text(name)),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(l.loading),
          ]),
        ),
      ),
      error: (e, _) {
        final msg = e is UnsupportedImageException
            ? switch (e.reason) { 'empty' => l.errorEmpty, 'damaged' => l.errorDamaged, _ => l.errorUnknown }
            : l.errorGeneric;
        return Scaffold(
          appBar: AppBar(title: Text(name)),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.broken_image_outlined, size: 56, color: Theme.of(context).colorScheme.error),
                const SizedBox(height: 16),
                Text(msg, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(l.tryAgain)),
              ]),
            ),
          ),
        );
      },
      data: (r) => _Loaded(r),
    );
  }
}

class _Loaded extends ConsumerWidget {
  const _Loaded(this.report);
  final ImageReport report;

  String _asText(AppLocalizations l, AppSettings s) {
    final b = StringBuffer('${report.name}\n');
    for (final g in report.groups) {
      b.writeln('\n[${groupTitle(l, g.id.name)}]');
      for (final e in g.entries) {
        final label = e.label ?? entryLabel(l, e.id) ?? e.id;
        b.writeln('$label: ${displayValue(l, e)}');
      }
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final hasLayers = report.hasLayers;
    final canPrint = report.width != null && report.height != null;
    final tabs = <(String, Widget)>[
      (l.tabOverview, OverviewTab(report: report)),
      (l.tabMetadata, MetadataTab(report: report)),
      if (hasLayers) (l.tabLayers, LayersTab(report: report)),
      if (canPrint) (l.tabPrint, PrintTab(report: report)),
      (l.tabConvert, ConvertTab(report: report)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(report.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: l.share,
              icon: const Icon(Icons.ios_share),
              onPressed: () => SharePlus.instance.share(ShareParams(text: _asText(l, s))),
            ),
          ],
          bottom: TabBar(
            isScrollable: tabs.length > 3,
            tabAlignment: tabs.length > 3 ? TabAlignment.start : null,
            tabs: [for (final t in tabs) Tab(text: t.$1)],
          ),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
    );
  }
}
