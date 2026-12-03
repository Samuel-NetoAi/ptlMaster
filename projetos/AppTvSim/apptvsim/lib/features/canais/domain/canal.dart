/// Um canal/tenant do app — ver `.specs/canais-multi-tenant-painel-inicial.md`.
/// O grid inicial (pré-login) lista os canais públicos ativos; o usuário
/// escolhe um antes de entrar no login, e toda a experiência autenticada
/// passa a operar dentro desse canal (header `X-Canal`).
class Canal {
  const Canal({
    required this.id,
    required this.slug,
    required this.name,
    required this.logoUrl,
    required this.headerLogoUrl,
    required this.color,
    required this.tagline,
    required this.displayOrder,
    this.theme,
  });

  final String id;
  final String slug;
  final String name;
  final String logoUrl;
  final String? headerLogoUrl;
  final String color;
  final String? tagline;
  final int displayOrder;
  final CanalThemeConfiguration? theme;

  factory Canal.fromJson(Map<String, dynamic> json) => Canal(
    id: json['id'] as String,
    slug: json['slug'] as String,
    name: json['name'] as String,
    logoUrl: json['logo_url'] as String,
    headerLogoUrl: json['header_logo_url'] as String?,
    color: json['color'] as String,
    tagline: json['tagline'] as String?,
    displayOrder: json['display_order'] as int,
    theme: CanalThemeConfiguration.tryFromJson(json['theme']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'slug': slug,
    'name': name,
    'logo_url': logoUrl,
    'header_logo_url': headerLogoUrl,
    'color': color,
    'tagline': tagline,
    'display_order': displayOrder,
    'theme': theme?.toJson(),
  };
}

/// Tema versionado publicado pelo painel e aplicado pelo resolvedor global.
/// Dados ausentes ou estruturalmente inválidos são ignorados para manter o
/// fallback seguro da TV Sim Brasil.
class CanalThemeConfiguration {
  const CanalThemeConfiguration({
    required this.version,
    required this.source,
    required this.tokens,
    required this.layoutTemplate,
    required this.layoutSchemaVersion,
    required this.homeOrder,
  });

  final int version;
  final String source;
  final CanalThemeTokens tokens;
  final String layoutTemplate;
  final int layoutSchemaVersion;
  final List<String> homeOrder;

  factory CanalThemeConfiguration.fromJson(Map<String, dynamic> json) {
    final layout = json['layout'] as Map<String, dynamic>;
    return CanalThemeConfiguration(
      version: json['version'] as int,
      source: json['source'] as String,
      tokens: CanalThemeTokens.fromJson(json['tokens'] as Map<String, dynamic>),
      layoutTemplate: layout['template'] as String,
      layoutSchemaVersion: layout['schema_version'] as int,
      homeOrder: List<String>.unmodifiable(
        (layout['home_order'] as List<dynamic>).cast<String>(),
      ),
    );
  }

  static CanalThemeConfiguration? tryFromJson(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    try {
      final configuration = CanalThemeConfiguration.fromJson(value);
      if (configuration.version < 1 ||
          configuration.layoutTemplate != 'tv-sim-brasil' ||
          configuration.layoutSchemaVersion < 1 ||
          configuration.homeOrder.isEmpty ||
          configuration.homeOrder.first != 'hero') {
        return null;
      }
      return configuration;
    } on Object {
      return null;
    }
  }

  Map<String, dynamic> toJson() => {
    'version': version,
    'source': source,
    'tokens': tokens.toJson(),
    'layout': {
      'template': layoutTemplate,
      'schema_version': layoutSchemaVersion,
      'home_order': homeOrder,
    },
  };
}

class CanalThemeTokens {
  const CanalThemeTokens({
    required this.primary,
    required this.secondary,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.onPrimary,
    required this.indicator,
  });

  final String primary;
  final String secondary;
  final String background;
  final String surface;
  final String textPrimary;
  final String textSecondary;
  final String border;
  final String onPrimary;
  final String indicator;

  factory CanalThemeTokens.fromJson(Map<String, dynamic> json) =>
      CanalThemeTokens(
        primary: json['primary'] as String,
        secondary: json['secondary'] as String,
        background: json['background'] as String,
        surface: json['surface'] as String,
        textPrimary: json['text_primary'] as String,
        textSecondary: json['text_secondary'] as String,
        border: json['border'] as String,
        onPrimary: json['on_primary'] as String,
        indicator: json['indicator'] as String,
      );

  Map<String, dynamic> toJson() => {
    'primary': primary,
    'secondary': secondary,
    'background': background,
    'surface': surface,
    'text_primary': textPrimary,
    'text_secondary': textSecondary,
    'border': border,
    'on_primary': onPrimary,
    'indicator': indicator,
  };
}

/// Resultado de `GET /resolve/content/{uuid}` — a que canal um conteúdo
/// compartilhado por link antigo (sem slug no path) pertence.
class ResolvedContent {
  const ResolvedContent({required this.type, required this.canal});

  final String type;
  final Canal canal;

  factory ResolvedContent.fromJson(Map<String, dynamic> json) =>
      ResolvedContent(
        type: json['type'] as String,
        canal: Canal.fromJson(json['canal'] as Map<String, dynamic>),
      );
}
