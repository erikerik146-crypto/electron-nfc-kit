import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:ndef/ndef.dart' as ndef;

import 'builders.dart';
import 'report.dart';
import 'type2.dart';

class _Job {
  _Job(this.action);
  final Future<Object?> Function(NFCTag tag) action;
  final Completer<Object?> done = Completer<Object?>();
}

class NfcException implements Exception {
  NfcException(this.message);
  final String message;
  @override
  String toString() => message;
}

enum WriteMode {
  /// Android: raw Type 2 dulu bila chip NTAG21x, lalu cara standar.
  /// iOS: cara standar (Core NFC) dulu, lalu raw.
  auto,

  /// Tulis halaman demi halaman lewat perintah WRITE (0xA2).
  raw,

  /// Hanya cara standar platform (Android Ndef / iOS Core NFC), seperti aplikasi biasa.
  standard,
}

/// Chip bukan keluarga NTAG213/215/216, jadi mode raw tidak berlaku.
class _NotType2 implements Exception {
  const _NotType2();
}

const String appVersion = 'Electron NFC Kit (Flutter) v1.0.0';

class TagReport {
  TagReport(
    this.tag,
    this.records, {
    this.dump,
    this.chip,
    this.config,
    this.counter,
    this.ndefUsed,
  });

  final NFCTag tag;
  final List<ndef.NDEFRecord> records;
  final List<String>? dump;
  final ChipInfo? chip;
  final ConfigState? config;
  final int? counter;
  final int? ndefUsed;

  String get tagTypeName => tag.type.toString().split('.').last;

  String? get forumType =>
      nfcForumType(tagType: tagTypeName, standard: tag.standard, chip: chip);

  bool get passwordActive {
    final l = chip?.layout;
    final c = config;
    return l != null && c != null && c.protectionActive(l);
  }

  List<TagBadge> get badges => buildBadges(
        writable: tag.ndefWritable,
        passwordActive: passwordActive,
        readProtected: config?.readProtected ?? false,
        forumType: forumType,
        counterOn: config?.counterEnabled ?? false,
        nxp: chip?.isNxp,
      );

  String toText() => buildScanReport(
        standard: tag.standard,
        uidHex: tag.id,
        atqaHex: tag.atqa,
        sakHex: tag.sak,
        chip: chip,
        config: config,
        ndefUsed: ndefUsed,
        ndefCapacity: tag.ndefCapacity,
        writable: tag.ndefWritable,
        counter: counter,
        footer:
            '${DateTime.now().toString().substring(0, 19)} - $appVersion',
      );
}

/// Pembungkus di atas flutter_nfc_kit. Satu fungsi publik = satu sesi NFC.
class NfcService {
  static bool get supportsMifareClassic => Platform.isAndroid;

  // ------------------------------------------------------ scan otomatis

  /// Android: reader mode menyala terus selama app di depan, di semua tab.
  /// Tag yang di-tap tidak pernah jatuh ke dialog sistem "Buka apl untuk
  /// memproses tag?". Bila ada operasi menunggu (tulis, password, dll.) tag
  /// dipakai untuk operasi itu; bila tidak, tag dibaca dan hasilnya ditampilkan.
  /// iOS selalu menampilkan sheet sistem, jadi tetap lewat tombol.
  static bool get autoScanSupported => Platform.isAndroid;

  /// Laporan tag terakhir yang terbaca otomatis.
  static final ValueNotifier<TagReport?> latest = ValueNotifier(null);

  /// Pesan status (mis. "NFC mati"). Kosong bila siap.
  static final ValueNotifier<String> status = ValueNotifier('');

  /// Pesan hasil operasi terakhir (mis. "Berhasil ditulis"), ditampilkan di tab
  /// Baca agar hasil tulis dan hasil baca ada di satu halaman. Kosong saat tag baru terbaca.
  static final ValueNotifier<String> notice = ValueNotifier('');

  /// Naik 1 setiap penulisan/penghapusan berhasil (memicu animasi centang).
  static final ValueNotifier<int> successTick = ValueNotifier(0);

  /// Aktifkan dump MIFARE Classic pada pembacaan otomatis.
  static bool dumpClassic = false;

  /// FLAG_READER_NO_PLATFORM_SOUNDS: matikan bunyi bawaan sistem; kita
  /// ganti dengan satu bunyi klik dan getar sendiri saat tag terbaca.
  static const int _noSoundFlag = 0x100;

  static bool _autoOn = false;
  static Future<void>? _autoTask;
  static _Job? _pending;

  static void _feedback() {
    HapticFeedback.mediumImpact();
    SystemSound.play(SystemSoundType.click);
  }

  static Future<void> stopAuto() async {
    _autoOn = false;
    final t = _autoTask;
    if (t != null) await t;
  }

  static Future<void> startAuto() async {
    if (!autoScanSupported || _autoOn) return;
    _autoOn = true;
    final prev = _autoTask;
    if (prev != null) await prev;
    if (!_autoOn) return;
    _autoTask = _autoLoop().whenComplete(() => _autoTask = null);
  }

  static void _setStatus(String s) {
    if (status.value != s) status.value = s;
  }

  static Future<void> _autoLoop() async {
    String? lastUid;
    var lastAt = DateTime.fromMillisecondsSinceEpoch(0);

    while (_autoOn) {
      try {
        final a = await FlutterNfcKit.nfcAvailability;
        if (a != NFCAvailability.available) {
          _setStatus(a == NFCAvailability.not_supported
              ? 'Perangkat ini tidak punya NFC.'
              : 'NFC mati. Aktifkan NFC di Pengaturan, lalu kembali ke aplikasi.');
          await Future<void>.delayed(const Duration(seconds: 2));
          continue;
        }
        _setStatus('');
        final tag = await FlutterNfcKit.poll(
          timeout: const Duration(seconds: 5),
          androidReaderModeFlags: _noSoundFlag,
        );
        final now = DateTime.now();
        try {
          final job = _pending;
          if (job != null) {
            // Ada operasi yang menunggu: pakai tag ini untuk operasi itu.
            _pending = null;
            try {
              final r = await job.action(tag);
              _feedback();
              job.done.complete(r);
            } catch (e) {
              job.done.completeError(e);
            }
          } else {
            final report = await _buildReport(tag, dumpClassic: dumpClassic);
            // Tag yang sama masih menempel: jangan tampilkan/bunyi berulang.
            final fresh = tag.id != lastUid ||
                now.difference(lastAt) > const Duration(seconds: 5);
            if (fresh && _autoOn) {
              _feedback();
              notice.value = '';
              latest.value = report;
            }
          }
          lastUid = tag.id;
          lastAt = now;
        } finally {
          await FlutterNfcKit.finish();
        }
        await Future<void>.delayed(const Duration(milliseconds: 300));
      } catch (_) {
        // Timeout 2 detik tanpa tag adalah hal normal; ulangi.
        try {
          await FlutterNfcKit.finish();
        } catch (_) {}
        await Future<void>.delayed(const Duration(milliseconds: 150));
      }
    }
  }

  // ---------------------------------------------------------------- dasar

  static Future<void> _ensureAvailable() async {
    final a = await FlutterNfcKit.nfcAvailability;
    if (a == NFCAvailability.not_supported) {
      throw NfcException('Perangkat ini tidak punya NFC.');
    }
    if (a == NFCAvailability.disabled) {
      throw NfcException('NFC mati. Aktifkan NFC di Pengaturan.');
    }
  }

  static Future<T> _session<T>(
    String prompt,
    Future<T> Function(NFCTag tag) action,
  ) async {
    if (_autoOn) {
      // Reader mode sudah menyala: daftarkan operasi, tag berikutnya dipakai.
      if (_pending != null) {
        throw NfcException('Masih ada operasi lain yang menunggu tag.');
      }
      final job = _Job((tag) async => await action(tag));
      _pending = job;
      try {
        final r = await job.done.future.timeout(
          const Duration(seconds: 30),
          onTimeout: () =>
              throw NfcException('Waktu habis: tidak ada tag yang didekatkan.'),
        );
        return r as T;
      } finally {
        if (identical(_pending, job)) _pending = null;
      }
    }

    await _ensureAvailable();
    final tag = await FlutterNfcKit.poll(
      timeout: const Duration(seconds: 30),
      iosAlertMessage: prompt,
      androidReaderModeFlags: _noSoundFlag,
    );
    try {
      final result = await action(tag);
      await FlutterNfcKit.finish(iosAlertMessage: 'Selesai');
      _feedback();
      return result;
    } catch (e) {
      await FlutterNfcKit.finish(iosErrorMessage: 'Gagal');
      rethrow;
    }
  }

  // ------------------------------------------------- perintah Type 2 mentah

  static Future<Uint8List> _tx(List<int> cmd) async {
    final resp = await FlutterNfcKit.transceive(toHex(cmd));
    final s = resp.toString();
    return s.isEmpty ? Uint8List(0) : parseHex(s);
  }

  /// READ (0x30): 16 byte = 4 halaman mulai dari [page].
  static Future<Uint8List> _readPages(int page) async {
    final r = await _tx([0x30, page]);
    if (r.length < 16) {
      throw NfcException('Halaman $page tidak bisa dibaca (proteksi baca?).');
    }
    return r;
  }

  /// WRITE (0xA2). Tag yang menolak (NAK) menyebabkan error; kita juga
  /// verifikasi dengan membaca balik karena sebagian plugin tidak melaporkan ACK.
  static Future<void> _writePage(int page, List<int> data,
      {bool verify = true}) async {
    Object? err;
    try {
      await _tx([0xA2, page, ...data]);
    } catch (e) {
      err = e;
    }
    if (!verify) return;
    final back = await _readPages(page);
    for (var i = 0; i < 4; i++) {
      if (back[i] != data[i]) {
        throw NfcException(
            'Halaman $page gagal ditulis${err == null ? '' : ' ($err)'}. '
            'Jika tag berpassword, isi kolom password lalu tap ulang.');
      }
    }
  }

  /// PWD_AUTH (0x1B). Mengembalikan PACK bila berhasil, null bila ditolak.
  static Future<List<int>?> _auth(List<int> pwd) async {
    try {
      final r = await _tx([0x1B, ...pwd]);
      return r.length >= 2 ? r.sublist(0, 2) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<ChipInfo?> _chipInfo() async {
    try {
      return ChipInfo.tryParse(await _tx([0x60]));
    } catch (_) {
      return null;
    }
  }

  static Future<Type2Layout> _layoutOrThrow() async {
    final layout = (await _chipInfo())?.layout;
    if (layout == null) {
      throw NfcException(
          'Chip bukan NTAG213/215/216 atau GET_VERSION tidak dijawab. '
          'Fitur ini dibatalkan agar tag tidak rusak.');
    }
    return layout;
  }

  static String _hexList(List<int> b) => toHex(b);

  // ------------------------------------------------------------------ baca

  static Future<TagReport> read({bool dumpClassic = false}) =>
      _session('Dekatkan ke tag NFC',
          (tag) => _buildReport(tag, dumpClassic: dumpClassic));

  static Future<TagReport> _buildReport(NFCTag tag,
      {bool dumpClassic = false}) async {
        var records = <ndef.NDEFRecord>[];
        if (tag.ndefAvailable == true) {
          records = await FlutterNfcKit.readNDEFRecords();
        }
        final nonEmpty = records
            .where((r) => r.tnf != ndef.TypeNameFormat.empty)
            .toList();
        final used =
            nonEmpty.isEmpty ? 0 : ndef.encodeNdefMessage(nonEmpty).length;

        ChipInfo? chip;
        ConfigState? config;
        int? counter;
        final sak = int.tryParse(tag.sak ?? '', radix: 16);
        if (sak == 0 || tag.type == NFCTagType.mifare_ultralight) {
          chip = await _chipInfo();
          final layout = chip?.layout;
          if (layout != null) {
            try {
              config =
                  ConfigState.fromRead(await _readPages(layout.cfg0Page));
              if (config.counterEnabled) {
                final c = await _tx([0x39, 0x02]);
                if (c.length >= 3) counter = c[0] | (c[1] << 8) | (c[2] << 16);
              }
            } catch (_) {
              // halaman konfigurasi terproteksi baca; biarkan kosong
            }
          }
        }

        List<String>? dump;
        if (dumpClassic &&
            supportsMifareClassic &&
            tag.type == NFCTagType.mifare_classic) {
          dump = await _dumpClassic();
        }
        return TagReport(tag, records,
            dump: dump,
            chip: chip,
            config: config,
            counter: counter,
            ndefUsed: used);
  }

  /// MIFARE Classic hanya bisa di Android (iOS tidak membukanya).
  static Future<List<String>> _dumpClassic() async {
    final lines = <String>[];
    for (var s = 0; s < 16; s++) {
      final ok =
          await FlutterNfcKit.authenticateSector(s, keyA: 'FFFFFFFFFFFF');
      if (!ok) {
        lines.add('Sektor $s: terkunci (key default salah)');
        continue;
      }
      for (var b = 0; b < 4; b++) {
        final block = s * 4 + b;
        final data = await FlutterNfcKit.readBlock(block);
        lines.add('Blok ${block.toString().padLeft(2)}: ${toHex(data)}');
      }
    }
    return lines;
  }

  // ----------------------------------------------------------------- tulis

  /// Tulis NDEF. Mengembalikan keterangan cara yang berhasil dipakai.
  static Future<String> writeNdef(
    List<ndef.NDEFRecord> records, {
    String? password,
    WriteMode mode = WriteMode.auto,
  }) =>
      _session('Dekatkan ke tag untuk menulis', (tag) async {
        final pwd = (password == null || password.isEmpty) ? null : password;
        final note = await _writeMessage(
            tag, records, ndef.encodeNdefMessage(records),
            password: pwd, mode: mode);
        await _publish(tag, note);
        return note;
      });

  /// Setelah tulis berhasil: baca ulang tag di sesi yang sama dan tampilkan di tab Baca.
  static Future<void> _publish(NFCTag tag, String note) async {
    notice.value = note;
    successTick.value++;
    try {
      latest.value = await _buildReport(tag);
    } catch (_) {
      // tag mungkin tidak bisa dibaca ulang; pesan sukses tetap tampil
    }
  }

  static Future<void> _writeStandard(
      NFCTag tag, List<ndef.NDEFRecord> records) async {
    if (tag.ndefAvailable == true && tag.ndefWritable == false) {
      throw NfcException('Tag read-only.');
    }
    await FlutterNfcKit.writeNDEFRecords(records);
  }

  static Future<String> _writeMessage(
    NFCTag tag,
    List<ndef.NDEFRecord> records,
    List<int> message, {
    String? password,
    required WriteMode mode,
    bool wipe = false,
  }) async {
    const noType2 = 'Chip bukan NTAG213/215/216 atau GET_VERSION tidak dijawab, '
        'jadi mode raw tidak bisa dipakai.';

    if (mode == WriteMode.standard) {
      await _writeStandard(tag, records);
      return 'Berhasil ditulis (cara standar platform).';
    }

    // Raw lebih dulu: di Android, bila password dipakai, atau bila dipilih.
    // Satu kegagalan di tengah penulisan bisa membuat koneksi tag putus,
    // jadi kegagalan raw yang nyata tidak dilanjutkan ke cara lain.
    if (mode == WriteMode.raw || password != null || Platform.isAndroid) {
      try {
        return await _writeRaw(message, password: password, wipe: wipe);
      } on _NotType2 {
        if (mode == WriteMode.raw || password != null) {
          throw NfcException(noType2);
        }
      }
      await _writeStandard(tag, records);
      return 'Berhasil ditulis (cara standar platform).';
    }

    // iOS otomatis: Core NFC dulu, raw sebagai cadangan.
    try {
      await _writeStandard(tag, records);
      return 'Berhasil ditulis (cara standar iOS).';
    } catch (e) {
      try {
        return await _writeRaw(message, wipe: wipe);
      } on _NotType2 {
        throw NfcException('Cara standar gagal ($e).');
      } catch (e2) {
        throw NfcException('Cara standar gagal ($e). Mode raw juga gagal: $e2');
      }
    }
  }

  /// Tulis TLV NDEF langsung ke halaman memori NTAG21x. Tidak menolak tag
  /// hanya karena AUTH0 terisi: sebagian chip klon (termasuk EL-N213) memuat
  /// AUTH0=0x04 tetapi tetap menerima tulis tanpa password.
  static Future<String> _writeRaw(List<int> message,
      {String? password, bool wipe = false}) async {
    final layout = (await _chipInfo())?.layout;
    if (layout == null) throw const _NotType2();

    var note = '';
    if (password != null && password.isNotEmpty) {
      if (await _auth(passwordBytes(password)) == null) {
        throw NfcException('Password ditolak tag. Tap ulang lalu coba lagi.');
      }
      note = ', terautentikasi';
    }

    final Uint8List data;
    try {
      data = buildType2Data(message, layout);
    } on FormatException catch (e) {
      throw NfcException(e.message);
    }

    final cc = await _readPages(3);
    if (cc[0] != 0xE1) {
      await _writePage(3, buildCapabilityContainer(layout));
    }

    final pages = splitPages(data);
    for (var i = 0; i < pages.length; i++) {
      await _writePage(4 + i, pages[i]);
    }
    if (wipe) {
      final last = 3 + layout.userBytes ~/ 4;
      for (var p = 4 + pages.length; p <= last; p++) {
        await _writePage(p, const [0, 0, 0, 0], verify: false);
      }
    }
    return 'Berhasil ditulis (mode raw Type 2$note).';
  }

  /// Kosongkan pesan NDEF (TLV kosong). Dengan [wipe] seluruh area data dinolkan (Format).
  static Future<String> erase({String? password, bool wipe = false}) =>
      _session(
        wipe ? 'Dekatkan ke tag untuk format' : 'Dekatkan ke tag untuk menghapus',
        (tag) async {
          final note = await _writeMessage(
            tag,
            [ndef.NDEFRecord(tnf: ndef.TypeNameFormat.empty)],
            const [],
            password: (password == null || password.isEmpty) ? null : password,
            mode: WriteMode.auto,
            wipe: wipe,
          );
          await _publish(tag, note);
          return note;
        },
      );

  /// Dump halaman memori NTAG21x (hex).
  static Future<String> dumpMemory() =>
      _session('Dekatkan ke tag', (tag) async {
        final layout = (await _chipInfo())?.layout;
        if (layout == null) {
          throw NfcException('Dump memori hanya untuk NTAG213/215/216.');
        }
        final b = StringBuffer();
        for (var p = 0; p < layout.totalPages; p += 4) {
          try {
            final r = await _readPages(p);
            for (var i = 0; i < 4 && p + i < layout.totalPages; i++) {
              final n = (p + i).toRadixString(16).padLeft(2, '0').toUpperCase();
              b.writeln(
                  '$n: ${formatHexSpaced(toHex(r.sublist(i * 4, i * 4 + 4)))}');
            }
          } catch (_) {
            b.writeln('Mulai halaman 0x${p.toRadixString(16)}: tidak terbaca '
                '(proteksi baca?).');
            break;
          }
        }
        return b.toString().trimRight();
      });

  /// Diagnosa kenapa tulis ditolak: baca lock bit, CC, konfigurasi, lalu coba
  /// menulis ulang isi halaman 4 yang sama (tidak mengubah data tag).
  static Future<String> diagnoseWrite() =>
      _session('Dekatkan ke tag', (tag) async {
        final b = StringBuffer();
        final info = await _chipInfo();
        b.writeln('GET_VERSION: '
            '${info == null ? 'tidak dijawab' : formatHexSpaced(toHex(info.raw))}');
        final head = await _readPages(0); // halaman 0-3
        b.writeln('Halaman 0-3: ${formatHexSpaced(toHex(head.sublist(0, 16)))}');
        final lock0 = head[10];
        final lock1 = head[11];
        b.writeln('Lock statik: ${hex2(lock0)} ${hex2(lock1)}'
            '${(lock0 & 0x10) != 0 ? ' -> halaman 4 TERKUNCI (bit L4)' : ' -> halaman 4 tidak terkunci'}');
        b.writeln('CC: ${formatHexSpaced(toHex(head.sublist(12, 16)))}');
        final layout = info?.layout;
        if (layout != null) {
          try {
            final cfg = ConfigState.fromRead(await _readPages(layout.cfg0Page));
            b.writeln('AUTH0: ${hex2(cfg.auth0)}  ACCESS: ${hex2(cfg.access)}');
          } catch (e) {
            b.writeln('Konfigurasi tidak terbaca: $e');
          }
        }
        final same = (await _readPages(4)).sublist(0, 4);
        b.writeln('Halaman 4: ${formatHexSpaced(toHex(same))}');
        try {
          final r = await _tx([0xA2, 4, ...same]);
          b.write('Tes tulis halaman 4 (isi yang sama): DITERIMA '
              '(respons ${r.isEmpty ? 'kosong' : toHex(r)}).');
        } catch (e) {
          b.write('Tes tulis halaman 4 (isi yang sama): DITOLAK ($e).');
        }
        return b.toString();
      });

  // -------------------------------------------------------------- password

  /// Diagnosa: apakah tag terproteksi dan apakah password default FFFFFFFF diterima.
  static Future<String> diagnoseProtection() =>
      _session('Dekatkan ke tag', (tag) async {
        final layout = await _layoutOrThrow();
        final cfg = ConfigState.fromRead(await _readPages(layout.cfg0Page));
        final b = StringBuffer()
          ..writeln('Chip: ${layout.name}')
          ..writeln('AUTH0: ${hex2(cfg.auth0)}  ACCESS: ${hex2(cfg.access)}')
          ..writeln(cfg.protectionActive(layout)
              ? 'Proteksi tulis AKTIF mulai halaman ${cfg.auth0}'
                  '${cfg.readProtected ? ' (baca juga dilindungi)' : ''}.'
              : 'Proteksi password tidak aktif.')
          ..writeln('Batas percobaan salah (AUTHLIM): ${cfg.authLimit == 0 ? 'tanpa batas' : cfg.authLimit}')
          ..writeln(cfg.configLocked ? 'Konfigurasi TERKUNCI permanen.' : '');
        final pack = await _auth(kDefaultPassword);
        b.write(pack == null
            ? 'Password default FFFFFFFF: ditolak.'
            : 'Password default FFFFFFFF: DITERIMA (PACK ${_hexList(pack)}).');
        return b.toString().trim();
      });

  /// Pasang password. PWD dan PACK ditulis dulu dan diuji lewat PWD_AUTH;
  /// proteksi baru diaktifkan hanya jika uji itu lolos (mencegah tag terkunci
  /// pada chip klon yang tata letak konfigurasinya berbeda).
  static Future<String> setPassword(
    String password, {
    bool protectRead = false,
    String? currentPassword,
  }) =>
      _session('Dekatkan ke tag untuk memasang password', (tag) async {
        final newPwd = passwordBytes(password);
        final layout = await _layoutOrThrow();
        var cfg = ConfigState.fromRead(await _readPages(layout.cfg0Page));
        if (cfg.configLocked) {
          throw NfcException(
              'Konfigurasi tag sudah dikunci permanen (CFGLCK). Tidak bisa diubah.');
        }
        if (cfg.protectionActive(layout)) {
          final cur = (currentPassword == null || currentPassword.isEmpty)
              ? kDefaultPassword
              : passwordBytes(currentPassword);
          if (await _auth(cur) == null) {
            throw NfcException(
                'Tag sudah terproteksi dan password saat ini ditolak. '
                'Isi "Password saat ini", lalu scan ulang.');
          }
          cfg = ConfigState.fromRead(await _readPages(layout.cfg0Page));
        }

        await _writePage(layout.pwdPage, newPwd, verify: false);
        await _writePage(layout.packPage, kDefaultPack, verify: false);

        final pack = await _auth(newPwd);
        if (pack == null || pack[0] != kDefaultPack[0] || pack[1] != kDefaultPack[1]) {
          throw NfcException(
              'Uji password gagal, proteksi TIDAK diaktifkan. Chip ini mungkin '
              'tidak mendukung PWD_AUTH standar NTAG. Tag aman dan tetap bisa ditulis.');
        }

        await _writePage(
            layout.cfg1Page, cfg1WithProtection(cfg, readToo: protectRead));
        await _writePage(layout.cfg0Page, cfg0WithAuth0(cfg, 0x04));
        return 'Password terpasang. Menulis di tag sekarang butuh password'
            '${protectRead ? ' (membaca juga)' : ''}. PACK: ${_hexList(kDefaultPack.sublist(0, 2))}.';
      });

  static Future<String> removePassword(String currentPassword) =>
      _session('Dekatkan ke tag untuk menghapus password', (tag) async {
        final layout = await _layoutOrThrow();
        final pwd = currentPassword.isEmpty
            ? kDefaultPassword
            : passwordBytes(currentPassword);
        if (await _auth(pwd) == null) {
          throw NfcException('Password ditolak. Scan ulang lalu coba lagi.');
        }
        final cfg = ConfigState.fromRead(await _readPages(layout.cfg0Page));
        if (cfg.configLocked) {
          throw NfcException('Konfigurasi tag terkunci permanen.');
        }
        await _writePage(layout.cfg0Page, cfg0WithAuth0(cfg, kAuth0Disabled));
        await _writePage(layout.cfg1Page,
            [cfg.access & 0x38, cfg.cfg1[1], cfg.cfg1[2], cfg.cfg1[3]]);
        await _writePage(layout.pwdPage, kDefaultPassword, verify: false);
        await _writePage(layout.packPage, const [0, 0, 0, 0], verify: false);
        return 'Password dihapus. Tag kembali bisa ditulis tanpa password.';
      });

  // --------------------------------------------------------------- mentah

  /// Kirim perintah hex satu per satu, kembalikan "perintah -> respons".
  static Future<List<String>> sendRaw(List<String> hexCommands) =>
      _session('Dekatkan ke tag', (tag) async {
        final out = <String>[];
        for (final cmd in hexCommands) {
          final clean = toHex(parseHex(cmd));
          try {
            final resp = await FlutterNfcKit.transceive(clean);
            out.add('$clean -> $resp');
          } catch (e) {
            out.add('$clean -> ERROR $e');
          }
        }
        return out;
      });
}
