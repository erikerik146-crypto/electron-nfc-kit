import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ndef/ndef.dart' as ndef;

import '../builders.dart';
import '../nfc_service.dart';

enum WriteType { text, url, phone, sms, email, location, wifi, vcard, mime }

const _labels = {
  WriteType.text: 'Teks',
  WriteType.url: 'URL / URI',
  WriteType.phone: 'Telepon',
  WriteType.sms: 'SMS',
  WriteType.email: 'Email',
  WriteType.location: 'Lokasi',
  WriteType.wifi: 'Wi-Fi',
  WriteType.vcard: 'Kontak (vCard)',
  WriteType.mime: 'MIME kustom',
};

/// Field per jenis: key -> label
const _fields = {
  WriteType.text: {'text': 'Teks', 'lang': 'Bahasa (mis. id)'},
  WriteType.url: {'url': 'URL (https://...)'},
  WriteType.phone: {'phone': 'Nomor telepon'},
  WriteType.sms: {'phone': 'Nomor', 'body': 'Isi pesan'},
  WriteType.email: {'to': 'Alamat email', 'subject': 'Subjek', 'body': 'Isi'},
  WriteType.location: {'lat': 'Latitude', 'lon': 'Longitude', 'label': 'Label'},
  WriteType.wifi: {'ssid': 'Nama jaringan (SSID)', 'password': 'Password'},
  WriteType.vcard: {
    'name': 'Nama',
    'phone': 'Telepon',
    'email': 'Email',
    'org': 'Perusahaan',
    'url': 'Website',
  },
  WriteType.mime: {'type': 'Tipe MIME (text/plain)', 'data': 'Isi'},
};

class WritePage extends StatefulWidget {
  const WritePage({super.key});
  @override
  State<WritePage> createState() => _WritePageState();
}

class _WritePageState extends State<WritePage> {
  WriteType _type = WriteType.text;
  bool _openWifi = false;
  bool _busy = false;
  WriteMode _mode = WriteMode.auto;
  String? _message;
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

  List<ndef.NDEFRecord> _build() {
    switch (_type) {
      case WriteType.text:
        if (_v('text').isEmpty) throw NfcException('Teks kosong.');
        return [
          ndef.TextRecord(
              text: _ctrl('text').text,
              language: _v('lang').isEmpty ? 'en' : _v('lang'))
        ];
      case WriteType.url:
        if (_v('url').isEmpty) throw NfcException('URL kosong.');
        return [ndef.UriRecord.fromString(_v('url'))];
      case WriteType.phone:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return [ndef.UriRecord.fromString('tel:${_v('phone')}')];
      case WriteType.sms:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return [
          ndef.UriRecord.fromString(buildSmsUri(_v('phone'), body: _v('body')))
        ];
      case WriteType.email:
        if (_v('to').isEmpty) throw NfcException('Alamat email kosong.');
        return [
          ndef.UriRecord.fromString(
              buildEmailUri(_v('to'), subject: _v('subject'), body: _v('body')))
        ];
      case WriteType.location:
        if (double.tryParse(_v('lat')) == null ||
            double.tryParse(_v('lon')) == null) {
          throw NfcException('Latitude/longitude harus angka.');
        }
        return [
          ndef.UriRecord.fromString(
              buildGeoUri(_v('lat'), _v('lon'), label: _v('label')))
        ];
      case WriteType.wifi:
        if (_v('ssid').isEmpty) throw NfcException('SSID kosong.');
        if (!_openWifi && _v('password').length < 8) {
          throw NfcException('Password WPA minimal 8 karakter.');
        }
        return [
          mimeRecord(
            'application/vnd.wfa.wsc',
            buildWifiPayload(
                ssid: _v('ssid'), password: _v('password'), open: _openWifi),
          )
        ];
      case WriteType.vcard:
        if (_v('name').isEmpty) throw NfcException('Nama kosong.');
        final card = buildVCard(
          name: _v('name'),
          phone: _v('phone'),
          email: _v('email'),
          org: _v('org'),
          url: _v('url'),
        );
        return [mimeRecord('text/vcard', utf8.encode(card))];
      case WriteType.mime:
        if (!_v('type').contains('/')) {
          throw NfcException('Tipe MIME harus seperti text/plain.');
        }
        return [mimeRecord(_v('type'), utf8.encode(_ctrl('data').text))];
    }
  }

  Future<void> _write() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final records = _build();
      final note = await NfcService.writeNdef(
        records,
        password: _v('pwd').isEmpty ? null : _v('pwd'),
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
    final fields = _fields[_type]!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DropdownButtonFormField<WriteType>(
          value: _type,
          decoration: const InputDecoration(
              labelText: 'Jenis data', border: OutlineInputBorder()),
          items: [
            for (final t in WriteType.values)
              DropdownMenuItem(value: t, child: Text(_labels[t]!)),
          ],
          onChanged: (t) => setState(() {
            _type = t!;
            _message = null;
          }),
        ),
        const SizedBox(height: 12),
        if (_type == WriteType.wifi)
          SwitchListTile(
            title: const Text('Jaringan terbuka (tanpa password)'),
            value: _openWifi,
            onChanged: (v) => setState(() => _openWifi = v),
          ),
        for (final e in fields.entries)
          if (!(_type == WriteType.wifi && _openWifi && e.key == 'password'))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: _ctrl('${e.key}'),
                obscureText: _type == WriteType.wifi && e.key == 'password',
                maxLines: (e.key == 'data' || e.key == 'body') ? 3 : 1,
                decoration: InputDecoration(
                    labelText: e.value, border: const OutlineInputBorder()),
              ),
            ),
        if (_type == WriteType.wifi)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Password tersimpan sebagai teks biasa di tag. Di iPhone, tag '
              'Wi-Fi bisa ditulis tetapi tidak otomatis menyambung saat di-tap.',
            ),
          ),
        const Divider(),
        const SizedBox(height: 8),
        const Text('Mode tulis'),
        const SizedBox(height: 8),
        SegmentedButton<WriteMode>(
          segments: const [
            ButtonSegment(value: WriteMode.auto, label: Text('Otomatis')),
            ButtonSegment(value: WriteMode.raw, label: Text('Raw Type 2')),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => setState(() => _mode = s.first),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text(
            'Raw Type 2 menulis halaman demi halaman untuk chip NTAG-kompatibel '
            'non-NXP yang menolak cara standar. Tag yang terproteksi dicoba '
            'dengan password default FFFFFFFF.',
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: _ctrl('pwd'),
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password tag (opsional)',
              helperText: '4 karakter, atau 8 digit hex',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        FilledButton.icon(
          onPressed: _busy ? null : _write,
          icon: const Icon(Icons.edit),
          label: Text(_busy ? 'Menunggu tag...' : 'Tulis ke tag'),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_message!),
          ),
      ],
    );
  }
}
