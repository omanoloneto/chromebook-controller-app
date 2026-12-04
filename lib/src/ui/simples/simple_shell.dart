// Versão simples: só a lista de computadores e os ajustes.

import 'package:flutter/material.dart';

import '../../pairing/pairing_controller.dart';
import '../settings_controller.dart';
import 'simple_pcs_page.dart';
import 'simple_settings_page.dart';

class SimpleShell extends StatefulWidget {
  const SimpleShell({super.key, required this.pairing, required this.settings});

  final PairingController pairing;
  final SettingsController settings;

  @override
  State<SimpleShell> createState() => _SimpleShellState();
}

class _SimpleShellState extends State<SimpleShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            SimplePcsPage(pairing: widget.pairing),
            SimpleSettingsPage(settings: widget.settings),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.computer_outlined),
              selectedIcon: Icon(Icons.computer),
              label: 'Computadores',
            ),
            NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: 'Ajustes',
            ),
          ],
        ),
      );
}
