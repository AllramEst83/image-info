import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../print/print_calculator.dart';
import '../../recents/recents_store.dart';
import '../../settings/settings.dart';
import '../format.dart';
import '../widgets/common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final s = ref.watch(settingsProvider);
    final c = ref.read(settingsProvider.notifier);
    final cs = Theme.of(context).colorScheme;

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(t, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
        );

    Widget slider(Rating r, int value, void Function(int) onChanged) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l.thresholdLabel(ratingLabel(l, r), value)),
            Slider(
              min: 50,
              max: 600,
              divisions: 55,
              value: value.toDouble().clamp(50, 600),
              label: '$value',
              onChanged: (v) => onChanged(v.round()),
            ),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l.settings)),
      body: ListView(
        padding: listPadding(context, const EdgeInsets.only(bottom: 32)),
        children: [
          header(l.settingsUnits),
          RadioGroup<Units>(
            groupValue: s.units,
            onChanged: (v) => c.setUnits(v!),
            child: Column(children: [
              RadioListTile<Units>(value: Units.metric, title: Text(l.unitsMetric)),
              RadioListTile<Units>(value: Units.imperial, title: Text(l.unitsImperial)),
            ]),
          ),
          header(l.settingsQuality),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l.settingsQualityHelp, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          ),
          slider(Rating.excellent, s.excellent, (v) {
            c.setThresholds(v, v < s.good ? v : s.good, v < s.fair ? v : s.fair);
          }),
          slider(Rating.good, s.good, (v) {
            c.setThresholds(v > s.excellent ? v : s.excellent, v, v < s.fair ? v : s.fair);
          }),
          slider(Rating.fair, s.fair, (v) {
            c.setThresholds(v > s.excellent ? v : s.excellent, v > s.good ? v : s.good, v);
          }),
          header(l.settingsPaperSets),
          for (final (set, label) in [(PaperSet.iso, l.setIso), (PaperSet.us, l.setUs), (PaperSet.photo, l.setPhoto)])
            CheckboxListTile(
              value: s.sets.contains(set),
              title: Text(label),
              onChanged: (v) => c.toggleSet(set, v ?? false),
            ),
          header(l.settingsDefaultFit),
          RadioGroup<FitMode>(
            groupValue: s.fitMode,
            onChanged: (v) => c.setFit(v!),
            child: Column(children: [
              RadioListTile<FitMode>(value: FitMode.fill, title: Text(l.printFill)),
              RadioListTile<FitMode>(value: FitMode.fit, title: Text(l.printFit)),
            ]),
          ),
          header(l.settingsAppearance),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SegmentedButton<ThemeMode>(
              segments: [
                ButtonSegment(value: ThemeMode.system, label: Text(l.themeSystem)),
                ButtonSegment(value: ThemeMode.light, label: Text(l.themeLight)),
                ButtonSegment(value: ThemeMode.dark, label: Text(l.themeDark)),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => c.setTheme(v.first),
            ),
          ),
          SwitchListTile(
            title: Text(l.dynamicColor),
            subtitle: Text(l.dynamicColorHelp),
            value: s.dynamicColor,
            onChanged: c.setDynamic,
          ),
          SwitchListTile(
            title: Text(l.showRaw),
            subtitle: Text(l.showRawHelp),
            value: s.showRawKeys,
            onChanged: c.setRaw,
          ),
          SwitchListTile(
            title: Text(l.keepRecents),
            value: s.keepRecents,
            onChanged: (v) {
              c.setKeepRecents(v);
              if (!v) ref.read(recentsProvider.notifier).clear();
            },
          ),
          header(l.settingsLanguage),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l.languageHelp, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
          header(l.settingsPrivacy),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l.privacyText, style: TextStyle(color: cs.onSurfaceVariant)),
          ),
          header(l.about),
          FutureBuilder<PackageInfo>(
            future: PackageInfo.fromPlatform(),
            builder: (context, snap) => ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(l.appName),
              subtitle: Text(snap.hasData ? l.versionLabel(snap.data!.version) : ''),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(l.licenses),
            onTap: () => showLicensePage(context: context, applicationName: l.appName),
          ),
        ],
      ),
    );
  }
}
