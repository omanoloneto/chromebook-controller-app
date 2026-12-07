import 'dart:async';

import 'package:flutter/material.dart';

import '../../cloud/thumb_estado.dart';
import '../../pairing/pairing_controller.dart';
import '../../util/versao.dart';
import '../componentes.dart';
import '../device_page.dart';
import '../grade_telas.dart';
import 'simple_pc_page.dart';
import 'simple_pcs_page.dart';

/// Tela do PC ao vivo: a miniatura da grade (a cada 10 s) enquanto esta tela
/// está na frente; ao sair, o PC para de capturar.
class SimpleTelaPage extends StatefulWidget {
  const SimpleTelaPage({super.key, required this.pairing, required this.deviceId});

  final PairingController pairing;
  final String deviceId;

  @override
  State<SimpleTelaPage> createState() => _SimpleTelaPageState();
}

class _SimpleTelaPageState extends State<SimpleTelaPage> with WidgetsBindingObserver, RouteAware {
  PairingController get _p => widget.pairing;

  bool _appNaFrente = true;
  bool _coberta = false;
  bool _rodando = false;
  String? _erro;
  PageRoute<dynamic>? _rota;
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final estado = WidgetsBinding.instance.lifecycleState;
    _appNaFrente = estado == null || estado == AppLifecycleState.resumed;
    _p.addListener(_onChange);
    _relogio = Timer.periodic(const Duration(seconds: 1), (_) => _onChange());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sincronizar());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rota = ModalRoute.of(context);
    if (rota is PageRoute<dynamic> && !identical(rota, _rota)) {
      observadorDeRotas.unsubscribe(this);
      observadorDeRotas.subscribe(this, rota);
      _rota = rota;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    observadorDeRotas.unsubscribe(this);
    _relogio?.cancel();
    _p.removeListener(_onChange);
    if (_rodando) unawaited(_p.fecharGrade());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _appNaFrente = true;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _appNaFrente = false;
      case AppLifecycleState.inactive:
        return;
    }
    _sincronizar();
  }

  @override
  void didPushNext() {
    _coberta = true;
    _sincronizar();
  }

  @override
  void didPopNext() {
    _coberta = false;
    _sincronizar();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _sincronizar() {
    final deve = mounted && _appNaFrente && !_coberta;
    if (deve && !_rodando) {
      _rodando = true;
      unawaited(
        _p.abrirGrade(soPc: widget.deviceId).then((erro) {
          if (mounted) setState(() => _erro = erro);
        }),
      );
    } else if (!deve && _rodando) {
      _rodando = false;
      unawaited(_p.fecharGrade());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pc = _p.pcPorId(widget.deviceId);
    final nome = pc == null ? 'Computador' : _p.nomeDe(pc);
    final estado = estadoDoQuadro(
      online: pc != null && _p.isOnline(pc),
      suportaTurma: suportaTurma(pc?.versaoExt),
      thumb: _p.miniaturaDe(widget.deviceId),
      gradeAbertaEm: _p.gradeAbertaEm,
      agoraMs: _p.agoraServidorMs(),
    );
    final jpeg = _p.miniaturaDe(widget.deviceId)?.jpeg;
    final erro = _erro ?? _p.erroGrade;
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: TituloDoPc(
          nome: nome,
          aluno: pc == null ? null : alunoNoPc(_p, widget.deviceId),
          prefixo: 'Tela — ',
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: erro != null
                  ? EstadoVazio(icone: Icons.desktop_access_disabled_outlined, titulo: erro)
                  : estado.temImagem && jpeg != null
                      ? InteractiveViewer(
                          maxScale: 4,
                          child: Center(
                            child: Opacity(
                              opacity: estado.esmaecida ? 0.5 : 1,
                              child: Image(
                                image: imagemDoPc(jpeg),
                                gaplessPlayback: true,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        )
                      : estado.tipo == TipoQuadro.carregando
                          ? const Center(child: CircularProgressIndicator())
                          : EstadoVazio(
                              icone: Icons.desktop_access_disabled_outlined,
                              titulo: estado.texto,
                            ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: [
                  if (estado.temImagem) ...[
                    Icon(
                      Icons.circle,
                      size: 10,
                      color: estado.esmaecida ? t.disabledColor : t.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Text('Ao vivo · ${estado.texto}', style: t.textTheme.bodyMedium),
                  ],
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: pc != null && _p.isOnline(pc) && temCelita(pc.versaoExt)
                        ? () => mostrarImagemDoPc(context, _p, widget.deviceId, nome, tela: true)
                        : null,
                    icon: const Icon(Icons.hd_outlined),
                    label: const Text('Ver nítida'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
