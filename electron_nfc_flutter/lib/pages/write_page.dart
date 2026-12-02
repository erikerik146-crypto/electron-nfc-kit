import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ndef/ndef.dart' as ndef;

import '../builders.dart';
import '../nfc_service.dart';

/// Halaman Tulis meniru alur NFC Tools: tambah satu atau lebih record ke daftar,
/// lalu tulis semuanya ke tag dengan satu tap.

enum RecordKind { text, url, uri, phone, sms, email, location, wifi, vcard, mime }

const _labels = {
  RecordKind.text: 'Teks',
  RecordKind.url: 'URL (situs web)',
  RecordKind.uri: 'URI kustom',
  RecordKind.phone: 'Nomor telepon',
  RecordKind.sms: 'SMS',
  RecordKind.email: 'Email',
  RecordKind.location: 'Lokasi',
  RecordKind.wifi: 'Wi-Fi',
  RecordKind.vcard: 'Kontak (vCard)',
  RecordKind.mime: 'Data MIME',
};

const _fields = {
  RecordKind.text: {'text': 'Teks', 'lang': 'Bahasa (mis. id)'},
  RecordKind.url: {'url': 'Alamat (mis. electron.id)'},
  RecordKind.uri: {'uri': 'URI lengkap (mis. geo:-6.2,106.8)'},
  RecordKind.phone: {'phone': 'Nomor telepon'},
  RecordKind.sms: {'phone': 'Nomor', 'body': 'Isi pesan'},
  RecordKind.email: {'to': 'Alamat email', 'subject': 'Subjek', 'body': 'Isi'},
  RecordKind.location: {
    'lat': 'Latitude',
    'lon': 'Longitude',
    'label': 'Label',
  },
  RecordKind.wifi: {'ssid': 'Nama jaringan (SSID)', 'password': 'Password'},
  RecordKind.vcard: {
    'name': 'Nama',
    'phone': 'Telepon',
    'email': 'Email',
    'org': 'Perusahaan',
    'url': 'Website',
  },
  RecordKind.mime: {'type': 'Tipe MIME (text/plain)', 'data': 'Isi'},
};

const _urlPrefixes = ['https://', 'http://', 'https://www.', 'http://www.'];

class _Item {
  _Item(this.kind, this.detail, this.records);
  final RecordKind kind;
  final String detail;
  final List<ndef.NDEFRecord> records;
}

class WritePage extends StatefulWidget {
  const WritePage({super.key});
  @override
  State<WritePage> createState() => _WritePageState();
}

class _WritePageState extends State<WritePage> {
  final _items = <_Item>[];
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
    final item = await showModalBottomSheet<_Item>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _RecordEditor(),
    );
    if (item != null) {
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Record (${_items.length})',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Belum ada record. Tekan "Tambah record".'),
          ),
        for (var i = 0; i < _items.length; i++)
          Card(
            child: ListTile(
              title: Text(_labels[_items[i].kind]!),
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
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _busy ? null : _addRecord,
          icon: const Icon(Icons.add),
          label: const Text('Tambah record'),
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        const Text('Mode tulis'),
        const SizedBox(height: 8),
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
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _write,
          icon: const Icon(Icons.edit),
          label: Text(_busy
              ? 'Menunggu tag...'
              : 'Tulis${_items.isEmpty ? '' : ' ($_bytes${cap == null ? '' : ' / $cap'} byte)'}'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SelectableText(_message!),
          ),
      ],
    );
  }
}

class _RecordEditor extends StatefulWidget {
  const _RecordEditor();
  @override
  State<_RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<_RecordEditor> {
  RecordKind _kind = RecordKind.url;
  String _prefix = _urlPrefixes.first;
  bool _openWifi = false;
  String? _error;
  final _c = <String, TextEditingController>{};

  TextEditingController _ctrl(String key) =>
      _c.putIfAbsent(key, () => TextEditingController());
  String _v(String key) => _ctrl(key).text.trim();

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  _Item _build() {
    switch (_kind) {
      case RecordKind.text:
        if (_v('text').isEmpty) throw NfcException('Teks kosong.');
        return _Item(_kind, _ctrl('text').text, [
          ndef.TextRecord(
              text: _ctrl('text').text,
              language: _v('lang').isEmpty ? 'en' : _v('lang'))
        ]);
      case RecordKind.url:
        if (_v('url').isEmpty) throw NfcException('Alamat kosong.');
        final full = buildUrl(_prefix, _v('url'));
        return _Item(_kind, full, [ndef.UriRecord.fromString(full)]);
      case RecordKind.uri:
        if (!_v('uri').contains(':')) {
          throw NfcException('URI harus memuat skema, mis. https:// atau geo:');
        }
        return _Item(_kind, _v('uri'), [ndef.UriRecord.fromString(_v('uri'))]);
      case RecordKind.phone:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return _Item(_kind, _v('phone'),
            [ndef.UriRecord.fromString('tel:${_v('phone')}')]);
      case RecordKind.sms:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return _Item(_kind, _v('phone'), [
          ndef.UriRecord.fromString(buildSmsUri(_v('phone'), body: _v('body')))
        ]);
      case RecordKind.email:
        if (_v('to').isEmpty) throw NfcException('Alamat email kosong.');
        return _Item(_kind, _v('to'), [
          ndef.UriRecord.fromString(
              buildEmailUri(_v('to'), subject: _v('subject'), body: _v('body')))
        ]);
      case RecordKind.location:
        if (double.tryParse(_v('lat')) == null ||
            double.tryParse(_v('lon')) == null) {
          throw NfcException('Latitude/longitude harus angka.');
        }
        return _Item(_kind, '${_v('lat')}, ${_v('lon')}', [
          ndef.UriRecord.fromString(
              buildGeoUri(_v('lat'), _v('lon'), label: _v('label')))
        ]);
      case RecordKind.wifi:
        if (_v('ssid').isEmpty) throw NfcException('SSID kosong.');
        if (!_openWifi && _v('password').length < 8) {
          throw NfcException('Password WPA minimal 8 karakter.');
        }
        return _Item(_kind, _v('ssid'), [
          mimeRecord(
            'application/vnd.wfa.wsc',
            buildWifiPayload(
                ssid: _v('ssid'), password: _v('password'), open: _openWifi),
          )
        ]);
      case RecordKind.vcard:
        if (_v('name').isEmpty) throw NfcException('Nama kosong.');
        final card = buildVCard(
          name: _v('name'),
          phone: _v('phone'),
          email: _v('email'),
          org: _v('org'),
          url: _v('url'),
        );
        return _Item(_kind, _v('name'), [mimeRecord('text/vcard', utf8.encode(card))]);
      case RecordKind.mime:
        if (!_v('type').contains('/')) {
          throw NfcException('Tipe MIME harus seperti text/plain.');
        }
        return _Item(_kind, _v('type'),
            [mimeRecord(_v('type'), utf8.encode(_ctrl('data').text))]);
    }
  }

  void _add() {
    try {
      Navigator.pop(context, _build());
    } on NfcException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = _fields[_kind]!;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<RecordKind>(
              value: _kind,
              decoration: const InputDecoration(
                  labelText: 'Jenis record', border: OutlineInputBorder()),
              items: [
                for (final k in RecordKind.values)
                  DropdownMenuItem(value: k, child: Text(_labels[k]!)),
              ],
              onChanged: (k) => setState(() {
                _kind = k!;
                _error = null;
              }),
            ),
            const SizedBox(height: 12),
            if (_kind == RecordKind.url)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: DropdownButtonFormField<String>(
                  value: _prefix,
                  decoration: const InputDecoration(
                      labelText: 'Protokol', border: OutlineInputBorder()),
                  items: [
                    for (final p in _urlPrefixes)
                      DropdownMenuItem(value: p, child: Text(p)),
                  ],
                  onChanged: (p) => setState(() => _prefix = p!),
                ),
              ),
            if (_kind == RecordKind.wifi)
              SwitchListTile(
                title: const Text('Jaringan terbuka (tanpa password)'),
                value: _openWifi,
                onChanged: (v) => setState(() => _openWifi = v),
              ),
            for (final e in fields.entries)
              if (!(_kind == RecordKind.wifi &&
                  _openWifi &&
                  e.key == 'password'))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _ctrl(e.key),
                    obscureText: _kind == RecordKind.wifi && e.key == 'password',
                    maxLines: (e.key == 'data' || e.key == 'body') ? 3 : 1,
                    decoration: InputDecoration(
                        labelText: e.value, border: const OutlineInputBorder()),
                  ),
                ),
            if (_kind == RecordKind.wifi)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Password tersimpan sebagai teks biasa di tag. Di iPhone, tag '
                  'Wi-Fi bisa ditulis tetapi tidak otomatis menyambung saat di-tap.',
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            FilledButton(onPressed: _add, child: const Text('Tambahkan')),
          ],
        ),
      ),
    );
  }
}
