import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../print/print_calculator.dart';

class AppSettings {
  const AppSettings({
    this.units = Units.metric,
    this.excellent = 300,
    this.good = 200,
    this.fair = 150,
    this.sets = const {PaperSet.iso, PaperSet.us, PaperSet.photo},
    this.fitMode = FitMode.fill,
    this.themeMode = ThemeMode.system,
    this.dynamicColor = true,
    this.showRawKeys = false,
    this.keepRecents = true,
  });

  final Units units;
  final int excellent, good, fair;
  final Set<PaperSet> sets;
  final FitMode fitMode;
  final ThemeMode themeMode;
  final bool dynamicColor, showRawKeys, keepRecents;

  DpiThresholds get thresholds => DpiThresholds(excellent, good, fair);

  AppSettings copyWith({
    Units? units,
    int? excellent,
    int? good,
    int? fair,
    Set<PaperSet>? sets,
    FitMode? fitMode,
    ThemeMode? themeMode,
    bool? dynamicColor,
    bool? showRawKeys,
    bool? keepRecents,
  }) =>
      AppSettings(
        units: units ?? this.units,
        excellent: excellent ?? this.excellent,
        good: good ?? this.good,
        fair: fair ?? this.fair,
        sets: sets ?? this.sets,
        fitMode: fitMode ?? this.fitMode,
        themeMode: themeMode ?? this.themeMode,
        dynamicColor: dynamicColor ?? this.dynamicColor,
        showRawKeys: showRawKeys ?? this.showRawKeys,
        keepRecents: keepRecents ?? this.keepRecents,
      );
}

final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

class SettingsController extends Notifier<AppSettings> {
  late final SharedPreferences _p;

  @override
  AppSettings build() {
    _p = ref.read(prefsProvider);
    T pick<T extends Enum>(String key, List<T> values, T fallback) {
      final i = _p.getString(key);
      return values.firstWhere((v) => v.name == i, orElse: () => fallback);
    }

    final sets = _p.getStringList('sets');
    return AppSettings(
      units: pick('units', Units.values, Units.metric),
      excellent: _p.getInt('dpi_excellent') ?? 300,
      good: _p.getInt('dpi_good') ?? 200,
      fair: _p.getInt('dpi_fair') ?? 150,
      sets: sets == null
          ? PaperSet.values.toSet()
          : PaperSet.values.where((s) => sets.contains(s.name)).toSet(),
      fitMode: pick('fit', FitMode.values, FitMode.fill),
      themeMode: pick('theme', ThemeMode.values, ThemeMode.system),
      dynamicColor: _p.getBool('dynamic') ?? true,
      showRawKeys: _p.getBool('raw') ?? false,
      keepRecents: _p.getBool('recents') ?? true,
    );
  }

  void setUnits(Units v) {
    _p.setString('units', v.name);
    state = state.copyWith(units: v);
  }

  void setThresholds(int excellent, int good, int fair) {
    _p.setInt('dpi_excellent', excellent);
    _p.setInt('dpi_good', good);
    _p.setInt('dpi_fair', fair);
    state = state.copyWith(excellent: excellent, good: good, fair: fair);
  }

  void toggleSet(PaperSet s, bool on) {
    final next = {...state.sets};
    on ? next.add(s) : next.remove(s);
    if (next.isEmpty) return;
    _p.setStringList('sets', next.map((e) => e.name).toList());
    state = state.copyWith(sets: next);
  }

  void setFit(FitMode v) {
    _p.setString('fit', v.name);
    state = state.copyWith(fitMode: v);
  }

  void setTheme(ThemeMode v) {
    _p.setString('theme', v.name);
    state = state.copyWith(themeMode: v);
  }

  void setDynamic(bool v) {
    _p.setBool('dynamic', v);
    state = state.copyWith(dynamicColor: v);
  }

  void setRaw(bool v) {
    _p.setBool('raw', v);
    state = state.copyWith(showRawKeys: v);
  }

  void setKeepRecents(bool v) {
    _p.setBool('recents', v);
    state = state.copyWith(keepRecents: v);
  }
}
