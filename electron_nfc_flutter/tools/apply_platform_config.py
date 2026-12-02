#!/usr/bin/env python3
"""Tambahkan konfigurasi NFC ke folder android/ dan ios/ hasil `flutter create`.

Jalankan dari root proyek:  python3 tools/apply_platform_config.py
Aman dijalankan berulang kali (idempotent).
"""
import glob
import pathlib
import re
import sys

ROOT = pathlib.Path(".")


def patch_android():
    manifest = ROOT / "android/app/src/main/AndroidManifest.xml"
    text = manifest.read_text()
    if "android.permission.NFC" not in text:
        add = (
            '    <uses-permission android:name="android.permission.NFC"/>\n'
            '    <uses-feature android:name="android.hardware.nfc" '
            'android:required="false"/>\n'
        )
        text = text.replace("<application", add + "    <application", 1)
        manifest.write_text(text)

    # flutter_nfc_kit membutuhkan minSdk 24
    for f in glob.glob("android/app/build.gradle*"):
        p = pathlib.Path(f)
        t = p.read_text()
        n = re.sub(r"minSdk(Version)?\s*=?\s*flutter\.minSdkVersion", "minSdk = 24", t)
        if n != t:
            p.write_text(n)


MAIN_ACTIVITY = """package {package}

import android.app.PendingIntent
import android.content.Intent
import android.nfc.NfcAdapter
import android.os.Build
import io.flutter.embedding.android.FlutterActivity

/**
 * Foreground dispatch: selama app di depan, tag yang di-tap di sela-sela
 * reader mode (jeda antar polling) diterima app ini. Tanpa ini Android
 * menampilkan notifikasi sistem "NFC tag terdeteksi / Baca tag".
 */
class MainActivity : FlutterActivity() {{
    private var nfcAdapter: NfcAdapter? = null

    override fun onResume() {{
        super.onResume()
        val adapter = NfcAdapter.getDefaultAdapter(this)
        nfcAdapter = adapter
        if (adapter == null) return
        val intent = Intent(this, javaClass).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
        val pending = PendingIntent.getActivity(this, 0, intent, flags)
        try {{
            adapter.enableForegroundDispatch(this, pending, null, null)
        }} catch (_: Exception) {{
        }}
    }}

    override fun onPause() {{
        try {{
            nfcAdapter?.disableForegroundDispatch(this)
        }} catch (_: Exception) {{
        }}
        super.onPause()
    }}
}}
"""


def patch_main_activity():
    files = glob.glob("android/app/src/main/**/MainActivity.kt", recursive=True)
    if not files:
        print("PERINGATAN: MainActivity.kt tidak ditemukan; foreground dispatch dilewati.")
        return
    f = pathlib.Path(files[0])
    m = re.search(r"^package\s+([\w.]+)", f.read_text(), re.M)
    if not m:
        print("PERINGATAN: baris package tidak ditemukan di MainActivity.kt.")
        return
    f.write_text(MAIN_ACTIVITY.format(package=m.group(1)))


ENTITLEMENTS = """<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.developer.nfc.readersession.formats</key>
	<array>
		<string>NDEF</string>
		<string>TAG</string>
	</array>
</dict>
</plist>
"""

PLIST_ADD = """	<key>NFCReaderUsageDescription</key>
	<string>Aplikasi memakai NFC untuk membaca dan menulis tag.</string>
	<key>com.apple.developer.nfc.readersession.iso7816.select-identifiers</key>
	<array>
		<string>D2760000850101</string>
	</array>
"""


def patch_ios():
    plist = ROOT / "ios/Runner/Info.plist"
    t = plist.read_text()
    if "NFCReaderUsageDescription" not in t:
        t = t.replace("</dict>\n</plist>", PLIST_ADD + "</dict>\n</plist>", 1)
        plist.write_text(t)

    (ROOT / "ios/Runner/Runner.entitlements").write_text(ENTITLEMENTS)

    pbx = ROOT / "ios/Runner.xcodeproj/project.pbxproj"
    t = pbx.read_text()
    if "CODE_SIGN_ENTITLEMENTS" not in t:
        # hanya target Runner, bukan RunnerTests
        t = re.sub(
            r"(\t+)(PRODUCT_BUNDLE_IDENTIFIER = (?!.*RunnerTests)[^;]+;\n)",
            r"\1CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;\n\1\2",
            t,
        )
        pbx.write_text(t)


if __name__ == "__main__":
    if not (ROOT / "android").exists() or not (ROOT / "ios").exists():
        sys.exit("Folder android/ atau ios/ belum ada. Jalankan `flutter create` dulu.")
    # test bawaan `flutter create` merujuk MyApp yang tidak ada di proyek ini
    default_test = ROOT / "test/widget_test.dart"
    if default_test.exists():
        default_test.unlink()
    patch_android()
    patch_main_activity()
    patch_ios()
    print("Konfigurasi NFC untuk Android dan iOS sudah diterapkan.")
