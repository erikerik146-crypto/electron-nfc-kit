# Electron NFC Kit (Flutter, Android + iOS)

Versi Flutter dari Electron NFC Kit dengan fungsi dasar seperti NFC Tools.
Plugin NFC: [`flutter_nfc_kit`](https://pub.dev/packages/flutter_nfc_kit).

## Fitur
| Fitur | Android | iOS |
|---|---|---|
| Scan: tipe, UID, ATQA/SAK, kapasitas NDEF | Ya | Ya |
| Baca record NDEF | Ya | Ya |
| Tulis: teks, URL, telepon, SMS, email, lokasi, Wi-Fi, vCard, MIME | Ya | Ya |
| Kosongkan tag | Ya | Ya |
| Identifikasi chip lewat GET_VERSION (termasuk non-NXP seperti EL-N213), AUTH0/ACCESS, counter | Ya | Ya (perlu dites di iPhone) |
| Tulis NDEF ke chip non-NXP (mode Raw Type 2, auto-coba password default FFFFFFFF) | Ya | Ya (perlu dites di iPhone) |
| Pasang / hapus password NTAG (diuji dulu lewat PWD_AUTH sebelum diaktifkan) | Ya | Ya (perlu dites di iPhone) |
| Salin laporan scan dalam format teks Electron NFC Kit | Ya | Ya |
| Perintah hex mentah | Ya | Ya (tag ISO 7816 butuh AID di Info.plist) |
| Dump MIFARE Classic (key default) | Ya | **Tidak** (dibatasi iOS) |
| Tag Wi-Fi tersambung otomatis saat di-tap | Ya | **Tidak** (dibatasi iOS) |

Belum ada (tahap berikutnya): lock tag permanen, verifikasi tanda tangan NXP, MIFARE Ultralight EV1
(UL11/UL21), riwayat scan, impor/ekspor.

## Struktur menu (mengikuti NFC Tools)
- **Baca:** info tag, identifikasi chip, record NDEF. Android membaca otomatis saat tag di-tap.
- **Tulis:** daftar record (Teks, URL dengan pilihan protokol, URI kustom, telepon, SMS, email, lokasi, Wi-Fi, vCard, MIME), lalu satu tombol Tulis.
- **Lainnya:** password, hapus, format, dump memori, perintah lanjutan. (Kunci permanen dan salin tag belum ada.)

## Catatan chip non-NXP
- Fitur raw dan password hanya aktif bila GET_VERSION menunjukkan keluarga NTAG213/215/216
  (tipe produk 0x04, storage 0x0F/0x11/0x13). Selain itu fitur dibatalkan agar tag tidak rusak.
- Pemasangan password menulis PWD dan PACK lebih dulu, menguji PWD_AUTH, dan baru mengaktifkan
  proteksi bila uji lolos. Chip klon yang tata letak konfigurasinya beda akan berhenti di tahap uji.
- Chip EL-N213 melaporkan AUTH0=0x04 tetapi tetap menerima tulis tanpa password (terbukti dengan aplikasi Electron NFC Kit v10).
  Karena itu penulisan tidak lagi ditolak hanya karena AUTH0 terisi; password dipakai bila Anda mengisinya.

## Cara menjalankan di lokal
```bash
flutter create --org id.electron --project-name electron_nfc_kit --platforms=android,ios .
python3 tools/apply_platform_config.py   # menambah izin NFC, entitlements, minSdk 24
flutter pub get
flutter run                               # NFC butuh perangkat fisik
```

## iOS
- iPhone 7 atau lebih baru, iOS 13+. Simulator tidak punya NFC.
- Butuh Apple Developer Program (berbayar) agar capability **NFC Tag Reading** bisa aktif.
- Buka `ios/Runner.xcworkspace` di Xcode, pilih Team, lalu pastikan capability NFC Tag Reading muncul di Signing & Capabilities.

## Pengujian di GitHub
`.github/workflows/ci.yml` menjalankan: analyze, unit test (logika Wi-Fi/URI/hex), build APK debug
(diunggah sebagai artifact), dan build iOS tanpa signing di runner macOS.
CI hanya membuktikan kode bisa dikompilasi. Pembacaan NFC sungguhan harus dites di perangkat fisik.
Untuk tester iPhone, tambahkan langkah fastlane ke TestFlight setelah akun developer siap.
