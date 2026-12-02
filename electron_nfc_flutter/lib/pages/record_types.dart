import 'package:flutter/material.dart';
import 'package:ndef/ndef.dart' as ndef;

/// Jenis record yang bisa ditambahkan di tab Tulis (daftar "Tambah record"
/// mengikuti susunan NFC Tools: ikon bulat berwarna, judul, keterangan).
enum RecordKind {
  text,
  url,
  uri,
  social,
  app,
  email,
  vcard,
  location,
  wifi,
  phone,
  sms,
  mime,
}

class RecordInfo {
  const RecordInfo(this.label, this.subtitle, this.icon, this.color);
  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
}

const Map<RecordKind, RecordInfo> recordInfo = {
  RecordKind.text: RecordInfo(
      'Teks', 'Teks biasa dengan kode bahasa', Icons.notes, Color(0xFF546E7A)),
  RecordKind.url: RecordInfo(
      'URL', 'Tautan situs web (https://...)', Icons.link, Color(0xFF1E88E5)),
  RecordKind.uri: RecordInfo('URI kustom',
      'Skema bebas: geo:, tel:, market: ...', Icons.code, Color(0xFF3949AB)),
  RecordKind.social: RecordInfo('Media sosial',
      'Instagram, Facebook, X, WhatsApp ...', Icons.public, Color(0xFF8E24AA)),
  RecordKind.app: RecordInfo('Aplikasi', 'Buka halaman aplikasi di Play Store',
      Icons.android, Color(0xFF43A047)),
  RecordKind.email: RecordInfo(
      'Email', 'Alamat, subjek, dan isi', Icons.email, Color(0xFFE53935)),
  RecordKind.vcard: RecordInfo('Kontak', 'Kartu kontak (vCard)',
      Icons.contact_page, Color(0xFFFB8C00)),
  RecordKind.location: RecordInfo(
      'Lokasi', 'Titik peta dengan label', Icons.place, Color(0xFFD81B60)),
  RecordKind.wifi: RecordInfo(
      'Wi-Fi', 'Nama jaringan dan password', Icons.wifi, Color(0xFF00897B)),
  RecordKind.phone: RecordInfo(
      'Nomor telepon', 'Panggil nomor', Icons.phone, Color(0xFF3949AB)),
  RecordKind.sms: RecordInfo(
      'SMS', 'Pesan teks siap kirim', Icons.sms, Color(0xFF6D4C41)),
  RecordKind.mime: RecordInfo('Data MIME', 'Tipe konten bebas (text/plain, ...)',
      Icons.data_object, Color(0xFF455A64)),
};

/// Satu entri di daftar record halaman Tulis.
class RecordItem {
  RecordItem(this.kind, this.detail, this.records);
  final RecordKind kind;
  final String detail;
  final List<ndef.NDEFRecord> records;
}
