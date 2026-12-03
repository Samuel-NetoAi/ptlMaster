import 'dart:async';
import 'package:dio/dio.dart';
import '../../../app/network/api_client.dart';
import '../../../app/services/auth_storage.dart';
import '../../../app/services/session_service.dart';
import '../../canais/data/canal_store.dart';
import 'short_favorites_storage.dart';

class ShortFavoritesRepository {
  ShortFavoritesRepository({Dio? dio}) : _client = dio;
  static final instance = ShortFavoritesRepository();
  final Dio? _client;
  final _syncs = <String, Future<void>>{};
  final _changes = StreamController<String>.broadcast();
  Stream<String> get changes => _changes.stream;
  final _storage = ShortFavoritesStorage.instance;

  Future<Set<String>> getIds() async {
    final ids = await _storage.getIds();
    unawaited(sync());
    return ids;
  }

  Future<Set<String>> toggle(String id) async {
    final revision = SessionService.instance.revision;
    final canalId = CanalStore.instance.current?.id;
    final ids = await _storage.toggle(id, canalId: canalId);
    if (SessionService.instance.isCurrent(revision)) {
      unawaited(sync(canalId: canalId));
    }
    return ids;
  }

  Future<void> sync({String? canalId}) {
    final channel = canalId ?? CanalStore.instance.current?.id;
    if (channel == null || SessionService.instance.isEnding) {
      return Future.value();
    }
    final revision = SessionService.instance.revision;
    final key = '$revision:$channel';
    return _syncs[key] ??= _sync(channel, revision).whenComplete(() {
      _syncs.remove(key);
    });
  }

  Future<void> _sync(String channel, int revision) async {
    bool current() => SessionService.instance.isCurrent(revision);
    try {
      if (!await AuthStorage.instance.hasToken() || !current()) return;
      final dio = _client ?? ApiClient.instance.dio;
      final options = Options(
        headers: {'X-Canal': channel},
        extra: {'sessionRevision': revision, 'skipCanal': true},
      );
      await _storage.prepareSync(canalId: channel);
      if (!current()) return;
      final response = await dio.get('/shorts/favorites', options: options);
      if (!current()) return;
      final body = response.data;
      if (body is! Map ||
          body['meta'] is! Map ||
          body['meta']['favorites_version'] != 1 ||
          body['data'] is! List ||
          !(body['data'] as List).every((id) => id is String)) {
        return;
      }
      final before = (await _storage.read(canalId: channel)).ids;
      if (!current()) return;
      final merged = await _storage.mergeRemote(
        (body['data'] as List).cast<String>().toSet(),
        canalId: channel,
      );
      if (!current()) return;
      if (before.length != merged.ids.length ||
          !before.containsAll(merged.ids)) {
        _changes.add(channel);
      }
      // Reler após cada resposta: uma confirmação antiga nunca apaga uma nova intenção.
      final attempted = <String>{};
      while (current()) {
        final pending = (await _storage.read(canalId: channel)).pending;
        if (!current() || pending.isEmpty) return;
        final candidates = pending.entries.where(
          (entry) => !attempted.contains('${entry.key}:${entry.value.version}'),
        );
        if (candidates.isEmpty) return;
        final entry = candidates.first;
        attempted.add('${entry.key}:${entry.value.version}');
        final path = '/shorts/${Uri.encodeComponent(entry.key)}/favorite';
        late Response<dynamic> result;
        try {
          result = entry.value.value
              ? await dio.put(path, options: options)
              : await dio.delete(path, options: options);
        } on DioException catch (error) {
          // Um short indisponível não bloqueia os demais favoritos.
          if (error.response?.statusCode == 404) continue;
          rethrow;
        }
        if (!current()) return;
        if (result.data is! Map ||
            result.data['data'] is! Map ||
            result.data['data']['favorite'] != entry.value.value) {
          return;
        }
        await _storage.acknowledge(
          entry.key,
          entry.value.version,
          canalId: channel,
        );
      }
    } catch (_) {
      // Servidor antigo, offline ou erro: preserva ids e diário para a próxima tentativa.
    }
  }
}
