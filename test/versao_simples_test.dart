import 'dart:io';

import 'package:controle_de_aula/src/cloud/archive_store.dart';
import 'package:controle_de_aula/src/commands/command.dart';
import 'package:controle_de_aula/src/pairing/pairing_controller.dart';
import 'package:controle_de_aula/src/pairing/prefs_store.dart';
import 'package:controle_de_aula/src/ui/settings_controller.dart';
import 'package:controle_de_aula/src/ui/simples/simple_pc_page.dart';
import 'package:controle_de_aula/src/ui/simples/simple_pcs_page.dart';
import 'package:controle_de_aula/src/ui/simples/simple_quem_esta_page.dart';
import 'package:controle_de_aula/src/ui/grade_telas.dart';
import 'package:controle_de_aula/src/ui/simples/simple_shell.dart';
import 'package:controle_de_aula/src/ui/simples/simple_tela_page.dart';
import 'package:controle_de_aula/src/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_pairing.dart';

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

  test('avisos do histórico: só os "Só me avisar", do mais novo ao mais velho', () {
    ArchivedSession sessao(String user, List<(int, String?)> eventos) =>
        ArchivedSession(user: user, login: 0)
          ..events.addAll([
            for (final (ts, acao) in eventos)
              ArchivedNavEvent(ts: ts, url: 'https://s$ts.com/', title: '', action: acao),
          ]);
    final ontem = sessao('ana', [(10, 'alerta'), (20, null), (30, 'bloqueado')]);
    final hoje = sessao('caio', [(100, 'alerta'), (90, 'alerta')]);
    final avisos = avisosDoHistorico({
      '2026-12-03': ArchivedDay(sessions: [ontem], unreadable: 0),
      '2026-12-04': ArchivedDay(sessions: [hoje], unreadable: 0),
    });
    expect(avisos.map((a) => a.evento.ts), [100, 90, 10]);
    expect(avisos.last.sessao.user, 'ana');
    expect(avisos.last.dia, '2026-12-03');
  });

  testWidgets('tela do PC mostra sites e programas abertos', (tester) async {
    final p = FakePairing()..iniciando = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1')
      ..tabs = [
        TabInfo(url: 'https://escola.com/aula', title: 'Aula de hoje', active: false),
        TabInfo(url: 'https://youtube.com/x', title: 'Vídeo', active: true),
      ]
      ..apps = [AppInfo(name: 'Calculadora', title: '')];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SimplePcPage(pairing: p, deviceId: 'a'),
      ),
    );

    expect(find.text('Sites abertos · 2'), findsOneWidget);
    expect(find.text('Na tela agora · youtube.com'), findsOneWidget);
    expect(find.text('Calculadora'), findsOneWidget);
    expect(find.text('Só nos computadores com Celita OS.'), findsOneWidget);
  });

  testWidgets('tela ao vivo liga a captura só deste PC e desliga ao sair', (tester) async {
    final p = FakePairing()..iniciando = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1', ext: 'celita-1.43.0').thumb =
        Miniatura(ts: kAgoraTeste, motivo: 'sem_sessao');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        navigatorObservers: [observadorDeRotas],
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => SimpleTelaPage(pairing: p, deviceId: 'a')),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(p.gradeSoPc, 'a');
    expect(p.gradeAberta, isTrue);
    expect(find.textContaining('logado'), findsOneWidget);

    await tester.pageBack();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(p.gradeAberta, isFalse);
  });

  testWidgets('lista mostra o aluno de cada unidade; a chamada vale mais que o portal',
      (tester) async {
    final p = FakePairing()
      ..iniciando = false
      ..aulaAtivaFake = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1').alunoPortal =
        const AlunoDoPortal(conta: 'ANA12', nome: 'Ana Lima', turma: '3º ano A', ano: 3);
    p.pc('b', nome: 'Unidade 2');
    p.pc('c', nome: 'Unidade 3', online: false).alunoPortal =
        const AlunoDoPortal(conta: 'CAIO1', nome: 'Caio Souza', turma: '3º ano A', ano: 3);

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: SimplePcsPage(pairing: p)),
    );
    expect(find.text('Ana Lima'), findsOneWidget);
    expect(find.text('Unidade 1 · Ligado'), findsOneWidget);
    expect(find.text('Unidade 2'), findsOneWidget);
    // Desligado: quem entrou no portal já saiu.
    expect(find.text('Caio Souza'), findsNothing);
    expect(find.text('Unidade 3'), findsOneWidget);

    p
      ..aulaAtivaFake = true
      ..vinculos['a'] = 'Beatriz Rocha'
      ..avisar();
    await tester.pump();
    expect(find.text('Beatriz Rocha'), findsOneWidget);
    expect(find.text('Ana Lima'), findsNothing);
  });

  testWidgets('página e tela ao vivo do PC dizem quem está nele', (tester) async {
    final p = FakePairing()
      ..iniciando = false
      ..aulaAtivaFake = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1', ext: 'celita-1.43.0').alunoPortal =
        const AlunoDoPortal(conta: 'ANA12', nome: 'Ana Lima', turma: '3º ano A', ano: 3);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SimplePcPage(pairing: p, deviceId: 'a'),
      ),
    );
    final barra = find.byType(AppBar);
    expect(find.descendant(of: barra, matching: find.text('Ana Lima')), findsOneWidget);
    expect(find.descendant(of: barra, matching: find.text('Unidade 1')), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SimpleTelaPage(pairing: p, deviceId: 'a'),
      ),
    );
    await tester.pump();
    expect(find.text('Tela — Ana Lima'), findsOneWidget);
    final unidade = find.descendant(of: find.byType(AppBar), matching: find.text('Unidade 1'));
    expect(unidade, findsOneWidget);
  });

  testWidgets('"Quem está usando agora": ligados com nome primeiro e o site na tela',
      (tester) async {
    final p = FakePairing()
      ..iniciando = false
      ..aulaAtivaFake = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1').alunoPortal =
        const AlunoDoPortal(conta: 'VICENTE', nome: 'Vicente Valim', turma: '3º ano', ano: 3);
    p.pc('b', nome: 'Unidade 2')
      ..alunoPortal =
          const AlunoDoPortal(conta: 'ISIS', nome: 'Isis Martins', turma: '3º ano', ano: 3)
      ..tabs = [TabInfo(url: 'https://poki.com/br/g/jogo', title: 'Jogo', active: true)];
    p.pc('c', nome: 'Unidade 3');
    p.pc('d', nome: 'Unidade 4', online: false).alunoPortal =
        const AlunoDoPortal(conta: 'A6RJE', nome: 'Gabriel Santos', turma: '3º ano', ano: 3);

    final usos = quemEstaUsando(p);
    expect(usos.comNome.map((u) => u.aluno), ['Isis Martins', 'Vicente Valim']);
    expect(usos.semNome.map((u) => u.unidade), ['Unidade 3']);

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: SimplePcsPage(pairing: p)),
    );
    await tester.tap(find.text('Quem está usando agora'));
    await tester.pumpAndSettle();

    expect(find.text('Com nome · 2'), findsOneWidget);
    expect(find.text('Unidade 2 · poki.com'), findsOneWidget);
    expect(find.text('Unidade 1 · Nenhum site na tela'), findsOneWidget);
    expect(find.text('Sem nome · 1'), findsOneWidget);
    expect(find.text('Gabriel Santos'), findsNothing);

    await tester.tap(find.text('Isis Martins'));
    await tester.pumpAndSettle();
    expect(find.byType(SimplePcPage), findsOneWidget);
  });

  testWidgets('"Quem está usando agora" sem ninguém identificado explica de onde vem o nome',
      (tester) async {
    final p = FakePairing()
      ..iniciando = false
      ..aulaAtivaFake = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1');

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: SimpleQuemEstaPage(pairing: p)),
    );
    expect(find.text('Com nome · 0'), findsOneWidget);
    expect(find.textContaining('entra na conta dele no portal'), findsOneWidget);
  });

  testWidgets('desligar um computador e todos de uma vez', (tester) async {
    // Fora da aula o alvo vem do transporte, que o FakePairing não tem.
    final p = FakePairing()..iniciando = false;
    addTearDown(p.dispose);
    p.pc('a', nome: 'Unidade 1', ext: 'celita-1.43.0');
    p.pc('b', nome: 'Unidade 2', ext: 'celita-1.43.0');

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SimplePcPage(pairing: p, deviceId: 'a'),
      ),
    );
    await tester.tap(find.text('Desligar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Desligar'));
    await tester.pumpAndSettle();
    expect(p.energias.single.alvos, ['a']);
    expect(p.energias.single.acao, AcaoEnergia.desligar);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SimplePcsPage(pairing: p),
      ),
    );
    await tester.tap(find.byTooltip('Todos os computadores'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desligar todos'));
    await tester.pumpAndSettle();
    expect(find.text('Desligar 2 computadores?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Desligar'));
    await tester.pumpAndSettle();
    expect(p.energias.last.alvos, unorderedEquals(['a', 'b']));
  });
}
