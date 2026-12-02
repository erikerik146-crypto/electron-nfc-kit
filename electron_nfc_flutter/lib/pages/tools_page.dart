import 'package:flutter/material.dart';

import '../builders.dart';
import '../nfc_service.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});
  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  final _hex = TextEditingController();
  final _newPwd = TextEditingController();
  final _curPwd = TextEditingController();
  bool _protectRead = false;
  String _output = '';
  bool _busy = false;

  @override
  void dispose() {
    _hex.dispose();
    _newPwd.dispose();
    _curPwd.dispose();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() job) async {
    setState(() {
      _busy = true;
      _output = '';
    });
    try {
      final r = await job();
      if (mounted) setState(() => _output = r);
    } on FormatException catch (e) {
      if (mounted) setState(() => _output = 'Gagal: ${e.message}');
    } catch (e) {
      if (mounted) setState(() => _output = 'Gagal: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(action)),
        ],
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme.titleMedium;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Password tag (NTAG213/215/216 dan kompatibel)', style: t),
        const SizedBox(height: 4),
        const Text(
          'Password 4 byte: ketik 4 karakter, atau 8 digit hex. Tanpa batas '
          'percobaan salah, dan konfigurasi tidak dikunci permanen. Password '
          'tersimpan di tag; jangan sampai lupa.',
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _run(NfcService.diagnoseProtection),
          icon: const Icon(Icons.health_and_safety_outlined),
          label: const Text('Cek proteksi dan tes password default'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _newPwd,
          obscureText: true,
          decoration: const InputDecoration(
              labelText: 'Password baru', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _curPwd,
          obscureText: true,
          decoration: const InputDecoration(
              labelText: 'Password saat ini (jika tag sudah berpassword)',
              border: OutlineInputBorder()),
        ),
        SwitchListTile(
          title: const Text('Lindungi pembacaan juga'),
          subtitle: const Text('Mati: siapa pun bisa baca, tulis butuh password'),
          value: _protectRead,
          onChanged: (v) => setState(() => _protectRead = v),
        ),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () async {
                      if (await _confirm(
                        'Pasang password?',
                        'Password diuji dulu sebelum proteksi diaktifkan. '
                            'Jika chip tidak mendukung, tag dibiarkan apa adanya.',
                        'Pasang',
                      )) {
                        await _run(() => NfcService.setPassword(
                              _newPwd.text,
                              protectRead: _protectRead,
                              currentPassword: _curPwd.text,
                            ));
                      }
                    },
              icon: const Icon(Icons.lock_outline),
              label: const Text('Pasang'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () => _run(() => NfcService.removePassword(_curPwd.text)),
              icon: const Icon(Icons.lock_open),
              label: const Text('Hapus'),
            ),
          ),
        ]),
        const SizedBox(height: 24),
        Text('Hapus data tag', style: t),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  if (await _confirm('Hapus data tag?',
                      'Semua record NDEF di tag akan dikosongkan.', 'Hapus')) {
                    await _run(() => NfcService.erase(
                          password: _curPwd.text.isEmpty ? null : _curPwd.text,
                        ));
                  }
                },
          icon: const Icon(Icons.delete_outline),
          label: const Text('Kosongkan tag NDEF'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  if (await _confirm(
                      'Format tag?',
                      'Seluruh area data tag dinolkan dan disiapkan sebagai NDEF kosong.',
                      'Format')) {
                    await _run(() => NfcService.erase(
                          password: _curPwd.text.isEmpty ? null : _curPwd.text,
                          wipe: true,
                        ));
                  }
                },
          icon: const Icon(Icons.cleaning_services_outlined),
          label: const Text('Format tag'),
        ),
        const SizedBox(height: 24),
        Text('Memori', style: t),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _run(NfcService.dumpMemory),
          icon: const Icon(Icons.memory),
          label: const Text('Dump memori (hex)'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _run(NfcService.diagnoseWrite),
          icon: const Icon(Icons.bug_report_outlined),
          label: const Text('Diagnosa tulis'),
        ),
        const SizedBox(height: 24),
        Text('Perintah lanjutan (hex)', style: t),
        const SizedBox(height: 4),
        const Text(
          'Satu perintah per baris. Contoh NTAG: 60 = GET_VERSION, '
          '30 04 = baca halaman 4-7. Perintah WRITE/LOCK yang salah bisa '
          'mengunci tag permanen.',
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _hex,
          maxLines: 4,
          style: const TextStyle(fontFamily: 'monospace'),
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(() async {
                    final cmds = _hex.text
                        .split('\n')
                        .where((l) => l.trim().isNotEmpty)
                        .toList();
                    if (cmds.isEmpty) return 'Isi perintah dulu.';
                    for (final c in cmds) {
                      parseHex(c); // validasi sebelum sesi NFC dimulai
                    }
                    return (await NfcService.sendRaw(cmds)).join('\n');
                  }),
          icon: const Icon(Icons.send),
          label: Text(_busy ? 'Menunggu tag...' : 'Kirim'),
        ),
        if (_output.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: SelectableText(_output,
                style: const TextStyle(fontFamily: 'monospace')),
          ),
      ],
    );
  }
}
