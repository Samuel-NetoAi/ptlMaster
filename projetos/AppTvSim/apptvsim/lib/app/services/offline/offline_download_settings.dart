import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferências de download do aparelho (não da conta): o espaço em disco e a
/// rede são do aparelho. Padrões decididos pelo usuário: 720p e só Wi-Fi.
class OfflineDownloadSettings extends ChangeNotifier {
  OfflineDownloadSettings._();
  static final instance = OfflineDownloadSettings._();

  static const qualities = ['480p', '720p', '1080p'];
  static const defaultQuality = '720p';
  static const _qualityKey = 'offline_download_quality_v1';
  static const _wifiKey = 'offline_download_wifi_only_v1';

  /// Megabytes por minuto medidos no Player TV Sim em 17/11/2026
  /// (≈0,7 / 1,4 / 2,3 GB por hora). Só para estimativa exibida ao usuário.
  static const _megabytesPerMinute = {'480p': 12, '720p': 23, '1080p': 39};

  static int estimateMegabytes(String quality, int minutes) =>
      (_megabytesPerMinute[quality] ?? 23) * minutes;

  static String formatSize(int megabytes) {
    if (megabytes < 1000) return '$megabytes MB';
    final gigabytes = megabytes / 1000;
    return '${gigabytes.toStringAsFixed(gigabytes < 10 ? 1 : 0).replaceAll('.', ',')} GB';
  }

  Future<String> quality() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_qualityKey);
    return qualities.contains(value) ? value! : defaultQuality;
  }

  Future<bool> wifiOnly() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_wifiKey) ?? true;
  }

  Future<void> setQuality(String quality) async {
    if (!qualities.contains(quality)) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_qualityKey, quality);
    notifyListeners();
  }

  Future<void> setWifiOnly(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wifiKey, value);
    notifyListeners();
  }
}
