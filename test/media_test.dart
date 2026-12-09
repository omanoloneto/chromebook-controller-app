// Fotos e vídeos da Câmera: o app abre o índice e as partes midia-v1 que o
// agente do Celita gera (vetor tirado do código Python), recusa parte fora de
// lugar e formata tamanho e duração.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:controle_de_aula/src/backend/backend.dart';
import 'package:controle_de_aula/src/cloud/media_store.dart';
import 'package:controle_de_aula/src/secure/crypto.dart';
import 'package:controle_de_aula/src/ui/media_page.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _hex(String h) => [
      for (var i = 0; i < h.length; i += 2) int.parse(h.substring(i, i + 2), radix: 16),
    ];

final Map<String, dynamic> _vetor =
    jsonDecode(File('test/fixtures/midia-v1.json').readAsStringSync()) as Map<String, dynamic>;

class _Blobs implements BlobStorage {
  final Map<String, Uint8List> objetos = {};

  @override
  Future<Uint8List?> getData(String path, int maxSize) async => objetos[path];

  @override
  Future<void> delete(String path) async {
    if (objetos.remove(path) == null) {
      throw FirebaseException(plugin: 'firebase_storage', code: 'object-not-found');
    }
  }
}

void main() {
  final crypto = SessionCrypto(_hex(_vetor['key'] as String));
  final mid = _vetor['mid'] as String;
  final r = _vetor['r'] as String;

  test('índice do agente abre e vira item', () async {
    final itens = await parseIndice(
      {
        mid: {'env': _vetor['env'], 'ts': 1},
        'outroXXXXXXXXXXX': {'env': 'lixo', 'ts': 1},
        'semEnvXXXXXXXXXX': {'ts': 1},
      },
      crypto,
    );
    expect(itens, hasLength(1));
    final item = itens.single;
    expect(item.mid, mid);
    expect(item.video, isTrue);
    expect(item.nome, 'Vídeo 2026-10-07 10.01.00.mp4');
    expect(item.conta, 'aluno');
    expect(item.guardado, isTrue);
    expect(item.expira, item.ts + 15 * 24 * 60 * 60 * 1000);
    expect(item.duracao, 3.5);
    expect(item.thumb, isNotNull);
  });

  test('item com chave trocada não entra', () async {
    final itens = await parseIndice(
      {
        'XXXXXXXXXXXXXXXX': {'env': _vetor['env'], 'ts': 1},
      },
      crypto,
    );
    expect(itens, isEmpty);
  });

  test('partes do agente abrem na ordem e recusam troca de lugar', () async {
    final partes = [for (final p in _vetor['partes'] as List) _hex(p as String)];
    final dados = <int>[];
    for (var n = 0; n < partes.length; n++) {
      dados.addAll(await crypto.openPart(partes[n], aadDaParte(mid, r, n, 2)));
    }
    expect(utf8.decode(dados), 'ola mundo');
    await expectLater(
      crypto.openPart(partes[1], aadDaParte(mid, r, 0, 2)),
      throwsA(anything),
    );
    await expectLater(
      crypto.openPart(partes[0], aadDaParte(mid, 'S' * 22, 0, 2)),
      throwsA(anything),
    );
  });

  test('envio do PC: caminho das partes e campos validados', () {
    final envio = EnvioMidia.fromMap({'u': 'uid-pc', 'r': r, 'partes': 3, 'prontas': 9, 'bytes': 10});
    expect(envio, isNotNull);
    expect(envio!.prontas, 3, reason: 'nunca mais prontas que partes');
    expect(envio.caminho(mid, 2), 'midia/uid-pc/$mid/${r}_2.bin');
    expect(EnvioMidia.fromMap({'u': '../x', 'r': r, 'partes': 1, 'prontas': 0, 'bytes': 1}), isNull);
    expect(EnvioMidia.fromMap({'u': 'uid', 'r': 'curto', 'partes': 1, 'prontas': 0, 'bytes': 1}), isNull);
    expect(EnvioMidia.fromMap({'u': 'uid', 'r': r, 'partes': 0, 'prontas': 0, 'bytes': 1}), isNull);
  });

  test('tamanho e duração legíveis', () {
    expect(tamanhoLegivel(850 * 1024), '850 KB');
    expect(tamanhoLegivel(12900000), '12,3 MB');
    expect(tamanhoLegivel(1288490189), '1,2 GB');
    expect(duracaoLegivel(42.4), '0:42');
    expect(duracaoLegivel(725), '12:05');
    expect(duracaoLegivel(3723), '1:02:03');
  });

  group('cópia na nuvem', () {
    const dia = 24 * 60 * 60 * 1000;
    Map<String, Object?> copia({int ts = 1000, String? env}) =>
        {'env': env ?? _vetor['env'], 'u': 'uid-pc', 'r': r, 'partes': 2, 'bytes': 9, 'ts': ts};

    test('campos validados e caminho das partes', () {
      final c = CopiaNaNuvem.fromMap(copia())!;
      expect(c.caminho(mid, 1), 'nuvem/uid-pc/$mid/${r}_1.bin');
      expect(c.expira, 1000 + 30 * dia);
      expect(CopiaNaNuvem.fromMap({...copia(), 'u': '../x'}), isNull);
      expect(CopiaNaNuvem.fromMap({...copia(), 'partes': 0}), isNull);
      expect(CopiaNaNuvem.fromMap({...copia()}..remove('ts')), isNull);
    });

    test('item do PC ganha a cópia; o que saiu do PC aparece pela cópia; vencida some', () async {
      final doPc = await parseIndice({mid: {'env': _vetor['env'], 'ts': 1}}, crypto);
      final junto = await juntarComNuvem(doPc, {mid: copia()}, crypto, 1000 + dia);
      expect(junto.single.nuvem, isNotNull);
      expect(junto.single.noPc, isTrue);

      final soNuvem = await juntarComNuvem([], {mid: copia()}, crypto, 1000 + dia);
      expect(soNuvem.single.mid, mid);
      expect(soNuvem.single.noPc, isFalse);
      expect(soNuvem.single.nuvem, isNotNull);

      expect(await juntarComNuvem([], {mid: copia()}, crypto, 1000 + 30 * dia), isEmpty);
      final vencidaNoPc = await juntarComNuvem(doPc, {mid: copia()}, crypto, 1000 + 31 * dia);
      expect(vencidaNoPc.single.nuvem, isNull);
      expect(await juntarComNuvem([], {mid: copia(env: 'lixo')}, crypto, 1000), isEmpty);
    });

    test('baixa direto das partes e apaga partes e nó, mesmo com parte já vencida', () async {
      final blobs = _Blobs();
      final partes = [for (final p in _vetor['partes'] as List) Uint8List.fromList(_hex(p as String))];
      blobs.objetos['nuvem/uid-pc/$mid/${r}_0.bin'] = partes[0];
      blobs.objetos['nuvem/uid-pc/$mid/${r}_1.bin'] = partes[1];
      final [item] = await juntarComNuvem([], {mid: copia()}, crypto, 1000);
      final store = MediaStore(deviceId: 'pc1', crypto: crypto, database: _SemBanco(), storage: blobs);
      final destino = File('${Directory.systemTemp.createTempSync().path}/x');
      final fracoes = <double>[];
      await store.baixarDaNuvem(item, destino, onProgress: fracoes.add);
      expect(destino.readAsStringSync(), 'ola mundo');
      expect(fracoes, [0.5, 1.0]);

      blobs.objetos.remove('nuvem/uid-pc/$mid/${r}_1.bin');
      await store.apagarDaNuvem(item);
      expect(blobs.objetos, isEmpty);
      expect(_SemBanco.removidos, ['nuvem/pc1/$mid']);
    });

    test('servidor sem as rules da nuvem: a galeria segue com o índice do PC', () async {
      final banco = _BancoAoVivo();
      final store = MediaStore(deviceId: 'pc1', crypto: crypto, database: banco, storage: _Blobs());
      final primeira = store.watch().first;
      banco.canal('nuvem/pc1').addError(Exception('permission-denied'));
      banco.canal('midia/pc1').add(DbEvent(_Valor({mid: {'env': _vetor['env'], 'ts': 1}})));
      final itens = await primeira;
      expect(itens.single.mid, mid);
      expect(itens.single.nuvem, isNull);
    });
  });
}

class _Ref implements DbRef {
  _Ref(this.caminho);

  final String caminho;

  @override
  Future<void> remove() async => _SemBanco.removidos.add(caminho);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SemBanco implements RealtimeDb {
  static final List<String> removidos = [];

  @override
  DbRef ref([String? path]) => _Ref(path!);
}

class _Valor implements DbSnapshot {
  _Valor(this.value);

  @override
  final Object? value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _RefAoVivo implements DbRef {
  _RefAoVivo(this.eventos);

  final StreamController<DbEvent> eventos;

  @override
  Stream<DbEvent> get onValue => eventos.stream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _BancoAoVivo implements RealtimeDb {
  final Map<String, StreamController<DbEvent>> _canais = {};

  StreamController<DbEvent> canal(String caminho) =>
      _canais.putIfAbsent(caminho, StreamController<DbEvent>.broadcast);

  @override
  DbRef ref([String? path]) => _RefAoVivo(canal(path!));
}
