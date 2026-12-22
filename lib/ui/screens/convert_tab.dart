import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../convert/convert_service.dart';
import '../../convert/plan.dart';
import '../../convert/writers.dart' show ConvertException;
import '../../core/format_detector.dart';
import '../../l10n/app_localizations.dart';
import '../../metadata/model.dart';
import '../../platform/files_channel.dart';
import '../format.dart';
import '../widgets/kv_row.dart';
import 'details_screen.dart';

String _reasonText(AppLocalizations l, PlanReason r) => switch (r) {
      PlanReason.sameFormat => l.reasonSame,
      PlanReason.lossyTarget => l.reasonLossy,
      PlanReason.cmyk => l.reasonCmyk,
      PlanReason.colorModel => l.reasonColorModel,
      PlanReason.animated => l.reasonAnimated,
      PlanReason.depthTooHigh => l.reasonDepthTooHigh,
      PlanReason.unsupportedDepth => l.reasonUnsupportedDepth,
      PlanReason.flattened => l.noteFlattened,
      PlanReason.gifPalette => l.noteGifPalette,
      PlanReason.bmpAlpha => l.noteBmpAlpha,
      PlanReason.metaDpiLost => l.noteDpiLost,
      PlanReason.metaIccLost => l.noteIccLost,
    };

String _errorText(AppLocalizations l, Object e) {
  if (e is ConvertException) {
    return switch (e.code) {
      'verify_failed' => l.convErrVerify,
      'too_many_colors' => l.convErrTooManyColors,
      'semi_alpha' => l.convErrSemiAlpha,
      'tiff_be16' => l.convErrBe16,
      final c when c.startsWith('psd_') => l.convErrPsd,
      _ => l.convErrFailed,
    };
  }
  return l.convErrFailed;
}

class ConvertTab extends StatefulWidget {
  const ConvertTab({super.key, required this.report});
  final ImageReport report;

  @override
  State<ConvertTab> createState() => _ConvertTabState();
}

class _ConvertTabState extends State<ConvertTab> with AutomaticKeepAliveClientMixin {
  ImageFormat? _target;
  bool _busy = false;
  ConvertResult? _result;
  Object? _error;
  String? _savedTo;
  bool _saveFailed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    for (final t in conversionTargets) {
      if (planConversion(widget.report, t).canConvert) {
        _target = t;
        break;
      }
    }
  }

  String get _baseName {
    final n = widget.report.name;
    final i = n.lastIndexOf('.');
    return i > 0 ? n.substring(0, i) : n;
  }

  Future<void> _convert() async {
    final r = widget.report;
    final target = _target!;
    setState(() {
      _busy = true;
      _result = null;
      _error = null;
      _savedTo = null;
      _saveFailed = false;
    });
    try {
      final dir = await getTemporaryDirectory();
      final res = await convertImage(ConvertRequest(
        sourcePath: r.path,
        sourceFormat: r.format,
        target: target,
        outDir: '${dir.path}${Platform.pathSeparator}converted',
        baseName: _baseName,
        dpiX: r.dpiX,
        dpiY: r.dpiY,
      ));
      if (mounted) setState(() => _result = res);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final res = _result!;
    final name = res.path.split(Platform.pathSeparator).last;
    final saved = await FilesChannel.saveImage(res.path, name, _target!.mime);
    if (!mounted) return;
    setState(() {
      _savedTo = saved?.location;
      _saveFailed = saved == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final report = widget.report;
    final plan = _target == null ? null : planConversion(report, _target!);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        SectionCard(
          icon: Icons.swap_horiz,
          title: l.convTitle,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l.convIntro, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            ),
            RadioGroup<ImageFormat>(
              groupValue: _target,
              onChanged: (v) => _busy ? null : setState(() => _target = v),
              child: Column(children: [
                for (final t in conversionTargets) _targetTile(context, l, t),
              ]),
            ),
          ]),
        ),
        if (plan != null && plan.reasons.isNotEmpty)
          SectionCard(
            icon: Icons.info_outline,
            title: _target!.label,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final r in plan.reasons)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('•  '),
                    Expanded(child: Text(_reasonText(l, r))),
                  ]),
                ),
              if (plan.canConvert)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('•  '),
                    Expanded(child: Text(l.noteMetaOther)),
                  ]),
                ),
            ]),
          )
        else if (plan != null && plan.canConvert)
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Text(l.noteMetaOther, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
          ),
        FilledButton.icon(
          onPressed: (_busy || plan == null || !plan.canConvert) ? null : _convert,
          icon: const Icon(Icons.swap_horiz),
          label: Text(l.convertAction),
        ),
        const SizedBox(height: 12),
        if (_busy)
          Card(
            elevation: 0,
            color: cs.surfaceContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.converting),
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ]),
            ),
          ),
        if (_error != null)
          Card(
            elevation: 0,
            color: cs.errorContainer,
            child: ListTile(
              leading: Icon(Icons.error_outline, color: cs.onErrorContainer),
              title: Text(_errorText(l, _error!), style: TextStyle(color: cs.onErrorContainer)),
            ),
          ),
        if (_result != null) _resultCard(context, l, _result!),
      ],
    );
  }

  Widget _targetTile(BuildContext context, AppLocalizations l, ImageFormat t) {
    final cs = Theme.of(context).colorScheme;
    final plan = planConversion(widget.report, t);
    final String sub = switch (plan.status) {
      PlanStatus.ok => l.convLossless,
      PlanStatus.note => l.convLosslessNotes,
      PlanStatus.blocked => _reasonText(l, plan.reasons.first),
    };
    final enabled = plan.canConvert;
    return RadioListTile<ImageFormat>(
      value: t,
      enabled: enabled && !_busy,
      contentPadding: EdgeInsets.zero,
      title: Text(t.label),
      subtitle: Text(sub, style: TextStyle(color: enabled ? cs.onSurfaceVariant : cs.outline, fontSize: 12.5)),
      secondary: Icon(
        switch (plan.status) {
          PlanStatus.ok => Icons.verified_outlined,
          PlanStatus.note => Icons.check_circle_outline,
          PlanStatus.blocked => Icons.block,
        },
        color: enabled ? cs.primary : cs.outline,
      ),
    );
  }

  Widget _resultCard(BuildContext context, AppLocalizations l, ConvertResult res) {
    final cs = Theme.of(context).colorScheme;
    final name = res.path.split(Platform.pathSeparator).last;
    return Card(
      elevation: 0,
      color: cs.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.verified, color: cs.onSecondaryContainer),
            const SizedBox(width: 8),
            Text(l.convDone,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: cs.onSecondaryContainer)),
          ]),
          const SizedBox(height: 8),
          Text(
            l.convResultLine(name, formatBytesShort(res.size, l.localeName),
                (res.elapsed.inMilliseconds / 1000).toStringAsFixed(1)),
            style: TextStyle(color: cs.onSecondaryContainer),
          ),
          const SizedBox(height: 4),
          Text(l.convVerified, style: TextStyle(fontSize: 13, color: cs.onSecondaryContainer)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.download), label: Text(l.convSave)),
            OutlinedButton.icon(
              onPressed: () => SharePlus.instance.share(ShareParams(files: [XFile(res.path)])),
              icon: const Icon(Icons.ios_share),
              label: Text(l.convShare),
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => DetailsScreen(path: res.path, name: name))),
              icon: const Icon(Icons.search),
              label: Text(l.convInspect),
            ),
          ]),
          if (_savedTo != null) ...[
            const SizedBox(height: 8),
            Text(l.convSavedTo(_savedTo!), style: TextStyle(color: cs.onSecondaryContainer)),
          ],
          if (_saveFailed) ...[
            const SizedBox(height: 8),
            Text(l.convSaveFailed, style: TextStyle(color: cs.error)),
          ],
        ]),
      ),
    );
  }
}
