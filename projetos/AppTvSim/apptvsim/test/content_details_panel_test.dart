import 'package:apptvsim/app/widgets/content_rating_badge.dart';
import 'package:apptvsim/features/home/data/models/content_detail.dart';
import 'package:apptvsim/features/home/presentation/widgets/content_details_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> detailJson() => {
  'id': 'program',
  'title': 'Programa',
  'type': 'series',
  'synopsis': 'Sinopse completa.',
  'release_year': 2026,
  'is_premium': false,
};

void main() {
  test(
    'detail decodes credits and rating descriptors and accepts older payloads',
    () {
      final detail = ContentDetail.fromJson({
        ...detailJson(),
        'cast': ['Atriz'],
        'participants': ['Convidado'],
        'producers': ['Produtor'],
        'production_company': 'Empresa',
        'rating_descriptors': ['Violência'],
        'rating_reason': 'Contém cenas de violência.',
      });
      expect(detail.cast, ['Atriz']);
      expect(detail.participants, ['Convidado']);
      expect(detail.producers, ['Produtor']);
      expect(detail.productionCompany, 'Empresa');
      expect(detail.ratingDescriptors, ['Violência']);
      expect(detail.ratingReason, 'Contém cenas de violência.');
      final legacy = ContentDetail.fromJson(detailJson());
      expect(legacy.participants, isEmpty);
      expect(legacy.producers, isEmpty);
      expect(legacy.ratingDescriptors, isEmpty);
      expect(legacy.ratingReason, isNull);
    },
  );

  testWidgets('unknown rating has no invented badge or advisory', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ContentDetailsPanel(
            content: ContentDetail.fromJson(detailJson()),
          ),
        ),
      ),
    );
    expect(find.byType(ContentRatingBadge), findsNothing);
    expect(find.text('Classificação não informada'), findsOneWidget);
    expect(
      find.text('Os motivos da classificação ainda não foram informados.'),
      findsOneWidget,
    );
    expect(find.text('Ficha técnica'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'registered credits and reasons fit narrow screens with enlarged text',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 900);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final detail = ContentDetail.fromJson({
        ...detailJson(),
        'director': 'Diretora',
        'cast': ['Atriz'],
        'participants': ['Convidado'],
        'producers': ['Produtor'],
        'production_company': 'Empresa',
        'rating': '14',
        'rating_descriptors': ['Violência', 'Linguagem imprópria'],
        'rating_reason': 'Contém cenas de violência e linguagem imprópria.',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: ContentDetailsPanel(content: detail),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        find.text('Não recomendado para menores de 14 anos'),
        findsOneWidget,
      );
      expect(
        find.text('Contém cenas de violência e linguagem imprópria.'),
        findsOneWidget,
      );
      expect(find.text('Convidado'), findsOneWidget);
      expect(find.text('Produtor'), findsOneWidget);
      expect(find.text('Empresa'), findsOneWidget);
      expect(find.text('2026'), findsOneWidget);
      expect(
        tester
            .widget<ContentRatingBadge>(find.byType(ContentRatingBadge))
            .rating,
        '14',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
