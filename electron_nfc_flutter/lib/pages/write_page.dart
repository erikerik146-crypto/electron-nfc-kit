import 'package:flutter/material.dart';
import 'package:ndef/ndef.dart' as ndef;

import '../nfc_service.dart';
import 'record_picker_page.dart';
import 'record_types.dart';

/// Halaman Tulis meniru NFC Tools: daftar record, tombol "Tambah record" membuka
/// halaman daftar jenis record, dan satu tombol Tulis untuk semuanya.
class WritePage extends StatefulWidget {
  const WritePage({super.key});
  @override
  State<WritePage> createState() => _WritePageState();
}

class _WritePageState extends State<WritePage> {
  final _items = <RecordItem>[];
  final _pwd = TextEditingController();
  WriteMode _mode = WriteMode.auto;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _pwd.dispose();
    super.dispose();
  }

  List<ndef.NDEFRecord> get _records => [for (final i in _items) ...i.records];

  int get _bytes {
    if (_items.isEmpty) return 0;
    try {
      return ndef.encodeNdefMessage(_records).length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _addRecord() async {
    final item = await Navigator.of(context).push<RecordItem>(
      MaterialPageRoute(builder: (_) => const RecordPickerPage()),
    );
    if (item != null && mounted) {
      setState(() {
        _items.add(item);
        _message = null;
      });
    }
  }

  Future<void> _write() async {
    if (_items.isEmpty) {
      setState(() => _message = 'Tambahkan minimal satu record.');
      return;
    }
    setState(() {
      _busy = true;
      _message = 'Dekatkan tag ke belakang HP...';
    });
    try {
      final note = await NfcService.writeNdef(
        _records,
        password: _pwd.text.trim().isEmpty ? null : _pwd.text.trim(),
        mode: _mode,
      );
      if (mounted) setState(() => _message = note);
    } catch (e) {
      if (mounted) setState(() => _message = 'Gagal: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cap = NfcService.latest.value?.tag.ndefCapacity;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: _busy ? null : _addRecord,
              icon: const Icon(Icons.add),
              label: const Text('Tambah record'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton.tonalIcon(
              onPressed: _busy ? null : _write,
              icon: const Icon(Icons.nfc),
              label: Text(_busy
                  ? 'Menunggu tag...'
                  : 'Tulis${_items.isEmpty ? '' : ' / $_bytes${cap == null ? '' : ' dari $cap'} B'}'),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        if (_items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(children: [
              Icon(Icons.post_add, size: 56, color: scheme.outline),
              const SizedBox(height: 12),
              const Text('Belum ada record.\nTekan "Tambah record" untuk memulai.',
                  textAlign: TextAlign.center),
            ]),
          ),
        for (var i = 0; i < _items.length; i++)
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: recordInfo[_items[i].kind]!.color,
                foregroundColor: Colors.white,
                child: Icon(recordInfo[_items[i].kind]!.icon),
              ),
              title: Text(recordInfo[_items[i].kind]!.label),
              subtitle: Text(_items[i].detail,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _items.removeAt(i);
                          _message = null;
                        }),
              ),
            ),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: SelectableText(_message!),
          ),
        const SizedBox(height: 8),
        ExpansionTile(
          title: const Text('Opsi tulis'),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          children: [
            SegmentedButton<WriteMode>(
              segments: const [
                ButtonSegment(value: WriteMode.auto, label: Text('Otomatis')),
                ButtonSegment(value: WriteMode.raw, label: Text('Raw')),
                ButtonSegment(value: WriteMode.standard, label: Text('Standar')),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Otomatis cocok untuk hampir semua tag. Raw menulis halaman demi '
                'halaman (NTAG dan chip kompatibel). Standar memakai cara bawaan '
                'Android/iOS.',
              ),
            ),
            TextField(
              controller: _pwd,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password tag (hanya jika tag berpassword)',
                helperText: '4 karakter, atau 8 digit hex',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
