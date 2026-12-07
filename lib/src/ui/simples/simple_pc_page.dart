import 'package:flutter/material.dart';

import '../../cloud/archive_store.dart';
import '../../cloud/conversa.dart';
import '../../cloud/session_registry.dart';
import '../../pairing/pairing_controller.dart';
import '../../util/versao.dart';
import '../../commands/command.dart';
import '../acoes_do_pc.dart';
import '../archive_page.dart';
import '../componentes.dart';
import '../device_page.dart';
import '../energia_controles.dart';
import '../theme.dart';
import 'simple_pcs_page.dart';
import 'simple_tela_page.dart';

typedef AvisoDoHistorico = ({String dia, ArchivedSession sessao, ArchivedNavEvent evento});

/// Visitas a sites marcados "Só me avisar", da mais nova para a mais velha.
List<AvisoDoHistorico> avisosDoHistorico(Map<String, ArchivedDay> dias) => [
      for (final MapEntry(key: dia, value: arquivo) in dias.entries)
        for (final sessao in arquivo.sessions)
          for (final evento in sessao.events)
            if (evento.action == 'alerta') (dia: dia, sessao: sessao, evento: evento),
    ]..sort((a, b) => b.evento.ts.compareTo(a.evento.ts));

class SimplePcPage extends StatefulWidget {
  const SimplePcPage({super.key, required this.pairing, required this.deviceId});

  final PairingController pairing;
  final String deviceId;

  @override
  State<SimplePcPage> createState() => _SimplePcPageState();
}

class _SimplePcPageState extends State<SimplePcPage> {
  late final ArchiveStore? _store = widget.pairing.arquivoDe(widget.deviceId);
  Future<List<AvisoDoHistorico>>? _avisos;

  @override
  void initState() {
    super.initState();
    _carregarAvisos();
  }

  void _carregarAvisos() {
    final store = _store;
    if (store == null) return;
    final dias = recentDays(widget.pairing.agoraServidorMs());
    setState(() {
      _avisos = Future.wait(dias.map(store.readDay)).then(
        (lidos) => avisosDoHistorico({for (final (i, dia) in dias.indexed) dia: lidos[i]}),
      );
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.pairing,
        builder: (context, _) {
          final pc = widget.pairing.pcPorId(widget.deviceId);
          final nome = pc == null ? 'Computador' : widget.pairing.nomeDe(pc);
          final aluno = pc == null ? null : alunoNoPc(widget.pairing, widget.deviceId);
          return Scaffold(
            appBar: AppBar(title: TituloDoPc(nome: nome, aluno: aluno)),
            body: SafeArea(
              top: false,
              bottom: false,
              child: pc == null
                  ? const EstadoVazio(
                      icone: Icons.computer_outlined,
                      titulo: 'Computador não encontrado',
                    )
                  : RefreshIndicator(
                      onRefresh: () async {
                        _carregarAvisos();
                        await _avisos;
                      },
                      child: ListView(
                        padding: recuoDaLista(context),
                        children: [
                          _botaoDaTela(pc),
                          _acoes(pc, nome),
                          ..._sites(pc),
                          if (pc.apps.isNotEmpty) ..._programas(pc),
                          ..._secaoAvisos(pc, nome),
                        ],
                      ),
                    ),
            ),
          );
        },
      );

  Widget _botaoDaTela(PcSession pc) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
        child: FilledButton.icon(
          onPressed: widget.pairing.isOnline(pc)
              ? () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SimpleTelaPage(pairing: widget.pairing, deviceId: widget.deviceId),
                    ),
                  )
              : null,
          icon: const Icon(Icons.screenshot_monitor_outlined),
          label: const Text('Ver a tela ao vivo'),
        ),
      );

  Widget _acoes(PcSession pc, String nome) {
    final p = widget.pairing;
    final id = widget.deviceId;
    final pode = p.isOnline(pc) && p.professorQueTravou(id) == null;
    final celita = temCelita(pc.versaoExt);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          BotaoDeAcao(
            icone: Icons.open_in_browser,
            rotulo: 'Abrir link',
            dica: 'Abrir um site neste computador',
            onPressed:
                pode ? () => mostrarSheetAbrirSite(context, p, deviceId: id, nomePc: nome) : null,
          ),
          BotaoDeAcao(
            icone: Icons.photo_camera_outlined,
            rotulo: 'Ver quem está usando',
            dica: 'Foto da câmera do computador',
            onPressed:
                p.isOnline(pc) ? () => mostrarImagemDoPc(context, p, id, nome, tela: false) : null,
          ),
          BotaoDeAcao(
            icone: Icons.tab_unselected,
            rotulo: 'Fechar abas',
            dica: 'Fechar todas as abas',
            onPressed: pode ? () => confirmarFecharAbas(context, p, id) : null,
          ),
          BotaoDeAcao(
            icone: Icons.power_settings_new,
            rotulo: 'Desligar',
            dica: celita ? 'Desligar este computador' : 'Desligar: só com Celita OS',
            tom: Tom.perigo,
            onPressed: pode && celita
                ? () => confirmarEnergiaNoPc(context, p, id, nome, AcaoEnergia.desligar)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _cartao(List<Widget> linhas) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (final (i, linha) in linhas.indexed) ...[
              if (i > 0) const Divider(indent: 56),
              linha,
            ],
          ],
        ),
      );

  Widget _texto(String texto) => Cartao(
        child: Text(texto, style: Theme.of(context).textTheme.bodySmall),
      );

  List<Widget> _sites(PcSession pc) {
    final on = widget.pairing.isOnline(pc);
    final abas = [...pc.tabs]..sort((a, b) => (b.active ? 1 : 0) - (a.active ? 1 : 0));
    final cor = Theme.of(context).colorScheme.onSurfaceVariant;
    return [
      TituloDeSecao('Sites abertos · ${on ? abas.length : 0}'),
      if (!on)
        _texto('Computador desligado.')
      else if (abas.isEmpty)
        _texto('Nenhum site aberto.')
      else
        _cartao([
          for (final aba in abas)
            ListTile(
              leading:
                  Icon(aba.active ? Icons.visibility_outlined : Icons.tab_outlined, color: cor),
              title: Text(
                aba.title.isEmpty ? dominioDe(aba.url) : aba.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [if (aba.active) 'Na tela agora', dominioDe(aba.url)].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ]),
    ];
  }

  List<Widget> _programas(PcSession pc) {
    final cor = Theme.of(context).colorScheme.onSurfaceVariant;
    return [
      TituloDeSecao('Programas abertos · ${pc.apps.length}'),
      _cartao([
        for (final app in pc.apps)
          ListTile(
            leading: Icon(Icons.desktop_windows_outlined, color: cor),
            title: Text(app.name, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: app.title.isEmpty
                ? null
                : Text(app.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ]),
    ];
  }

  List<Widget> _secaoAvisos(PcSession pc, String nome) {
    const titulo = TituloDeSecao('Avisos de sites');
    final store = _store;
    if (store == null || !temCelita(pc.versaoExt)) {
      return [titulo, _texto('Só nos computadores com Celita OS.')];
    }
    return [
      titulo,
      FutureBuilder<List<AvisoDoHistorico>>(
        future: _avisos,
        builder: (context, snap) {
          if (snap.hasError) {
            return _texto('Não deu para carregar o histórico. Puxe para tentar de novo.');
          }
          final avisos = snap.data;
          if (avisos == null) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (avisos.isEmpty) return _texto('Nenhum aviso nos últimos 15 dias.');
          return _cartao([for (final a in avisos) _linhaDoAviso(store, a, nome)]);
        },
      ),
    ];
  }

  Widget _linhaDoAviso(ArchiveStore store, AvisoDoHistorico aviso, String nome) {
    final e = aviso.evento;
    final data = '${aviso.dia.substring(8, 10)}/${aviso.dia.substring(5, 7)}';
    return ListTile(
      leading: Icon(Icons.warning_amber_rounded, color: cores(context).atencao),
      title: Text(
        e.title.isEmpty ? dominioDe(e.url) : e.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          '$data às ${horaMinuto(e.ts)}',
          if (aviso.sessao.aluno case final aluno?) aluno.nome,
          dominioDe(e.url),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: PopupMenuButton<String>(
        tooltip: 'Opções do aviso',
        onSelected: (_) => verQuemEstavaNoPc(context, store, aviso.dia, aviso.sessao, e, nome),
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: 'quem',
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.person_search_outlined),
              title: Text('Ver quem estava usando'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Título da página de um PC: o aluno em cima e a unidade embaixo; sem aluno,
/// só a unidade.
class TituloDoPc extends StatelessWidget {
  const TituloDoPc({super.key, required this.nome, this.aluno, this.prefixo = ''});

  final String nome;
  final String? aluno;
  final String prefixo;

  @override
  Widget build(BuildContext context) {
    final aluno = this.aluno;
    if (aluno == null) return Text('$prefixo$nome', maxLines: 1, overflow: TextOverflow.ellipsis);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$prefixo$aluno', maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(
          nome,
          style: Theme.of(context).textTheme.bodySmall,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}
