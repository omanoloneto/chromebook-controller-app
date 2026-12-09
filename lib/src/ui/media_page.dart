// Fotos e vídeos tirados na Câmera de um PC do Celita OS: as da pasta de cada
// conta, as que o logout dos alunos guardou no PC (15 dias) e as cópias que o
// PC subiu sozinho para a nuvem (30 dias, baixam com o PC desligado). Tocar
// baixa e abre em tela cheia (foto com zoom, vídeo no player); salvar vai
// para a galeria do celular; excluir apaga do PC e da nuvem. Segurar
// seleciona vários.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../cloud/archive_store.dart';
import '../cloud/media_store.dart';
import '../pairing/pairing_controller.dart';
import '../platform/computer_files.dart';
import '../platform/host.dart';
import '../util/versao.dart';
import 'archive_page.dart';
import 'componentes.dart';
import 'theme.dart';
import 'visualizador.dart';

String _dois(int n) => n.toString().padLeft(2, '0');

/// "850 KB", "12,3 MB", "1,2 GB".
String tamanhoLegivel(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
  final mb = bytes / (1024 * 1024);
  if (mb < 1024) return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
  return '${(mb / 1024).toStringAsFixed(1).replaceAll('.', ',')} GB';
}

/// "0:42", "12:05", "1:02:03".
String duracaoLegivel(double segundos) {
  final total = segundos.round();
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  return h > 0 ? '$h:${_dois(m)}:${_dois(s)}' : '$m:${_dois(s)}';
}

String mensagemDeMidia(Object erro) {
  if (erro is! MidiaException) return 'Não deu para baixar. Tente de novo.';
  return switch (erro.motivo) {
    'pc_falhou' => 'O PC não conseguiu enviar este arquivo. Tente de novo.',
    'sem_progresso' => 'O envio parou. Confira a internet do PC e $ofThisDeviceText.',
    'parte_ilegivel' => 'O arquivo chegou corrompido. Tente de novo.',
    'download' => 'Não deu para baixar. Confira a internet $ofThisDeviceText.',
    _ => erro.motivo,
  };
}

class MediaPage extends StatefulWidget {
  const MediaPage({super.key, required this.pairing, required this.deviceId});

  final PairingController pairing;
  final String deviceId;

  @override
  State<MediaPage> createState() => _MediaPageState();
}

class _MediaPageState extends State<MediaPage> {
  late final MediaStore? _store = widget.pairing.midiaDe(widget.deviceId);
  late final Stream<List<MediaItem>>? _itens = _store?.watch();
  final Set<String> _selecionados = {};
  final Map<String, double> _progresso = {};
  bool _baixando = false;

  @override
  void initState() {
    super.initState();
    widget.pairing.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.pairing.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _snack(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(texto)));
  }

  String get _nome {
    final s = widget.pairing.pcPorId(widget.deviceId);
    return s != null ? widget.pairing.nomeDe(s) : 'PC';
  }

  bool get _pcLigado {
    final s = widget.pairing.pcPorId(widget.deviceId);
    return s != null && widget.pairing.isOnline(s);
  }

  /// Da nuvem quando há cópia; senão pede ao PC.
  Future<void> _baixarUm(MediaStore store, MediaItem item, File destino) {
    void progresso(double f) {
      if (mounted) setState(() => _progresso[item.mid] = f);
    }

    if (item.nuvem != null) return store.baixarDaNuvem(item, destino, onProgress: progresso);
    return store.baixar(
      item,
      destino,
      pedir: () => widget.pairing.pedirEnvioDeMidia(widget.deviceId, item.mid),
      onProgress: progresso,
    );
  }

  Future<void> _baixar(List<MediaItem> todos) async {
    final store = _store;
    if (store == null || todos.isEmpty || _baixando) return;
    final ligado = _pcLigado;
    final itens = [for (final i in todos) if (ligado || i.nuvem != null) i];
    final ficaram = todos.length - itens.length;
    if (itens.isEmpty) {
      _snack('O PC está desligado e isto ainda não subiu para a nuvem. Ligue-o para baixar.');
      return;
    }
    setState(() {
      _baixando = true;
      _selecionados.clear();
    });
    var salvos = 0;
    String? erro;
    final pasta = Directory('${(await getTemporaryDirectory()).path}/midia');
    await pasta.create(recursive: true);
    for (final item in itens) {
      if (!mounted) break;
      setState(() => _progresso[item.mid] = 0);
      final destino = File('${pasta.path}/${item.nome.replaceAll('/', '-')}');
      try {
        await _baixarUm(store, item, destino);
        erro = await salvarArquivoNaGaleria(destino.path, video: item.video);
        if (erro == null) salvos++;
      } catch (e) {
        erro = mensagemDeMidia(e);
      } finally {
        try {
          if (await destino.exists()) await destino.delete();
        } catch (_) {}
        if (mounted) setState(() => _progresso.remove(item.mid));
      }
      if (erro != null) break;
    }
    if (!mounted) return;
    setState(() => _baixando = false);
    final faltou = ficaram == 0
        ? ''
        : ' ${ficaram == 1 ? '1 arquivo só baixa' : '$ficaram arquivos só baixam'} com o PC ligado.';
    if (salvos > 0) {
      final quantos = salvos == 1 ? '1 arquivo salvo' : '$salvos arquivos salvos';
      final onde = onComputer ? kSavedOnComputerText : 'na galeria (álbum $kAlbum)';
      _snack(erro == null ? '$quantos $onde.$faltou' : '$quantos. $erro');
    } else if (erro != null) {
      _snack(erro);
    }
  }

  /// Apaga do PC (se ainda está lá) e da nuvem. null = tudo certo.
  Future<String?> _excluir(List<MediaItem> itens) async {
    final store = _store;
    if (store == null) return 'Este PC não está mais conectado.';
    final noPc = [for (final i in itens) if (i.noPc) i.mid];
    if (noPc.isNotEmpty) {
      if (!_pcLigado) return 'O PC está desligado. Ligue-o para apagar o que ainda está nele.';
      final erro = await widget.pairing.apagarMidias(widget.deviceId, noPc);
      // "Não está mais no PC" não impede apagar a cópia da nuvem.
      if (erro != null && erro != 'Este arquivo não está mais no PC.') return erro;
    }
    try {
      for (final item in itens) {
        await store.apagarDaNuvem(item);
      }
    } catch (_) {
      return 'Não deu para apagar da nuvem. Confira a internet $ofThisDeviceText.';
    }
    return null;
  }

  Future<void> _apagar(List<MediaItem> itens) async {
    if (itens.isEmpty) return;
    final n = itens.length;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(n == 1 ? 'Apagar?' : 'Apagar $n arquivos?'),
        content: const Text('Eles somem do computador e da nuvem. Não dá para desfazer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (confirmou != true || !mounted) return;
    final erro = await esperarComSpinner(
      context,
      n == 1 ? 'Apagando…' : 'Apagando $n arquivos…',
      _excluir(itens),
    );
    if (!mounted) return;
    setState(_selecionados.clear);
    _snack(erro ?? (n == 1 ? 'Apagado.' : '$n arquivos apagados.'));
  }

  String _legenda(MediaItem item) {
    final quando = DateTime.fromMillisecondsSinceEpoch(item.ts);
    final expira = item.expira != null && item.noPc ? DateTime.fromMillisecondsSinceEpoch(item.expira!) : null;
    final nuvem = item.nuvem != null ? DateTime.fromMillisecondsSinceEpoch(item.nuvem!.expira) : null;
    final linha = [
      'Conta ${item.conta}',
      '${_dois(quando.day)}/${_dois(quando.month)} às ${_dois(quando.hour)}:${_dois(quando.minute)}',
      tamanhoLegivel(item.bytes),
      if (item.duracao != null) duracaoLegivel(item.duracao!),
    ].join(' · ');
    return [
      linha,
      if (expira != null)
        'Saiu da pasta do aluno ao sair da conta; fica no PC até '
            '${_dois(expira.day)}/${_dois(expira.month)}.',
      if (!item.noPc) 'Não está mais no PC.',
      if (nuvem != null) 'Na nuvem até ${_dois(nuvem.day)}/${_dois(nuvem.month)}.',
    ].join('\n');
  }

  /// Baixa o arquivo para a pasta temporária e abre em tela cheia; o arquivo
  /// sai do celular ao fechar (salvar copia para a galeria).
  Future<void> _abrir(MediaItem item) async {
    final store = _store;
    if (store == null || _progresso.containsKey(item.mid)) return;
    if (item.nuvem == null && !_pcLigado) {
      _snack('O PC está desligado e isto ainda não subiu para a nuvem. Ligue-o para abrir.');
      return;
    }
    final pasta = Directory('${(await getTemporaryDirectory()).path}/midia-aberta');
    await pasta.create(recursive: true);
    final arquivo = File('${pasta.path}/${item.nome.replaceAll('/', '-')}');
    if (!mounted) return;
    setState(() => _progresso[item.mid] = 0);
    try {
      await _baixarUm(store, item, arquivo);
    } catch (e) {
      await _apagarDoCelular(arquivo);
      _snack(mensagemDeMidia(e));
      return;
    } finally {
      if (mounted) setState(() => _progresso.remove(item.mid));
    }
    try {
      if (!mounted || !continuaNaFrente(context)) return;
      Future<String?> excluir() => _excluir([item]);
      if (item.video) {
        await abrirVideo(
          context,
          arquivo: arquivo,
          titulo: _nome,
          legenda: _legenda(item),
          onExcluir: excluir,
          avisoAoExcluir: 'O vídeo some do computador e da nuvem. Não dá para desfazer.',
        );
      } else {
        final bytes = await arquivo.readAsBytes();
        if (!mounted) return;
        await abrirImagem(
          context,
          bytes: bytes,
          titulo: _nome,
          legenda: _legenda(item),
          nomeArquivo: item.nome,
          onSalvar: () => salvarArquivoNaGaleria(arquivo.path, video: false),
          onExcluir: excluir,
          avisoAoExcluir: 'A foto some do computador e da nuvem. Não dá para desfazer.',
        );
      }
    } finally {
      await _apagarDoCelular(arquivo);
    }
  }

  static Future<void> _apagarDoCelular(File arquivo) async {
    try {
      if (await arquivo.exists()) await arquivo.delete();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<MediaItem>>(
      stream: _itens,
      builder: (context, snap) {
        final itens = snap.data ?? const <MediaItem>[];
        final escolhidos = [for (final i in itens) if (_selecionados.contains(i.mid)) i];
        return Scaffold(
          appBar: escolhidos.isEmpty
              ? AppBar(
                  title: Text('Fotos e vídeos — $_nome'),
                  actions: [
                    if (itens.isNotEmpty)
                      IconButton(
                        tooltip: 'Baixar tudo',
                        onPressed: _baixando ? null : () => _baixar(itens),
                        icon: const Icon(Icons.download),
                      ),
                  ],
                )
              : AppBar(
                  leading: IconButton(
                    tooltip: 'Cancelar seleção',
                    onPressed: () => setState(_selecionados.clear),
                    icon: const Icon(Icons.close),
                  ),
                  title: Text('${escolhidos.length} selecionado${escolhidos.length == 1 ? '' : 's'}'),
                  actions: [
                    IconButton(
                      tooltip: 'Selecionar tudo',
                      onPressed: () => setState(() => _selecionados.addAll(itens.map((i) => i.mid))),
                      icon: const Icon(Icons.select_all),
                    ),
                    IconButton(
                      tooltip: 'Baixar',
                      onPressed: _baixando ? null : () => _baixar(escolhidos),
                      icon: const Icon(Icons.download),
                    ),
                    IconButton(
                      tooltip: 'Apagar',
                      onPressed: () => _apagar(escolhidos),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
          body: _corpo(snap, itens),
        );
      },
    );
  }

  Widget _mensagem(String texto) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(texto, textAlign: TextAlign.center),
        ),
      );

  Widget _corpo(AsyncSnapshot<List<MediaItem>> snap, List<MediaItem> itens) {
    final s = widget.pairing.pcPorId(widget.deviceId);
    if (s == null || _store == null) return _mensagem('Este PC não está mais conectado.');
    if (!temCelita(s.versaoExt)) {
      return _mensagem('As fotos e vídeos da Câmera existem só nos PCs com Celita OS.');
    }
    if (!widget.pairing.workspaceAtivo) {
      return _mensagem('As fotos e vídeos da Câmera chegam só dos PCs da escola.');
    }
    if (snap.hasError) return _mensagem('Não deu para carregar. Confira a internet $ofThisDeviceText.');
    if (!snap.hasData) return const Center(child: CircularProgressIndicator());
    if (itens.isEmpty) {
      return _mensagem('Nenhuma foto ou vídeo tirado na Câmera deste PC.');
    }
    final grupos = <String, List<MediaItem>>{};
    for (final item in itens) {
      (grupos[dayOf(item.ts)] ??= []).add(item);
    }
    final hoje = dayOf(widget.pairing.agoraServidorMs());
    final dias = grupos.keys.toList();
    return CustomScrollView(
      slivers: [
        if (!widget.pairing.isOnline(s))
          SliverToBoxAdapter(
            child: Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: const Text('Este PC está desligado. O que tem a nuvem baixa agora; o resto, '
                  'só com ele ligado.'),
            ),
          ),
        for (final dia in dias) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                rotuloDoDia(dia, dia == hoje ? 0 : (dayStartMs(hoje) - dayStartMs(dia)) ~/ 86400000),
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 180,
                mainAxisSpacing: 6,
                crossAxisSpacing: 6,
                childAspectRatio: 16 / 11,
              ),
              delegate: SliverChildListDelegate([for (final item in grupos[dia]!) _tile(item)]),
            ),
          ),
        ],
        const SliverSafeArea(top: false, sliver: SliverToBoxAdapter(child: SizedBox(height: 24))),
      ],
    );
  }

  Widget _tile(MediaItem item) {
    final tema = Theme.of(context);
    final selecionado = _selecionados.contains(item.mid);
    final progresso = _progresso[item.mid];
    final quando = DateTime.fromMillisecondsSinceEpoch(item.ts);
    return Semantics(
      label: '${item.video ? 'Vídeo' : 'Foto'} da conta ${item.conta}',
      selected: selecionado,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          if (_selecionados.isNotEmpty) {
            setState(() => selecionado ? _selecionados.remove(item.mid) : _selecionados.add(item.mid));
          } else {
            _abrir(item);
          }
        },
        onLongPress: () => setState(() => _selecionados.add(item.mid)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(
                color: tema.colorScheme.surfaceContainerHighest,
                child: item.thumb != null
                    ? Image.memory(item.thumb!, fit: BoxFit.cover, gaplessPlayback: true)
                    : Icon(
                        item.video ? Icons.videocam_outlined : Icons.photo_outlined,
                        color: tema.colorScheme.onSurfaceVariant,
                      ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 4),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                  child: Row(
                    children: [
                      if (item.video) const Icon(Icons.play_circle_outline, size: 14, color: Colors.white),
                      if (item.video) const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          [
                            '${_dois(quando.hour)}:${_dois(quando.minute)}',
                            item.conta,
                            if (item.video && item.duracao != null) duracaoLegivel(item.duracao!),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (item.guardado)
                Positioned(
                  top: 4,
                  left: 4,
                  child: Tooltip(
                    message: 'Guardado no PC depois que o aluno saiu da conta',
                    child: Icon(Icons.inventory_2_outlined, size: 16, color: cores(context).atencao),
                  ),
                ),
              if (item.nuvem != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Tooltip(
                    message: 'Na nuvem: baixa com o PC desligado',
                    child: Icon(Icons.cloud_done_outlined, size: 16, color: tema.colorScheme.onSurfaceVariant),
                  ),
                ),
              if (selecionado)
                Container(
                  color: tema.colorScheme.primary.withValues(alpha: 0.35),
                  alignment: Alignment.topRight,
                  padding: const EdgeInsets.all(4),
                  child: const Icon(Icons.check_circle, color: Colors.white),
                ),
              if (progresso != null)
                Container(
                  color: Colors.black45,
                  alignment: Alignment.center,
                  child: CircularProgressIndicator(
                    value: progresso > 0 ? progresso : null,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
