import 'dart:io';
import 'dart:ui' show GestureSettings;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:imageinfo/core/format_detector.dart';
import 'package:imageinfo/l10n/app_localizations.dart';
import 'package:imageinfo/metadata/metadata_service.dart';
import 'package:imageinfo/metadata/model.dart';
import 'package:imageinfo/print/print_calculator.dart';
import 'package:imageinfo/recents/recents_store.dart';
import 'package:imageinfo/settings/settings.dart';
import 'package:imageinfo/ui/layout.dart';
import 'package:imageinfo/ui/screens/details_screen.dart';
import 'package:imageinfo/ui/screens/home_screen.dart';
import 'package:imageinfo/ui/screens/print_tab.dart';
import 'package:imageinfo/ui/screens/settings_screen.dart';
import 'package:imageinfo/ui/widgets/common.dart';
import 'package:imageinfo/ui/widgets/image_viewer.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

const landscape = Size(1280, 800), portrait = Size(800, 1280), phone = Size(384, 820);

late Directory tmp;
late SharedPreferences prefs;
final png = img.encodePng(img.Image(width: 40, height: 30));

LayerNode layer(int i, String name, {LayerKind kind = LayerKind.pixel, Rect r = Rect.zero, List<LayerNode>? children}) =>
    LayerNode(
        index: i, name: name, kind: kind, visible: true, opacity: 255, blendMode: 'Normal', children: children,
        left: r.left.toInt(), top: r.top.toInt(), right: r.right.toInt(), bottom: r.bottom.toInt());

ImageReport report() => ImageReport(
      path: 'x.psd', name: 'art.psd', size: 10, format: ImageFormat.psd, width: 4000, height: 3000, bitDepth: 8,
      groups: [MetadataGroup(GroupId.file)..entries.add(MetadataEntry('format', 'PSD'))],
      previewPng: png,
      layers: [
        layer(0, 'Group', kind: LayerKind.group, children: [
          layer(1, 'Eyes', r: const Rect.fromLTRB(100, 200, 300, 400)),
          layer(2, 'Hair', r: const Rect.fromLTRB(500, 50, 900, 350)),
        ]),
      ],
    );

Future<AppLocalizations> show(WidgetTester t, Size size, {Widget? home, double text = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(ProviderScope(
    overrides: [prefsProvider.overrideWithValue(prefs), cacheDirProvider.overrideWithValue(tmp)],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home ?? ReportView(report()),
    ),
  ));
  await t.pumpAndSettle();
  return AppLocalizations.of(t.element(find.byType(Scaffold).first));
}

double zoom(WidgetTester t) =>
    t.widget<InteractiveViewer>(find.byType(InteractiveViewer)).transformationController!.value.getMaxScaleOnAxis();

Future<void> ctrl(WidgetTester t, LogicalKeyboardKey key) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(key);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pumpAndSettle();
}

void main() {
  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('imageinfo_tablet');
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  test('layout follows the window', () {
    expect(PaneLayout.forSize(landscape), PaneLayout.sideBySide);
    expect(PaneLayout.forSize(portrait), PaneLayout.stacked);
    expect(PaneLayout.forSize(phone), PaneLayout.single);
    expect(PaneLayout.forSize(const Size(924, 1480)), PaneLayout.stacked); // large tablet, upright
    expect(PaneLayout.canSwitch(const Size(924, 1480)), isTrue);
    expect(PaneLayout.canSwitch(phone), isFalse);
    expect(PaneLayout.canSwitch(const Size(915, 412)), isFalse);
    expect(PaneLayout.forSize(const Size(915, 412)), PaneLayout.single); // phone on its side
    expect(PaneLayout.forSize(const Size(500, 800)), PaneLayout.single); // tablet in split screen
  });

  testWidgets('phone keeps its single pane', (t) async {
    await show(t, phone);
    expect(find.byType(ImageViewer), findsNothing);
    expect(find.byType(ReportPreview), findsOneWidget);
  });

  for (final (name, size) in [('landscape', landscape), ('portrait', portrait)]) {
    testWidgets('$name: the image stays visible on every tab', (t) async {
      final l = await show(t, size);
      for (final tab in [l.tabMetadata, l.tabLayers, l.tabPrint, l.tabConvert, l.tabOverview]) {
        await t.tap(find.widgetWithText(Tab, tab));
        await t.pumpAndSettle();
        expect(find.byType(ImageViewer), findsOneWidget);
        expect(t.takeException(), isNull);
      }
      expect(find.byType(ReportPreview), findsNothing); // not shown twice
      final viewer = t.getRect(find.byType(ImageViewer)), pages = t.getRect(find.byType(TabBarView));
      expect(viewer.overlaps(pages), isFalse);
      expect(size == landscape ? viewer.right < pages.left : viewer.bottom < pages.top, isTrue);
    });

    testWidgets('$name: fits with double text size', (t) async {
      final l = await show(t, size, text: 2);
      for (final tab in [l.tabLayers, l.tabPrint]) {
        await t.ensureVisible(find.widgetWithText(Tab, tab));
        await t.tap(find.widgetWithText(Tab, tab));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a tapped layer is marked on the image and described, without a sheet', (t) async {
    final l = await show(t, landscape);
    await t.tap(find.widgetWithText(Tab, l.tabLayers));
    await t.pumpAndSettle();
    expect(find.text(l.layerTapHint), findsOneWidget);
    await t.tap(find.text('Eyes'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('viewer-highlight')), findsOneWidget);
    expect(find.text('Eyes · 200 × 200 px'), findsOneWidget);
    expect(find.text('100, 200 → 300, 400'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);

    // Tapping a group selects it, only the arrow closes it.
    await t.tap(find.text('Group'));
    await t.pumpAndSettle();
    expect(find.text('Group · 800 × 350 px'), findsOneWidget);
    expect(find.text('Hair'), findsOneWidget);
    await t.tap(find.byTooltip(l.layerCollapse));
    await t.pumpAndSettle();
    expect(find.text('Hair'), findsNothing);

    // The mark belongs to the Layers tab.
    await t.tap(find.widgetWithText(Tab, l.tabMetadata));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('viewer-highlight')), findsNothing);
    await t.tap(find.widgetWithText(Tab, l.tabLayers));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(l.viewerClear));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('viewer-highlight')), findsNothing);
  });

  testWidgets('a tapped paper size shows the crop, then the borders', (t) async {
    final l = await show(t, landscape);
    await t.tap(find.widgetWithText(Tab, l.tabPrint));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('A6'), 100, scrollable: find.byType(Scrollable).last);
    await t.pumpAndSettle();
    await t.tap(find.text('A6'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('viewer-highlight')), findsOneWidget);
    await t.scrollUntilVisible(find.text(l.printFit), -100, scrollable: find.byType(Scrollable).last);
    await t.ensureVisible(find.text(l.printFit));
    await t.pumpAndSettle();
    await t.tap(find.text(l.printFit));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('viewer-highlight')), findsNothing);
    final sheet = t.getSize(find.byKey(const Key('viewer-sheet')));
    expect(sheet.width / sheet.height, closeTo(148 / 105, 0.01));
  });

  test('crop area', () {
    PrintResult p(double w, double h) => evaluate(
        imgW: 4000, imgH: 3000, name: 'x', paperWmm: w, paperHmm: h, mode: FitMode.fill,
        thresholds: const DpiThresholds(300, 200, 150));
    expect(cropRect(4000, 3000, p(100, 100)), const Rect.fromLTRB(500, 0, 3500, 3000));
    final wide = cropRect(4000, 3000, p(200, 100));
    expect(wide, const Rect.fromLTRB(0, 500, 4000, 2500));
    expect(p(200, 100).cropPercent, closeTo(100 * (1 - wide.width * wide.height / 12e6), 0.1));
  });

  testWidgets('zooms by button, double-tap and keyboard', (t) async {
    final l = await show(t, landscape);
    await t.tap(find.byTooltip(l.zoomIn));
    await t.pumpAndSettle();
    expect(zoom(t), closeTo(1.6, 0.01));
    await t.tap(find.byTooltip(l.zoomFit));
    await t.pumpAndSettle();
    expect(zoom(t), 1);
    final c = t.getCenter(find.byType(InteractiveViewer));
    for (final want in [3.0, 1.0]) {
      await t.tapAt(c);
      await t.pump(const Duration(milliseconds: 80));
      await t.tapAt(c);
      await t.pumpAndSettle();
      expect(zoom(t), closeTo(want, 0.01));
    }
    await ctrl(t, LogicalKeyboardKey.equal);
    expect(zoom(t), closeTo(1.6, 0.01));
    await ctrl(t, LogicalKeyboardKey.digit0);
    expect(zoom(t), 1);
    await ctrl(t, LogicalKeyboardKey.minus);
    expect(zoom(t), 1); // never smaller than the whole image
  });

  testWidgets('image only, and Back returns to the details', (t) async {
    final l = await show(t, landscape);
    await t.tap(find.widgetWithText(Tab, l.tabPrint));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip(l.viewerImageOnly));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(ImageViewer)).width, landscape.width);
    expect(find.text(l.printFill), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(ReportView), findsOneWidget);
    expect(find.text(l.printFill), findsOneWidget); // still on the same tab
  });

  testWidgets('the divider can be dragged and is remembered', (t) async {
    await show(t, landscape);
    double width() => t.getSize(find.byType(ImageViewer)).width;
    final before = width();
    await t.drag(find.byKey(const Key('pane-divider')), const Offset(-200, 0));
    await t.pumpAndSettle();
    final after = width();
    expect(after, lessThan(before - 150));
    await t.drag(find.byKey(const Key('pane-divider')), const Offset(-2000, 0));
    await t.pumpAndSettle();
    expect(width(), closeTo(340, 1)); // both panes stay usable
    await t.pumpWidget(const SizedBox());
    await show(t, landscape);
    expect(width(), closeTo(340, 1));
  });

  testWidgets('rotating keeps the tab, the selection and what was typed', (t) async {
    final l = await show(t, landscape);
    await t.tap(find.widgetWithText(Tab, l.tabPrint));
    await t.pumpAndSettle();
    final list = find.descendant(of: find.byType(PrintTab), matching: find.byType(Scrollable)).first;
    await t.scrollUntilVisible(find.byIcon(Icons.edit_outlined), 300, scrollable: list);
    await t.drag(list, const Offset(0, -600));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, '20');
    await t.enterText(find.byType(TextField).last, '20');
    await t.pumpAndSettle();
    for (final size in [portrait, phone, landscape]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(PrintTab), findsOneWidget, reason: 'still on the Print tab at $size');
      await t.scrollUntilVisible(find.byIcon(Icons.edit_outlined), 300, scrollable: list, maxScrolls: 60);
      await t.drag(list, const Offset(0, -600));
      await t.pumpAndSettle();
      expect(t.widget<TextField>(find.byType(TextField).first).controller!.text, '20');
    }
  });

  testWidgets('home shows recent files as a grid on a tablet', (t) async {
    for (final n in ['a', 'b', 'c']) {
      File('${tmp.path}/$n.psd').writeAsBytesSync([1]);
    }
    prefs.setString('recent_files',
        '[${['a', 'b', 'c'].map((n) => '{"path":"${tmp.path.replaceAll('\\', '/')}/$n.psd","name":"$n.psd","size":1,"opened":1}').join(',')}]');
    for (final size in [landscape, portrait]) {
      await show(t, size, home: const HomeScreen(), text: 2);
      expect(t.takeException(), isNull);
      expect(t.getTopLeft(find.text('a.psd')).dy, t.getTopLeft(find.text('b.psd')).dy);
    }
    await show(t, phone, home: const HomeScreen());
    expect(find.byType(GridView), findsNothing);
  });

  for (final (name, size) in [('wide', landscape), ('upright', const Size(924, 1480))]) {
    testWidgets('$name: a button switches the arrangement, and it is remembered', (t) async {
      bool above() => t.getRect(find.byType(ImageViewer)).bottom < t.getRect(find.byType(TabBarView)).top;
      final l = await show(t, size);
      final start = size == landscape ? l.layoutAbove : l.layoutBeside;
      final back = size == landscape ? l.layoutBeside : l.layoutAbove;
      expect(above(), size != landscape);
      await t.tap(find.widgetWithText(Tab, l.tabPrint));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip(start));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(above(), size == landscape);
      expect(find.byType(PrintTab), findsOneWidget); // same tab as before

      // The divider works in the new arrangement too.
      final before = t.getSize(find.byType(ImageViewer));
      await t.drag(find.byKey(const Key('pane-divider')), size == landscape ? const Offset(0, 60) : const Offset(60, 0));
      await t.pumpAndSettle();
      final after = t.getSize(find.byType(ImageViewer));
      expect(size == landscape ? after.height - before.height : after.width - before.width, greaterThan(30));

      await t.pumpWidget(const SizedBox());
      await show(t, size);
      expect(above(), size == landscape);
      await t.tap(find.byTooltip(back));
      await t.pumpAndSettle();
      expect(above(), size != landscape);
    });
  }

  testWidgets('no switch button on a phone', (t) async {
    final l = await show(t, phone);
    expect(find.byTooltip(l.layoutAbove), findsNothing);
    expect(find.byTooltip(l.layoutBeside), findsNothing);
  });

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.stylus]) {
    testWidgets('a tab reacts even if the ${kind.name} slides a little', (t) async {
      t.view.gestureSettings = const GestureSettings(physicalTouchSlop: 8); // as on Android
      final l = await show(t, landscape);
      final g = await t.startGesture(t.getCenter(find.widgetWithText(Tab, l.tabPrint)), kind: kind);
      await g.moveBy(const Offset(14, 9));
      await g.up();
      await t.pumpAndSettle();
      expect(find.text(l.printFill), findsOneWidget);
    });
  }

  testWidgets('the eye hides a layer, tapping the row still frames it', (t) async {
    final f = File('${tmp.path}/art.psd')
      ..writeAsBytesSync(buildPsd(60, 40, [
        TestLayer('Paper', 0, 0, 60, 40, [200, 200, 200]),
        TestLayer('Ink', 10, 10, 30, 30, [255, 0, 0]),
      ]));
    final r = (await t.runAsync(() => analyzeImage(f.path, 'art.psd')))!;
    final l = await show(t, landscape, home: ReportView(r));
    await t.tap(find.widgetWithText(Tab, l.tabLayers));
    // The thumbnail spinner never settles here.
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));

    final composed = find.byKey(const Key('viewer-composed')), frame = find.byKey(const Key('viewer-highlight'));
    Future<void> settle(bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 20));
      }
    }

    await t.tap(find.text('Ink'));
    await t.pump(const Duration(milliseconds: 400));
    expect(frame, findsOneWidget);
    expect(composed, findsNothing);

    final eye = t.getCenter(find.byTooltip(l.layerHide).first); // Ink is on top
    await t.tapAt(eye);
    await settle(() => composed.evaluate().isNotEmpty);
    expect(composed, findsOneWidget);
    expect(frame, findsOneWidget); // both at once
    expect(find.text(l.layersAsSaved), findsOneWidget);
    expect(t.getCenter(find.byTooltip(l.layerShow)), eye); // a second tap hits the same eye
    expect(find.text(l.layersApproximate), findsNothing);

    // Only the Layers tab shows it; the choice is still there when coming back.
    await t.tap(find.widgetWithText(Tab, l.tabPrint));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(composed, findsNothing);
    await t.tap(find.widgetWithText(Tab, l.tabLayers));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(composed, findsOneWidget);

    await t.tap(find.text(l.layersAsSaved));
    await t.pump();
    expect(composed, findsNothing);
    expect(find.byTooltip(l.layerShow), findsNothing);
    expect(frame, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final (units, own, other) in [(null, 'cm', 'in'), (Units.imperial, 'in', 'cm')]) {
    testWidgets('sizes are only shown in $own', (t) async {
      if (units != null) await prefs.setString('units', units.name);
      List<String> texts() => [
            for (final w in t.widgetList<Text>(find.byType(Text, skipOffstage: false))) w.data ?? '',
          ];
      void check() {
        final sizes = texts().where((s) => RegExp('[0-9] $own\\b').hasMatch(s));
        expect(sizes, isNotEmpty);
        expect(texts().where((s) => RegExp('([0-9] |\\()$other\\b').hasMatch(s)), isEmpty);
      }

      // Tall enough to build every paper size at once.
      final l = await show(t, const Size(1280, 5000));
      check(); // Overview, with the largest good print
      await t.tap(find.widgetWithText(Tab, l.tabPrint));
      await t.pumpAndSettle();
      check();
      expect(find.text('A0'), findsOneWidget);
      final fourBySix = own == 'cm' ? '15.2 × 10.2 cm' : '6 × 4 in';
      await t.tap(find.text(fourBySix));
      await t.pumpAndSettle();
      expect(find.textContaining('$fourBySix · '), findsOneWidget); // caption on the image
      check();
    });
  }

  testWidgets('the unit is chosen in settings', (t) async {
    final l = await show(t, landscape, home: const SettingsScreen());
    Units? selected() => t.widget<RadioGroup<Units>>(find.byType(RadioGroup<Units>)).groupValue;
    expect(selected(), Units.metric);
    await t.tap(find.text(l.unitsImperial));
    await t.pumpAndSettle();
    expect(selected(), Units.imperial);
    expect(prefs.getString('units'), 'imperial');
  });

  testWidgets('settings keep a readable width', (t) async {
    await show(t, landscape, home: const SettingsScreen());
    expect(t.getSize(find.byType(RadioListTile<Units>).first).width, 720);
  });
}
