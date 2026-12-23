import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/core/worker.dart';
import 'package:imageinfo/l10n/app_localizations.dart';
import 'package:imageinfo/metadata/metadata_service.dart';
import 'package:imageinfo/metadata/model.dart';
import 'package:imageinfo/print/print_calculator.dart';
import 'package:imageinfo/recents/recents_store.dart';
import 'package:imageinfo/settings/settings.dart';
import 'package:imageinfo/ui/screens/convert_tab.dart';
import 'package:imageinfo/ui/screens/details_screen.dart';
import 'package:imageinfo/ui/screens/overview_tab.dart';
import 'package:imageinfo/ui/screens/print_tab.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

late Directory tmp;
late SharedPreferences prefs;

List<Override> get overrides =>
    [prefsProvider.overrideWithValue(prefs), cacheDirProvider.overrideWithValue(tmp)];

Widget app(Widget body, {double scale = 1, double navigationBar = 0}) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale), padding: EdgeInsets.only(bottom: navigationBar)),
          child: child!,
        ),
        home: Scaffold(body: body),
      ),
    );

ImageReport fake({int w = 4000, int h = 3000, String path = 'x.jpg', ImageFormat format = ImageFormat.jpeg}) => ImageReport(
    path: path, name: 'a.${format.name}', size: 10, format: format, width: w, height: h, groups: [], bitDepth: 8);

void phone(WidgetTester t) {
  t.view.physicalSize = const Size(384, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('imageinfo_ui');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('an unreadable file gives its error at once', () async {
    final f = File('${tmp.path}/junk')..writeAsBytesSync(List.filled(64, 7));
    final c = ProviderContainer(overrides: overrides);
    addTearDown(c.dispose);
    final sub = c.listen(reportProvider((path: f.path, name: 'junk')), (_, _) {});
    final clock = Stopwatch()..start();
    while (sub.read().isLoading && clock.elapsed.inSeconds < 10) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(sub.read().error, isA<UnsupportedImageException>());
    expect(clock.elapsed.inSeconds, lessThan(5));
  });

  group('worker', () {
    test('returns values and errors', () async {
      expect(await Worker(() => 42).result, 42);
      await expectLater(Worker<int>(() => throw UnsupportedImageException('empty')).result,
          throwsA(isA<UnsupportedImageException>()));
    });
    test('stops an endless loop on timeout and on cancel', () async {
      await expectLater(Worker<int>(_forever, timeout: const Duration(milliseconds: 300)).result,
          throwsA(isA<WorkerException>().having((e) => e.reason, 'reason', 'timeout')));
      final w = Worker<int>(_forever);
      Future<void>.delayed(const Duration(milliseconds: 100), w.cancel);
      await expectLater(w.result, throwsA(isA<WorkerException>().having((e) => e.reason, 'reason', 'cancelled')));
    });
  });

  group('convert tab', () {
    testWidgets('saves once, with the type of the result, and forgets it when the target changes', (t) async {
      phone(t);
      final src = File('${tmp.path}/a.bmp')..writeAsBytesSync(img.encodeBmp(img.Image(width: 4, height: 4)));
      final saves = <Map<Object?, Object?>>[];
      final m = t.binding.defaultBinaryMessenger;
      m.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
      m.setMockMethodCallHandler(const MethodChannel('imageinfo/files'), (c) async {
        saves.add(c.arguments as Map);
        return {'uri': 'u', 'location': 'Pictures/Image Info'};
      });
      await t.pumpWidget(app(ConvertTab(report: fake(w: 4, h: 4, path: src.path, format: ImageFormat.bmp))));
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(ConvertTab)));

      final convert = find.widgetWithText(FilledButton, l.convertAction);
      await t.scrollUntilVisible(convert, 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.runAsync(() async {
        await t.tap(convert);
        for (var i = 0; i < 100 && find.text(l.convDone).evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump();
        }
      });
      final save = find.text(l.convSave);
      await t.scrollUntilVisible(save, 200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.tap(save, warnIfMissed: false);
      await t.pumpAndSettle();
      expect(saves, hasLength(1));
      expect(saves.single['mime'], 'image/png');
      expect(saves.single['name'], 'a.png');

      await t.scrollUntilVisible(find.text('PSD'), -200, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.text('PSD'));
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).first, const Offset(0, -3000));
      await t.pumpAndSettle();
      expect(find.text(l.convDone), findsNothing);
    });

    testWidgets('the button stays clear of the navigation bar', (t) async {
      phone(t);
      await t.pumpWidget(app(ConvertTab(report: fake()), navigationBar: 48));
      await t.pumpAndSettle();
      await t.drag(find.byType(Scrollable).first, const Offset(0, -5000));
      await t.pumpAndSettle();
      final l = AppLocalizations.of(t.element(find.byType(ConvertTab)));
      expect(t.getRect(find.widgetWithText(FilledButton, l.convertAction)).bottom, lessThanOrEqualTo(820 - 48));
    });
  });

  testWidgets('print tab fits at double text size and explains bad input', (t) async {
    phone(t);
    await t.pumpWidget(app(PrintTab(report: fake()), scale: 2));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.pumpWidget(app(PrintTab(report: fake())));
    await t.drag(find.byType(Scrollable).first, const Offset(0, -9000));
    await t.pumpAndSettle();
    final l = AppLocalizations.of(t.element(find.byType(PrintTab)));
    await t.enterText(find.byType(TextField).first, '0');
    await t.enterText(find.byType(TextField).last, '29,7');
    await t.pumpAndSettle();
    expect(find.text(l.printCustomInvalid), findsOneWidget);
    await t.enterText(find.byType(TextField).first, '21');
    await t.pumpAndSettle();
    expect(find.text(l.printCustomInvalid), findsNothing);
  });

  test('largest good print avoids sizes that cut away much of the image', () {
    final c = ProviderContainer(overrides: overrides);
    addTearDown(c.dispose);
    final s = c.read(settingsProvider);
    expect(bestPrint(fake(), s)!.cropPercent, lessThanOrEqualTo(25));
    final panorama = bestPrint(fake(w: 10000, h: 1000), s);
    expect(panorama, isA<PrintResult>());
    expect(panorama!.cropPercent, greaterThan(50)); // nothing fits, so the note must say so
  });

  group('recent files', () {
    File file(String path, {Duration age = Duration.zero}) {
      final f = File('${tmp.path}/$path')
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List(5));
      if (age != Duration.zero) f.setLastModifiedSync(DateTime.now().subtract(age));
      return f;
    }

    test('opening the same image again replaces the older copy', () {
      final c = ProviderContainer(overrides: overrides);
      addTearDown(c.dispose);
      final a = file('incoming/1_a.png'), b = file('incoming/2_a.png');
      c.read(recentsProvider.notifier)
        ..add(a.path, 'a.png', 5)
        ..add(b.path, 'a.png', 5);
      expect(c.read(recentsProvider).map((r) => r.path), [b.path]);
      expect((a.existsSync(), b.existsSync()), (false, true));
    });

    test('never deletes a file outside the app cache', () {
      final outside = Directory.systemTemp.createTempSync('gallery');
      addTearDown(() => outside.deleteSync(recursive: true));
      final mine = File('${outside.path}/cache/mine.jpg')..createSync(recursive: true);
      final sneaky = '${tmp.path}/../${outside.uri.pathSegments.lastWhere((s) => s.isNotEmpty)}/cache/mine.jpg';
      final c = ProviderContainer(overrides: overrides);
      addTearDown(c.dispose);
      c.read(recentsProvider.notifier)
        ..add(mine.path, 'mine.jpg', 0)
        ..add(sneaky, 'other.jpg', 1)
        ..clear();
      expect(mine.existsSync(), isTrue);
    });

    test('startup removes old leftovers only', () {
      const old = Duration(hours: 2);
      final kept = file('incoming/kept.png', age: old), stale = file('incoming/stale.png', age: old);
      final converted = file('converted/x.png', age: old), fresh = file('incoming/fresh.png');
      final other = file('something_else/y.bin', age: old);
      prefs.setString('recent_files', '[{"path":${_json(kept.path)},"name":"k","size":5,"opened":1}]');
      final c = ProviderContainer(overrides: overrides);
      addTearDown(c.dispose);
      expect(c.read(recentsProvider), hasLength(1));
      expect([kept, stale, converted, fresh, other].map((f) => f.existsSync()), [true, false, false, true, true]);
    });
  });
}

String _json(String s) => '"${s.replaceAll('\\', '\\\\')}"';

int _forever() {
  while (true) {}
}
