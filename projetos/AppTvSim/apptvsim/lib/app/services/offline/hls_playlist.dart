/// Leitura mínima de HLS para download offline: playlists de mídia com
/// segmentos MPEG-TS sem criptografia, o formato do Player TV Sim.
class HlsFormatException implements Exception {
  const HlsFormatException(this.reason);
  final String reason;
  @override
  String toString() => 'HlsFormatException: $reason';
}

class HlsMediaPlaylist {
  const HlsMediaPlaylist({required this.segmentUrls, required this.localText});

  /// URLs absolutas dos segmentos, na ordem da playlist.
  final List<Uri> segmentUrls;

  /// Playlist equivalente apontando para arquivos locais `seg_00000.ts`.
  final String localText;

  static String segmentFileName(int index) =>
      'seg_${index.toString().padLeft(5, '0')}.ts';
}

class HlsPlaylist {
  HlsPlaylist._();

  static bool isMaster(String text) => text.contains('#EXT-X-STREAM-INF');

  /// Escolhe a variante de um master pela altura pedida (lado menor do
  /// RESOLUTION), como o backend faz; sem correspondência, a menor.
  static Uri selectVariant(String text, Uri masterUrl, String quality) {
    final target = int.tryParse(quality.replaceAll('p', '')) ?? 720;
    final variants = <int, Uri>{};
    int? pending;
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.startsWith('#EXT-X-STREAM-INF:')) {
        final match = RegExp(r'RESOLUTION=(\d+)x(\d+)').firstMatch(line);
        pending = match == null
            ? 0
            : [
                int.parse(match.group(1)!),
                int.parse(match.group(2)!),
              ].reduce((a, b) => a < b ? a : b);
      } else if (line.isNotEmpty && !line.startsWith('#') && pending != null) {
        variants[pending] = _resolve(masterUrl, line);
        pending = null;
      }
    }
    if (variants.isEmpty) {
      throw const HlsFormatException('master sem variantes');
    }
    final heights = variants.keys.toList()..sort();
    final fitting = heights.where((height) => height <= target);
    return variants[fitting.isEmpty ? heights.first : fitting.last]!;
  }

  static HlsMediaPlaylist parseMedia(String text, Uri playlistUrl) {
    final lines = text.split(RegExp(r'\r?\n'));
    if (lines.isEmpty || lines.first.trim() != '#EXTM3U') {
      throw const HlsFormatException('não é uma playlist HLS');
    }
    final segments = <Uri>[];
    final local = StringBuffer();
    var sawEnd = false;
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#EXT-X-STREAM-INF')) {
        throw const HlsFormatException('esperada playlist de mídia');
      }
      if (line.startsWith('#EXT-X-KEY') && !line.contains('METHOD=NONE')) {
        throw const HlsFormatException('mídia criptografada');
      }
      if (line.startsWith('#EXT-X-MAP')) {
        throw const HlsFormatException('segmentos fMP4 não suportados');
      }
      if (line == '#EXT-X-ENDLIST') sawEnd = true;
      if (line.startsWith('#')) {
        local.writeln(line);
        continue;
      }
      local.writeln(HlsMediaPlaylist.segmentFileName(segments.length));
      segments.add(_resolve(playlistUrl, line));
    }
    if (segments.isEmpty) throw const HlsFormatException('sem segmentos');
    // Transmissão ao vivo não tem fim definido; VOD baixado precisa dele.
    if (!sawEnd) throw const HlsFormatException('playlist sem fim (ao vivo)');
    return HlsMediaPlaylist(segmentUrls: segments, localText: local.toString());
  }

  /// Resolve relativo à playlist e propaga a assinatura (query) do Player
  /// quando o segmento do mesmo host não traz a sua.
  static Uri _resolve(Uri base, String reference) {
    final uri = base.resolve(reference);
    if (uri.host == base.host && uri.query.isEmpty && base.query.isNotEmpty) {
      return uri.replace(query: base.query);
    }
    return uri;
  }
}
