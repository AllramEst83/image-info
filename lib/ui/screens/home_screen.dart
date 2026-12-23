import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../recents/recents_store.dart';
import '../format.dart';
import '../widgets/common.dart';
import 'details_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final f = await FilePicker.pickFile();
    if (f == null || f.path == null || !context.mounted) return;
    ref.read(recentsProvider.notifier).add(f.path!, f.name, File(f.path!).lengthSync());
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: f.path!, name: f.name)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final recents = ref.watch(recentsProvider);
    return Scaffold(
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
      body: ListView(
        padding: listPadding(context, const EdgeInsets.fromLTRB(16, 8, 16, 32)),
        children: [
          Card(
            color: cs.primaryContainer,
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(children: [
                Icon(Icons.image_search, size: 56, color: cs.onPrimaryContainer),
                const SizedBox(height: 12),
                Text(l.openImageHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onPrimaryContainer)),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: () => _pick(context, ref),
                  icon: const Icon(Icons.folder_open),
                  label: Text(l.openImage),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 24),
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
          else
            for (final r in recents)
              Card(
                elevation: 0,
                color: cs.surfaceContainer,
                child: ListTile(
                  leading: _RecentThumb(r.path),
                  title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(formatBytesShort(r.size, l.localeName)),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: r.path, name: r.name))),
                ),
              ),
        ],
      ),
    );
  }
}

class _RecentThumb extends StatelessWidget {
  const _RecentThumb(this.path);
  final String path;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lower = path.toLowerCase();
    final decodable = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'].any(lower.endsWith);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 48,
        height: 48,
        child: decodable
            ? Image(
                image: ResizeImage(FileImage(File(path)), width: 96),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
              )
            : ColoredBox(color: cs.surfaceContainerHighest, child: const Icon(Icons.image_outlined)),
      ),
    );
  }
}
