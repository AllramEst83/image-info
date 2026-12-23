import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'recents/recents_store.dart';
import 'settings/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final cache = await getTemporaryDirectory();
  runApp(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs), cacheDirProvider.overrideWithValue(cache)],
    child: const ImageInfoApp(),
  ));
}
