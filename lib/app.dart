import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n/app_localizations.dart';
import 'platform/incoming_file_channel.dart';
import 'recents/recents_store.dart';
import 'settings/settings.dart';
import 'ui/screens/details_screen.dart';
import 'ui/screens/home_screen.dart';

final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

class ImageInfoApp extends ConsumerStatefulWidget {
  const ImageInfoApp({super.key});

  @override
  ConsumerState<ImageInfoApp> createState() => _ImageInfoAppState();
}

class _ImageInfoAppState extends ConsumerState<ImageInfoApp> {
  @override
  void initState() {
    super.initState();
    IncomingFileChannel(
      (f) => _whenReady(() {
        ref.read(recentsProvider.notifier).add(f.path, f.name, f.size);
        messengerKey.currentState?.clearSnackBars();
        // Replace an image that is already open instead of stacking screens in memory.
        navigatorKey.currentState
          ?..popUntil((r) => r.isFirst)
          ..push(MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: f.path, name: f.name)));
      }),
      onLoading: () => _whenReady(() => _message((l) => l.incomingLoading, const Duration(minutes: 5))),
      onError: () => _whenReady(() => _message((l) => l.incomingFailed, const Duration(seconds: 6))),
    ).start();
  }

  // The Navigator may not exist yet on a cold start from an intent.
  void _whenReady(void Function() action) {
    WidgetsBinding.instance.addPostFrameCallback((_) => action());
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _message(String Function(AppLocalizations) text, Duration duration) {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    messengerKey.currentState
      ?..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(text(AppLocalizations.of(context))), duration: duration));
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    const seed = Color(0xFF3F6FD8);
    return DynamicColorBuilder(builder: (lightDyn, darkDyn) {
      ColorScheme scheme(Brightness b, ColorScheme? dyn) =>
          (s.dynamicColor && dyn != null) ? dyn.harmonized() : ColorScheme.fromSeed(seedColor: seed, brightness: b);
      ThemeData theme(Brightness b, ColorScheme? dyn) => ThemeData(
            useMaterial3: true,
            colorScheme: scheme(b, dyn),
            visualDensity: VisualDensity.standard,
          );
      return MaterialApp(
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: messengerKey,
        onGenerateTitle: (c) => AppLocalizations.of(c).appName,
        theme: theme(Brightness.light, lightDyn),
        darkTheme: theme(Brightness.dark, darkDyn),
        themeMode: s.themeMode,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const HomeScreen(),
      );
    });
  }
}
