# Controle de Aula — App (controle no celular)

App **Flutter** (Android) do professor: pareia Chromebooks por **QR** e os
controla via **Firebase Realtime Database**, com **criptografia ponta-a-ponta**
— funciona mesmo com os aparelhos em **redes Wi-Fi diferentes**. Faz parte do
projeto **Controle de Aula**:

| Componente | Repositório | Papel |
|------------|-------------|-------|
| **App de controle** (este repo) | `chromebook-controller-app` | Celular do professor |
| **Extensão** | [`chromebook-controller-extension`](https://github.com/omanoloneto/chromebook-controller-extension) | Cliente no Chromebook |

> ⚠️ **Status:** em desenvolvimento. Protocolo v4 (Firebase) implementado nos
> dois lados; conexão real entre 2 aparelhos ainda não testada em campo.

## Como funciona (pareamento por QR)

- Cada Chromebook (extensão) exibe um **QR**; o professor **escaneia com o
  app** (1x por PC). O vínculo é **exclusivo** (TOFU imposto nas Security
  Rules) e o token do QR é de **uso único**.
- Depois disso o PC **conecta sozinho de qualquer rede** — o transporte é o
  RTDB (projeto `controle-de-aula-f53bd`), sem servidor local e sem varredura
  de LAN.
- O professor digita uma URL → **"Abrir na turma toda"** ou em um PC específico.
- Cada PC **informa a aba ativa, as abas abertas e o histórico de navegação**
  (somente URLs/títulos — **sem captura de tela**; dados só na memória do
  celular).
- O professor pode **renomear cada PC** com o nome do aluno (fica no celular).
- Tudo **criptografado ponta-a-ponta** (X25519 → AES-256-GCM): o Firebase só
  carrega envelopes cifrados.

```
APP (professor)                RTDB               CHROMEBOOKS (extensão)
escaneia QR ─► grava bind ───►  ◄───────────────  exibem QR {id, pub, token}
cmd/state (cifrado) ─────────►  ◄── stream SSE ── executam, ack
◄──────── report (cifrado) ──   ◄───────────────  abas + histórico
```

Detalhes: [`docs/arquitetura.md`](docs/arquitetura.md) e
[`docs/protocolo.md`](docs/protocolo.md).

## Estrutura

```
lib/src/
├── cloud/     # firebase_transport.dart, session_registry.dart,
│              # replay_guard.dart (anti-replay), qr_payload.dart
├── secure/    # crypto.dart (AES-GCM), keypair.dart (X25519+HKDF), key_store.dart
├── pairing/   # pairing_controller.dart (orquestra), name/rules/favorites stores
├── commands/  # command.dart (open_url, close_tabs, ...), domain_rules.dart
├── service/   # foreground_service.dart (conexão viva com a tela apagada)
└── ui/        # theme.dart (claro/escuro), app_shell (4 abas), aula_page,
               # students_page, sites_page (favoritos+regras), settings_page,
               # device_page, scan_page (QR)
firebase/      # database.rules.json (Security Rules, canônico) + emuladores
test/          # crypto/keypair/replay/tab_report/rules (paridade com o JS)
```

## Tecnologias

- **Flutter / Dart**, FlutterFire (`firebase_core`, `firebase_auth` anônima,
  `firebase_database`)
- [`cryptography`](https://pub.dev/packages/cryptography) — AES-256-GCM + X25519/HKDF
- [`mobile_scanner`](https://pub.dev/packages/mobile_scanner) — leitura do QR
- [`flutter_foreground_task`](https://pub.dev/packages/flutter_foreground_task)

## Rodando

`flutter pub get` e `flutter run`. Setup do Firebase (console + rules) e uso em
[`docs/instalacao.md`](docs/instalacao.md).

**Versão simples** (só a lista de computadores ativos/inativos e Ajustes com
tema e versão): `flutter run -t lib/main_simples.dart` ou
`flutter build apk -t lib/main_simples.dart`. Usa o mesmo pacote Android, então
substitui o app completo no aparelho.

## Roteiro

- [x] Transporte Firebase RTDB (protocolo v4) + Auth anônima
- [x] Pareamento por **QR** (token one-time; TOFU nas Security Rules)
- [x] Lista de PCs + **abrir na turma toda** / individual
- [x] **Monitorar abas** (aba ativa, abas abertas, histórico — sem captura de tela)
- [x] **Renomear PCs** / **esquecer PC**
- [x] **Fechar abas/sites** (na turma toda, num PC ou uma aba específica)
- [x] **Regras de sites**: bloquear (vale nos Chromebooks) ou alertar (cartão vermelho)
- [x] **Favoritos** ilimitados (no "Abrir site", reordenáveis)
- [x] ***Foreground service*** (conexão viva com a tela apagada)
- [x] **Papel de parede** da escola (galeria → todos os PCs, telão incluído; ChromeOS e Celita OS)
- [x] **Turmas e alunos** (cadastro local) + vínculo aluno↔PC por aula
- [x] **Chamada** ao iniciar a aula: marcar presente já pergunta a unidade
      (número digitado ou atalho das ligadas e livres); troca, falta e aluno novo
- [x] **Fechar todas as abas** (turma toda ou um PC)
- [x] **Encerrar aula**: fecha o navegador de todos os PCs e limpa os vínculos
- [x] **Liberar sites para 1 PC** durante a aula (ações do computador)
- [x] **Tela cheia para fotos, telas e vídeos**: zoom nas fotos, player com
      tela cheia ao deitar o celular, salvar na galeria e excluir da nuvem e do PC
- [x] **Notificações com som**: site de alerta acessado ou bloqueado tentado
- [x] **Fotos de início de sessão** de todos os PCs da escola (ou de um),
      por dia: salvar na galeria ou abrir o histórico só daquela entrada na
      conta (índice marcado com `l`, Celita OS ≥ 1.30)
- [x] **Sair da conta, reiniciar ou desligar** um PC (ações do computador)
      ou os PCs da aula (botão Desligar nas ações da aula), na hora, nos PCs
      com Celita OS ≥ 1.30
- [x] **Push dos recados dos alunos** (chat, pedido de liberação, mão
      levantada) com o app fechado: Cloud Function `avisarRecado`
      (`firebase/functions`) + FCM, envelope cifrado ponta a ponta; na
      escola, PC fora de aula avisa o fundador
- [x] **Notificação fixa com os PCs ligados**, também com o app fechado e
      depois de reiniciar o celular (o serviço conta e renova a reserva da
      aula aberta)
- [x] **PC do professor**: fora dos broadcasts/bloqueios; recebe links do
      histórico dos alunos e os avisos (notificação no Chromebook)
- [x] **Ficha do aluno**: aulas que participou (data) + acessos por aula —
      persistido no Firebase SEMPRE cifrado (só o celular do professor decifra)
- [x] **Cadastrar aluno na vinculação** (botão no menu de vínculo do PC)
- [x] **Em aula = só vinculados**: comandos de turma (abrir/fechar/encerrar) só
      atingem PCs vinculados a aluno; fora de aula, todos
- [x] **Layout estilo Instagram** (flat, hairlines, navbar icon-only) + dark AMOLED
- [x] **Visão da turma no telão**: página na extensão do PC do professor com a
      lista de PCs e a aba ativa de cada um (snapshot agregado pelo app,
      re-cifrado só para o telão; ext ≥ 0.4.3)
- [x] **Número da unidade automático**: cada PC pareado ganha o **menor número
      livre** (1..22 e 98 ocupados → próximo é 23); vai no bind; a extensão
      exibe grande no popup; re-parear mantém o número
- [x] **Editar número da unidade** (menu do PC): número ocupado = os dois PCs
      trocam; viaja por `state/unit` (funciona mesmo com o PC offline na hora)
- [x] **Login Google + backup por PIN**: trocar de celular levando tudo
      (chave cifrada pelo PIN; stores sincronizados)
- [x] **Workspace da escola**: professores logam com Google e compartilham
      PCs, turmas, regras e histórico; aulas simultâneas com trava "1 PC em
      1 aula por vez"; telão por professor (desmarca ao encerrar)
- [x] **Mensagem individual**: menu do PC → "Enviar mensagem" → popup na tela
      do aluno (ext ≥ 0.4.8; antiga vira notificação)
- [x] **UX leigo**: navbar com nomes, linguagem simples (Conectar/Escolher
      aluno/Telão da sala/Escola), vazios com instrução
- [ ] Teste de campo (professor + turma real)
- [ ] Comandos futuros: bloquear tela, mensagem

## Licença

[MIT](LICENSE) © 2026 Mano Afonso (@omanoloneto)
