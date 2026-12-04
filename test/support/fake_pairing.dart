// PairingController de mentira para os testes de tela (D2): os PCs ficam num
// mapa em memória, a hora do servidor é fixa e as ações só anotam a chamada.
// Nada aqui fala com o Firebase.

import 'dart:typed_data';

import 'package:controle_de_aula/src/cloud/archive_store.dart';
import 'package:controle_de_aula/src/cloud/conversa.dart';
import 'package:controle_de_aula/src/cloud/entrega.dart';
import 'package:controle_de_aula/src/cloud/session_registry.dart';
import 'package:controle_de_aula/src/commands/command.dart';
import 'package:controle_de_aula/src/pairing/pairing_controller.dart';
import 'package:controle_de_aula/src/pairing/students_store.dart';
import 'package:controle_de_aula/src/secure/crypto.dart';
import 'package:controle_de_aula/src/util/versao.dart';

/// Hora fixa do "servidor" nos testes: 2/10/2026 10:42 (hora local).
final int kAgoraTeste = DateTime(2026, 10, 2, 10, 42).millisecondsSinceEpoch;

class FakePairing extends PairingController {
  FakePairing() : super(deviceName: 'Professora');

  final Map<String, PcSession> mapa = {};
  final Map<String, String> nomes = {};
  final Set<String> desligados = {};
  final Map<String, String> outrosProfessores = {};
  final Set<String> semProfessor = {};
  final Set<String> travados = {};
  final Set<String> emProva = {};
  List<String> turma = [];
  String? semTurma;
  int agora = kAgoraTeste;
  List<String> padroes = [];
  List<String> silenciados = [];
  bool provaLigadaFake = false;
  bool travaLigadaFake = false;
  bool aulaAtivaFake = true;

  // Entregas (faixa).
  Entrega? entregaFake;
  String? entregaUmPcFake;
  Entrega? entregaTravaFake;
  Entrega? entregaProvaFake;

  // Grade.
  int? abertaEm;
  String? erroGradeFake;
  int abrirGradeChamadas = 0;
  int fecharGradeChamadas = 0;

  // O que as ações receberam.
  final List<(String, String)> chatsEnviados = [];
  String? erroDoChat;
  final List<(PedidoLiberacao, String?)> recusados = [];
  final List<(PedidoLiberacao, List<String>?)> liberados = [];
  final List<String> maosBaixadas = [];
  final List<String> conversasAbertas = [];

  /// Põe um PC no mapa (e na turma, se [naTurma]).
  PcSession pc(
    String id, {
    String? nome,
    String ext = '0.7.0',
    bool online = true,
    bool naTurma = true,
  }) {
    final s = PcSession(
      deviceId: id,
      label: id,
      crypto: SessionCrypto(List.filled(32, 0)),
    )..versaoExt = ext;
    mapa[id] = s;
    if (nome != null) nomes[id] = nome;
    if (!online) desligados.add(id);
    if (naTurma) turma.add(id);
    return s;
  }

  void avisar() => notifyListeners();

  /// Arquivo de 15 dias de mentira por PC (galeria e histórico).
  final Map<String, ArchiveStore> arquivos = {};
  @override
  ArchiveStore? arquivoDe(String deviceId) => arquivos[deviceId];

  @override
  List<PcSession> get pcs => mapa.values.toList();
  @override
  PcSession? pcPorId(String deviceId) => mapa[deviceId];
  @override
  bool isOnline(PcSession s) => !desligados.contains(s.deviceId);
  @override
  bool carregandoPc(String deviceId) => false;
  @override
  int agoraServidorMs() => agora;
  @override
  String nomeDe(PcSession s) => nomes[s.deviceId] ?? s.label;
  @override
  String nomeDoPc(String deviceId) => alunoDe(deviceId) ?? nomes[deviceId] ?? deviceId;
  @override
  String? alunoDe(String deviceId) => vinculos[deviceId];
  @override
  List<String> get pcsDaTurma => turma;
  @override
  String? get motivoSemTurma => semTurma;
  @override
  String? professorQueTravou(String deviceId) => outrosProfessores[deviceId];
  @override
  bool telaTravada(String deviceId) => travados.contains(deviceId);
  @override
  bool travadaSemProfessor(String deviceId) =>
      travados.contains(deviceId) && semProfessor.contains(deviceId);
  @override
  bool provaNoPc(String deviceId) => emProva.contains(deviceId);
  @override
  bool get provaLigada => provaLigadaFake;
  @override
  bool get travaLigada => travaLigadaFake;
  @override
  bool get aulaAtiva => aulaAtivaFake;
  @override
  DateTime? get travaDesde => null;

  // ---- Recados -----------------------------------------------------------
  @override
  List<PedidoLiberacao> get pedidosPendentes => [
        for (final s in mapa.values) ...s.pedidos,
      ]..sort((a, b) => a.ts.compareTo(b.ts));
  @override
  List<PcSession> get maosLevantadas =>
      mapa.values.where((s) => maoLevantada(s.deviceId)).toList();
  @override
  bool maoLevantada(String deviceId) {
    final em = mapa[deviceId]?.maoEm;
    return em != null &&
        agora - em < const Duration(minutes: 10).inMilliseconds;
  }

  @override
  List<PcSession> get conversas =>
      mapa.values.where((s) => s.chat.isNotEmpty).toList()
        ..sort((a, b) => b.chat.last.ts.compareTo(a.chat.last.ts));
  @override
  List<String> get pcsSilenciados => silenciados;
  @override
  List<String> padroesParaLiberar(PedidoLiberacao pedido) => padroes;

  @override
  Future<String?> liberarPedido(
    PedidoLiberacao pedido, {
    List<String>? padroes,
  }) async {
    liberados.add((pedido, padroes));
    mapa[pedido.deviceId]?.pedidos.remove(pedido);
    notifyListeners();
    return null;
  }

  @override
  Future<String?> recusarPedido(
    PedidoLiberacao pedido, {
    String? motivo,
  }) async {
    recusados.add((pedido, motivo));
    mapa[pedido.deviceId]?.pedidos.remove(pedido);
    notifyListeners();
    return null;
  }

  @override
  Future<void> baixarMao(String deviceId) async {
    maosBaixadas.add(deviceId);
    mapa[deviceId]?.maoEm = null;
    notifyListeners();
  }

  // ---- Conversa ----------------------------------------------------------
  @override
  Future<void> abrirConversa(String deviceId) async {
    conversasAbertas.add(deviceId);
    mapa[deviceId]?.naoLidas = 0;
  }

  @override
  Future<String?> enviarChat(String deviceId, String texto) async {
    chatsEnviados.add((deviceId, texto));
    if (erroDoChat != null) return erroDoChat;
    mapa[deviceId]?.chat.add(
          ChatItem(
            id: 'm${chatsEnviados.length}',
            autor: AutorChat.professor,
            texto: texto.trim(),
            ts: agora,
            estado: EstadoBalao.enviando,
          ),
        );
    notifyListeners();
    return null;
  }

  // ---- Trava e prova -----------------------------------------------------
  final List<({String texto, bool mute, Set<String>? apenas})> travas = [];
  int destravarTurmaChamadas = 0;
  final List<String> destravados = [];
  List<String> sites = [];
  int ligarProvaChamadas = 0;
  int desligarProvaChamadas = 0;

  @override
  Future<String?> travarTurma({
    required String texto,
    bool mute = true,
    Iterable<String>? apenas,
  }) async {
    travas.add((texto: texto, mute: mute, apenas: apenas?.toSet()));
    return null;
  }

  @override
  Future<String?> destravarTurma() async {
    destravarTurmaChamadas++;
    return null;
  }

  @override
  Future<String?> destravarPc(String deviceId) async {
    destravados.add(deviceId);
    return null;
  }

  @override
  List<String> get sitesProva => sites;
  @override
  List<PcSession> get pcsSemModoProva => [
        for (final id in turma)
          if (mapa[id] case final s? when !suportaTurma(s.versaoExt)) s,
      ];

  @override
  Future<String?> ligarProva() async {
    ligarProvaChamadas++;
    provaLigadaFake = true;
    notifyListeners();
    return null;
  }

  @override
  Future<String?> desligarProva() async {
    desligarProvaChamadas++;
    provaLigadaFake = false;
    notifyListeners();
    return null;
  }

  // ---- Grade -------------------------------------------------------------
  bool gradeAbertaFake = false;
  String? gradeSoPc;

  @override
  bool get gradeAberta => gradeAbertaFake;

  // Como o controller: sem turma, recusa (e não abre).
  @override
  Future<String?> abrirGrade({String? soPc}) async {
    abrirGradeChamadas++;
    gradeSoPc = soPc;
    if (soPc == null && semTurma != null) return semTurma;
    gradeAbertaFake = true;
    abertaEm ??= agora - 60000;
    return null;
  }

  @override
  Future<void> fecharGrade() async {
    fecharGradeChamadas++;
    gradeAbertaFake = false;
  }

  // ---- Energia: só a gravação é de mentira (bloqueios e alvo são os reais) --
  final List<({List<String> alvos, AcaoEnergia acao, bool umPc})> energias = [];
  String? erroDaEnergia;

  @override
  Future<String?> enviarEnergia(
    List<String> alvos,
    AcaoEnergia acao, {
    bool umPc = false,
  }) async {
    if (erroDaEnergia != null) return erroDaEnergia;
    energias.add((alvos: alvos, acao: acao, umPc: umPc));
    return null;
  }

  final List<String> fotosDeTela = [];
  final List<String> capturasApagadas = [];

  @override
  Future<String?> apagarCaptura(String deviceId) async {
    capturasApagadas.add(deviceId);
    return null;
  }

  @override
  Future<Uint8List?> tirarFotoTela(String deviceId) async {
    fotosDeTela.add(deviceId);
    return null; // a tela inteira não veio
  }

  @override
  int? get gradeAbertaEm => abertaEm;
  @override
  String? get erroGrade => erroGradeFake;
  @override
  Miniatura? miniaturaDe(String deviceId) => mapa[deviceId]?.thumb;

  // ---- Entregas ----------------------------------------------------------
  @override
  Entrega? get entrega => entregaFake;
  @override
  String? get entregaUmPc => entregaUmPcFake;
  @override
  String? get textoDaEntrega {
    final e = entregaFake;
    if (e == null) return null;
    final um = entregaUmPcFake;
    return um == null ? textoEntrega(e) : textoEntregaUmPc(e, nomeDoPc(um));
  }

  @override
  Entrega? get entregaTrava => entregaTravaFake;
  @override
  String? get textoDaTrava =>
      entregaTravaFake == null ? null : textoTrava(entregaTravaFake!);
  @override
  Entrega? get entregaProva => entregaProvaFake;
  @override
  String? get textoDaProva =>
      entregaProvaFake == null ? null : textoProva(entregaProvaFake!);
  @override
  String textoDaEntregaNoPc(Entrega e, EntregaPc p) =>
      '${nomeDoPc(p.deviceId)} — ${textoDoPc(e, p)}';

  // ---- Aula e chamada ----------------------------------------------------
  List<Turma> turmasFake = [];
  String turmaFake = '';
  List<String> alunosFake = [];
  final Map<String, int> numeros = {}; // deviceId -> unidade
  final Map<String, String> vinculos = {}; // deviceId -> aluno
  String? telaoFake;
  final List<String> aulasIniciadas = [];
  final List<(String, int)> presencas = [];
  final Set<String> presentesFake = {}; // presentes sem PC
  final List<(String, int)> diagnosticos = []; // (deviceId, horas)
  final List<(String, String)> presencasEmPc = []; // (aluno, deviceId)
  final List<String> tirados = [];
  final List<String> faltas = [];
  final List<String> cadastrados = [];

  @override
  List<Turma> get turmas => turmasFake;
  @override
  String get turmaDaAula => turmaFake;
  DateTime? inicioFake;
  @override
  DateTime? get inicioDaAula => aulaAtivaFake ? inicioFake : null;
  @override
  List<String> get alunosDaAula => alunosFake;
  @override
  int get totalVinculados => vinculos.length;
  @override
  int get totalPresentes => alunosFake.where(alunoPresente).length;
  @override
  bool alunoPresente(String aluno) =>
      presentesFake.contains(aluno) || vinculos.containsValue(aluno);
  @override
  int get totalAlunosDaTurma => alunosFake.length;
  @override
  int? numeroDe(String deviceId) => numeros[deviceId];
  @override
  bool ehPcProfessor(String deviceId) => deviceId == telaoFake;
  @override
  String? pcDoAluno(String aluno) =>
      vinculos.entries.where((e) => e.value == aluno).firstOrNull?.key;
  @override
  String? pcDaUnidade(int numero) => numeros.entries
      .where((e) => e.value == numero && mapa.containsKey(e.key))
      .firstOrNull
      ?.key;

  @override
  Future<void> iniciarAula(String turma) async {
    aulasIniciadas.add(turma);
    aulaAtivaFake = true;
    turmaFake = turma;
    alunosFake = [
      for (final t in turmasFake)
        if (t.nome == turma) ...t.alunos,
    ];
    notifyListeners();
  }

  // Como o controller: o aluno sai do PC antigo e quem estava no novo fica sem.
  @override
  Future<String?> marcarPresente(String aluno, int numero) async {
    presencas.add((aluno, numero));
    final id = pcDaUnidade(numero);
    if (id == null) return 'Nenhum PC é a unidade $numero.';
    vinculos.removeWhere((_, a) => a == aluno);
    vinculos[id] = aluno;
    notifyListeners();
    return null;
  }

  final List<String> atualizados = [];

  @override
  Future<String?> atualizarPc(String deviceId) async {
    atualizados.add(deviceId);
    return null;
  }

  @override
  Future<String?> diagnosticoPc(String deviceId, int horas) async {
    diagnosticos.add((deviceId, horas));
    return null;
  }

  @override
  Future<String?> marcarPresenteNoPc(String aluno, String deviceId) async {
    presencasEmPc.add((aluno, deviceId));
    vinculos.removeWhere((_, a) => a == aluno);
    vinculos[deviceId] = aluno;
    notifyListeners();
    return null;
  }

  @override
  Future<String?> marcarPresenteSemPc(String aluno) async {
    presentesFake.add(aluno);
    notifyListeners();
    return null;
  }

  @override
  Future<void> tirarDoPc(String aluno) async {
    tirados.add(aluno);
    vinculos.removeWhere((_, a) => a == aluno);
    presentesFake.add(aluno);
    notifyListeners();
  }

  @override
  Future<void> marcarFalta(String aluno) async {
    faltas.add(aluno);
    presentesFake.remove(aluno);
    vinculos.removeWhere((_, a) => a == aluno);
    notifyListeners();
  }

  @override
  Future<String?> cadastrarAlunoNaAula(String nome) async {
    cadastrados.add(nome.trim());
    alunosFake = [...alunosFake, nome.trim()];
    notifyListeners();
    return null;
  }
}

/// Uma mensagem da conversa (hora = [kAgoraTeste] + [min] minutos).
ChatItem msg(
  String id,
  AutorChat autor,
  String texto, {
  int min = 0,
  EstadoBalao? estado,
  bool paraTurma = false,
}) =>
    ChatItem(
      id: id,
      autor: autor,
      texto: texto,
      ts: kAgoraTeste + min * 60000,
      estado: estado,
      paraTurma: paraTurma,
    );
