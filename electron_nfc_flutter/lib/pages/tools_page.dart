import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../builders.dart';
import '../nfc_service.dart';
import '../widgets/success_check.dart';

/// Tab "Lainnya": daftar menu sederhana. Tiap menu membuka dialog kecil yang
/// hanya meminta isian yang diperlukan, lalu menunggu tag di-tap.
class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});
  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  bool _busy = false;

  /// Jalankan tugas NFC; hasil ditampilkan di dialog (centang jika berhasil).
  Future<void> _run(Future<String> Function() job, {bool info = false}) async {
    setState(() => _busy = true);
    String out;
    bool ok = true;
    try {
      out = await job();
    } on FormatException catch (e) {
      out = e.message;
      ok = false;
    } catch (e) {
      out = '$e';
      ok = false;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok && !info && !out.startsWith('Gagal')) {
      await showSuccessAnimation(context, out.split('\n').first);
    } else {
      await _showText(ok && !out.startsWith('Gagal') ? 'Hasil' : 'Gagal', out);
    }
  }

  Future<void> _showText(String title, String text) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: SelectableText(text,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(ClipboardData(text: text)),
            child: const Text('Salin'),
          ),
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
        ],
      ),
    );
  }

  /// Dialog isian. [fields] berisi label; hasil: nilai tiap isian, atau null jika batal.
  Future<List<String>?> _ask({
    required String title,
    String? body,
    required String action,
    List<String> fields = const [],
    String? switchLabel,
    ValueNotifier<bool>? switchValue,
  }) {
    final ctrls = [for (final _ in fields) TextEditingController()];
    return showDialog<List<String>>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (body != null) Text(body),
            for (var i = 0; i < fields.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: ctrls[i],
                  obscureText: true,
                  decoration: InputDecoration(
                      labelText: fields[i], border: const OutlineInputBorder()),
                ),
              ),
            if (switchLabel != null && switchValue != null)
              ValueListenableBuilder<bool>(
                valueListenable: switchValue,
                builder: (_, v, __) => SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(switchLabel),
                  value: v,
                  onChanged: (x) => switchValue.value = x,
                ),
              ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          FilledButton(
            onPressed: () =>
                Navigator.pop(ctx, [for (final c in ctrls) c.text.trim()]),
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<void> _setPassword() async {
    final protectRead = ValueNotifier(false);
    final r = await _ask(
      title: 'Pasang password',
      body: '4 karakter, atau 8 digit hex. Simpan baik-baik: password '
          'tersimpan di tag.',
      action: 'Pasang',
      fields: const ['Password baru', 'Password lama (jika sudah ada)'],
      switchLabel: 'Kunci juga pembacaan',
      switchValue: protectRead,
    );
    if (r == null) return;
    await _run(() => NfcService.setPassword(r[0],
        protectRead: protectRead.value, currentPassword: r[1]));
  }

  Future<void> _removePassword() async {
    final r = await _ask(
      title: 'Hapus password',
      action: 'Hapus',
      fields: const ['Password saat ini'],
    );
    if (r == null) return;
    await _run(() => NfcService.removePassword(r[0]));
  }

  Future<void> _erase({required bool wipe}) async {
    final r = await _ask(
      title: wipe ? 'Format tag?' : 'Kosongkan tag?',
      body: wipe
          ? 'Seluruh area data dinolkan dan disiapkan sebagai NDEF kosong.'
          : 'Semua record NDEF di tag akan dihapus.',
      action: wipe ? 'Format' : 'Kosongkan',
      fields: const ['Password tag (kosongkan jika tidak ada)'],
    );
    if (r == null) return;
    await _run(() => NfcService.erase(
        password: r[0].isEmpty ? null : r[0], wipe: wipe));
  }

  Future<void> _rawCommands() async {
    final ctrl = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Perintah hex'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Satu perintah per baris. Contoh: 60 = GET_VERSION, '
              '30 04 = baca halaman 4-7. Perintah WRITE/LOCK yang salah bisa '
              'mengunci tag permanen.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            maxLines: 4,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Kirim')),
        ],
      ),
    );
    if (go != true) return;
    await _run(() async {
      final cmds =
          ctrl.text.split('\n').where((l) => l.trim().isNotEmpty).toList();
      if (cmds.isEmpty) return 'Isi perintah dulu.';
      for (final c in cmds) {
        parseHex(c);
      }
      return (await NfcService.sendRaw(cmds)).join('\n');
    }, info: true);
  }

  Widget _item(IconData icon, String title, String subtitle, VoidCallback f) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      enabled: !_busy,
      onTap: f,
    );
  }

  Widget _header(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: Theme.of(context).colorScheme.primary)),
      );

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        if (_busy) const LinearProgressIndicator(),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Dekatkan tag ke belakang HP...'),
          ),
        _header('Keamanan'),
        _item(Icons.lock_outline, 'Pasang password',
            'Lindungi tag dengan password', _setPassword),
        _item(Icons.lock_open, 'Hapus password', 'Buka proteksi tag',
            _removePassword),
        _header('Data tag'),
        _item(Icons.delete_outline, 'Kosongkan tag',
            'Hapus semua record NDEF', () => _erase(wipe: false)),
        _item(Icons.cleaning_services_outlined, 'Format tag',
            'Nolkan seluruh memori', () => _erase(wipe: true)),
        _header('Info dan diagnosa'),
        _item(Icons.health_and_safety_outlined, 'Cek proteksi',
            'Status password dan tes password default',
            () => _run(NfcService.diagnoseProtection, info: true)),
        _item(Icons.memory, 'Dump memori', 'Tampilkan isi memori (hex)',
            () => _run(NfcService.dumpMemory, info: true)),
        _item(Icons.bug_report_outlined, 'Diagnosa tulis',
            'Uji kemampuan tulis tag',
            () => _run(NfcService.diagnoseWrite, info: true)),
        _header('Lanjutan'),
        _item(Icons.terminal, 'Perintah hex', 'Kirim perintah mentah ke tag',
            _rawCommands),
      ],
    );
  }
}
