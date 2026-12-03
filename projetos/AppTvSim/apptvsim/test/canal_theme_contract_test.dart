import 'package:apptvsim/features/canais/domain/canal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const baseJson = <String, dynamic>{
    'id': 'canal-1',
    'slug': 'tv-sim-brasil',
    'name': 'TV Sim Brasil',
    'logo_url': 'asset:logo.png',
    'header_logo_url': null,
    'color': '#17C984',
    'tagline': null,
    'display_order': 1,
  };

  test('mantém fallback atual quando não existe tema publicado', () {
    final canal = Canal.fromJson(baseJson);

    expect(canal.theme, isNull);
    expect(canal.toJson()['theme'], isNull);
  });

  test('desserializa e persiste o contrato de tema publicado', () {
    final canal = Canal.fromJson({
      ...baseJson,
      'theme': {
        'version': 3,
        'source': 'manual',
        'tokens': {
          'primary': '#17C984',
          'secondary': '#3FD89B',
          'background': '#090B0A',
          'surface': '#101713',
          'text_primary': '#FFFFFF',
          'text_secondary': '#A8B0AC',
          'border': '#2A332F',
          'on_primary': '#000000',
          'indicator': '#17C984',
        },
        'layout': {
          'template': 'tv-sim-brasil',
          'schema_version': 1,
          'home_order': ['hero', 'exclusives'],
        },
      },
    });

    expect(canal.theme?.version, 3);
    expect(canal.theme?.tokens.surface, '#101713');
    expect(canal.theme?.layoutTemplate, 'tv-sim-brasil');
    expect(canal.theme?.homeOrder.first, 'hero');
    expect(canal.toJson()['theme']['tokens']['primary'], '#17C984');
  });

  test('ignora versão com layout incompatível', () {
    final canal = Canal.fromJson({
      ...baseJson,
      'theme': {
        'version': 1,
        'source': 'manual',
        'tokens': const <String, dynamic>{},
        'layout': {
          'template': 'outro-layout',
          'schema_version': 1,
          'home_order': ['hero'],
        },
      },
    });

    expect(canal.theme, isNull);
  });
}
