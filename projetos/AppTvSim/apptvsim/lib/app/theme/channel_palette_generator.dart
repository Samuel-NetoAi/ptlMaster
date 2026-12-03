import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Paleta pronta para ser persistida no cadastro de um canal.
@immutable
class ChannelGeneratedPalette {
  const ChannelGeneratedPalette({
    required this.representative,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.border,
    required this.onPrimary,
    required this.indicator,
    required this.usedFallback,
  });

  final Color representative;
  final Color primary;
  final Color secondary;
  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;
  final Color border;
  final Color onPrimary;
  final Color indicator;
  final bool usedFallback;

  /// Formato compatível com os tokens de tema já usados pelos tenants.
  Map<String, String> toThemeHex() => {
    'primary': ChannelPaletteGenerator.toHex(primary),
    'secondary': ChannelPaletteGenerator.toHex(secondary),
    'background': ChannelPaletteGenerator.toHex(background),
    'surface': ChannelPaletteGenerator.toHex(surface),
    'textPrimary': ChannelPaletteGenerator.toHex(textPrimary),
    'textSecondary': ChannelPaletteGenerator.toHex(textSecondary),
    'border': ChannelPaletteGenerator.toHex(border),
    'onPrimary': ChannelPaletteGenerator.toHex(onPrimary),
    'indicator': ChannelPaletteGenerator.toHex(indicator),
  };
}

/// Extrai e deriva a identidade visual de uma logo.
///
/// Deve ser chamado no cadastro/publicação e o resultado deve ser persistido.
/// O aplicativo consumidor continua apenas lendo os tokens já calculados.
abstract final class ChannelPaletteGenerator {
  static const _minimumAlpha = 128;
  static const _minimumSaturation = 0.18;
  static const _minimumValue = 0.12;
  static const _maximumWhiteValue = 0.96;
  static const _maximumWhiteSaturation = 0.24;
  static const _maximumSampledPixels = 65536;

  /// Decodifica um asset com amostragem limitada para não processar imagens de
  /// cadastro em resolução integral.
  static Future<ChannelGeneratedPalette> fromAsset({
    required AssetBundle bundle,
    required String asset,
    required Color fallbackColor,
  }) async {
    try {
      final data = await bundle.load(asset);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 128);
      final frame = await codec.getNextFrame();
      try {
        final rgba = await frame.image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        if (rgba == null) {
          return fromRgba(const [], fallbackColor: fallbackColor);
        }
        return fromRgba(
          rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
          fallbackColor: fallbackColor,
        );
      } finally {
        frame.image.dispose();
        codec.dispose();
      }
    } on Object {
      return fromRgba(const [], fallbackColor: fallbackColor);
    }
  }

  /// Entrada pura e testável para pixels RGBA (8 bits por canal).
  static ChannelGeneratedPalette fromRgba(
    List<int> rgba, {
    required Color fallbackColor,
  }) {
    if (rgba.length % 4 != 0) {
      throw ArgumentError.value(
        rgba.length,
        'rgba.length',
        'A sequência deve conter grupos completos de quatro canais.',
      );
    }

    final extracted = _extractRepresentative(rgba);
    final representative = extracted ?? _opaque(fallbackColor);
    return _derive(representative, usedFallback: extracted == null);
  }

  static Color? _extractRepresentative(List<int> rgba) {
    if (rgba.isEmpty) return null;
    final pixelCount = rgba.length ~/ 4;
    final stride = pixelCount > _maximumSampledPixels
        ? (pixelCount / _maximumSampledPixels).ceil()
        : 1;
    final buckets = <int, _ColorBucket>{};

    for (var pixel = 0; pixel < pixelCount; pixel += stride) {
      final offset = pixel * 4;
      final alpha = rgba[offset + 3];
      if (alpha < _minimumAlpha) continue;

      final red = rgba[offset].clamp(0, 255);
      final green = rgba[offset + 1].clamp(0, 255);
      final blue = rgba[offset + 2].clamp(0, 255);
      final metrics = _hsvMetrics(red, green, blue);
      if (metrics.value < _minimumValue ||
          metrics.saturation < _minimumSaturation ||
          (metrics.value > _maximumWhiteValue &&
              metrics.saturation < _maximumWhiteSaturation)) {
        continue;
      }

      // Quantização em 4 bits agrupa pequenas diferenças de antialiasing e
      // compressão sem fundir cores de marca realmente distintas.
      final key = (red >> 4) << 8 | (green >> 4) << 4 | (blue >> 4);
      final bucket = buckets.putIfAbsent(key, _ColorBucket.new);
      bucket
        ..red += red
        ..green += green
        ..blue += blue
        ..count += 1
        ..score += 0.55 + metrics.saturation * 0.45;
    }

    if (buckets.isEmpty) return null;
    final selected = buckets.values.reduce(
      (best, candidate) => candidate.score > best.score ? candidate : best,
    );
    return Color.fromARGB(
      255,
      (selected.red / selected.count).round(),
      (selected.green / selected.count).round(),
      (selected.blue / selected.count).round(),
    );
  }

  static ChannelGeneratedPalette _derive(
    Color representative, {
    required bool usedFallback,
  }) {
    final brand = HSLColor.fromColor(representative);
    final saturation = brand.saturation < 0.12
        ? 0.0
        : brand.saturation.clamp(0.42, 0.88);
    final background = _fromHsl(brand.hue, saturation * 0.22, 0.025);
    final surface = _fromHsl(brand.hue, saturation * 0.2, 0.075);
    final border = _fromHsl(brand.hue, saturation * 0.28, 0.2);
    final initialPrimary = _fromHsl(
      brand.hue,
      saturation,
      brand.lightness.clamp(0.43, 0.62),
    );
    final primary = _ensureContrast(
      initialPrimary,
      background,
      minimumRatio: 3,
    );
    final primaryHsl = HSLColor.fromColor(primary);
    final secondary = _fromHsl(
      primaryHsl.hue,
      (primaryHsl.saturation * 0.78).clamp(0.35, 0.76),
      (primaryHsl.lightness + 0.12).clamp(0.52, 0.74),
    );
    final onPrimary =
        contrastRatio(Colors.black, primary) >=
            contrastRatio(Colors.white, primary)
        ? Colors.black
        : Colors.white;

    return ChannelGeneratedPalette(
      representative: representative,
      primary: primary,
      secondary: secondary,
      background: background,
      surface: surface,
      textPrimary: Colors.white,
      textSecondary: _fromHsl(brand.hue, saturation * 0.1, 0.68),
      border: border,
      onPrimary: onPrimary,
      indicator: primary,
      usedFallback: usedFallback,
    );
  }

  static Color _ensureContrast(
    Color foreground,
    Color background, {
    required double minimumRatio,
  }) {
    if (contrastRatio(foreground, background) >= minimumRatio) {
      return foreground;
    }
    var hsl = HSLColor.fromColor(foreground);
    for (var step = 0; step < 20; step++) {
      hsl = hsl.withLightness((hsl.lightness + 0.025).clamp(0, 1));
      final candidate = hsl.toColor();
      if (contrastRatio(candidate, background) >= minimumRatio) {
        return candidate;
      }
    }
    return Colors.white;
  }

  static double contrastRatio(Color first, Color second) {
    final lighter = first.computeLuminance() >= second.computeLuminance()
        ? first
        : second;
    final darker = identical(lighter, first) ? second : first;
    return (lighter.computeLuminance() + 0.05) /
        (darker.computeLuminance() + 0.05);
  }

  static String toHex(Color color) {
    int channel(double value) => (value * 255).round().clamp(0, 255);
    final red = channel(color.r).toRadixString(16).padLeft(2, '0');
    final green = channel(color.g).toRadixString(16).padLeft(2, '0');
    final blue = channel(color.b).toRadixString(16).padLeft(2, '0');
    return '#${red.toUpperCase()}${green.toUpperCase()}${blue.toUpperCase()}';
  }

  static Color _fromHsl(double hue, double saturation, double lightness) {
    return HSLColor.fromAHSL(
      1,
      hue,
      saturation.clamp(0, 1),
      lightness.clamp(0, 1),
    ).toColor();
  }

  static Color _opaque(Color color) => Color.fromARGB(
    255,
    (color.r * 255).round(),
    (color.g * 255).round(),
    (color.b * 255).round(),
  );

  static _HsvMetrics _hsvMetrics(int red, int green, int blue) {
    final r = red / 255;
    final g = green / 255;
    final b = blue / 255;
    final maximum = [r, g, b].reduce((a, value) => a > value ? a : value);
    final minimum = [r, g, b].reduce((a, value) => a < value ? a : value);
    final saturation = maximum == 0 ? 0.0 : (maximum - minimum) / maximum;
    return _HsvMetrics(saturation: saturation, value: maximum);
  }
}

class _ColorBucket {
  int red = 0;
  int green = 0;
  int blue = 0;
  int count = 0;
  double score = 0;
}

class _HsvMetrics {
  const _HsvMetrics({required this.saturation, required this.value});

  final double saturation;
  final double value;
}
