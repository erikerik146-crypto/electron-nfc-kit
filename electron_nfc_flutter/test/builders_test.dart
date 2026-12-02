import 'dart:convert';

import 'package:electron_nfc_kit/builders.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Wi-Fi payload', () {
    test('diawali versi WSC dan kredensial, panjang konsisten', () {
      final p = buildWifiPayload(ssid: 'Kantor', password: 'rahasia123');
      expect(p.sublist(0, 5), [0x10, 0x4A, 0x00, 0x01, 0x10]);
      expect(p.sublist(5, 7), [0x10, 0x0E]);
      final credLen = (p[7] << 8) | p[8];
      expect(p.length, 5 + 4 + credLen);
    });

    test('memuat SSID dan password', () {
      final p = buildWifiPayload(ssid: 'Kantor', password: 'rahasia123');
      final s = latin1.decode(p, allowInvalid: true);
      expect(s.contains('Kantor'), isTrue);
      expect(s.contains('rahasia123'), isTrue);
    });

    test('jaringan terbuka tidak memuat password', () {
      final p = buildWifiPayload(ssid: 'Tamu', password: 'abaikan', open: true);
      expect(latin1.decode(p, allowInvalid: true).contains('abaikan'), isFalse);
    });
  });

  group('URI builder', () {
    test('email dengan subjek dan isi di-encode', () {
      expect(buildEmailUri('a@b.com', subject: 'Halo dunia', body: 'x&y'),
          'mailto:a@b.com?subject=Halo%20dunia&body=x%26y');
    });
    test('geo dengan label', () {
      expect(buildGeoUri('-6.2', '106.8', label: 'Kantor'),
          'geo:-6.2,106.8?q=-6.2,106.8(Kantor)');
    });
    test('sms', () {
      expect(buildSmsUri('0812', body: 'Hi'), 'sms:0812?body=Hi');
    });
  });

  group('buildUrl', () {
    test('menambahkan protokol pilihan', () {
      expect(buildUrl('https://', 'electron.id'), 'https://electron.id');
      expect(buildUrl('http://www.', ' electron.id/a '), 'http://www.electron.id/a');
    });
    test('skema yang sudah diketik dipertahankan', () {
      expect(buildUrl('https://', 'http://electron.id'), 'http://electron.id');
    });
  });

  group('hex', () {
    test('parse dengan spasi dan titik dua', () {
      expect(parseHex('30 04'), [0x30, 0x04]);
      expect(parseHex('aa:BB'), [0xAA, 0xBB]);
    });
    test('hex ganjil atau salah ditolak', () {
      expect(() => parseHex('123'), throwsFormatException);
      expect(() => parseHex('zz'), throwsFormatException);
      expect(() => parseHex(''), throwsFormatException);
    });
    test('toHex huruf besar', () {
      expect(toHex([0x04, 0xAB]), '04AB');
    });
  });

  test('vCard memuat field yang diisi', () {
    final v = buildVCard(name: 'Budi', phone: '0812', email: 'b@x.id');
    expect(v, contains('FN:Budi'));
    expect(v, contains('TEL:0812'));
    expect(v, contains('EMAIL:b@x.id'));
    expect(v.startsWith('BEGIN:VCARD'), isTrue);
    expect(v.endsWith('END:VCARD'), isTrue);
  });
}
