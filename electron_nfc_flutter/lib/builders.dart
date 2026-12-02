import 'dart:convert';
import 'dart:typed_data';

import 'package:ndef/ndef.dart' as ndef;

/// Logika murni (tanpa plugin) supaya bisa diuji di CI tanpa perangkat NFC.

Uint8List _tlv(int type, List<int> value) => Uint8List.fromList([
      type >> 8,
      type & 0xFF,
      value.length >> 8,
      value.length & 0xFF,
      ...value,
    ]);

/// Payload Wi-Fi Simple Configuration (application/vnd.wfa.wsc),
/// format yang dibaca Android saat tag Wi-Fi di-tap.
Uint8List buildWifiPayload({
  required String ssid,
  String password = '',
  bool open = false,
}) {
  final credential = <int>[
    ..._tlv(0x1026, [0x01]), // network index
    ..._tlv(0x1045, utf8.encode(ssid)),
    ..._tlv(0x1003, open ? [0x00, 0x01] : [0x00, 0x22]), // Open / WPA+WPA2-PSK
    ..._tlv(0x100F, open ? [0x00, 0x01] : [0x00, 0x0C]), // None / TKIP+AES
    ..._tlv(0x1027, utf8.encode(open ? '' : password)),
    ..._tlv(0x1020, List.filled(6, 0xFF)), // MAC broadcast
  ];
  return Uint8List.fromList([
    ..._tlv(0x104A, [0x10]), // versi WSC 1.0
    ..._tlv(0x100E, credential),
  ]);
}

String buildVCard({
  required String name,
  String phone = '',
  String email = '',
  String org = '',
  String url = '',
}) {
  final b = StringBuffer()
    ..writeln('BEGIN:VCARD')
    ..writeln('VERSION:3.0')
    ..writeln('FN:$name');
  if (org.isNotEmpty) b.writeln('ORG:$org');
  if (phone.isNotEmpty) b.writeln('TEL:$phone');
  if (email.isNotEmpty) b.writeln('EMAIL:$email');
  if (url.isNotEmpty) b.writeln('URL:$url');
  b.write('END:VCARD');
  return b.toString();
}

String buildEmailUri(String to, {String subject = '', String body = ''}) {
  final q = <String>[];
  if (subject.isNotEmpty) q.add('subject=${Uri.encodeComponent(subject)}');
  if (body.isNotEmpty) q.add('body=${Uri.encodeComponent(body)}');
  return 'mailto:$to${q.isEmpty ? '' : '?${q.join('&')}'}';
}

String buildGeoUri(String lat, String lon, {String label = ''}) {
  final l = label.isEmpty ? '' : '(${Uri.encodeComponent(label)})';
  return 'geo:$lat,$lon?q=$lat,$lon$l';
}

/// Gabungkan protokol pilihan dengan alamat, seperti kolom URL di NFC Tools.
/// Jika pengguna sudah mengetik skema lengkap ("https://..."), dipakai apa adanya.
String buildUrl(String prefix, String input) {
  final v = input.trim();
  if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(v)) return v;
  return '$prefix$v';
}

/// Tautan profil media sosial: [base] + nama pengguna tanpa "@" dan spasi.
String buildSocialUrl(String base, String user) =>
    '$base${user.trim().replaceFirst(RegExp(r'^@+'), '')}';

/// Halaman aplikasi di Play Store (seperti rekaman "Aplikasi" di NFC Tools).
String buildMarketUri(String packageName) =>
    'market://details?id=${packageName.trim()}';

String buildSmsUri(String number, {String body = ''}) =>
    'sms:$number${body.isEmpty ? '' : '?body=${Uri.encodeComponent(body)}'}';

ndef.MimeRecord mimeRecord(String type, List<int> payload) =>
    ndef.MimeRecord(decodedType: type, payload: Uint8List.fromList(payload));

String toHex(List<int> bytes) => bytes
    .map((b) => b.toRadixString(16).padLeft(2, '0'))
    .join()
    .toUpperCase();

/// Ubah teks hex ("04 A1 ff") menjadi bytes. Melempar FormatException jika salah.
Uint8List parseHex(String input) {
  final clean = input.replaceAll(RegExp(r'[\s:]'), '');
  if (clean.isEmpty || clean.length.isOdd ||
      !RegExp(r'^[0-9a-fA-F]+$').hasMatch(clean)) {
    throw const FormatException('Hex tidak valid');
  }
  return Uint8List.fromList([
    for (var i = 0; i < clean.length; i += 2)
      int.parse(clean.substring(i, i + 2), radix: 16),
  ]);
}

String describeRecord(ndef.NDEFRecord r) {
  if (r is ndef.TextRecord) return 'Teks (${r.language}): ${r.text}';
  if (r is ndef.UriRecord) return 'URI: ${r.uri}';
  if (r is ndef.MimeRecord) {
    final p = r.payload ?? Uint8List(0);
    final text = utf8.decode(p, allowMalformed: true);
    final printable = !text.contains(RegExp(r'[\x00-\x08\x0E-\x1F]'));
    return 'MIME ${r.decodedType}: ${printable ? text : toHex(p)}';
  }
  return r.toString();
}
