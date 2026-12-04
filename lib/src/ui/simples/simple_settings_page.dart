import 'package:flutter/material.dart';

import '../componentes.dart';
import '../settings_controller.dart';
import '../theme.dart';

class SimpleSettingsPage extends StatelessWidget {
  const SimpleSettingsPage({super.key, required this.settings});

  final SettingsController settings;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Ajustes')),
        body: ListenableBuilder(
          listenable: settings,
          builder: (context, _) => SafeArea(
            top: false,
            bottom: false,
            child: ListView(
              padding: recuoDaLista(context),
              children: [
                GrupoDeOpcoes(
                  titulo: 'Aparência',
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: ThemeMode.system, label: Text('Sistema')),
                            ButtonSegment(value: ThemeMode.light, label: Text('Claro')),
                            ButtonSegment(value: ThemeMode.dark, label: Text('Escuro')),
                          ],
                          selected: {settings.themeMode},
                          onSelectionChanged: (sel) => settings.setThemeMode(sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
                const GrupoDeOpcoes(
                  titulo: 'Sobre',
                  children: [
                    ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Controle de Aula'),
                      subtitle: Text('Versão $kVersaoApp'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}
