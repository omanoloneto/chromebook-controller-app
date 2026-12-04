import 'package:flutter/material.dart';

import '../../cloud/session_registry.dart';
import '../../pairing/pairing_controller.dart';
import '../../util/natural_sort.dart';
import '../acoes_do_pc.dart';
import '../componentes.dart';
import 'simple_pc_page.dart';

({List<T> ativos, List<T> inativos}) separarPorEstado<T>(
  Iterable<T> pcs, {
  required bool Function(T) online,
  required String Function(T) nome,
}) {
  List<T> ordenar(Iterable<T> xs) => [...xs]..sort((a, b) => compararNatural(nome(a), nome(b)));
  return (ativos: ordenar(pcs.where(online)), inativos: ordenar(pcs.where((p) => !online(p))));
}

class SimplePcsPage extends StatelessWidget {
  const SimplePcsPage({super.key, required this.pairing});

  final PairingController pairing;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Computadores')),
        body: ListenableBuilder(listenable: pairing, builder: (context, _) => _body()),
      );

  Widget _body() {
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
      padding: const EdgeInsets.only(bottom: 24),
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
    final aluno = pairing.ehPcProfessor(pc.deviceId) ? null : pairing.quemEstaNoPc(pc.deviceId);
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
        [if (aluno != null) nome, on ? 'Ligado' : 'Desligado'].join(' · '),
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
