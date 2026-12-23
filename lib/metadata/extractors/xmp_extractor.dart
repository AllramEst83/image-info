import 'package:xml/xml.dart';

import '../model.dart';

/// Pulls the commonly useful fields out of an XMP packet.
void extractXmp(String packet, Extraction out) {
  final start = packet.indexOf('<x:xmpmeta');
  final startAlt = start >= 0 ? start : packet.indexOf('<rdf:RDF');
  if (startAlt < 0) return;
  XmlDocument doc;
  try {
    doc = XmlDocument.parse(packet.substring(startAlt).replaceAll(RegExp(r'<\?xpacket[^>]*\?>'), ''));
  } catch (_) {
    return;
  }

  final props = <String, String>{};
  final history = <String>[];

  String textOf(XmlElement e) {
    final lis = e.descendantElements.where((x) => x.name.local == 'li').toList();
    if (lis.isNotEmpty && e.childElements.any((x) => x.name.local == 'Alt')) {
      // The same text in several languages: take the default one.
      final d = lis.where((x) => x.getAttribute('xml:lang') == 'x-default').firstOrNull ?? lis.first;
      return d.innerText.trim();
    }
    if (lis.isNotEmpty) {
      return lis.map((x) => x.innerText.trim()).where((s) => s.isNotEmpty).join(', ');
    }
    return e.innerText.trim();
  }

  for (final d in doc.findAllElements('Description', namespaceUri: '*')) {
    for (final a in d.attributes) {
      if (a.name.prefix == 'xmlns' || a.name.prefix == 'rdf') continue;
      props.putIfAbsent('${a.name.prefix}:${a.name.local}', () => a.value);
    }
    for (final c in d.childElements) {
      final key = '${c.name.prefix}:${c.name.local}';
      if (key == 'xmpMM:History') {
        for (final li in c.descendantElements.where((x) => x.name.local == 'li')) {
          String attr(String n) =>
              li.getAttribute('stEvt:$n') ?? li.getElement('stEvt:$n')?.innerText.trim() ?? '';
          final parts = [attr('action'), attr('softwareAgent'), attr('when')]
              .where((s) => s.isNotEmpty)
              .join(' · ');
          if (parts.isNotEmpty) history.add(parts);
        }
      } else {
        final t = textOf(c);
        if (t.isNotEmpty) props.putIfAbsent(key, () => t);
      }
    }
  }

  final g = out.group(GroupId.authoring);
  g.add('title', props['dc:title']);
  g.add('creator', props['dc:creator']);
  g.add('description', props['dc:description']);
  g.add('copyright', props['dc:rights']);
  g.add('software', props['xmp:CreatorTool']);
  g.add('created', _iso(props['xmp:CreateDate']), kind: EntryKind.dateTime);
  g.add('modified', _iso(props['xmp:ModifyDate']), kind: EntryKind.dateTime);
  g.add('keywords', props['dc:subject']);
  g.add('rating', props['xmp:Rating']);
  g.add('document_id', props['xmpMM:DocumentID'], kind: EntryKind.mono);
  for (var i = 0; i < history.length && i < 25; i++) {
    g.add('history', history[i], label: null);
  }
  if (history.length > 25) g.add('history', '+${history.length - 25} …');

  final c = out.group(GroupId.color);
  c.add('icc_name', props['photoshop:ICCProfile']);
  c.add('color_mode_xmp', props['photoshop:ColorMode']);
}

String? _iso(String? s) {
  if (s == null) return null;
  // Keep the time as the author's clock showed it; parsing the zone would shift it to UTC.
  final local = s.replaceFirst(RegExp(r'(Z|[+-]\d{2}:?\d{2})$'), '');
  return local.contains('T') ? DateTime.tryParse(local)?.toIso8601String() ?? s : s;
}
