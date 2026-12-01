import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../builders.dart';
import '../nfc_service.dart';
import '../report.dart';

class ReadPage extends StatefulWidget {
  const ReadPage({super.key});

  @override
  State<ReadPage> createState() => _ReadPageState();
}

class _ReadPageState extends State<ReadPage> {
  TagReport? _report = NfcService.latest.value;
  String? _error;
  String _nfcStatus = NfcService.status.value;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    NfcService.latest.addListener(_onLatest);
    NfcService.status.addListener(_onStatus);
  }

  @override
  void dispose() {
    NfcService.latest.removeListener(_onLatest);
    NfcService.status.removeListener(_onStatus);
    super.dispose();
  }

  void _onLatest() {
    if (!mounted) return;
    setState(() {
      _report = NfcService.latest.value;
      _error = null;
    });
  }

  void _onStatus() {
    if (mounted) setState(() => _nfcStatus = NfcService.status.value);
  }

  /// Hanya dipakai di iOS (Android membaca otomatis).
  Future<void> _scan() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await NfcService.read(dumpClassic: NfcService.dumpClassic);
      if (mounted) setState(() => _report = r);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy(TagReport r) async {
    await Clipboard.setData(ClipboardData(text: r.toText()));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Laporan disalin')));
  }

  @override
  Widget build(BuildContext context) {
    final r = _report;
    final chip = r?.chip;
    final cfg = r?.config;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (NfcService.autoScanSupported && _nfcStatus.isNotEmpty)
          Card(
            color: scheme.errorContainer,
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(Icons.nfc, color: scheme.onErrorContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_nfcStatus,
                      style: TextStyle(color: scheme.onErrorContainer)),
                ),
              ]),
            ),
          ),
        if (NfcService.autoScanSupported && _nfcStatus.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text('Dekatkan tag ke belakang HP, terbaca otomatis.'),
          ),
        if (!NfcService.autoScanSupported)
          FilledButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.nfc),
            label: Text(_busy ? 'Menunggu tag...' : 'Scan tag'),
          ),
        if (NfcService.supportsMifareClassic)
          SwitchListTile(
            title: const Text('Dump MIFARE Classic (key default)'),
            subtitle: const Text('Hanya Android'),
            value: NfcService.dumpClassic,
            onChanged: (v) => setState(() => NfcService.dumpClassic = v),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          ),
        if (r != null) ...[
          const SizedBox(height: 16),
          _Section('Info tag', [
            _row('Standar', r.tag.standard),
            _row('UID', formatUid(r.tag.id)),
            _row('ATQA',
                r.tag.atqa == null ? null : formatHexSpaced(r.tag.atqa!)),
            _row('SAK', r.tag.sak),
            _row('NDEF', r.tag.ndefAvailable == true ? 'Ya' : 'Tidak'),
            _row('Bisa ditulis', r.tag.ndefWritable?.toString()),
            _row(
                'Kapasitas NDEF',
                r.tag.ndefCapacity == null
                    ? null
                    : '${r.ndefUsed ?? 0} / ${r.tag.ndefCapacity} byte'),
          ]),
          if (chip != null)
            _Section('Identifikasi chip', [
              _row('Chip', chip.chipName),
              _row('Kompatibel dengan', chip.compatibleName),
              _row('Vendor', hex2(chip.vendor)),
              _row('GET_VERSION', formatHexSpaced(toHex(chip.raw))),
              _row('Versi', chip.versionText),
              _row(
                  'Tanda tangan NXP',
                  chip.isNxp
                      ? 'Belum diverifikasi'
                      : 'Tidak valid (bukan chip NXP)'),
              if (cfg != null) ...[
                _row('AUTH0', hex2(cfg.auth0)),
                _row('ACCESS', hex2(cfg.access)),
                _row(
                    'Proteksi password',
                    chip.layout != null && cfg.protectionActive(chip.layout!)
                        ? 'Aktif mulai halaman ${cfg.auth0}'
                        : 'Tidak aktif'),
                _row(
                    'Counter',
                    cfg.counterEnabled
                        ? 'On${r.counter == null ? '' : ' (${r.counter})'}'
                        : 'Off'),
              ],
            ]),
          _Section('Record NDEF (${r.records.length})', [
            if (r.records.isEmpty) const Text('Tidak ada data NDEF'),
            for (final rec in r.records) SelectableText(describeRecord(rec)),
          ]),
          if (r.dump != null)
            _Section('Dump MIFARE Classic', [
              for (final l in r.dump!)
                SelectableText(l,
                    style: const TextStyle(fontFamily: 'monospace')),
            ]),
          OutlinedButton.icon(
            onPressed: () => _copy(r),
            icon: const Icon(Icons.copy),
            label: const Text('Salin laporan teks'),
          ),
        ],
      ],
    );
  }

  Widget _row(String k, String? v) => (v == null || v.isEmpty)
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 130, child: Text(k)),
            Expanded(child: SelectableText(v)),
          ]),
        );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );
}
