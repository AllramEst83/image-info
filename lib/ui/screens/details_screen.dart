import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../l10n/labels.dart';
import '../../metadata/metadata_service.dart';
import '../../metadata/model.dart';
import '../../settings/settings.dart';
import '../layer_composer.dart';
import '../layout.dart';
import '../open_image.dart';
import '../widgets/entry_text.dart';
import '../widgets/image_viewer.dart';
import '../widgets/split_panes.dart';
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
      data: (r) => ReportView(r),
    );
  }
}

enum _Tab { overview, metadata, layers, print, convert }

/// Everything about one image. In a large window the image stays visible next to the details.
class ReportView extends ConsumerStatefulWidget {
  const ReportView(this.report, {super.key});
  final ImageReport report;

  @override
  ConsumerState<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends ConsumerState<ReportView> with SingleTickerProviderStateMixin {
  ImageReport get report => widget.report;

  late final _tabs = [
    _Tab.overview,
    _Tab.metadata,
    if (report.hasLayers) _Tab.layers,
    if (report.width != null && report.height != null) _Tab.print,
    _Tab.convert,
  ];
  late final _controller = TabController(length: _tabs.length, vsync: this)..addListener(() => setState(() {}));
  final _selection = ViewerSelection();
  late final _composer = LayerComposer(report);
  final _viewer = ViewerController();
  // Keeps the tabs alive (a running conversion, for one) when rotating moves them elsewhere.
  final _pagesKey = GlobalKey();
  bool _imageOnly = false;

  @override
  void dispose() {
    _controller.dispose();
    _selection.dispose();
    _composer.dispose();
    super.dispose();
  }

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

  String _title(AppLocalizations l, _Tab t) => switch (t) {
        _Tab.overview => l.tabOverview,
        _Tab.metadata => l.tabMetadata,
        _Tab.layers => l.tabLayers,
        _Tab.print => l.tabPrint,
        _Tab.convert => l.tabConvert,
      };

  IconData _icon(_Tab t) => switch (t) {
        _Tab.overview => Icons.info_outline,
        _Tab.metadata => Icons.list_alt,
        _Tab.layers => Icons.layers_outlined,
        _Tab.print => Icons.print_outlined,
        _Tab.convert => Icons.swap_horiz,
      };

  /// The user's choice of arrangement, remembered separately for an upright and a wide window.
  String _layoutKey(Size s) => s.width > s.height ? 'layout_wide' : 'layout_upright';

  PaneLayout _layout(Size s) {
    final auto = PaneLayout.forSize(s);
    if (!PaneLayout.canSwitch(s)) return auto;
    final saved = ref.read(prefsProvider).getString(_layoutKey(s));
    return PaneLayout.values.firstWhere((v) => v.name == saved && v != PaneLayout.single, orElse: () => auto);
  }

  void _switchLayout(Size s) {
    final next = _layout(s) == PaneLayout.stacked ? PaneLayout.sideBySide : PaneLayout.stacked;
    ref.read(prefsProvider).setString(_layoutKey(s), next.name);
    setState(() {});
  }

  void _toggleImageOnly() => setState(() => _imageOnly = !_imageOnly);

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final size = MediaQuery.sizeOf(context);
    final layout = _layout(size);
    final wide = layout != PaneLayout.single;
    final selection = wide ? _selection : null;

    final pages = TabBarView(key: _pagesKey, controller: _controller, children: [
      for (final t in _tabs)
        switch (t) {
          _Tab.overview => OverviewTab(
              report: report,
              showPreview: !wide,
              onShowPrint: () => _controller.animateTo(_tabs.indexOf(_Tab.print))),
          _Tab.metadata => MetadataTab(report: report),
          _Tab.layers => LayersTab(report: report, selection: selection, composer: wide ? _composer : null),
          _Tab.print => PrintTab(report: report, selection: selection),
          _Tab.convert => ConvertTab(report: report),
        }
    ]);

    final screen = Scaffold(
      appBar: AppBar(
        title: Text(report.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (wide && !_imageOnly && PaneLayout.canSwitch(size))
            IconButton(
              tooltip: layout == PaneLayout.stacked ? l.layoutBeside : l.layoutAbove,
              // Shows the arrangement it switches to.
              icon: Icon(layout == PaneLayout.stacked ? Icons.vertical_split_outlined : Icons.horizontal_split_outlined),
              onPressed: () => _switchLayout(size),
            ),
          if (wide)
            IconButton(
              tooltip: l.openImage,
              icon: const Icon(Icons.folder_open),
              onPressed: () => pickImage(context, ref, replace: true),
            ),
          IconButton(
            tooltip: l.share,
            icon: const Icon(Icons.ios_share),
            onPressed: () => SharePlus.instance.share(ShareParams(text: _asText(l, s))),
          ),
        ],
        bottom: wide
            ? null
            : TabBar(
                controller: _controller,
                isScrollable: _tabs.length > 3,
                tabAlignment: _tabs.length > 3 ? TabAlignment.start : null,
                tabs: [for (final t in _tabs) Tab(text: _title(l, t))],
              ),
      ),
      body: wide ? SafeArea(bottom: false, child: _panes(context, l, layout, pages)) : pages,
    );

    const ctrl = true;
    return PopScope(
      canPop: !(wide && _imageOnly),
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _toggleImageOnly();
      },
      child: CallbackShortcuts(
        // All with Ctrl, so they never get in the way of typing a custom size.
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyO, control: ctrl): () => pickImage(context, ref, replace: true),
          if (wide) ...{
            const SingleActivator(LogicalKeyboardKey.equal, control: ctrl): _viewer.zoomIn,
            const SingleActivator(LogicalKeyboardKey.add, control: ctrl): _viewer.zoomIn,
            const SingleActivator(LogicalKeyboardKey.numpadAdd, control: ctrl): _viewer.zoomIn,
            const SingleActivator(LogicalKeyboardKey.minus, control: ctrl): _viewer.zoomOut,
            const SingleActivator(LogicalKeyboardKey.numpadSubtract, control: ctrl): _viewer.zoomOut,
            const SingleActivator(LogicalKeyboardKey.digit0, control: ctrl): _viewer.fit,
            const SingleActivator(LogicalKeyboardKey.numpad0, control: ctrl): _viewer.fit,
            const SingleActivator(LogicalKeyboardKey.keyF, control: ctrl): _toggleImageOnly,
          },
        },
        child: Focus(autofocus: true, child: screen),
      ),
    );
  }

  Widget _panes(BuildContext context, AppLocalizations l, PaneLayout layout, Widget pages) {
    final side = layout == PaneLayout.sideBySide;
    final prefs = ref.read(prefsProvider);
    final key = side ? 'pane_side' : 'pane_stacked';
    final fallback = side ? 0.58 : 0.45;
    final active = _tabs[_controller.index];
    // Large text doesn't fit five across, so the tabs scroll instead.
    final scroll = MediaQuery.textScalerOf(context).scale(10) > 13;
    return SplitPanes(
      axis: side ? Axis.horizontal : Axis.vertical,
      initial: prefs.getDouble(key) ?? fallback,
      fallback: fallback,
      onChanged: (v) => prefs.setDouble(key, v),
      firstOnly: _imageOnly,
      first: ListenableBuilder(
        listenable: Listenable.merge([_selection, _composer]),
        // In the middle of the screen there is no navigation bar to stay clear of.
        builder: (context, _) => MediaQuery.removePadding(
          context: context,
          removeBottom: !side && !_imageOnly,
          child: ImageViewer(
            report: report,
            controller: _viewer,
            // Only what belongs to the open tab is marked.
            layer: active == _Tab.layers ? _selection.layer : null,
            print: active == _Tab.print ? _selection.print : null,
            units: ref.watch(settingsProvider).units,
            // Like the marks, hidden layers belong to the Layers tab: printing and converting
            // use the picture as it is saved.
            composed: active == _Tab.layers ? _composer.image : null,
            busy: active == _Tab.layers && _composer.loading,
            onClear: () => active == _Tab.layers ? _selection.layer = null : _selection.print = null,
            expanded: _imageOnly,
            onToggleExpanded: _toggleImageOnly,
          ),
        ),
      ),
      second: Column(children: [
        _tolerant(
          context,
          enabled: !scroll,
          child: TabBar(
            controller: _controller,
            isScrollable: scroll,
            tabAlignment: scroll ? TabAlignment.start : null,
            labelPadding: scroll ? null : const EdgeInsets.symmetric(horizontal: 2),
            tabs: [
              for (final t in _tabs)
                Tab(icon: Icon(_icon(t)), child: Text(_title(l, t), maxLines: 1, softWrap: false, overflow: TextOverflow.fade)),
            ],
          ),
        ),
        Expanded(child: pages),
      ]),
    );
  }

  /// Android drops a tap once the finger has slid 8 dp, which is easily done on a large tablet.
  /// These tabs don't scroll, so there is nothing a longer slide could mean instead.
  Widget _tolerant(BuildContext context, {required bool enabled, required Widget child}) => MediaQuery(
        data: enabled
            ? MediaQuery.of(context).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 32))
            : MediaQuery.of(context),
        child: child,
      );
}
