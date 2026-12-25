import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../core/worker.dart';
import '../../metadata/metadata_service.dart';
import '../../metadata/model.dart';
import '../layer_composer.dart';
import '../widgets/common.dart';
import '../widgets/image_viewer.dart';
import '../widgets/kv_row.dart';

IconData kindIcon(LayerKind k) => switch (k) {
      LayerKind.pixel => Icons.image_outlined,
      LayerKind.group => Icons.folder_outlined,
      LayerKind.text => Icons.text_fields,
      LayerKind.adjustment => Icons.tune,
      LayerKind.smartObject => Icons.widgets_outlined,
      LayerKind.fill => Icons.format_color_fill,
      LayerKind.shape => Icons.interests_outlined,
    };

String kindLabel(AppLocalizations l, LayerKind k) => switch (k) {
      LayerKind.pixel => l.kindPixel,
      LayerKind.group => l.kindGroup,
      LayerKind.text => l.kindText,
      LayerKind.adjustment => l.kindAdjustment,
      LayerKind.smartObject => l.kindSmartObject,
      LayerKind.fill => l.kindFill,
      LayerKind.shape => l.kindShape,
    };

class LayersTab extends StatefulWidget {
  const LayersTab({super.key, required this.report, this.selection, this.composer});
  final ImageReport report;

  /// Set when the image is on screen too: tapping a layer then marks it on the image and
  /// shows its details below the list, instead of covering the screen with a sheet.
  final ViewerSelection? selection;

  /// Hides and shows layers on that image. Null when the image isn't on screen.
  final LayerComposer? composer;

  @override
  State<LayersTab> createState() => _LayersTabState();
}

class _LayersTabState extends State<LayersTab> with AutomaticKeepAliveClientMixin {
  Map<int, Uint8List> _thumbs = {};
  bool _loading = true;
  final _collapsed = <LayerNode>{};
  bool _init = false;
  Worker<Map<int, Uint8List>>? _job;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final r = widget.report;
    // Skip pixel decoding for very large files to keep the app responsive.
    if (r.size > 400 * 1024 * 1024 || r.psdDepth == null) {
      _loading = false;
    } else {
      final job = _job = loadLayerThumbnails(r.path, r.layers, r.psdDepth!, r.psdMode ?? 3);
      job.result.then((m) {
        if (mounted) setState(() => (_thumbs = m, _loading = false));
      }).catchError((_) {
        if (mounted) setState(() => _loading = false);
      });
    }
  }

  @override
  void dispose() {
    _job?.cancel();
    super.dispose();
  }

  void _collectClosed(List<LayerNode> ls) {
    for (final n in ls) {
      if (n.kind == LayerKind.group) {
        if (!n.open) _collapsed.add(n);
        _collectClosed(n.children);
      }
    }
  }

  void _flatten(List<LayerNode> ls, int depth, List<(LayerNode, int)> out) {
    for (final n in ls) {
      out.add((n, depth));
      if (n.kind == LayerKind.group && !_collapsed.contains(n)) _flatten(n.children, depth + 1, out);
    }
  }

  void _toggleGroup(LayerNode n) =>
      setState(() => _collapsed.contains(n) ? _collapsed.remove(n) : _collapsed.add(n));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final selection = widget.selection;
    if (selection == null) return _content(context, null);
    return ListenableBuilder(
      listenable: Listenable.merge([selection, widget.composer]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) => Column(children: [
          Expanded(child: _content(context, selection)),
          if (selection.layer != null)
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: box.maxHeight * 0.45),
              child: _detailCard(context, selection.layer!),
            ),
        ]),
      ),
    );
  }

  Widget _detailCard(BuildContext context, LayerNode n) => Card(
        margin: EdgeInsets.fromLTRB(12, 4, 12, 12 + MediaQuery.paddingOf(context).bottom),
        elevation: 0,
        color: Theme.of(context).colorScheme.surfaceContainer,
        child: SingleChildScrollView(
          key: ValueKey(n),
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              LayerThumb(png: _thumbs[n.index], icon: kindIcon(n.kind), size: 72),
              const SizedBox(width: 12),
              Expanded(child: Text(n.name, style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 4),
            ..._details(AppLocalizations.of(context), n),
          ]),
        ),
      );

  Widget _content(BuildContext context, ViewerSelection? selection) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    if (!_init) {
      _init = true;
      _collectClosed(widget.report.layers);
    }
    final rows = <(LayerNode, int)>[];
    _flatten(widget.report.layers, 0, rows);
    final groups = _countGroups(widget.report.layers);
    final composer = widget.composer;
    final switches = composer != null && composer.available;
    return Column(children: [
      Container(
        // Room for the button from the start: rows must not move when it appears.
        constraints: BoxConstraints(minHeight: switches ? 56 : 0),
        padding: switches ? const EdgeInsets.fromLTRB(16, 4, 16, 4) : const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(children: [
          Expanded(
            child: Text(
              [l.layerCount(widget.report.layerCount - groups), if (groups > 0) l.groupCount(groups)].join(' · '),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (composer != null && composer.changed)
            TextButton.icon(
              icon: const Icon(Icons.restore),
              label: Text(l.layersAsSaved),
              onPressed: composer.reset,
            )
          else if (_loading)
            Row(children: [
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Text(l.layersThumbsLoading, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
            ]),
        ]),
      ),
      if (selection != null && selection.layer == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(switches ? '${l.layerTapHint} ${l.layerEyeHint}' : l.layerTapHint, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
        ),
      Expanded(
        child: ListView.builder(
          padding: selection?.layer != null
              ? const EdgeInsets.only(bottom: 8)
              : listPadding(context, const EdgeInsets.only(bottom: 24)),
          itemCount: rows.length,
          itemBuilder: (context, i) {
            final (n, depth) = rows[i];
            final isGroup = n.kind == LayerKind.group;
            final selected = selection != null && selection.layer == n;
            final on = switches ? composer.isOn(n) : n.visible;
            final arrow = Icon(_collapsed.contains(n) ? Icons.chevron_right : Icons.expand_more, size: 20);
            final row = InkWell(
              onTap: selection != null
                  ? () => selection.layer = selected ? null : n
                  : () => isGroup && n.children.isNotEmpty ? _toggleGroup(n) : _showDetail(context, n),
              onLongPress: selection != null ? null : () => _showDetail(context, n),
              child: Padding(
                padding: EdgeInsets.fromLTRB(12 + depth * 18.0, 6, 12, 6),
                child: Row(children: [
                  // With the image beside it, a tap selects the group; the arrow opens it.
                  if (selection != null)
                    SizedBox(
                      width: 48,
                      child: isGroup && n.children.isNotEmpty
                          ? IconButton(
                              tooltip: _collapsed.contains(n) ? l.layerExpand : l.layerCollapse,
                              icon: arrow,
                              onPressed: () => _toggleGroup(n))
                          : null,
                    )
                  else ...[
                    if (isGroup) arrow else const SizedBox(width: 20),
                    const SizedBox(width: 4),
                  ],
                  LayerThumb(png: _thumbs[n.index], icon: kindIcon(n.kind), size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Opacity(
                      opacity: (switches ? composer.isShown(n) : n.visible) ? 1 : 0.5,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyLarge),
                        Text(
                          '${kindLabel(l, n.kind)} · ${n.blendMode} · ${n.opacityPercent}%'
                          '${isGroup ? ' · ${l.layerCount(n.totalCount - 1)}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ]),
                    ),
                  ),
                  if (switches)
                    IconButton(
                      tooltip: on ? l.layerHide : l.layerShow,
                      icon: Icon(on ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => composer.toggle(n),
                    )
                  else
                    Icon(on ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        semanticLabel: on ? l.layerVisible : l.layerHidden, size: 20, color: cs.onSurfaceVariant),
                ]),
              ),
            );
            if (selection == null) return row;
            return Semantics(
              selected: selected,
              child: Material(color: selected ? cs.secondaryContainer : Colors.transparent, child: row),
            );
          },
        ),
      ),
      if (composer != null && (composer.failed || (composer.changed && composer.approximate)))
        // Below the list, so the eyes don't move away under the finger.
        Padding(
          padding: selection?.layer != null
              ? const EdgeInsets.fromLTRB(16, 8, 16, 4)
              : listPadding(context, const EdgeInsets.fromLTRB(16, 8, 16, 8)),
          child: Row(children: [
            Icon(Icons.info_outline, size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(composer.failed ? l.layersPreviewFailed : l.layersApproximate,
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            ),
          ]),
        ),
    ]);
  }

  int _countGroups(List<LayerNode> ls) =>
      ls.fold(0, (a, n) => a + (n.kind == LayerKind.group ? 1 + _countGroups(n.children) : 0));

  List<Widget> _details(AppLocalizations l, LayerNode n) => [
        KvRow(l.layerType, kindLabel(l, n.kind)),
        KvRow(l.layerVisible, (widget.composer?.isOn(n) ?? n.visible) ? l.yes : l.no),
        KvRow(l.layerOpacity, '${n.opacityPercent}%'),
        if (n.fillOpacity != null) KvRow(l.layerFillOpacity, '${(n.fillOpacity! * 100 / 255).round()}%'),
        KvRow(l.layerBlend, n.blendMode),
        if (n.kind != LayerKind.group || n.width > 0) ...[
          KvRow(l.layerSize, '${n.width} × ${n.height} px'),
          KvRow(l.layerBounds, '${n.left}, ${n.top} → ${n.right}, ${n.bottom}'),
        ],
        if (n.clipping) KvRow(l.layerClipping, l.yes),
        if (n.hasMask) KvRow(l.layerMask, l.yes),
        if (n.transparencyLocked) KvRow(l.layerLockedAlpha, l.yes),
        if (n.kind == LayerKind.group) KvRow(l.layerChildren, l.layerCount(n.totalCount - 1)),
      ];

  void _showDetail(BuildContext context, LayerNode n) {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: listPadding(context, const EdgeInsets.fromLTRB(20, 0, 20, 24)),
          children: [
            Text(n.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Center(
              child: LayerThumb(png: _thumbs[n.index], icon: kindIcon(n.kind), size: 160),
            ),
            const SizedBox(height: 12),
            ..._details(l, n),
          ],
        ),
      ),
    );
  }
}
