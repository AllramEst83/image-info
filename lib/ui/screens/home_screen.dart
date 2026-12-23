import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../recents/recents_store.dart';
import '../format.dart';
import '../layout.dart';
import '../open_image.dart';
import '../widgets/common.dart';
import 'details_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final recents = ref.watch(recentsProvider);
    final layout = PaneLayout.of(context);
    void open(RecentFile r) => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: r.path, name: r.name)));

    final openCard = Card(
      color: cs.primaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.image_search, size: 56, color: cs.onPrimaryContainer),
          const SizedBox(height: 12),
          Text(l.openImageHint, textAlign: TextAlign.center, style: TextStyle(color: cs.onPrimaryContainer)),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => pickImage(context, ref),
            icon: const Icon(Icons.folder_open),
            label: Text(l.openImage),
          ),
        ]),
      ),
    );

    final recentSection = <Widget>[
      Row(children: [
        Expanded(child: Text(l.recentFiles, style: Theme.of(context).textTheme.titleMedium)),
        if (recents.isNotEmpty)
          TextButton(onPressed: () => ref.read(recentsProvider.notifier).clear(), child: Text(l.clearRecents)),
      ]),
      const SizedBox(height: 4),
      if (recents.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Center(child: Text(l.noRecents, style: TextStyle(color: cs.onSurfaceVariant))),
        )
      else if (layout == PaneLayout.single)
        for (final r in recents)
          Card(
            elevation: 0,
            color: cs.surfaceContainer,
            child: ListTile(
              leading: _RecentThumb(r.path),
              title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text(formatBytesShort(r.size, l.localeName)),
              onTap: () => open(r),
            ),
          )
      else
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 220,
            mainAxisExtent: 150 + MediaQuery.textScalerOf(context).scale(56),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: recents.length,
          itemBuilder: (context, i) => _RecentTile(recents[i], onTap: () => open(recents[i])),
        ),
    ];

    final body = layout == PaneLayout.sideBySide
        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 340,
              child: SingleChildScrollView(
                  padding: listPadding(context, const EdgeInsets.fromLTRB(16, 8, 0, 16)), child: openCard),
            ),
            Expanded(
              child: ListView(
                  padding: listPadding(context, const EdgeInsets.fromLTRB(24, 8, 24, 32)), children: recentSection),
            ),
          ])
        : ListView(
            padding: listPadding(context, const EdgeInsets.fromLTRB(16, 8, 16, 32)),
            children: [openCard, const SizedBox(height: 24), ...recentSection],
          );

    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.keyO, control: true): () => pickImage(context, ref)},
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: Text(l.appName),
            actions: [
              IconButton(
                tooltip: l.settings,
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
              ),
            ],
          ),
          body: SafeArea(bottom: false, child: body),
        ),
      ),
    );
  }
}

class _RecentTile extends StatelessWidget {
  const _RecentTile(this.file, {required this.onTap});
  final RecentFile file;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: cs.surfaceContainer,
      child: InkWell(
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _RecentThumb(file.path, size: null)),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodyMedium),
              Text(formatBytesShort(file.size, AppLocalizations.of(context).localeName),
                  maxLines: 1, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _RecentThumb extends StatelessWidget {
  const _RecentThumb(this.path, {this.size = 48});
  final String path;

  /// Null fills the space it gets.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lower = path.toLowerCase();
    final decodable = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'].any(lower.endsWith);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size == null ? 0 : 8),
      child: SizedBox(
        width: size ?? double.infinity,
        height: size ?? double.infinity,
        child: decodable
            ? Image(
                image: ResizeImage(FileImage(File(path)), width: size == null ? 440 : 96),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
              )
            : ColoredBox(color: cs.surfaceContainerHighest, child: const Icon(Icons.image_outlined)),
      ),
    );
  }
}
