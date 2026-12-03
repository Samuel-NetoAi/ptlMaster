import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/channel_hero_carousel.dart';
import 'package:flutter/material.dart';
import 'package:apptvsim/app/widgets/title_artwork_image.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const first = ChannelHeroItem(
    id: 'first',
    title: 'Primeiro destaque',
    subtitle: 'Documentário · 2026',
    rating: '12',
    badgeLabel: 'EXCLUSIVO',
  );
  const second = ChannelHeroItem(
    id: 'second',
    title: 'Segundo destaque',
    subtitle: 'Série · 2025',
  );

  Widget subject({
    List<ChannelHeroItem> items = const [first, second],
    ValueChanged<ChannelHeroItem>? onItemTap,
    ValueChanged<ChannelHeroItem>? onPrimaryAction,
    bool enablePrimaryAction = false,
    Duration autoPlayInterval = const Duration(seconds: 5),
    Duration previewDelay = const Duration(seconds: 3),
    Duration previewDuration = const Duration(seconds: 8),
    Duration postPreviewDwell = const Duration(seconds: 3),
    ChannelHeroPreviewBuilder? previewBuilder,
  }) {
    return MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 320,
            child: ChannelHeroCarousel(
              items: items,
              imageBuilder: (_, item) => ColoredBox(
                color: item.id == 'first' ? Colors.blue : Colors.green,
              ),
              onItemTap: onItemTap,
              onPrimaryAction: onPrimaryAction,
              enablePrimaryAction: enablePrimaryAction,
              autoPlayInterval: autoPlayInterval,
              previewDelay: previewDelay,
              previewDuration: previewDuration,
              postPreviewDwell: postPreviewDwell,
              previewBuilder: previewBuilder,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('não inventa compatibilidade e qualidade quando ausentes', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        items: const [
          ChannelHeroItem(
            id: 'real',
            title: 'Título real',
            subtitle: 'Série · 2026',
            matchPercentage: null,
            qualityLabel: '',
          ),
        ],
      ),
    );
    expect(find.byKey(const ValueKey('channel-hero-match')), findsNothing);
    expect(find.text('96% compatível'), findsNothing);
    expect(find.text('HD'), findsNothing);
    expect(find.text('Série · 2026'), findsOneWidget);
  });

  testWidgets('mantém a geometria e os metadados canônicos', (tester) async {
    await tester.pumpWidget(subject());

    final heroSize = tester.getSize(
      find.byKey(const ValueKey('channel-hero-carousel')),
    );
    expect(heroSize.width, 320);
    expect(heroSize.height, 320 / ChannelLayoutTokens.heroAspectRatio);
    expect(find.byType(ClipRRect), findsWidgets);
    expect(find.text('PRIMEIRO DESTAQUE'), findsOneWidget);
    expect(find.text('Documentário · 2026'), findsOneWidget);
    expect(find.text('EXCLUSIVO'), findsOneWidget);
    expect(find.byKey(const ValueKey('channel-hero-rating')), findsOneWidget);
    expect(find.text('96% compatível'), findsWidgets);
    expect(find.byKey(const ValueKey('channel-hero-synopsis')), findsWidgets);
    expect(find.text('HD'), findsWidgets);
    expect(find.byKey(const ValueKey('channel-hero-hud')), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);

    final pageView = tester.widget<PageView>(
      find.byKey(const ValueKey('channel-hero-page-view')),
    );
    expect(
      pageView.controller!.viewportFraction,
      ChannelLayoutTokens.heroViewportFraction,
    );

    final title = tester.widget<Text>(find.text('PRIMEIRO DESTAQUE'));
    final badge = tester.widget<Text>(find.text('EXCLUSIVO'));
    final metadata = tester.widget<Text>(find.text('Documentário · 2026'));
    expect(title.style?.fontSize, ChannelLayoutTokens.heroTitleShortSize);
    expect(badge.style?.fontSize, ChannelLayoutTokens.heroBadgeTextSize);
    expect(metadata.style?.fontSize, ChannelLayoutTokens.heroMetadataTextSize);

    expect(
      tester
          .getSize(find.byKey(const ValueKey('channel-hero-progress-fill')))
          .width,
      31,
    );
    final progressFill = tester.widget<AnimatedContainer>(
      find.byKey(const ValueKey('channel-hero-progress-fill')),
    );
    expect(
      (progressFill.decoration! as BoxDecoration).color,
      AppChromeColors.watchedProgress,
    );
    expect(
      tester
          .widget<ChannelHeroCarousel>(find.byType(ChannelHeroCarousel))
          .previewDelay,
      const Duration(seconds: 3),
    );
    expect(
      tester
          .widget<ChannelHeroCarousel>(find.byType(ChannelHeroCarousel))
          .previewDuration,
      const Duration(seconds: 8),
    );
    expect(
      tester
          .widget<ChannelHeroCarousel>(find.byType(ChannelHeroCarousel))
          .postPreviewDwell,
      const Duration(seconds: 3),
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('navega entre itens e encaminha o toque', (tester) async {
    ChannelHeroItem? tapped;
    await tester.pumpWidget(subject(onItemTap: (item) => tapped = item));

    await tester.drag(find.byType(PageView), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('channel-hero-current')))
          .data,
      '02',
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('channel-hero-progress-fill')))
          .width,
      62,
    );

    await tester.tap(find.text('SEGUNDO DESTAQUE'));
    expect(tapped?.id, 'second');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('CTA só aparece quando a feature flag está habilitada', (
    tester,
  ) async {
    const actionable = ChannelHeroItem(
      id: 'action',
      title: 'Destaque com ação',
      subtitle: 'Filme · 2026',
      primaryActionLabel: 'Assistir',
    );
    ChannelHeroItem? activated;

    await tester.pumpWidget(
      subject(
        items: const [actionable],
        onPrimaryAction: (item) => activated = item,
      ),
    );
    expect(
      find.byKey(const ValueKey('channel-hero-primary-action')),
      findsNothing,
    );

    await tester.pumpWidget(
      subject(
        items: const [actionable],
        enablePrimaryAction: true,
        onPrimaryAction: (item) => activated = item,
      ),
    );
    final action = find.byKey(const ValueKey('channel-hero-primary-action'));
    final button = tester.widget<FilledButton>(action);
    expect(button.style?.backgroundColor?.resolve({}), Colors.white);
    expect(button.style?.foregroundColor?.resolve({}), Colors.black);
    final shape = button.style?.shape?.resolve({}) as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(8));
    expect(tester.getSize(action).height, 36);

    await tester.tap(action);
    expect(activated?.id, 'action');
  });

  testWidgets('CTA usa Assistir quando o conteúdo não fornece rótulo', (
    tester,
  ) async {
    const itemWithoutLabel = ChannelHeroItem(
      id: 'play-fallback',
      title: 'Destaque reproduzível',
      subtitle: 'Filme · 2026',
    );

    await tester.pumpWidget(
      subject(
        items: const [itemWithoutLabel],
        enablePrimaryAction: true,
        onPrimaryAction: (_) {},
      ),
    );

    expect(
      find.byKey(const ValueKey('channel-hero-primary-action')),
      findsOneWidget,
    );
    expect(find.text('Assistir'), findsOneWidget);
  });

  testWidgets('CTA local reinicia o preview sem exigir navegação', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        items: const [
          ChannelHeroItem(
            id: 'local-preview',
            title: 'Programa local',
            subtitle: 'Documentário · 2026',
            previewUrl: 'asset:preview.mp4',
          ),
        ],
        enablePrimaryAction: true,
        previewDelay: const Duration(days: 1),
        previewBuilder: (_, _, onReady, _) =>
            _ReadyHeroPreview(onReady: onReady),
      ),
    );

    expect(
      find.byKey(const ValueKey('channel-hero-primary-action')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('channel-hero-secondary-action')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('fake-hero-preview')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('channel-hero-primary-action')));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const ValueKey('fake-hero-preview')), findsOneWidget);
  });

  testWidgets('CTA secundário local abre informações no padrão compartilhado', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        items: const [
          ChannelHeroItem(
            id: 'local-details',
            title: 'Programa local',
            subtitle: 'Documentário · 2026',
            synopsis: 'Sinopse disponibilizada pelo catálogo local.',
            previewUrl: 'asset:preview.mp4',
          ),
        ],
        enablePrimaryAction: true,
        previewDelay: const Duration(days: 1),
      ),
    );

    await tester.tap(
      find.byKey(const ValueKey('channel-hero-secondary-action')),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('channel-hero-default-details')),
      findsOneWidget,
    );
    expect(
      find.text('Sinopse disponibilizada pelo catálogo local.'),
      findsWidgets,
    );
    expect(find.text('Fechar'), findsOneWidget);
  });

  testWidgets('skeleton usa a mesma proporção do hero', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: 320, child: ChannelHeroSkeleton()),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byKey(const ValueKey('channel-hero-skeleton'))),
      Size(320, 320 / ChannelLayoutTokens.heroAspectRatio),
    );
  });

  testWidgets('aceita arte de título ou título incorporado à imagem', (
    tester,
  ) async {
    const artwork = ChannelHeroItem(
      id: 'artwork',
      title: 'Título acessível',
      subtitle: 'Filme · 2026',
      titleArtworkSource: 'assets/images/app_icon-removebg.png',
    );
    await tester.pumpWidget(subject(items: const [artwork]));
    expect(
      find.byKey(const ValueKey('channel-hero-title-artwork')),
      findsOneWidget,
    );
    expect(find.byType(TitleArtworkImage), findsOneWidget);

    const embedded = ChannelHeroItem(
      id: 'embedded',
      title: 'Título incorporado',
      subtitle: 'Série · 2026',
      titleEmbeddedInImage: true,
    );
    await tester.pumpWidget(subject(items: const [embedded]));
    expect(
      find.byKey(const ValueKey('channel-hero-title-artwork')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('channel-hero-text-title')), findsNothing);
  });

  testWidgets('preview espera o delay, toca pelo período definido e some', (
    tester,
  ) async {
    const previewItem = ChannelHeroItem(
      id: 'preview',
      title: 'Destaque em movimento',
      subtitle: 'Filme · 2026',
      previewUrl: 'https://example.com/preview.m3u8',
    );

    await tester.pumpWidget(
      subject(
        items: const [previewItem],
        previewDelay: const Duration(milliseconds: 100),
        previewDuration: const Duration(milliseconds: 500),
        previewBuilder: (context, item, onReady, onUnavailable) =>
            _ReadyHeroPreview(onReady: onReady),
      ),
    );

    await tester.pump(const Duration(milliseconds: 99));
    expect(find.byKey(const ValueKey('fake-hero-preview')), findsNothing);

    await tester.pump(const Duration(milliseconds: 2));
    await tester.pump();
    expect(find.byKey(const ValueKey('fake-hero-preview')), findsOneWidget);
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('channel-hero-video-preview')),
          )
          .opacity,
      1,
    );

    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester
          .widget<AnimatedOpacity>(
            find.byKey(const ValueKey('channel-hero-video-preview')),
          )
          .opacity,
      0,
    );
    await tester.pump(const Duration(milliseconds: 221));
    expect(find.byKey(const ValueKey('fake-hero-preview')), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'durante o preview mantém só o título embaixo e depois restaura os dados',
    (tester) async {
      const previewItem = ChannelHeroItem(
        id: 'preview-focused',
        title: 'Destaque em movimento',
        subtitle: 'Filme · 2026',
        rating: '12',
        badgeLabel: 'EXCLUSIVO',
        primaryActionLabel: 'Assistir',
        synopsis: 'Sinopse que deve desaparecer enquanto o vídeo toca.',
        previewUrl: 'https://example.com/preview.m3u8',
      );

      await tester.pumpWidget(
        subject(
          items: const [previewItem],
          enablePrimaryAction: true,
          previewDelay: const Duration(milliseconds: 50),
          previewDuration: const Duration(milliseconds: 600),
          previewBuilder: (context, item, onReady, onUnavailable) =>
              _ReadyHeroPreview(onReady: onReady),
        ),
      );

      final title = find.byKey(const ValueKey('channel-hero-persistent-title'));
      final details = find.byKey(
        const ValueKey('channel-hero-preview-details'),
      );
      final badge = find.byKey(const ValueKey('channel-hero-preview-badge'));
      final initialTitleTop = tester.getTopLeft(title).dy;

      expect(tester.getSize(details).height, greaterThan(0));
      expect(tester.getSize(badge).height, greaterThan(0));

      await tester.pump(const Duration(milliseconds: 51));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 261));

      expect(find.text('DESTAQUE EM MOVIMENTO'), findsOneWidget);
      expect(tester.getTopLeft(title).dy, greaterThan(initialTitleTop));
      expect(tester.getSize(details).height, 0);
      expect(tester.getSize(badge).height, 0);

      await tester.pump(const Duration(milliseconds: 340));
      await tester.pump(const Duration(milliseconds: 261));

      expect(
        tester.getTopLeft(title).dy,
        moreOrLessEquals(initialTitleTop, epsilon: 0.1),
      );
      expect(tester.getSize(details).height, greaterThan(0));
      expect(tester.getSize(badge).height, greaterThan(0));

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'aguarda a pausa pós-preview antes de avançar para o próximo destaque',
    (tester) async {
      const previewItem = ChannelHeroItem(
        id: 'preview-with-dwell',
        title: 'Primeiro com vídeo',
        subtitle: 'Filme · 2026',
        previewUrl: 'https://example.com/preview.m3u8',
      );

      await tester.pumpWidget(
        subject(
          items: const [previewItem, second],
          autoPlayInterval: const Duration(milliseconds: 20),
          previewDelay: const Duration(milliseconds: 50),
          previewDuration: const Duration(milliseconds: 100),
          postPreviewDwell: const Duration(milliseconds: 300),
          previewBuilder: (context, item, onReady, onUnavailable) =>
              _ReadyHeroPreview(onReady: onReady),
        ),
      );

      await tester.pump(const Duration(milliseconds: 51));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 101));
      await tester.pump(const Duration(milliseconds: 299));

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('channel-hero-current')))
            .data,
        '01',
      );

      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump(const Duration(milliseconds: 721));

      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('channel-hero-current')))
            .data,
        '02',
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _ReadyHeroPreview extends StatefulWidget {
  const _ReadyHeroPreview({required this.onReady});

  final VoidCallback onReady;

  @override
  State<_ReadyHeroPreview> createState() => _ReadyHeroPreviewState();
}

class _ReadyHeroPreviewState extends State<_ReadyHeroPreview> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady();
    });
  }

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      key: ValueKey('fake-hero-preview'),
      color: Colors.purple,
    );
  }
}
