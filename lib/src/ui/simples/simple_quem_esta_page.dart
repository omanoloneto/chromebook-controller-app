import 'package:flutter/material.dart';

import '../../cloud/session_registry.dart';
import '../../pairing/pairing_controller.dart';
import '../../util/natural_sort.dart';
import '../acoes_do_pc.dart';
import '../componentes.dart';
import '../device_page.dart';
import 'simple_pc_page.dart';
import 'simple_pcs_page.dart';

typedef UsoAgora = ({PcSession pc, String unidade, String? aluno, String? site});

/// Os computadores ligados agora, com quem está em cada um e o site na tela.
/// Os identificados vêm primeiro, por nome; os outros, pela unidade.
({List<UsoAgora> comNome, List<UsoAgora> semNome}) quemEstaUsando(PairingController p) {
  final usos = [
    for (final pc in p.pcs)
      if (p.isOnline(pc) && !p.ehPcProfessor(pc.deviceId))
        (
          pc: pc,
          unidade: p.nomeDe(pc),
          aluno: alunoNoPc(p, pc.deviceId),
          site: pc.tabs.where((a) => a.active).map((a) => dominioDe(a.url)).firstOrNull,
        ),
  ];
  return (
    comNome: usos.where((u) => u.aluno != null).toList()
      ..sort((a, b) => compararNatural(a.aluno!, b.aluno!)),
    semNome: usos.where((u) => u.aluno == null).toList()
      ..sort((a, b) => compararNatural(a.unidade, b.unidade)),
  );
}

class SimpleQuemEstaPage extends StatelessWidget {
  const SimpleQuemEstaPage({super.key, required this.pairing});

  final PairingController pairing;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Quem está usando agora')),
        body: ListenableBuilder(
          listenable: pairing,
          builder: (context, _) => SafeArea(top: false, bottom: false, child: _body(context)),
        ),
      );

  Widget _body(BuildContext context) {
    final usos = quemEstaUsando(pairing);
    if (usos.comNome.isEmpty && usos.semNome.isEmpty) {
      return const EstadoVazio(icone: Icons.computer_outlined, titulo: 'Nenhum computador ligado');
    }
    return ListView(
      padding: recuoDaLista(context),
      children: [
        TituloDeSecao('Com nome · ${usos.comNome.length}'),
        if (usos.comNome.isEmpty)
          Cartao(
            child: Text(
              'O nome aparece quando o aluno entra na conta dele no portal ou é marcado na chamada.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          _cartao(context, usos.comNome),
        if (usos.semNome.isNotEmpty) ...[
          TituloDeSecao('Sem nome · ${usos.semNome.length}'),
          _cartao(context, usos.semNome),
        ],
      ],
    );
  }

  Widget _cartao(BuildContext context, List<UsoAgora> usos) => Card(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            for (final (i, uso) in usos.indexed) ...[
              if (i > 0) const Divider(indent: 74),
              _linha(context, uso),
            ],
          ],
        ),
      );

  Widget _linha(BuildContext context, UsoAgora uso) => ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        leading: SeloDaUnidade(
          numero: pairing.numeroDe(uso.pc.deviceId),
          estado: estadoDoPc(pairing, uso.pc),
        ),
        title: Text(uso.aluno ?? uso.unidade, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          [if (uso.aluno != null) uso.unidade, uso.site ?? 'Nenhum site na tela'].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => SimplePcPage(pairing: pairing, deviceId: uso.pc.deviceId),
          ),
        ),
      );
}
