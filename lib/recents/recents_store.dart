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

final recentsProvider = NotifierProvider<RecentsController, List<RecentFile>>(RecentsController.new);

class RecentsController extends Notifier<List<RecentFile>> {
  static const _max = 10;
  late final _p = ref.read(prefsProvider);

  @override
  List<RecentFile> build() {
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
      ...state.where((r) => r.path != path),
    ];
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

  // Only ever delete our own cached copies, never a user's original file.
  void _deleteIfCached(String path) {
    if (path.contains('${Platform.pathSeparator}cache${Platform.pathSeparator}') ||
        path.contains('/cache/')) {
      try {
        File(path).deleteSync();
      } catch (_) {}
    }
  }
}
