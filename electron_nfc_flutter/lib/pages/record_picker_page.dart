import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:ndef/ndef.dart' as ndef;

import '../builders.dart';
import '../nfc_service.dart';
import 'record_types.dart';

/// Halaman penuh berisi semua jenis record (seperti "Add a record" di NFC Tools).
/// Memilih satu jenis membuka halaman isian; hasilnya dikembalikan ke halaman Tulis.
class RecordPickerPage extends StatelessWidget {
  const RecordPickerPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tambah record')),
      body: ListView.separated(
        itemCount: RecordKind.values.length,
        separatorBuilder: (context, index) =>
            const Divider(height: 1, indent: 72),
        itemBuilder: (context, i) {
          final kind = RecordKind.values[i];
          final info = recordInfo[kind]!;
          return ListTile(
            leading: CircleAvatar(
              backgroundColor: info.color,
              foregroundColor: Colors.white,
              child: Icon(info.icon),
            ),
            title: Text(info.label),
            subtitle: Text(info.subtitle),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final item = await Navigator.of(context).push<RecordItem>(
                MaterialPageRoute(builder: (_) => RecordEditorPage(kind: kind)),
              );
              if (item != null && context.mounted) {
                Navigator.of(context).pop(item);
              }
            },
          );
        },
      ),
    );
  }
}

const _urlPrefixes = ['https://', 'http://', 'https://www.', 'http://www.'];

const _socials = {
  'Instagram': 'https://instagram.com/',
  'Facebook': 'https://facebook.com/',
  'X (Twitter)': 'https://x.com/',
  'LinkedIn': 'https://linkedin.com/in/',
  'YouTube': 'https://youtube.com/@',
  'TikTok': 'https://tiktok.com/@',
  'Telegram': 'https://t.me/',
  'WhatsApp (nomor)': 'https://wa.me/',
};

const _fields = {
  RecordKind.text: {'text': 'Teks', 'lang': 'Bahasa (mis. id)'},
  RecordKind.url: {'url': 'Alamat (mis. electron.id)'},
  RecordKind.uri: {'uri': 'URI lengkap (mis. geo:-6.2,106.8)'},
  RecordKind.social: {'user': 'Nama pengguna / nomor'},
  RecordKind.app: {'pkg': 'Nama paket (mis. com.whatsapp)'},
  RecordKind.email: {'to': 'Alamat email', 'subject': 'Subjek', 'body': 'Isi'},
  RecordKind.vcard: {
    'name': 'Nama',
    'phone': 'Telepon',
    'email': 'Email',
    'org': 'Perusahaan',
    'url': 'Website',
  },
  RecordKind.location: {'lat': 'Latitude', 'lon': 'Longitude', 'label': 'Label'},
  RecordKind.wifi: {'ssid': 'Nama jaringan (SSID)', 'password': 'Password'},
  RecordKind.phone: {'phone': 'Nomor telepon'},
  RecordKind.sms: {'phone': 'Nomor', 'body': 'Isi pesan'},
  RecordKind.mime: {'type': 'Tipe MIME (text/plain)', 'data': 'Isi'},
};

class RecordEditorPage extends StatefulWidget {
  const RecordEditorPage({super.key, required this.kind});
  final RecordKind kind;

  @override
  State<RecordEditorPage> createState() => _RecordEditorPageState();
}

class _RecordEditorPageState extends State<RecordEditorPage> {
  String _prefix = _urlPrefixes.first;
  String _network = _socials.keys.first;
  bool _openWifi = false;
  String? _error;
  final _c = <String, TextEditingController>{};

  RecordKind get _kind => widget.kind;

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

  RecordItem _build() {
    switch (_kind) {
      case RecordKind.text:
        if (_v('text').isEmpty) throw NfcException('Teks kosong.');
        return RecordItem(_kind, _ctrl('text').text, [
          ndef.TextRecord(
              text: _ctrl('text').text,
              language: _v('lang').isEmpty ? 'en' : _v('lang'))
        ]);
      case RecordKind.url:
        if (_v('url').isEmpty) throw NfcException('Alamat kosong.');
        final full = buildUrl(_prefix, _v('url'));
        return RecordItem(_kind, full, [ndef.UriRecord.fromString(full)]);
      case RecordKind.uri:
        if (!_v('uri').contains(':')) {
          throw NfcException('URI harus memuat skema, mis. https:// atau geo:');
        }
        return RecordItem(
            _kind, _v('uri'), [ndef.UriRecord.fromString(_v('uri'))]);
      case RecordKind.social:
        if (_v('user').isEmpty) throw NfcException('Nama pengguna kosong.');
        final link = buildSocialUrl(_socials[_network]!, _v('user'));
        return RecordItem(_kind, link, [ndef.UriRecord.fromString(link)]);
      case RecordKind.app:
        if (!_v('pkg').contains('.')) {
          throw NfcException('Nama paket harus seperti com.whatsapp.');
        }
        final uri = buildMarketUri(_v('pkg'));
        return RecordItem(_kind, uri, [ndef.UriRecord.fromString(uri)]);
      case RecordKind.email:
        if (_v('to').isEmpty) throw NfcException('Alamat email kosong.');
        return RecordItem(_kind, _v('to'), [
          ndef.UriRecord.fromString(
              buildEmailUri(_v('to'), subject: _v('subject'), body: _v('body')))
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
        return RecordItem(
            _kind, _v('name'), [mimeRecord('text/vcard', utf8.encode(card))]);
      case RecordKind.location:
        if (double.tryParse(_v('lat')) == null ||
            double.tryParse(_v('lon')) == null) {
          throw NfcException('Latitude/longitude harus angka.');
        }
        return RecordItem(_kind, '${_v('lat')}, ${_v('lon')}', [
          ndef.UriRecord.fromString(
              buildGeoUri(_v('lat'), _v('lon'), label: _v('label')))
        ]);
      case RecordKind.wifi:
        if (_v('ssid').isEmpty) throw NfcException('SSID kosong.');
        if (!_openWifi && _v('password').length < 8) {
          throw NfcException('Password WPA minimal 8 karakter.');
        }
        return RecordItem(_kind, _v('ssid'), [
          mimeRecord(
            'application/vnd.wfa.wsc',
            buildWifiPayload(
                ssid: _v('ssid'), password: _v('password'), open: _openWifi),
          )
        ]);
      case RecordKind.phone:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return RecordItem(_kind, _v('phone'),
            [ndef.UriRecord.fromString('tel:${_v('phone')}')]);
      case RecordKind.sms:
        if (_v('phone').isEmpty) throw NfcException('Nomor kosong.');
        return RecordItem(_kind, _v('phone'), [
          ndef.UriRecord.fromString(buildSmsUri(_v('phone'), body: _v('body')))
        ]);
      case RecordKind.mime:
        if (!_v('type').contains('/')) {
          throw NfcException('Tipe MIME harus seperti text/plain.');
        }
        return RecordItem(_kind, _v('type'),
            [mimeRecord(_v('type'), utf8.encode(_ctrl('data').text))]);
    }
  }

  void _submit() {
    try {
      Navigator.of(context).pop(_build());
    } on NfcException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = recordInfo[_kind]!;
    final fields = _fields[_kind]!;
    return Scaffold(
      appBar: AppBar(
        title: Text(info.label),
        actions: [
          TextButton(onPressed: _submit, child: const Text('Tambahkan')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            CircleAvatar(
              backgroundColor: info.color,
              foregroundColor: Colors.white,
              child: Icon(info.icon),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(info.subtitle)),
          ]),
          const SizedBox(height: 20),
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
          if (_kind == RecordKind.social)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                value: _network,
                decoration: const InputDecoration(
                    labelText: 'Jaringan', border: OutlineInputBorder()),
                items: [
                  for (final n in _socials.keys)
                    DropdownMenuItem(value: n, child: Text(n)),
                ],
                onChanged: (n) => setState(() => _network = n!),
              ),
            ),
          if (_kind == RecordKind.wifi)
            SwitchListTile(
              title: const Text('Jaringan terbuka (tanpa password)'),
              value: _openWifi,
              onChanged: (v) => setState(() => _openWifi = v),
            ),
          for (final e in fields.entries)
            if (!(_kind == RecordKind.wifi && _openWifi && e.key == 'password'))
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
          FilledButton(onPressed: _submit, child: const Text('Tambahkan')),
        ],
      ),
    );
  }
}
