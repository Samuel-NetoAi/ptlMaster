import '../../../app/services/personal_data_storage.dart';

/// Shorts que o usuário dispensou ("Não tenho interesse") ou denunciou.
/// Ficam ocultos no aparelho na hora, por conta e canal — sem depender da
/// resposta do servidor (que também passa a não mandá-los no feed).
class HiddenShortsStorage {
  HiddenShortsStorage._();

  static final instance = HiddenShortsStorage._();

  static const _kind = 'hidden_shorts';
  static const _limit = 500;

  Future<Set<String>> load() async =>
      (await PersonalDataStorage.instance.read(_kind)).toSet();

  Future<void> hide(String shortId) => PersonalDataStorage.instance.update(
    _kind,
    (ids) =>
        [shortId, ...ids.where((id) => id != shortId)].take(_limit).toList(),
  );

  /// "Desfazer": o vídeo volta a aparecer.
  Future<void> unhide(String shortId) => PersonalDataStorage.instance.update(
    _kind,
    (ids) => ids.where((id) => id != shortId).toList(),
  );
}
