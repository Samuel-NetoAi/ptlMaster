import 'dart:convert';
import '../../../app/services/personal_data_storage.dart';
import '../../canais/data/canal_store.dart';

class FavoriteIntent {
  const FavoriteIntent(this.value, this.version);
  final bool value;
  final String version;
}

class ShortFavoritesState {
  ShortFavoritesState({
    required this.ids,
    required this.pending,
    required this.imported,
  });
  final Set<String> ids;
  final Map<String, FavoriteIntent> pending;
  bool imported;
}

/// Diário atômico por conta/API/canal; aceita a lista legada sem perder dados.
class ShortFavoritesStorage {
  ShortFavoritesStorage._();
  static final instance = ShortFavoritesStorage._();
  int _sequence = 0;
  List<String> _legacy(String? canalId) => [
    'short_favorite_ids_v1_${canalId ?? CanalStore.instance.current?.id ?? 'sem-canal'}',
  ];
  String _version() =>
      '${DateTime.now().microsecondsSinceEpoch}-${_sequence++}';

  ShortFavoritesState _decode(List<String> values) {
    if (values.length == 1 && values.first.startsWith('{')) {
      final json = jsonDecode(values.first) as Map<String, dynamic>;
      return ShortFavoritesState(
        ids: (json['ids'] as List).cast<String>().toSet(),
        imported: json['imported'] == true,
        pending: (json['pending'] as Map<String, dynamic>).map(
          (id, raw) => MapEntry(
            id,
            FavoriteIntent(raw['value'] as bool, raw['version'] as String),
          ),
        ),
      );
    }
    return ShortFavoritesState(
      ids: values.toSet(),
      pending: {},
      imported: false,
    );
  }

  List<String> _encode(ShortFavoritesState state) => [
    jsonEncode({
      'ids': state.ids.toList(),
      'imported': state.imported,
      'pending': state.pending.map(
        (id, intent) =>
            MapEntry(id, {'value': intent.value, 'version': intent.version}),
      ),
    }),
  ];

  Future<ShortFavoritesState> read({String? canalId}) async => _decode(
    await PersonalDataStorage.instance.read(
      'shorts',
      canalId: canalId,
      legacyKeys: _legacy(canalId),
    ),
  );
  Future<ShortFavoritesState> _update(
    void Function(ShortFavoritesState) change, {
    String? canalId,
  }) async => _decode(
    await PersonalDataStorage.instance.update(
      'shorts',
      (values) {
        final state = _decode(values);
        change(state);
        return _encode(state);
      },
      canalId: canalId,
      legacyKeys: _legacy(canalId),
    ),
  );
  Future<Set<String>> getIds() async => (await read()).ids;

  Future<Set<String>> toggle(String shortId, {String? canalId}) async =>
      (await _update((state) {
        final value = !state.ids.contains(shortId);
        value ? state.ids.add(shortId) : state.ids.remove(shortId);
        state.pending[shortId] = FavoriteIntent(value, _version());
      }, canalId: canalId)).ids;

  Future<ShortFavoritesState> prepareSync({required String canalId}) =>
      _update((state) {
        if (state.imported) return;
        for (final id in state.ids) {
          state.pending.putIfAbsent(id, () => FavoriteIntent(true, _version()));
        }
        state.imported = true;
      }, canalId: canalId);

  Future<ShortFavoritesState> mergeRemote(
    Set<String> remote, {
    required String canalId,
  }) => _update((state) {
    state.ids
      ..clear()
      ..addAll(remote);
    for (final entry in state.pending.entries) {
      entry.value.value
          ? state.ids.add(entry.key)
          : state.ids.remove(entry.key);
    }
  }, canalId: canalId);

  Future<void> acknowledge(
    String id,
    String version, {
    required String canalId,
  }) async {
    await _update((state) {
      if (state.pending[id]?.version == version) state.pending.remove(id);
    }, canalId: canalId);
  }

  Future<void> clear() => PersonalDataStorage.instance.clear('shorts');
}
