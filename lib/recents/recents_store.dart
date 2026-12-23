import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../settings/settings.dart';

class RecentFile {
  RecentFile(this.path, this.name, this.size, this.opened);
  final String path, name;
  final int size;
  final int opened;

  Map<String, Object> toJson() => {'path': path, 'name': name, 'size': size, 'opened': opened};
  static RecentFile fromJson(Map<String, dynamic> j) =>
      RecentFile(j['path'] as String, j['name'] as String, j['size'] as int, j['opened'] as int);
}

/// The app's own cache folder, set in main().
final cacheDirProvider = Provider<Directory>((ref) => throw UnimplementedError());

final recentsProvider = NotifierProvider<RecentsController, List<RecentFile>>(RecentsController.new);

class RecentsController extends Notifier<List<RecentFile>> {
  static const _max = 10;
  late final _p = ref.read(prefsProvider);

  @override
  List<RecentFile> build() {
    final list = _load();
    _removeLeftovers(list.map((r) => r.path).toSet());
    return list;
  }

  List<RecentFile> _load() {
    final raw = _p.getString('recent_files');
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List)
          .map((e) => RecentFile.fromJson(e as Map<String, dynamic>))
          .where((r) => File(r.path).existsSync())
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  void add(String path, String name, int size) {
    if (!ref.read(settingsProvider).keepRecents) return;
    final next = [
      RecentFile(path, name, size, DateTime.now().millisecondsSinceEpoch),
      // Every open makes a new copy, so the same image is recognized by name and size.
      ...state.where((r) => r.path != path && !(r.name == name && r.size == size)),
    ];
    for (final old in state) {
      if (!next.any((r) => r.path == old.path)) _deleteIfCached(old.path);
    }
    for (final old in next.skip(_max)) {
      _deleteIfCached(old.path);
    }
    state = next.take(_max).toList();
    _save();
  }

  void clear() {
    for (final r in state) {
      _deleteIfCached(r.path);
    }
    state = [];
    _save();
  }

  void _save() => _p.setString('recent_files', jsonEncode(state.map((e) => e.toJson()).toList()));

  /// Deletes copies from earlier sessions that nothing refers to any more: converted files,
  /// half-finished copies, and images opened while recent files were turned off.
  void _removeLeftovers(Set<String> recent) {
    // The same file can be spelled in several ways, so compare where paths really lead.
    final keep = {for (final p in recent) _real(p)};
    // Recent enough to belong to the file that is being opened right now.
    final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
    final cache = ref.read(cacheDirProvider);
    for (final name in ['incoming', 'converted', 'file_picker']) {
      final dir = Directory('${cache.path}${Platform.pathSeparator}$name');
      try {
        if (!dir.existsSync()) continue;
        for (final f in dir.listSync(recursive: true, followLinks: false).whereType<File>()) {
          if (!keep.contains(_real(f.path)) && f.lastModifiedSync().isBefore(cutoff)) _deleteIfCached(f.path);
        }
      } catch (_) {
        // Cleaning up is optional; Android also clears the cache when space runs low.
      }
    }
  }

  static String _real(String path) {
    try {
      return File(path).resolveSymbolicLinksSync();
    } catch (_) {
      return path;
    }
  }

  // Only ever delete our own cached copies, never a user's original file. Links are resolved
  // first, so the check is about where the file really is and not what its path looks like.
  void _deleteIfCached(String path) {
    try {
      final cache = ref.read(cacheDirProvider).resolveSymbolicLinksSync();
      final real = File(path).resolveSymbolicLinksSync();
      if (real.startsWith('$cache${Platform.pathSeparator}')) File(real).deleteSync();
    } catch (_) {}
  }
}
