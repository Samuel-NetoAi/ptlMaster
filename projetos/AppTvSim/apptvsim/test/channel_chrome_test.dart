import 'package:apptvsim/app/theme/app_theme.dart';
import 'package:apptvsim/app/theme/channel_appearance.dart';
import 'package:apptvsim/app/widgets/channel_category_tabs.dart';
import 'package:apptvsim/features/home/presentation/widgets/app_top_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('header resolve a logo diretamente da identidade do canal', (
    tester,
  ) async {
    final appearance = ChannelAppearance.tvSimBrasil.copyWith(
      logoSource: 'assets/branding/app_icon.png',
      primary: const Color(0xFF18C98B),
    );
    final theme = AppTheme.dark().copyWith(
      colorScheme: appearance.toDarkColorScheme(),
      extensions: [appearance],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: AppTopBar(onDtvTap: () {}, onSearchTap: () {}),
          ),
        ),
      ),
    );

    expect(
      find.byKey(
        const ValueKey('app-top-bar-logo-assets/branding/app_icon.png'),
      ),
      findsOneWidget,
    );
    final logoImage = tester.widget<Image>(
      find.descendant(
        of: find.byKey(
          const ValueKey('app-top-bar-logo-assets/branding/app_icon.png'),
        ),
        matching: find.byType(Image),
      ),
    );
    expect(logoImage.alignment, Alignment.centerLeft);
    final logoFrame = tester.getSize(
      find.byKey(const ValueKey('app-top-bar-logo-frame')),
    );
    expect(logoFrame.width, ChannelLayoutTokens.headerLogoMaxWidth);
    expect(logoFrame.height, ChannelLayoutTokens.headerLogoRowHeight);
    expect(ChannelLayoutTokens.headerLogoRowHeight, 52);
    expect(ChannelLayoutTokens.headerLogoMaxHeight, 52);
  });

  testWidgets('header preto mantém ações legíveis com fundo de canal claro', (
    tester,
  ) async {
    final appearance = ChannelAppearance.tvSimBrasil.copyWith(
      background: const Color(0xFFF7F7FA),
      surface: Colors.white,
      textPrimary: const Color(0xFF171A19),
      textSecondary: const Color(0xFF626A67),
    );
    final theme = AppTheme.dark().copyWith(
      colorScheme: appearance.toColorScheme(),
      extensions: [appearance],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: AppTopBar(onDtvTap: () {}, onSearchTap: () {}),
          ),
        ),
      ),
    );

    expect(find.byTooltip('DTV'), findsNothing);
    final searchButton = tester.widget<TextButton>(
      find.byKey(const ValueKey('home-search-button')),
    );
    expect(
      searchButton.style?.foregroundColor?.resolve({}),
      Colors.white.withValues(alpha: 0.65),
    );
  });

  testWidgets('categorias usam medidas fixas e destaque branco', (
    tester,
  ) async {
    const primary = Color(0xFF18C98B);
    var selected = -1;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark().copyWith(
          colorScheme: AppTheme.dark().colorScheme.copyWith(primary: primary),
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ChannelCategoryTabs(
              items: const ['Início', 'Filmes', 'Séries', 'Documentários'],
              selectedIndex: selected < 0 ? 0 : selected,
              onSelected: (index) => setState(() => selected = index),
            ),
          ),
        ),
      ),
    );
    // O indicador só é posicionado depois de medir a aba selecionada num
    // post-frame callback.
    await tester.pump();

    final strip = tester.getSize(
      find.byKey(const ValueKey('channel-category-tabs')),
    );
    final stripBackground = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('channel-category-tabs')),
    );
    final indicatorPositioned = tester.widget<AnimatedPositioned>(
      find.byKey(const ValueKey('channel-category-indicator')),
    );
    final indicatorFill = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('channel-category-indicator-fill')),
    );

    expect(
      strip.height,
      ChannelLayoutTokens.categoryTopPadding +
          ChannelLayoutTokens.categoryBarHeight +
          ChannelLayoutTokens.categoryBottomPadding,
    );
    expect(stripBackground.color, Colors.black);
    expect(indicatorPositioned.height, 2);
    expect((indicatorFill.decoration as BoxDecoration).color, Colors.white);

    // Desliza pra debaixo da aba tocada em vez de trocar cor num traço fixo.
    final beforeLeft = indicatorPositioned.left;
    await tester.tap(find.byKey(const ValueKey('channel-category-tab-2')));
    expect(selected, 2);
    await tester.pump();
    await tester.pump();
    final afterLeft = tester
        .widget<AnimatedPositioned>(
          find.byKey(const ValueKey('channel-category-indicator')),
        )
        .left;
    expect(afterLeft, isNot(beforeLeft));
  });

  testWidgets('categoria selecionada desliza para o início visível', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 180);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var selected = 0;
    StateSetter? updateSelection;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              updateSelection = setState;
              return ChannelCategoryTabs(
                items: const [
                  'Sugestões para Você',
                  'Séries de Comédia',
                  'Filmes',
                  'Documentários',
                ],
                selectedIndex: selected,
                onSelected: (index) => setState(() => selected = index),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    updateSelection!(() => selected = 2);
    await tester.pumpAndSettle();

    final scrollView = find.byKey(
      const ValueKey('channel-category-tabs-scroll'),
    );
    final controller = tester
        .widget<SingleChildScrollView>(scrollView)
        .controller!;
    expect(controller.offset, greaterThan(0));
    expect(
      tester
          .getTopLeft(find.byKey(const ValueKey('channel-category-tab-2')))
          .dx,
      closeTo(tester.getTopLeft(scrollView).dx, 1),
    );
  });
}
