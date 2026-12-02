import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../builders.dart';
import '../nfc_service.dart';
import '../widgets/nfc_pulse.dart';
import '../report.dart';

/// Satu halaman untuk membaca dan hasil penulisan: tag yang di-tap langsung
/// tampil di sini, tanpa halaman lain.
class ReadPage extends StatefulWidget {
  const ReadPage({super.key});

  @override
  State<ReadPage> createState() => _ReadPageState();
}

class _ReadPageState extends State<ReadPage> {
  TagReport? _report = NfcService.latest.value;
  String? _error;
  String _nfcStatus = NfcService.status.value;
  String _notice = NfcService.notice.value;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    NfcService.latest.addListener(_onLatest);
    NfcService.status.addListener(_onStatus);
    NfcService.notice.addListener(_onNotice);
  }

  @override
  void dispose() {
    NfcService.latest.removeListener(_onLatest);
    NfcService.status.removeListener(_onStatus);
    NfcService.notice.removeListener(_onNotice);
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

  void _onNotice() {
    if (mounted) setState(() => _notice = NfcService.notice.value);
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
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (!NfcService.autoScanSupported)
          FilledButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const Icon(Icons.nfc),
            label: Text(_busy ? 'Menunggu tag...' : 'Scan tag'),
          ),
        if (NfcService.autoScanSupported) _statusPill(scheme),
        if (_notice.isNotEmpty)
          Card(
            color: scheme.primaryContainer,
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(Icons.check_circle, color: scheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(_notice,
                      style: TextStyle(color: scheme.onPrimaryContainer)),
                ),
              ]),
            ),
          ),
        if (NfcService.supportsMifareClassic)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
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
        if (r == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(children: [
              const NfcPulse(),
              const SizedBox(height: 16),
              Text('Dekatkan tag ke belakang HP',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              Text('Terbaca otomatis, tanpa tombol.',
                  style: TextStyle(color: scheme.outline)),
              const SizedBox(height: 28),
              Opacity(
                opacity: 0.9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset('assets/logo.png', height: 72),
                ),
              ),
            ]),
          )
        else ...[
          const SizedBox(height: 12),
          _summaryCard(r, scheme),
          _detailCard(r),
          _section('Record NDEF (${r.records.length})', [
            if (r.records.isEmpty) const Text('Tidak ada data NDEF'),
            for (final rec in r.records) SelectableText(describeRecord(rec)),
          ]),
          if (r.dump != null)
            _section('Dump MIFARE Classic', [
              for (final l in r.dump!)
                SelectableText(l,
                    style: const TextStyle(fontFamily: 'monospace')),
            ]),
        ],
      ],
    );
  }

  /// Indikator status NFC (siap, atau pesan NFC mati).
  Widget _statusPill(ColorScheme scheme) {
    final off = _nfcStatus.isNotEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: off ? scheme.errorContainer : scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(children: [
        Icon(off ? Icons.nfc : Icons.circle,
            size: off ? 20 : 10,
            color: off ? scheme.onErrorContainer : scheme.primary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            off ? _nfcStatus : 'Siap. Tap tag lain kapan saja.',
            style: TextStyle(
                color: off
                    ? scheme.onErrorContainer
                    : scheme.onSecondaryContainer),
          ),
        ),
      ]),
    );
  }

  /// Kartu ringkas: nama chip, pemakaian memori, dan indikator.
  Widget _summaryCard(TagReport r, ColorScheme scheme) {
    final used = r.ndefUsed ?? 0;
    final cap = r.tag.ndefCapacity;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.nfc, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(r.chip?.chipName ?? r.tagTypeName,
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              if (cap != null)
                Text('$used / $cap bytes',
                    style: Theme.of(context).textTheme.bodyMedium),
            ]),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [for (final b in r.badges) _badgeChip(b, scheme)],
            ),
            if (cap != null && cap > 0) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: (used / cap).clamp(0.0, 1.0),
                  minHeight: 6,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badgeChip(TagBadge b, ColorScheme scheme) {
    final color = switch (b.tone) {
      BadgeTone.good => Colors.green,
      BadgeTone.warn => Colors.orange,
      BadgeTone.bad => Colors.red,
      BadgeTone.info => Colors.blueGrey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(b.label,
          style: TextStyle(
              color: Theme.of(context).brightness == Brightness.dark
                  ? color.shade200
                  : color.shade800,
              fontWeight: FontWeight.w600,
              fontSize: 13)),
    );
  }

  /// Detail teknis dalam satu kartu, dengan tombol salin laporan.
  Widget _detailCard(TagReport r) {
    final chip = r.chip;
    final cfg = r.config;
    final uid = formatUid(r.tag.id);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                child: Text('Detail teknis',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
              IconButton(
                tooltip: 'Salin laporan',
                icon: const Icon(Icons.share),
                onPressed: () => _copy(r),
              ),
            ]),
            _row('Tag type', r.tag.standard),
            _row('NFC Forum', r.forumType),
            _row('UID', uid),
            _row('Manufacturer', uid.length >= 2 ? '0x${uid.substring(0, 2)}' : null),
            _row('ATQA',
                r.tag.atqa == null ? null : formatHexSpaced(r.tag.atqa!)),
            _row('SAK', r.tag.sak),
            _row('Writable', r.tag.ndefWritable == null
                ? null
                : (r.tag.ndefWritable! ? 'Yes' : 'No')),
            if (chip != null) ...[
              _head('Chip identification'),
              _row('Chip', chip.chipName),
              _row('Compatible with', chip.compatibleName),
              _row('GET_VERSION', formatHexSpaced(toHex(chip.raw))),
              _row('Vendor', hex2(chip.vendor)),
              _row('Product type', hex2(chip.productType)),
              _row('Storage size', hex2(chip.storage)),
              _row('Chip version', chip.versionText),
              _row(
                  'NXP signature',
                  chip.isNxp
                      ? 'Not verified'
                      : 'Not valid (non-NXP chip)'),
            ],
            if (cfg != null) ...[
              _head('Memory information'),
              _row('AUTH0', hex2(cfg.auth0)),
              _row('ACCESS', hex2(cfg.access)),
              _row('Password',
                  r.passwordActive ? 'Active (from page ${cfg.auth0})' : 'None'),
              _row(
                  'Counter',
                  cfg.counterEnabled
                      ? 'On${r.counter == null ? '' : ' (${r.counter})'}'
                      : 'Off'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(t,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _row(String k, String? v) => (v == null || v.isEmpty)
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 130,
              child: Text(k,
                  style: TextStyle(color: Theme.of(context).colorScheme.outline)),
            ),
            Expanded(child: SelectableText(v)),
          ]),
        );

  Widget _section(String title, List<Widget> children) => Card(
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
