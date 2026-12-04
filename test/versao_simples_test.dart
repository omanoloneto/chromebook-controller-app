import 'dart:io';

import 'package:controle_de_aula/src/pairing/pairing_controller.dart';
import 'package:controle_de_aula/src/pairing/prefs_store.dart';
import 'package:controle_de_aula/src/ui/settings_controller.dart';
import 'package:controle_de_aula/src/ui/simples/simple_pcs_page.dart';
import 'package:controle_de_aula/src/ui/simples/simple_shell.dart';
import 'package:controle_de_aula/src/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('separa ligados e desligados em ordem natural', () {
    final pcs = [
      ('Unidade 12', true),
      ('Unidade 3', false),
      ('Unidade 2', true),
      ('Unidade 10', false),
    ];
    final grupos = separarPorEstado(pcs, online: (p) => p.$2, nome: (p) => p.$1);
    expect(grupos.ativos.map((p) => p.$1), ['Unidade 2', 'Unidade 12']);
    expect(grupos.inativos.map((p) => p.$1), ['Unidade 3', 'Unidade 10']);
  });

  testWidgets('versão simples tem só Computadores e Ajustes', (tester) async {
    late final PrefsStore prefs;
    late final Directory dir;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('cda_simples_');
      prefs = await PrefsStore.load(dir: dir);
    });
    addTearDown(() => dir.delete(recursive: true));
    final pairing = PairingController();
    addTearDown(pairing.dispose);
    final settings = SettingsController(prefs);

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: settings,
        builder: (context, _) => MaterialApp(
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: settings.themeMode,
          home: SimpleShell(pairing: pairing, settings: settings),
        ),
      ),
    );

    expect(find.byType(NavigationDestination), findsNWidgets(2));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Ajustes'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Versão $kVersaoApp'), findsOneWidget);

    await tester.tap(find.text('Escuro'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(settings.themeMode, ThemeMode.dark);
  });
}
