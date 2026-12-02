import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nfc_service.dart';
import 'pages/read_page.dart';
import 'pages/tools_page.dart';
import 'pages/write_page.dart';
import 'widgets/success_check.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _hideNavBar();
  runApp(const ElectronNfcApp());
}

/// Sembunyikan bilah navigasi sistem (tombol back/home); geser dari bawah untuk memunculkan.
void _hideNavBar() {
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
      overlays: [SystemUiOverlay.top]);
}

class ElectronNfcApp extends StatelessWidget {
  const ElectronNfcApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Electron NFC Kit',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF1565C0),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: const Color(0xFF1565C0),
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NfcService.latest.addListener(_onTag);
    NfcService.successTick.addListener(_onSuccess);
    NfcService.startAuto();
  }

  @override
  void dispose() {
    NfcService.latest.removeListener(_onTag);
    NfcService.successTick.removeListener(_onSuccess);
    WidgetsBinding.instance.removeObserver(this);
    NfcService.stopAuto();
    super.dispose();
  }

  /// Tag yang di-tap tanpa operasi menunggu langsung ditampilkan di tab Baca,
  /// seperti aplikasi Electron NFC Kit bawaan.
  void _onTag() {
    if (mounted && _index != 0) setState(() => _index = 0);
  }

  void _onSuccess() {
    if (!mounted) return;
    showSuccessAnimation(context, 'Berhasil');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _hideNavBar();
      NfcService.startAuto();
    } else if (state == AppLifecycleState.paused) {
      NfcService.stopAuto();
    }
  }

  @override
  Widget build(BuildContext context) {
    // Tombol back sistem: dari Tulis/Lainnya kembali ke Baca, baru keluar dari Baca.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _index = 0);
      },
      child: Scaffold(
      appBar: AppBar(title: const Text('Electron NFC Kit')),
      body: IndexedStack(
        index: _index,
        children: const [ReadPage(), WritePage(), ToolsPage()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.nfc), label: 'Baca'),
          NavigationDestination(icon: Icon(Icons.edit), label: 'Tulis'),
          NavigationDestination(icon: Icon(Icons.build), label: 'Lainnya'),
        ],
      ),
    ));
  }
}
