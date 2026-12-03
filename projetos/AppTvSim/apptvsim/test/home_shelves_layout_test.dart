import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() async {
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-VariableFont.ttf'));
    final roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/Roboto-VariableFont.ttf'));
    final comfortaa = FontLoader(
      'Comfortaa',
    )..addFont(rootBundle.load('assets/fonts/Comfortaa-VariableFont_wght.ttf'));
    await Future.wait([font.load(), roboto.load(), comfortaa.load()]);
  });

  test('banner horizontal tem prioridade, com fallback para capa', () {
    final json = <String, dynamic>{
      'id': '1',
      'title': 'Teste',
      'type': 'movie',
      'thumbnail_url': 'poster.jpg',
      'banner_url': 'banner.jpg',
      'release_year': 2026,
      'is_premium': false,
    };
    expect(ContentCard.fromJson(json).landscapeUrl, 'banner.jpg');
    expect(ContentCard.fromJson(json).heroArtworkUrl, 'banner.jpg');
    json['banner_url'] = ' ';
    expect(ContentCard.fromJson(json).landscapeUrl, 'poster.jpg');
    json.remove('banner_url');
    expect(ContentCard.fromJson(json).landscapeUrl, 'poster.jpg');
  });

  testWidgets('Home compacta e Top 10 horizontal em 393px', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 852);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final cards = List.generate(
      4,
      (i) => ContentCard(
        id: '$i',
        title: i.isEven ? 'Jerusa Defende' : 'Em destaque',
        type: i.isEven ? 'series' : 'movie',
        thumbnailUrl: 'asset:assets/images/Capas-0${i % 3 + 2}.png',
        bannerUrl: 'asset:assets/images/Capas-0${i % 3 + 2}.png',
        releaseYear: 2026,
        isPremium: false,
        genres: const ['Drama'],
      ),
    );
    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: RepaintBoundary(
            key: const ValueKey('shelves-preview'),
            child: ListView(
              children: [
                const SizedBox(height: 24),
                CarouselSection(
                  title: 'Filmes em Destaque',
                  data: AsyncData(cards),
                  onCardTap: (card) => selected = card.id,
                ),
                CarouselSection(
                  title: 'Top 10',
                  variant: CarouselSectionVariant.topTen,
                  data: AsyncData(cards),
                  onCardTap: (card) => selected = card.id,
                ),
                CarouselSection(
                  title: 'Séries em Destaque',
                  data: AsyncData(cards),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final context = tester.element(
        find.byKey(const ValueKey('shelves-preview')),
      );
      await Future.wait([
        for (final asset in [
          'assets/images/Capas-02.png',
          'assets/images/Capas-03.png',
          'assets/images/Capas-04.png',
          'assets/images/top_10_title.png',
          'assets/images/top_1.png',
          'assets/images/top_2.png',
        ])
          precacheImage(AssetImage(asset), context),
      ]);
    });
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Série  •  2026  •  Drama'), findsWidgets);
    await expectLater(
      find.byKey(const ValueKey('shelves-preview')),
      matchesGoldenFile('goldens/home_shelves_393x852.png'),
    );
    await tester.tap(find.byType(TopTenCardWidget).first);
    expect(selected, '0');
  });
}
