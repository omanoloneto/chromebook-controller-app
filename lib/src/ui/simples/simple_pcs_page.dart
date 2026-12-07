import 'package:flutter/material.dart';

import '../../cloud/session_registry.dart';
import '../../commands/command.dart';
import '../../pairing/pairing_controller.dart';
import '../../util/natural_sort.dart';
import '../acoes_do_pc.dart';
import '../componentes.dart';
import '../device_page.dart';
import '../energia_controles.dart';
import 'simple_pc_page.dart';

({List<T> ativos, List<T> inativos}) separarPorEstado<T>(
  Iterable<T> pcs, {
  required bool Function(T) online,
  required String Function(T) nome,
}) {
  List<T> ordenar(Iterable<T> xs) => [...xs]..sort((a, b) => compararNatural(nome(a), nome(b)));
  return (ativos: ordenar(pcs.where(online)), inativos: ordenar(pcs.where((p) => !online(p))));
}

/// Quem está no PC: o da chamada, ou o que entrou no portal (vínculo
/// automático). O PC do professor nunca tem aluno.
String? alunoNoPc(PairingController p, String deviceId) =>
    p.ehPcProfessor(deviceId) ? null : p.quemEstaNoPc(deviceId);

/// O que o PC ligado está fazendo: sem conta aberta, o site na tela ou nenhum.
String atividadeDoPc(PcSession pc) {
  if (pc.usuario == null) return 'Nenhum usuário logado';
  final aba = pc.tabs.where((a) => a.active).firstOrNull;
  return aba == null ? 'Nenhum site na tela' : dominioDe(aba.url);
}

class SimplePcsPage extends StatelessWidget {
  const SimplePcsPage({super.key, required this.pairing});

  final PairingController pairing;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Computadores'),
          actions: [_MenuDeTodos(pairing: pairing)],
        ),
        body: ListenableBuilder(
          listenable: pairing,
          builder: (context, _) => SafeArea(top: false, bottom: false, child: _body(context)),
        ),
      );

  Widget _body(BuildContext context) {
    if (pairing.iniciando) return const Center(child: CircularProgressIndicator());
    final erro = pairing.erroDeConexao;
    if (erro != null) {
      return EstadoVazio(icone: Icons.cloud_off_outlined, titulo: 'Sem conexão', texto: erro);
    }
    final pcs = pairing.pcs;
    if (pcs.isEmpty) {
      return const EstadoVazio(
        icone: Icons.computer_outlined,
        titulo: 'Nenhum computador conectado',
      );
    }
    final grupos = separarPorEstado(pcs, online: pairing.isOnline, nome: pairing.nomeDe);
    return ListView(
      padding: recuoDaLista(context),
      children: [..._secao('Ativos', grupos.ativos), ..._secao('Inativos', grupos.inativos)],
    );
  }

  List<Widget> _secao(String titulo, List<PcSession> pcs) => [
        TituloDeSecao('$titulo · ${pcs.length}'),
        if (pcs.isNotEmpty)
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (final (i, pc) in pcs.indexed) ...[
                  if (i > 0) const Divider(indent: 74),
                  _PcTile(pairing: pairing, pc: pc),
                ],
              ],
            ),
          ),
      ];
}

class _PcTile extends StatelessWidget {
  const _PcTile({required this.pairing, required this.pc});

  final PairingController pairing;
  final PcSession pc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final on = pairing.isOnline(pc);
    final nome = pairing.nomeDe(pc);
    final aluno = alunoNoPc(pairing, pc.deviceId);
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      leading: SeloDaUnidade(
        numero: pairing.numeroDe(pc.deviceId),
        estado: estadoDoPc(pairing, pc),
      ),
      title: Text(
        aluno ?? nome,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: on ? null : t.colorScheme.onSurfaceVariant),
      ),
      subtitle: Text(
        [if (aluno != null) nome, on ? atividadeDoPc(pc) : 'Desligado'].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => SimplePcPage(pairing: pairing, deviceId: pc.deviceId),
        ),
      ),
    );
  }
}

enum _AcaoEmTodos { abrir, fecharAbas, desligar }

class _MenuDeTodos extends StatelessWidget {
  const _MenuDeTodos({required this.pairing});

  final PairingController pairing;

  Future<void> _fecharAbas(BuildContext context) async {
    final n = pairing.pcsAlvoCount;
    final messenger = ScaffoldMessenger.of(context);
    if (n == 0) {
      messenger.showSnackBar(const SnackBar(content: Text('Nenhum computador conectado ainda.')));
      return;
    }
    final ok = await confirmar(
      context,
      titulo: 'Fechar todas as abas',
      mensagem: n == 1
          ? 'Fechar todas as abas de 1 computador? Fica uma aba vazia.'
          : 'Fechar todas as abas dos $n computadores? Fica uma aba vazia em cada um.',
      acao: 'Fechar tudo',
    );
    if (!ok) return;
    pairing.fecharTodasAsAbasEmTodos();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Fechando todas as abas…')));
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<_AcaoEmTodos>(
        tooltip: 'Todos os computadores',
        onSelected: (acao) => switch (acao) {
          _AcaoEmTodos.abrir => mostrarSheetAbrirSite(context, pairing),
          _AcaoEmTodos.fecharAbas => _fecharAbas(context),
          _AcaoEmTodos.desligar => confirmarEnergiaNaTurma(context, pairing, AcaoEnergia.desligar),
        },
        itemBuilder: (_) => const [
          PopupMenuItem(
            value: _AcaoEmTodos.abrir,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.open_in_browser),
              title: Text('Abrir link em todos'),
            ),
          ),
          PopupMenuItem(
            value: _AcaoEmTodos.fecharAbas,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.tab_unselected),
              title: Text('Fechar as abas de todos'),
            ),
          ),
          PopupMenuItem(
            value: _AcaoEmTodos.desligar,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.power_settings_new),
              title: Text('Desligar todos'),
            ),
          ),
        ],
      );
}
