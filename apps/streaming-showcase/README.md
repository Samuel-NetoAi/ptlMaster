# Stream Lab aplicativo Flutter de streaming

**Recorte executável de um aplicativo profissional, disponibilizado para avaliação de portfólio com autorização informada pelo responsável pela publicação.**

Esta edição adapta componentes do aplicativo real a um ambiente independente. É possível explorar um catálogo fictício, abrir detalhes e episódios, salvar favoritos e reproduzir um vídeo local com os controles de reprodução extraídos do projeto.

![Tela inicial da edição pública](docs/home.png)

[Interface mobile](docs/mobile.png) · [Player em execução](docs/player.png)

## Executar

Ambiente validado: Flutter **3.47.0** e Dart **3.13.0**. Não exige servidor, conta, token ou arquivo de ambiente.

```bash
git clone https://github.com/Samuel-NetoAi/ptlMaster.git
cd ptlMaster/apps/streaming-showcase
flutter pub get
flutter run -d chrome
```

Para servir o build web de release com suporte à busca de posição no vídeo:

```bash
flutter build web --release --no-web-resources-cdn
python3 tool/serve_web.py
# Abra http://127.0.0.1:8010
```

No Android, abra um emulador ou conecte um aparelho com depuração USB e execute `flutter run`. A validação desta entrega cobre web e testes de widgets; homologação Android física permanece pendente.

## Código do aplicativo real

Os seguintes módulos foram extraídos do aplicativo de origem. A estrutura de diretórios foi preservada para facilitar a leitura:

| Módulo | Uso nesta edição |
| --- | --- |
| `lib/app/widgets/channel_content_shelf.dart` | Prateleiras horizontais, cards de pôster e cards de continuar assistindo |
| `lib/features/home/presentation/widgets/motion_bottom_bar.dart` | Barra de navegação animada entre as quatro áreas |
| `lib/features/player/presentation/widgets/cinema_controls.dart` | Controles de play, pausa, avanço/recuo, velocidade e tela cheia |
| `lib/features/home/presentation/widgets/animated_progress_bar.dart` | Indicador de progresso dos episódios |
| `lib/features/home/data/models/content_card.dart` | Modelo do catálogo, com tratamento de imagens adaptado |
| `lib/features/home/data/models/home_catalog_classification.dart` | Classificação por metadados, tipos e gêneros |
| `lib/features/home/data/models/home_discovery_policy.dart` | Política de seleção de destaques |
| `lib/features/home/domain/search_catalog_source.dart` | Contrato da fonte de busca |
| `lib/features/player/data/models/playback_models.dart` | Contratos de reprodução e recuo de dez segundos ao retomar |
| `lib/app/services/serial_queue.dart` | Fila ordenada para operações assíncronas |
| `lib/app/theme` | Cores estruturais e constantes de layout extraídas |

[Origem e adaptações](docs/provenance.md) descreve o recorte. O [manifesto de arquivos](docs/source-manifest.json) registra hashes de origem e da edição pública para tornar as adaptações rastreáveis. O histórico privado não integra este repositório.

A montagem das telas em `lib/demo`, o armazenamento da biblioteca e a fonte de catálogo local são adaptações específicas para tornar esse conjunto executável sem as integrações comerciais. Não representam o aplicativo completo nem o backend de produção.

## O que pode ser avaliado

- Catálogo com seis títulos fictícios, classificação por filmes, séries e documentários e busca sem distinção de acentos.
- Navegação entre início, área de demonstração de canal, explorar e perfil local.
- Detalhes, três episódios de demonstração por série e favoritos persistidos no aparelho.
- Reprodução real de um MP4 sintético de 90 segundos incluído no projeto, sem áudio.
- Play/pausa, avanço e recuo de dez segundos, velocidade e tela cheia com os controles reais do app.
- Progresso separado por título/episódio, preservado ao reabrir. A retomada recua dez segundos sem descontar da posição armazenada na leitura.
- Testes de classificação, busca, persistência, retomada e ordenação de operações.

Todos os títulos e episódios usam o mesmo vídeo sintético. “Ao vivo” identifica a área de navegação herdada; nesta edição ela apresenta explicitamente um vídeo local, sem transmissão ao vivo.

## Verificar

```bash
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build web --release --no-web-resources-cdn
```

Roteiro de avaliação: [teste manual](docs/manual-test.md). Favoritos e progresso ficam em SharedPreferences, sem criptografia, identificação de conta ou sincronização. Limpar os dados do aplicativo/navegador remove essa biblioteca. A gravação é ordenada dentro de uma instância; concorrência entre abas não é suportada.

A edição não inclui autenticação, pagamento, Cast, backend, downloads de conteúdo ou integração com canais reais. O vídeo é um asset empacotado, sem demonstrar download offline pelo usuário. A versão web precisa de hospedagem ou servidor local para abrir; cache para uso offline não foi implementado.

## Autoria e direitos

Portfólio de [Samuel Neto](https://github.com/Samuel-NetoAi). O trabalho de origem é colaborativo e utiliza apoio de ferramentas de IA; a publicação não atribui autoria exclusiva da plataforma ao autor deste portfólio.

Código apresentado para avaliação profissional. Não é concedida licença de reutilização ou redistribuição; os direitos dos componentes permanecem com seus respectivos titulares. A autorização de publicação não é uma transferência de propriedade. Consulte [NOTICE](NOTICE).
