import 'package:flutter/material.dart';

import 'pages/read_page.dart';
import 'pages/tools_page.dart';
import 'pages/write_page.dart';

void main() => runApp(const ElectronNfcApp());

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

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Electron NFC Kit')),
      body: IndexedStack(
        index: _index,
        children: [
          // Scan otomatis hanya berjalan saat tab Baca terlihat.
          ReadPage(active: _index == 0),
          const WritePage(),
          const ToolsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.nfc), label: 'Baca'),
          NavigationDestination(icon: Icon(Icons.edit), label: 'Tulis'),
          NavigationDestination(icon: Icon(Icons.build), label: 'Alat'),
        ],
      ),
    );
  }
}
