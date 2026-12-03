import 'package:apptvsim/app/channel_page_contract.dart';
import 'package:apptvsim/features/home/presentation/widgets/channel_shell.dart';
import 'package:apptvsim/features/home/presentation/widgets/motion_bottom_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<ChannelPage, ChannelShellPageBuilder> pages() => {
    for (final page in ChannelPage.values)
      page: (context, navigation, active) => _StatefulTestPage(page: page),
  };

  testWidgets('preserva estado das quatro páginas ao trocar pela bottom bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelShell(pages: pages(), bottomBarItemKeyPrefix: 'shell-tab'),
      ),
    );

    expect(find.byType(MotionBottomBar), findsOneWidget);
    for (final page in ChannelPage.values) {
      expect(
        find.byKey(
          ValueKey(ChannelPageContract.surfaceKey(page)),
          skipOffstage: false,
        ),
        findsOneWidget,
      );
    }

    await tester.tap(find.byKey(const ValueKey('increment-home')));
    await tester.pump();
    expect(find.text('home:1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shell-tab-1')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('live:0'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('shell-tab-0')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('home:1'), findsOneWidget);
    expect(find.byType(MotionBottomBar), findsOneWidget);
  });

  testWidgets('página auxiliar mantém Explorar selecionado na bottom bar', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelShell(
          pages: {
            ...pages(),
            ChannelPage.explore: (context, navigation, active) => Center(
              child: FilledButton(
                key: const ValueKey('open-timeline'),
                onPressed: () => navigation.openAuxiliaryPage('timeline'),
                child: const Text('Abrir Linha'),
              ),
            ),
          },
          auxiliaryPages: [
            ChannelAuxiliaryPage(
              id: 'timeline',
              bottomBarPage: ChannelPage.explore,
              builder: (context, navigation, active) =>
                  const Center(child: Text('Linha ativa')),
            ),
          ],
          bottomBarItemKeyPrefix: 'shell-tab',
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('shell-tab-2')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('open-timeline')));
    await tester.pump();

    expect(find.text('Linha ativa'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('channel-auxiliary-timeline')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<MotionBottomBar>(find.byType(MotionBottomBar))
          .selectedIndex,
      2,
    );
    expect(find.byType(MotionBottomBar), findsOneWidget);
  });

  testWidgets('página auxiliar inicial mantém barra e recebe contexto extra', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ChannelShell(
          pages: pages(),
          initialAuxiliaryPageId: 'search',
          initialAuxiliaryPageExtra: 'documentário',
          auxiliaryPages: [
            ChannelAuxiliaryPage(
              id: 'search',
              bottomBarPage: ChannelPage.home,
              builder: (context, navigation, active) => Center(
                child: Text('Busca: ${navigation.auxiliaryPageExtra}'),
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('Busca: documentário'), findsOneWidget);
    expect(find.byType(MotionBottomBar), findsOneWidget);
    expect(
      tester
          .widget<MotionBottomBar>(find.byType(MotionBottomBar))
          .selectedIndex,
      ChannelPage.home.index,
    );
  });
}

class _StatefulTestPage extends StatefulWidget {
  const _StatefulTestPage({required this.page});

  final ChannelPage page;

  @override
  State<_StatefulTestPage> createState() => _StatefulTestPageState();
}

class _StatefulTestPageState extends State<_StatefulTestPage> {
  int _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${widget.page.name}:$_count'),
          FilledButton(
            key: ValueKey('increment-${widget.page.name}'),
            onPressed: () => setState(() => _count++),
            child: const Text('Incrementar'),
          ),
        ],
      ),
    );
  }
}
