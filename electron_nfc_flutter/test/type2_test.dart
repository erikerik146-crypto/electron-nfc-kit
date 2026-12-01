import 'package:electron_nfc_kit/report.dart';
import 'package:electron_nfc_kit/type2.dart';
import 'package:flutter_test/flutter_test.dart';

// Data nyata dari scan Electron NFC Kit v5: chip EL-N213 (non-NXP).
const _getVersion = [0x00, 0x53, 0x04, 0x02, 0x01, 0x00, 0x0F, 0x03];

void main() {
  group('ChipInfo (data scan EL-N213)', () {
    final chip = ChipInfo.tryParse(_getVersion)!;

    test('field GET_VERSION', () {
      expect(chip.vendor, 0x53);
      expect(chip.productType, 0x04);
      expect(chip.storage, 0x0F);
      expect(chip.versionText, '1.0');
      expect(chip.isNxp, isFalse);
    });

    test('dikenali sebagai kompatibel NTAG213', () {
      expect(chip.chipName, 'EL-N213');
      expect(chip.compatibleName, 'NTAG213');
      expect(chip.layout!.cfg0Page, 0x29);
      expect(chip.layout!.userBytes, 144);
    });

    test('NTAG213 NXP asli memakai nama NTAG213', () {
      final nxp = ChipInfo.tryParse([0x00, 0x04, 0x04, 0x02, 0x01, 0x00, 0x0F, 0x03])!;
      expect(nxp.chipName, 'NTAG213');
      expect(nxp.isNxp, isTrue);
    });

    test('215 dan 216 memakai halaman konfigurasi yang benar', () {
      final n215 = ChipInfo.tryParse([0, 4, 4, 2, 1, 0, 0x11, 3])!;
      final n216 = ChipInfo.tryParse([0, 4, 4, 2, 1, 0, 0x13, 3])!;
      expect(n215.layout!.cfg0Page, 0x83);
      expect(n216.layout!.cfg0Page, 0xE3);
      expect(n216.layout!.pwdPage, 0xE5);
    });

    test('chip tak dikenal tidak punya layout (fitur raw/password mati)', () {
      expect(ChipInfo.tryParse([0, 0x53, 0x03, 2, 1, 0, 0x0F, 3])!.layout, isNull);
      expect(ChipInfo.tryParse([0, 1, 2]), isNull);
    });
  });

  group('ConfigState (AUTH0=0x04, ACCESS=0x00 dari scan)', () {
    final layout = ChipInfo.tryParse(_getVersion)!.layout!;
    final cfg = ConfigState.fromRead(
        [0, 0, 0, 0x04, 0x00, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]);

    test('AUTH0=0x04 berarti proteksi tulis aktif dari halaman 4', () {
      expect(cfg.auth0, 4);
      expect(cfg.protectionActive(layout), isTrue);
      expect(cfg.readProtected, isFalse);
      expect(cfg.counterEnabled, isFalse);
      expect(cfg.authLimit, 0);
    });

    test('AUTH0=0xFF berarti tidak ada proteksi', () {
      final off = ConfigState.fromRead([0, 0, 0, 0xFF, 0, 0, 0, 0]);
      expect(off.protectionActive(layout), isFalse);
    });

    test('ACCESS baru mempertahankan bit counter dan mengosongkan AUTHLIM/CFGLCK', () {
      final s = ConfigState.fromRead([0, 0, 0, 0xFF, 0x57, 0, 0, 0]); // cnt_en + authlim + cfglck
      expect(cfg1WithProtection(s, readToo: false)[0], 0x10);
      expect(cfg1WithProtection(s, readToo: true)[0], 0x90);
    });

    test('cfg0 hanya mengubah AUTH0', () {
      final s = ConfigState.fromRead([0xAA, 0xBB, 0xCC, 0xFF, 0, 0, 0, 0]);
      expect(cfg0WithAuth0(s, 4), [0xAA, 0xBB, 0xCC, 0x04]);
    });
  });

  group('passwordBytes', () {
    test('4 karakter = ASCII', () => expect(passwordBytes('abcd'), [0x61, 0x62, 0x63, 0x64]));
    test('8 digit hex = byte mentah', () => expect(passwordBytes('FFFFFFFF'), kDefaultPassword));
    test('panjang lain ditolak', () {
      expect(() => passwordBytes('abc'), throwsFormatException);
      expect(() => passwordBytes('abcde'), throwsFormatException);
    });
  });

  group('data Type 2', () {
    final layout = ChipInfo.tryParse(_getVersion)!.layout!;

    test('TLV NDEF dipad ke kelipatan 4 byte dengan terminator', () {
      final d = buildType2Data([0xD1, 0x01, 0x00], layout);
      expect(d, [0x03, 0x03, 0xD1, 0x01, 0x00, 0xFE, 0x00, 0x00]);
      expect(d.length % 4, 0);
    });

    test('pesan >= 255 byte memakai panjang 3 byte', () {
      final msg = List.filled(300, 0x41);
      final big = ChipInfo.tryParse([0, 4, 4, 2, 1, 0, 0x11, 3])!.layout!; // 215
      final d = buildType2Data(msg, big);
      expect(d.sublist(0, 4), [0x03, 0xFF, 0x01, 0x2C]);
    });

    test('melebihi kapasitas NTAG213 ditolak', () {
      expect(() => buildType2Data(List.filled(142, 0), layout), throwsFormatException);
      expect(() => buildType2Data(List.filled(141, 0), layout), returnsNormally);
    });

    test('Capability Container NTAG213', () {
      expect(buildCapabilityContainer(layout), [0xE1, 0x10, 0x12, 0x00]);
    });

    test('splitPages', () {
      final pages = splitPages(buildType2Data([1, 2, 3], layout));
      expect(pages.length, 2);
      expect(pages.every((p) => p.length == 4), isTrue);
    });
  });

  test('laporan scan sesuai format Electron NFC Kit', () {
    final chip = ChipInfo.tryParse(_getVersion)!;
    final cfg = ConfigState.fromRead([0, 0, 0, 0x04, 0, 0, 0, 0]);
    final text = buildScanReport(
      standard: 'ISO 14443-3A (NFC-A)',
      uidHex: '53383D0E140001',
      atqaHex: '4400',
      sakHex: '0',
      chip: chip,
      config: cfg,
      ndefUsed: 0,
      ndefCapacity: 137,
      writable: true,
      footer: 'FOOTER',
    );
    for (final line in [
      'Tag type: ISO 14443-3A (NFC-A)',
      'UID: 53:38:3D:0E:14:00:01',
      'Manufacturer: 0x53',
      'ATQA: 44 00',
      'SAK: 00',
      '[Chip identification]',
      'Chip: EL-N213',
      'Compatible with: NTAG213',
      'GET_VERSION: 00 53 04 02 01 00 0F 03',
      'Vendor: 0x53',
      'Product type: 0x04',
      'Storage size: 0x0F',
      'Chip version: 1.0',
      'NXP signature: Not valid (non-NXP chip)',
      '[Memory information]',
      'Data format: NFC Forum Type 2',
      'Size: 0 / 137 bytes',
      'Writable: Yes',
      'Tag empty: Yes',
      'AUTH0: 0x04',
      'ACCESS: 0x00',
      'Counter: Off',
    ]) {
      expect(text.split('\n'), contains(line), reason: line);
    }
    expect(text.trimRight().endsWith('FOOTER'), isTrue);
  });
}
