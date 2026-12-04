// Aluno que entrou no portal num PC da escola (docs/protocolo.md §3.3): o
// campo `aluno` do tab_report e dos lotes do arquivo, o que o registry
// guarda e a comparação de nomes que evita turma repetida.

import 'package:controle_de_aula/src/cloud/archive_store.dart';
import 'package:controle_de_aula/src/cloud/session_registry.dart';
import 'package:controle_de_aula/src/commands/command.dart';
import 'package:controle_de_aula/src/pairing/students_store.dart';
import 'package:controle_de_aula/src/secure/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const _joao = {'conta': 'JOAO67', 'nome': 'João', 'turma': '3° ano', 'ano': 3};

void main() {
  group('AlunoDoPortal.fromMap', () {
    test('lê o vínculo como o agente manda', () {
      final a = AlunoDoPortal.fromMap(_joao)!;
      expect((a.conta, a.nome, a.turma, a.ano), ('JOAO67', 'João', '3° ano', 3));
      expect(a, AlunoDoPortal.fromMap(Map.of(_joao)));
    });

    test('turma sem ano e ano fora de 1..9 ficam sem ano', () {
      expect(AlunoDoPortal.fromMap({..._joao, 'turma': 'Robótica'}..remove('ano'))!.ano, isNull);
      expect(AlunoDoPortal.fromMap({..._joao, 'ano': 12})!.ano, isNull);
    });

    test('corta nome e turma compridos', () {
      final a = AlunoDoPortal.fromMap({..._joao, 'nome': 'N' * 200, 'turma': 'T' * 200})!;
      expect((a.nome.length, a.turma.length), (kMaxChatNome, kMaxAlunoTurma));
    });

    test('recusa o que não vale', () {
      for (final ruim in <Object?>[
        null,
        'JOAO67',
        {..._joao, 'conta': 'joao67'},
        {..._joao, 'conta': 7},
        {..._joao, 'nome': 'J'},
        {..._joao, 'turma': '  '},
      ]) {
        expect(AlunoDoPortal.fromMap(ruim), isNull, reason: '$ruim');
      }
    });
  });

  group('tab_report', () {
    test('aluno vem no relatório só quando o PC manda', () {
      expect(TabReport.fromMap({'type': 'tab_report', 'aluno': _joao})!.aluno?.nome, 'João');
      expect(TabReport.fromMap({'type': 'tab_report'})!.aluno, isNull);
      expect(TabReport.fromMap({'type': 'tab_report', 'aluno': 'João'})!.aluno, isNull);
    });

    test('registry guarda o aluno, avisa a cada relatório e esquece quando ele sai', () {
      final reg = SessionRegistry()
        ..bind(deviceId: 'pc1', label: 'Unidade 7', sessionKey: List<int>.generate(32, (i) => i));
      final avisos = <String>[];
      reg.onAlunoPortal = (id, a) => avisos.add('$id:${a.conta}');
      final comAluno = TabReport(tabs: const [], events: const [], aluno: AlunoDoPortal.fromMap(_joao));
      reg.applyReport('pc1', comAluno);
      reg.applyReport('pc1', comAluno);
      expect(reg.byId('pc1')!.alunoPortal?.nome, 'João');
      expect(avisos, ['pc1:JOAO67', 'pc1:JOAO67']);
      reg.applyReport('pc1', TabReport(tabs: const [], events: const []));
      expect(reg.byId('pc1')!.alunoPortal, isNull);
      expect(avisos, hasLength(2));
    });
  });

  group('arquivo da unidade', () {
    final crypto = SessionCrypto(List<int>.generate(32, (i) => i));

    Future<Map<String, dynamic>> lote(int ts, {Map<String, Object?>? aluno}) async => {
          'env': await crypto.seal({
            'v': 1,
            'type': 'archived_nav',
            'user': 'aluno',
            'login': 1000,
            'events': [
              {'ts': ts, 'url': 'https://a.test/$ts', 'title': 'A'},
            ],
            if (aluno != null) 'aluno': aluno,
          }),
          'ts': 1,
        };

    test('a entrada na conta fica com o aluno do lote que disse quem é', () async {
      final dia = await parseNavDay(
        {
          '-a': await lote(1100),
          '-b': await lote(1200, aluno: _joao),
          '-c': await lote(1300),
        },
        crypto,
      );
      expect(dia.unreadable, 0);
      expect(dia.sessions.single.events, hasLength(3));
      expect(dia.sessions.single.aluno?.nome, 'João');
    });

    test('entrou no portal no último minuto: a entrada inteira é dele', () async {
      final marca = {
        'env': await crypto.seal({
          'v': 1,
          'type': 'archived_nav',
          'user': 'aluno',
          'login': 1000,
          'events': <Object>[],
          'aluno': _joao,
        }),
        'ts': 2,
      };
      final dia = await parseNavDay({'-a': await lote(1100), '-b': await lote(1200), '-z': marca}, crypto);
      expect(dia.unreadable, 0);
      expect(dia.sessions.single.events.map((e) => e.ts), [1100, 1200]);
      expect(dia.sessions.single.aluno?.conta, 'JOAO67');
    });

    test('lote de PC antigo, sem aluno, continua abrindo', () async {
      final dia = await parseNavDay({'-a': await lote(1100)}, crypto);
      expect(dia.sessions.single.aluno, isNull);
    });
  });

  test('mesmoNome ignora maiúsculas, espaços a mais e o sinal do ordinal', () {
    expect(mesmoNome('3° ano', '3º  Ano '), isTrue);
    expect(mesmoNome('João', 'joão'), isTrue);
    expect(mesmoNome('3° ano', '4° ano'), isFalse);
    expect(mesmoNome('João', 'Joao'), isFalse);
  });
}
