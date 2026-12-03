import 'package:apptvsim/features/home/data/models/content_card.dart';
import 'package:apptvsim/features/home/presentation/widgets/catalog_widgets.dart';
import 'package:apptvsim/app/theme/app_chrome_colors.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/channel_content_shelf.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cardOutline = Color(0xFF26352E);
  const primary = Color(0xFF0E6B4C);

  Widget subject(Widget child) {
    return MaterialApp(
      theme: ThemeData.dark().copyWith(
        colorScheme: const ColorScheme.dark(
          primary: primary,
          secondary: Color(0xFF69E7BD),
          outline: cardOutline,
        ),
        scaffoldBackgroundColor: const Color(0xFF101713),
      ),
      home: Scaffold(body: child),
    );
  }

  testWidgets('prateleira fixa título, margens, espaçamento e rolagem', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        ChannelContentShelf(
          title: 'Exclusivos do canal',
          height: ChannelLayoutTokens.posterShelfHeight,
          itemCount: 3,
          onSeeAll: () {},
          itemBuilder: (_, index) => ChannelPosterCard(
            image: ColoredBox(color: Colors.primaries[index]),
          ),
        ),
      ),
    );

    final title = tester.widget<Text>(find.text('Exclusivos do canal'));
    final shelf = tester
        .widgetList<Padding>(find.byType(Padding))
        .singleWhere(
          (padding) =>
              padding.padding is EdgeInsets &&
              (padding.padding as EdgeInsets).bottom ==
                  ChannelLayoutTokens.sectionSpacing,
        );
    expect((shelf.padding as EdgeInsets).top, 0);
    expect(title.style?.fontSize, ChannelLayoutTokens.shelfTitleSize);
    expect(title.style?.fontWeight, FontWeight.w500);
    final seeAllButton = tester.widget<IconButton>(
      find.byKey(const ValueKey('channel-shelf-see-all')),
    );
    expect((seeAllButton.icon as Icon).color, Colors.white);

    final firstCard = find.byKey(const ValueKey('channel-poster-card')).first;
    final firstCardClip = tester.widget<ClipRRect>(
      find.byKey(const ValueKey('channel-poster-card-clip')).first,
    );
    expect(
      tester.getSize(firstCard),
      const Size(
        ChannelLayoutTokens.posterCardWidth,
        ChannelLayoutTokens.posterCardHeight,
      ),
    );
    expect(
      firstCardClip.borderRadius,
      BorderRadius.circular(ChannelLayoutTokens.carouselCardRadius),
    );
    expect(
      tester.getTopLeft(firstCard).dx,
      ChannelLayoutTokens.shelfHorizontalPadding,
    );
    expect(
      tester.getTopLeft(find.text('Exclusivos do canal')).dx,
      tester.getTopLeft(firstCard).dx,
    );
    expect(
      find.byKey(const ValueKey('channel-poster-card-border')),
      findsNothing,
    );

    final list = tester.widget<ListView>(find.byType(ListView));
    expect(list.scrollDirection, Axis.horizontal);
    expect(list.physics, isA<ClampingScrollPhysics>());
  });

  testWidgets('Top 10 e progresso usam os cards canônicos', (tester) async {
    await tester.pumpWidget(
      subject(
        Column(
          children: [
            SizedBox(
              height: ChannelLayoutTokens.topTenShelfHeight,
              child: ChannelTopTenCard(
                rank: 1,
                image: const ColoredBox(color: Colors.blue),
              ),
            ),
            SizedBox(
              height: ChannelLayoutTokens.continueShelfHeight,
              child: ChannelContinueCard(
                title: 'Retomar conteúdo',
                progress: 0.42,
                image: const ColoredBox(color: Colors.purple),
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('1'), findsNothing);
    expect(find.byKey(const ValueKey('channel-top-ten-rank')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('channel-top-ten-rank-shadow')),
      findsNothing,
    );
    final imageShadow = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('channel-top-ten-image-shadow')),
    );
    final imageDecoration = imageShadow.decoration as BoxDecoration;
    expect(
      imageDecoration.borderRadius,
      BorderRadius.circular(ChannelLayoutTokens.carouselCardRadius),
    );
    expect(imageDecoration.boxShadow, hasLength(2));
    expect(imageDecoration.boxShadow!.first.offset, const Offset(0, 3));
    expect(imageDecoration.boxShadow!.first.spreadRadius, 2);
    expect(imageDecoration.boxShadow!.last.offset, const Offset(-10, 14));
    expect(imageDecoration.boxShadow!.last.spreadRadius, 5);
    expect(
      tester.getSize(find.byKey(const ValueKey('channel-top-ten-card'))).width,
      ChannelLayoutTokens.topTenCardWidth,
    );
    expect(
      tester.getSize(find.byKey(const ValueKey('channel-continue-card'))),
      const Size(
        ChannelLayoutTokens.continueCardWidth,
        ChannelLayoutTokens.continueShelfHeight,
      ),
    );
    final progress = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    final continueTitle = tester.widget<Text>(find.text('Retomar conteúdo'));
    final continueSurface = tester.widget<Ink>(
      find.byKey(const ValueKey('channel-continue-card-surface')),
    );
    final topTenClip = tester.widget<ClipRRect>(
      find.descendant(
        of: find.byKey(const ValueKey('channel-top-ten-card')),
        matching: find.byType(ClipRRect),
      ),
    );
    expect(
      find.byKey(const ValueKey('channel-top-ten-card-border')),
      findsNothing,
    );
    final continueDecoration = continueSurface.decoration as BoxDecoration;
    expect(
      topTenClip.borderRadius,
      BorderRadius.circular(ChannelLayoutTokens.carouselCardRadius),
    );
    expect(
      continueDecoration.borderRadius,
      BorderRadius.circular(ChannelLayoutTokens.carouselCardRadius),
    );
    expect(continueDecoration.border, isNull);
    expect(
      continueTitle.style?.fontSize,
      ChannelLayoutTokens.continueCardTitleSize,
    );
    expect(progress.value, 0.42);
    expect(progress.color, AppChromeColors.watchedProgress);
    expect(progress.backgroundColor, AppChromeColors.watchedProgressTrack);
  });

  testWidgets('Top 10 usa título fixo e geometria horizontal', (tester) async {
    await tester.pumpWidget(
      subject(
        ChannelContentShelf(
          title: 'Top 10 de qualquer canal',
          titleVariant: ChannelShelfTitleVariant.topTen,
          height: ChannelLayoutTokens.topTenShelfHeight,
          itemSpacing: ChannelLayoutTokens.topTenCardSpacing,
          itemCount: 2,
          itemBuilder: (_, index) => ChannelTopTenCard(
            rank: index + 1,
            image: ColoredBox(color: Colors.primaries[index]),
          ),
        ),
      ),
    );

    final title = tester.widget<Image>(
      find.byKey(const ValueKey('channel-top-ten-title')),
    );
    final shelf = tester
        .widgetList<Padding>(find.byType(Padding))
        .singleWhere(
          (padding) =>
              padding.padding is EdgeInsets &&
              (padding.padding as EdgeInsets).bottom ==
                  ChannelLayoutTokens.sectionSpacing,
        );
    expect(
      (shelf.padding as EdgeInsets).top,
      ChannelLayoutTokens.topTenTopSpacing,
    );
    final cards = find.byKey(const ValueKey('channel-top-ten-card'));
    final firstCard = tester.getRect(cards.at(0));
    final secondCard = tester.getRect(cards.at(1));
    final rank = tester.widget<Image>(
      find.byKey(const ValueKey('channel-top-ten-rank')).first,
    );

    expect(title.image, isA<AssetImage>());
    expect(
      (title.image as AssetImage).assetName,
      ChannelLayoutTokens.topTenTitleAsset,
    );
    expect(title.height, ChannelLayoutTokens.topTenTitleHeight);
    expect(find.text('TOP 10'), findsNothing);
    expect(find.text('Top 10 de qualquer canal'), findsNothing);
    expect(
      secondCard.left - firstCard.right,
      ChannelLayoutTokens.topTenCardSpacing,
    );
    expect(rank.image, isA<ResizeImage>());
    final rankAsset = (rank.image as ResizeImage).imageProvider as AssetImage;
    expect(rankAsset.assetName, ChannelLayoutTokens.topTenRankAssets.first);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('channel-top-ten-rank')).first)
          .width,
      ChannelLayoutTokens.topTenRankSingleDigitWidth,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('channel-top-ten-rank')).first)
          .height,
      ChannelLayoutTokens.topTenRankHeight,
    );
  });

  testWidgets('Top 10 preenche o card e preserva rosto e título no recorte', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        SizedBox(
          height: ChannelLayoutTokens.topTenShelfHeight,
          child: TopTenCardWidget(
            rank: 1,
            card: ContentCard(
              id: 'poster',
              title: 'Capa vertical',
              type: 'movie',
              thumbnailUrl: 'asset:assets/images/Capas-04.png',
              releaseYear: 2026,
              isPremium: false,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final poster = tester.widget<Image>(
      find.descendant(
        of: find.byType(CatalogArtwork),
        matching: find.byType(Image),
      ),
    );
    expect(poster.fit, BoxFit.cover);
    expect(poster.alignment, const Alignment(0, -0.45));
    // Actual source: 882 x 1234. Both the face and title must fit
    // inside the 16:9 source crop, with no letterboxing.
    const source = Size(882, 1234);
    const target = Size(280, 157.5);
    final fitted = applyBoxFit(poster.fit!, source, target);
    final crop = poster.alignment
        .resolve(TextDirection.ltr)
        .inscribe(fitted.source, Offset.zero & source);
    expect(crop.contains(const Offset(555, 245)), isTrue);
    expect(crop.contains(const Offset(760, 510)), isTrue);
    expect(crop.contains(const Offset(50, 455)), isTrue);
    expect(crop.contains(const Offset(450, 635)), isTrue);
    expect(fitted.destination, target);
    final number = tester.widget<Image>(
      find.byKey(const ValueKey('channel-top-ten-rank')),
    );
    expect(number.width, ChannelLayoutTokens.topTenRankSingleDigitWidth);
    expect(number.height, ChannelLayoutTokens.topTenRankHeight);
    expect(number.fit, BoxFit.contain);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trocar a posição preserva capa e metadados alinhados', (
    tester,
  ) async {
    for (var rank = 1; rank <= 10; rank++) {
      await tester.pumpWidget(
        subject(
          Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: ChannelLayoutTokens.topTenShelfHeight,
              child: ChannelTopTenCard(
                rank: rank,
                image: const ColoredBox(color: Colors.blue),
                metadata: const Text('Mesmo conteúdo'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.getRect(
        find.byKey(const ValueKey('channel-top-ten-card')),
      );
      final poster = tester.getRect(
        find.byKey(const ValueKey('channel-top-ten-image-shadow')),
      );
      final metadata = tester.getRect(find.text('Mesmo conteúdo'));
      expect(poster.top, card.top);
      expect(
        poster.size,
        const Size(
          ChannelLayoutTokens.topTenPosterWidth,
          ChannelLayoutTokens.topTenPosterHeight,
        ),
      );
      expect(metadata.left, poster.left);
      expect(metadata.top, poster.bottom);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('número 10 usa o asset e o canvas de dois dígitos', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: ChannelLayoutTokens.topTenShelfHeight,
            child: ChannelTopTenCard(
              rank: 10,
              image: ColoredBox(color: Colors.blue),
            ),
          ),
        ),
      ),
    );

    final rank = tester.widget<Image>(
      find.byKey(const ValueKey('channel-top-ten-rank')),
    );

    expect(rank.image, isA<ResizeImage>());
    final rankAsset = (rank.image as ResizeImage).imageProvider as AssetImage;
    expect(rankAsset.assetName, ChannelLayoutTokens.topTenRankAssets.last);
    expect(
      tester.getSize(find.byKey(const ValueKey('channel-top-ten-rank'))).width,
      ChannelLayoutTokens.topTenRankDoubleDigitWidth,
    );
    expect(
      tester
          .getSize(find.byKey(const ValueKey('channel-top-ten-rank')).first)
          .height,
      ChannelLayoutTokens.topTenRankHeight,
    );

    final card = tester.getRect(
      find.byKey(const ValueKey('channel-top-ten-card')),
    );
    final poster = tester.getRect(
      find.byKey(const ValueKey('channel-top-ten-image-shadow')),
    );
    expect(card.width, ChannelLayoutTokens.topTenDoubleDigitCardWidth);
    expect(
      poster.left - card.left,
      ChannelLayoutTokens.topTenDoubleDigitPosterLeftOffset,
    );
    expect(
      poster.left - card.left,
      greaterThan(ChannelLayoutTokens.topTenPosterLeftOffset),
    );
  });
}
