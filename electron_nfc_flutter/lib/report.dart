import 'type2.dart';

/// Laporan scan dalam format teks yang sama dengan Electron NFC Kit (Android).

String formatHexSpaced(String hex) {
  final h = hex.replaceAll(RegExp(r'[^0-9a-fA-F]'), '').toUpperCase();
  return [for (var i = 0; i + 1 < h.length; i += 2) h.substring(i, i + 2)]
      .join(' ');
}

String formatUid(String hex) => formatHexSpaced(hex).replaceAll(' ', ':');

String hex2(int v) =>
    '0x${v.toRadixString(16).padLeft(2, '0').toUpperCase()}';

String buildScanReport({
  required String standard,
  required String uidHex,
  String? atqaHex,
  String? sakHex,
  ChipInfo? chip,
  ConfigState? config,
  int? ndefUsed,
  int? ndefCapacity,
  bool? writable,
  int? counter,
  required String footer,
}) {
  final b = StringBuffer();
  final uid = formatHexSpaced(uidHex);
  b.writeln('Tag type: $standard');
  b.writeln('UID: ${formatUid(uidHex)}');
  if (uid.length >= 2) {
    b.writeln('Manufacturer: 0x${uid.substring(0, 2)}');
  }
  if (atqaHex != null && atqaHex.isNotEmpty) {
    b.writeln('ATQA: ${formatHexSpaced(atqaHex)}');
  }
  if (sakHex != null && sakHex.isNotEmpty) {
    b.writeln('SAK: ${sakHex.toUpperCase().padLeft(2, '0')}');
  }

  if (chip != null) {
    b
      ..writeln()
      ..writeln('[Chip identification]')
      ..writeln('Chip: ${chip.chipName}')
      ..writeln('Compatible with: ${chip.compatibleName}')
      ..writeln(
          'GET_VERSION: ${chip.raw.map((e) => e.toRadixString(16).padLeft(2, '0')).join(' ').toUpperCase()}')
      ..writeln('Vendor: ${hex2(chip.vendor)}')
      ..writeln('Product type: ${hex2(chip.productType)}')
      ..writeln('Storage size: ${hex2(chip.storage)}')
      ..writeln('Chip version: ${chip.versionText}')
      ..writeln(chip.isNxp
          ? 'NXP signature: Not verified'
          : 'NXP signature: Not valid (non-NXP chip)');
  }

  if (chip != null || ndefCapacity != null) {
    b
      ..writeln()
      ..writeln('[Memory information]');
    if (chip != null) b.writeln('Data format: NFC Forum Type 2');
    if (ndefCapacity != null) {
      b.writeln('Size: ${ndefUsed ?? 0} / $ndefCapacity bytes');
    }
    if (writable != null) b.writeln('Writable: ${writable ? 'Yes' : 'No'}');
    if (ndefUsed != null) {
      b.writeln('Tag empty: ${ndefUsed == 0 ? 'Yes' : 'No'}');
    }
    if (config != null) {
      b
        ..writeln('AUTH0: ${hex2(config.auth0)}')
        ..writeln('ACCESS: ${hex2(config.access)}')
        ..writeln(config.counterEnabled
            ? 'Counter: On${counter == null ? '' : ' ($counter)'}'
            : 'Counter: Off');
    }
  }

  b
    ..writeln()
    ..write(footer);
  return b.toString();
}


enum BadgeTone { good, warn, bad, info }

class TagBadge {
  const TagBadge(this.label, this.tone);
  final String label;
  final BadgeTone tone;
}

/// Jenis NFC Forum dari teknologi tag. Null bila tidak bisa dipastikan.
String? nfcForumType({
  required String tagType,
  required String standard,
  ChipInfo? chip,
}) {
  final t = tagType.toLowerCase();
  final s = standard.toLowerCase();
  if (chip?.layout != null || t.contains('ultralight')) {
    return 'NFC Forum Type 2';
  }
  if (t.contains('iso7816') || t.contains('desfire') || s.contains('14443-4')) {
    return 'NFC Forum Type 4';
  }
  if (t.contains('15693') || s.contains('15693')) return 'NFC Forum Type 5';
  if (s.contains('18092') || s.contains('felica')) return 'NFC Forum Type 3';
  if (t.contains('classic')) return 'MIFARE Classic';
  return null;
}

/// Indikator ringkas di kartu hasil baca (Writable, Password, NFC Forum Type ...).
List<TagBadge> buildBadges({
  bool? writable,
  bool passwordActive = false,
  bool readProtected = false,
  String? forumType,
  bool counterOn = false,
  bool? nxp,
}) =>
    [
      if (writable == true) const TagBadge('Writable', BadgeTone.good),
      if (writable == false) const TagBadge('Read-only', BadgeTone.bad),
      if (passwordActive)
        TagBadge(readProtected ? 'Password (baca+tulis)' : 'Password',
            BadgeTone.warn),
      if (forumType != null) TagBadge(forumType, BadgeTone.info),
      if (counterOn) const TagBadge('Counter', BadgeTone.info),
      if (nxp == false) const TagBadge('Non-NXP', BadgeTone.info),
    ];
