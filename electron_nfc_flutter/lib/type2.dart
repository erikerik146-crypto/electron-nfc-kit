import 'dart:typed_data';

/// Logika NFC Forum Type 2 / NTAG21x yang murni (tanpa plugin), supaya bisa
/// diuji di CI. Dipakai untuk chip NXP asli maupun chip kompatibel non-NXP.

const List<int> kDefaultPassword = [0xFF, 0xFF, 0xFF, 0xFF];
const List<int> kDefaultPack = [0x80, 0x80, 0x00, 0x00];
const int kAuth0Disabled = 0xFF;
const int kVendorNxp = 0x04;

/// Kode vendor di GET_VERSION yang dipakai chip EL-N213 (dari data scan Electron NFC Kit).
const int kVendorElectron = 0x53;

enum ChipFamily { ntag213, ntag215, ntag216 }

class Type2Layout {
  const Type2Layout(
    this.family,
    this.name,
    this.totalPages,
    this.userBytes,
    this.cfg0Page,
    this.ccSize,
  );

  final ChipFamily family;
  final String name;
  final int totalPages;

  /// Area data pengguna (halaman 4 dst.) dalam byte.
  final int userBytes;

  /// Halaman CFG0 (berisi AUTH0). Berikutnya: CFG1/ACCESS, PWD, PACK.
  final int cfg0Page;

  /// Byte ke-3 Capability Container (ukuran / 8).
  final int ccSize;

  int get cfg1Page => cfg0Page + 1;
  int get pwdPage => cfg0Page + 2;
  int get packPage => cfg0Page + 3;
}

const Map<int, Type2Layout> _layoutByStorage = {
  0x0F: Type2Layout(ChipFamily.ntag213, 'NTAG213', 45, 144, 0x29, 0x12),
  0x11: Type2Layout(ChipFamily.ntag215, 'NTAG215', 135, 504, 0x83, 0x3E),
  0x13: Type2Layout(ChipFamily.ntag216, 'NTAG216', 231, 888, 0xE3, 0x6F),
};

/// Hasil perintah GET_VERSION (0x60): 8 byte.
/// [0]=header [1]=vendor [2]=tipe produk [3]=subtipe [4]=major [5]=minor
/// [6]=storage [7]=protokol
class ChipInfo {
  ChipInfo._(this.raw);

  static ChipInfo? tryParse(List<int> response) {
    if (response.length < 8) return null;
    return ChipInfo._(List.unmodifiable(response.sublist(0, 8)));
  }

  final List<int> raw;

  int get vendor => raw[1];
  int get productType => raw[2];
  int get subType => raw[3];
  int get major => raw[4];
  int get minor => raw[5];
  int get storage => raw[6];
  int get protocol => raw[7];

  bool get isNxp => vendor == kVendorNxp;
  String get versionText => '$major.$minor';

  /// Null jika bukan keluarga NTAG213/215/216 (mode raw dan password dinonaktifkan).
  Type2Layout? get layout =>
      productType == 0x04 ? _layoutByStorage[storage] : null;

  String get compatibleName => layout?.name ?? 'Tidak dikenali';

  String get chipName {
    final l = layout;
    if (l == null) return 'Tidak dikenali';
    if (isNxp) return l.name;
    if (vendor == kVendorElectron) return 'EL-N${l.name.substring(4)}';
    return 'Kompatibel ${l.name}';
  }
}

/// Halaman konfigurasi: CFG0 (4 byte) dan CFG1 (4 byte).
class ConfigState {
  ConfigState(this.cfg0, this.cfg1);

  /// [r] adalah hasil READ (16 byte) mulai dari halaman CFG0.
  factory ConfigState.fromRead(List<int> r) {
    if (r.length < 8) throw const FormatException('Data konfigurasi kurang');
    return ConfigState(r.sublist(0, 4), r.sublist(4, 8));
  }

  final List<int> cfg0;
  final List<int> cfg1;

  int get auth0 => cfg0[3];
  int get access => cfg1[0];
  bool get readProtected => access & 0x80 != 0;
  bool get configLocked => access & 0x40 != 0;
  bool get counterEnabled => access & 0x10 != 0;
  int get authLimit => access & 0x07;

  /// Proteksi password aktif bila AUTH0 menunjuk halaman yang ada di chip.
  bool protectionActive(Type2Layout l) => auth0 <= l.packPage;
}

/// ACCESS baru: PROT sesuai pilihan, AUTHLIM=0 (tanpa batas percobaan, agar
/// tidak terkunci permanen), CFGLCK=0; bit counter dipertahankan.
List<int> cfg1WithProtection(ConfigState s, {required bool readToo}) => [
      (s.access & 0x38) | (readToo ? 0x80 : 0x00),
      s.cfg1[1],
      s.cfg1[2],
      s.cfg1[3],
    ];

List<int> cfg0WithAuth0(ConfigState s, int auth0) =>
    [s.cfg0[0], s.cfg0[1], s.cfg0[2], auth0];

/// 4 karakter = teks ASCII, 8 digit hex = 4 byte mentah (seperti "enter as hex" di NFC Tools).
List<int> passwordBytes(String input) {
  if (RegExp(r'^[0-9a-fA-F]{8}$').hasMatch(input)) {
    return [
      for (var i = 0; i < 8; i += 2)
        int.parse(input.substring(i, i + 2), radix: 16),
    ];
  }
  if (input.length == 4 && input.codeUnits.every((c) => c >= 32 && c < 127)) {
    return input.codeUnits;
  }
  throw const FormatException(
      'Password harus 4 karakter (teks) atau 8 digit hex.');
}

/// Isi area data: TLV NDEF (0x03) + terminator (0xFE), dipad ke kelipatan 4 byte.
Uint8List buildType2Data(List<int> ndefMessage, Type2Layout l) {
  final n = ndefMessage.length;
  final tlv = <int>[
    0x03,
    if (n < 0xFF) n else ...[0xFF, n >> 8, n & 0xFF],
    ...ndefMessage,
    0xFE,
  ];
  if (tlv.length > l.userBytes) {
    throw FormatException(
        'Data ${tlv.length} byte melebihi kapasitas ${l.userBytes} byte ${l.name}.');
  }
  while (tlv.length % 4 != 0) {
    tlv.add(0x00);
  }
  return Uint8List.fromList(tlv);
}

List<int> buildCapabilityContainer(Type2Layout l) =>
    [0xE1, 0x10, l.ccSize, 0x00];

List<Uint8List> splitPages(Uint8List data) => [
      for (var i = 0; i < data.length; i += 4) data.sublist(i, i + 4),
    ];
