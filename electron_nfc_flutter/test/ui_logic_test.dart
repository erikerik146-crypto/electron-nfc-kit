import 'package:electron_nfc_kit/builders.dart';
import 'package:electron_nfc_kit/report.dart';
import 'package:electron_nfc_kit/type2.dart';
import 'package:flutter_test/flutter_test.dart';

// Data nyata scan EL-N213 (non-NXP, AUTH0=0x04, writable).
const _getVersion = [0x00, 0x53, 0x04, 0x02, 0x01, 0x00, 0x0F, 0x03];

void main() {
  group('nfcForumType', () {
    final chip = ChipInfo.tryParse(_getVersion);

    test('chip NTAG kompatibel = Type 2 walau tipe tag tidak dikenali', () {
      expect(
          nfcForumType(
              tagType: 'unknown', standard: 'ISO 14443-3 (Type A)', chip: chip),
          'NFC Forum Type 2');
    });
    test('Ultralight = Type 2', () {
      expect(nfcForumType(tagType: 'mifare_ultralight', standard: 'x'),
          'NFC Forum Type 2');
    });
    test('ISO-DEP = Type 4', () {
      expect(nfcForumType(tagType: 'iso7816', standard: 'ISO 14443-4 (Type A)'),
          'NFC Forum Type 4');
    });
    test('ISO 15693 = Type 5, FeliCa = Type 3', () {
      expect(nfcForumType(tagType: 'iso15693', standard: 'ISO 15693'),
          'NFC Forum Type 5');
      expect(nfcForumType(tagType: 'unknown', standard: 'ISO 18092'),
          'NFC Forum Type 3');
    });
    test('tidak dikenal = null', () {
      expect(nfcForumType(tagType: 'unknown', standard: 'ISO 14443-3 (Type B)'),
          isNull);
    });
  });

  group('buildBadges', () {
    test('EL-N213 dari scan: Writable, Password, Type 2, Non-NXP', () {
      final labels = buildBadges(
        writable: true,
        passwordActive: true,
        forumType: 'NFC Forum Type 2',
        nxp: false,
      ).map((b) => b.label).toList();
      expect(labels, ['Writable', 'Password', 'NFC Forum Type 2', 'Non-NXP']);
    });
    test('read-only dan password baca+tulis', () {
      final b = buildBadges(
          writable: false, passwordActive: true, readProtected: true);
      expect(b.map((e) => e.label), ['Read-only', 'Password (baca+tulis)']);
      expect(b.first.tone, BadgeTone.bad);
      expect(b.last.tone, BadgeTone.warn);
    });
    test('tanpa info tidak ada indikator', () {
      expect(buildBadges(), isEmpty);
    });
  });

  group('builder media sosial dan aplikasi', () {
    test('menghapus @ dan spasi', () {
      expect(buildSocialUrl('https://instagram.com/', ' @electron.id '),
          'https://instagram.com/electron.id');
    });
    test('nomor WhatsApp', () {
      expect(buildSocialUrl('https://wa.me/', '62812345'),
          'https://wa.me/62812345');
    });
    test('market URI', () {
      expect(buildMarketUri(' com.whatsapp '),
          'market://details?id=com.whatsapp');
    });
  });
}
