import 'package:flutter/material.dart';

import '../app/widgets/channel_content_shelf.dart';
import '../features/home/data/models/content_card.dart';
import '../features/home/data/models/home_catalog_classification.dart';
import '../features/home/data/models/home_discovery_policy.dart';
import '../features/home/presentation/widgets/animated_progress_bar.dart';
import '../features/home/presentation/widgets/motion_bottom_bar.dart';
import 'catalog.dart';
import 'demo_library.dart';
import 'showcase_player.dart';

const highlight = Color(0xFFB9FC6B);

class ShowcaseApp extends StatelessWidget {
  const ShowcaseApp({super.key, required this.library});
  final DemoLibrary library;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Stream Lab · app showcase',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      useMaterial3: true,
      scaffoldBackgroundColor: Colors.black,
      colorScheme: ColorScheme.fromSeed(
        seedColor: highlight,
        brightness: Brightness.dark,
        primary: highlight,
        surface: const Color(0xFF101214),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: highlight,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ),
    home: ShowcaseHome(library: library),
  );
}

class ShowcaseHome extends StatefulWidget {
  const ShowcaseHome({super.key, required this.library});
  final DemoLibrary library;
  @override
  State<ShowcaseHome> createState() => _ShowcaseHomeState();
}

class _ShowcaseHomeState extends State<ShowcaseHome> {
  int tab = 0;
  final search = TextEditingController();
  String? filter;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  void detail(ContentCard card) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ShowcaseDetail(content: card, library: widget.library),
    ),
  );
  void play(ContentCard card, [int episode = 0]) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ShowcasePlayer(
        content: card,
        library: widget.library,
        episode: episode,
      ),
    ),
  );

  Widget poster(ContentCard card) => Semantics(
    button: true,
    label: 'Abrir ${card.title}',
    child: ChannelPosterCard(
      onTap: () => detail(card),
      image: Image.asset(card.thumbnailUrl, fit: BoxFit.cover),
    ),
  );
  Widget shelf(String title, List<ContentCard> cards) => cards.isEmpty
      ? const SizedBox.shrink()
      : ChannelContentShelf(
          title: title,
          height: 170,
          itemCount: cards.length,
          itemBuilder: (_, i) => poster(cards[i]),
        );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.library,
    builder: (context, _) {
      final library = widget.library;
      final shelves = HomeCatalogClassification.automatic(demoCatalog);
      final featured = HomeDiscoveryPolicy.hero(const [], demoCatalog).first;
      return Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.play_circle_outline, color: highlight),
              SizedBox(width: 10),
              Text(
                'STREAM LAB',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2,
                ),
              ),
            ],
          ),
          actions: [
            const Center(
              child: Text(
                'PORTFÓLIO',
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 1.5,
                  color: Colors.white60,
                ),
              ),
            ),
            IconButton(
              tooltip: 'Buscar',
              onPressed: () => setState(() => tab = 2),
              icon: const Icon(Icons.search),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              children: [
                if (library.error != null)
                  MaterialBanner(
                    content: Text(library.error!),
                    actions: [
                      TextButton(
                        onPressed: library.retrySave,
                        child: const Text('Tentar salvar'),
                      ),
                    ],
                  ),
                Expanded(
                  child: switch (tab) {
                    0 => ListView(
                      key: const PageStorageKey('home'),
                      padding: const EdgeInsets.only(bottom: 28),
                      children: [
                        _hero(featured),
                        const Padding(
                          padding: EdgeInsets.fromLTRB(14, 4, 14, 20),
                          child: Text(
                            'Recorte executável do app profissional • Catálogo fictício e mídia sintética',
                            style: TextStyle(
                              fontSize: 10,
                              color: Colors.white54,
                            ),
                          ),
                        ),
                        if (demoCatalog.any((c) => library.hasProgress(c.id)))
                          ChannelContentShelf(
                            title: 'Continuar assistindo',
                            height: 150,
                            itemCount: demoCatalog
                                .where((c) => library.hasProgress(c.id))
                                .length,
                            itemBuilder: (context, i) {
                              final card = demoCatalog
                                  .where((c) => library.hasProgress(c.id))
                                  .elementAt(i);
                              final episode = library.lastEpisode(card.id);
                              return ChannelContinueCard(
                                title: card.title,
                                subtitle: card.isSeriesLike
                                    ? 'Episódio ${episode + 1}'
                                    : 'Demonstração',
                                progress:
                                    library.position(card.id, episode) / 90,
                                image: Image.asset(
                                  card.thumbnailUrl,
                                  fit: BoxFit.cover,
                                ),
                                onTap: () => play(card, episode),
                              );
                            },
                          ),
                        shelf('Destaques para descobrir', demoCatalog),
                        for (final group in shelves.where(
                          (s) => s.homeRole == 'navigation',
                        ))
                          shelf(group.title, group.items),
                        shelf(
                          'Minha lista',
                          demoCatalog
                              .where((c) => library.favorites.contains(c.id))
                              .toList(),
                        ),
                      ],
                    ),
                    1 => ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Text(
                          'Canal de demonstração',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 16),
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Image.asset(
                            'assets/images/horizon.png',
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Reprodução local de teste',
                          style: TextStyle(fontSize: 22),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Esta edição não transmite canais ao vivo. O botão abre o vídeo sintético empacotado no app.',
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: () => play(demoCatalog[1]),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Reproduzir demonstração'),
                        ),
                      ],
                    ),
                    2 => _explore(),
                    _ => ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const Icon(
                          Icons.account_circle_outlined,
                          size: 64,
                          color: Colors.white70,
                        ),
                        const SizedBox(height: 16),
                        const Center(
                          child: Text(
                            'Visitante',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Center(
                          child: Text(
                            'Biblioteca local • sem login ou servidor',
                            style: TextStyle(color: Colors.white54),
                          ),
                        ),
                        const SizedBox(height: 30),
                        Text(
                          '${library.favorites.length} favoritos salvos neste aparelho',
                        ),
                        const SizedBox(height: 16),
                        if (library.favorites.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Text(
                              'Sua lista está vazia. Abra um título e toque em Minha lista.',
                            ),
                          ),
                        shelf(
                          'Minha lista',
                          demoCatalog
                              .where((c) => library.favorites.contains(c.id))
                              .toList(),
                        ),
                        const Divider(),
                        ListTile(
                          title: const Text('Sobre esta edição'),
                          subtitle: const Text(
                            'Componentes reais do aplicativo, conectados a dados fictícios. Vídeos de todos os títulos e episódios usam a mesma mídia sintética de 90 segundos.',
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () async {
                            final clear = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Limpar biblioteca local?'),
                                content: const Text(
                                  'Favoritos e progresso desta demonstração serão removidos deste aparelho.',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancelar'),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Limpar'),
                                  ),
                                ],
                              ),
                            );
                            if (clear == true) await library.clear();
                          },
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Limpar dados da demonstração'),
                        ),
                      ],
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: MotionBottomBar(
          selectedIndex: tab,
          onSelected: (value) => setState(() => tab = value),
          indicatorColor: highlight.withValues(alpha: .18),
        ),
      );
    },
  );

  Widget _hero(ContentCard card) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth > 650;
      return SizedBox(
        height: wide ? 400 : 440,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(
              card.thumbnailUrl,
              fit: BoxFit.cover,
              alignment: const Alignment(0, -.5),
            ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x22000000), Color(0x55000000), Colors.black],
                  stops: [0, .45, 1],
                ),
              ),
            ),
            Positioned(
              left: 22,
              right: 22,
              bottom: 28,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'EM DESTAQUE / CATÁLOGO DEMO',
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 2,
                      color: highlight,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    card.title,
                    style: TextStyle(
                      fontSize: wide ? 48 : 34,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '2026  •  ${card.typeLabel}  •  ${card.genres.join(' · ')}',
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    demoDescription(card),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: () => play(card),
                        icon: const Icon(Icons.play_arrow),
                        label: const Text('Assistir demonstração'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => detail(card),
                        icon: const Icon(Icons.info_outline),
                        label: const Text('Detalhes'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _explore() {
    final normalized = HomeCatalogClassification.key(search.text);
    final cards = demoCatalog
        .where(
          (card) =>
              HomeCatalogClassification.matchesType(card.type, filter) &&
              HomeCatalogClassification.key(
                '${card.title} ${card.genres.join(' ')}',
              ).contains(normalized),
        )
        .toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Explorar',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Buscar no catálogo fictício',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpar busca',
                    onPressed: () => setState(search.clear),
                    icon: const Icon(Icons.close),
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in <String?, String>{
              null: 'Todos',
              'movie': 'Filmes',
              'series': 'Séries',
              'doc': 'Documentários',
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: filter == entry.key,
                onSelected: (_) => setState(() => filter = entry.key),
              ),
          ],
        ),
        const SizedBox(height: 24),
        if (cards.isEmpty)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: Text('Nenhum título encontrado.')),
          )
        else
          Wrap(
            spacing: 14,
            runSpacing: 20,
            children: [
              for (final card in cards)
                SizedBox(
                  width: 148,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(height: 166, child: poster(card)),
                      const SizedBox(height: 8),
                      Text(card.title, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class ShowcaseDetail extends StatelessWidget {
  const ShowcaseDetail({
    super.key,
    required this.content,
    required this.library,
  });
  final ContentCard content;
  final DemoLibrary library;
  void play(BuildContext context, int episode) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          ShowcasePlayer(content: content, library: library, episode: episode),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: library,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: Text(content.title)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              SizedBox(
                height: 300,
                child: Image.asset(content.thumbnailUrl, fit: BoxFit.cover),
              ),
              const SizedBox(height: 22),
              Text(
                content.title,
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${content.releaseYear} • ${content.typeLabel} • ${content.genres.join(' / ')}',
              ),
              const SizedBox(height: 16),
              Text(
                demoDescription(content),
                style: const TextStyle(height: 1.6, color: Colors.white70),
              ),
              const SizedBox(height: 12),
              const Text(
                'Obra fictícia. Todos os vídeos usam a mesma mídia sintética local.',
                style: TextStyle(fontSize: 11, color: Colors.white54),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => play(context, library.lastEpisode(content.id)),
                icon: const Icon(Icons.play_arrow),
                label: Text(
                  library.hasProgress(content.id)
                      ? 'Continuar assistindo'
                      : 'Assistir demonstração',
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => library.toggleFavorite(content.id),
                icon: Icon(
                  library.favorites.contains(content.id)
                      ? Icons.check
                      : Icons.add,
                ),
                label: Text(
                  library.favorites.contains(content.id)
                      ? 'Remover da minha lista'
                      : 'Minha lista',
                ),
              ),
              if (library.error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(library.error!),
                ),
              if (content.isSeriesLike) ...[
                const SizedBox(height: 24),
                const Text(
                  'Temporada 1',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                for (var episode = 0; episode < 3; episode++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.play_circle_outline),
                    title: Text('Episódio ${episode + 1}'),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Vídeo sintético • 90 s'),
                        const SizedBox(height: 6),
                        AnimatedProgressBar(
                          value: library.position(content.id, episode) / 90,
                          color: Colors.white,
                        ),
                      ],
                    ),
                    onTap: () => play(context, episode),
                  ),
              ],
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    ),
  );
}
