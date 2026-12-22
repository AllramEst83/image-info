import '../../l10n/app_localizations.dart';
import '../../metadata/model.dart';
import '../format.dart';

/// Human-readable, localized value for an entry.
String displayValue(AppLocalizations l, MetadataEntry e) {
  switch (e.kind) {
    case EntryKind.bool:
      return e.value == 'true' ? l.yes : l.no;
    case EntryKind.bytes:
      return formatBytes(int.tryParse(e.value) ?? 0, l.localeName);
    case EntryKind.dateTime:
      return formatDate(e.value, l.localeName);
    default:
      if (e.id == 'loops' && e.value == 'infinite') return l.infinite;
      return e.value;
  }
}
