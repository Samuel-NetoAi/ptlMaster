import '../network/api_config.dart';

/// Somente links públicos reconhecidos; nunca contém URL de mídia ou token.
class SharedContentLink {
  const SharedContentLink({
    required this.id,
    required this.isShort,
    this.canalSlug,
  });
  final String id;
  final bool isShort;
  final String? canalSlug;

  String get route =>
      '${isShort ? '/shorts' : '/content'}/${Uri.encodeComponent(id)}';

  static SharedContentLink? parse(Uri uri) {
    if (uri.scheme != 'https' ||
        uri.host != ApiConfig.shortsPublicHost ||
        uri.hasPort ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    final parts = uri.pathSegments;
    bool valid(String value) => RegExp(r'^[A-Za-z0-9-]+$').hasMatch(value);
    if (parts.length == 2 && parts[0] == 'shorts' && valid(parts[1])) {
      return SharedContentLink(id: parts[1], isShort: true);
    }
    if (parts.length != 4 ||
        parts[0] != 'c' ||
        !valid(parts[1]) ||
        !valid(parts[3])) {
      return null;
    }
    if (parts[2] != 'shorts' && parts[2] != 'content') return null;
    return SharedContentLink(
      id: parts[3],
      isShort: parts[2] == 'shorts',
      canalSlug: parts[1],
    );
  }
}
