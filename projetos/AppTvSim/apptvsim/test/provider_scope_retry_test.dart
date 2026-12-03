import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retry desligado (mesma config de app.dart) não re-tenta provider que '
      'falha', () async {
    var callCount = 0;
    final provider = FutureProvider<int>((ref) {
      callCount++;
      throw Exception('falha simulada');
    });

    final container = ProviderContainer(
      // Mesma config de AppTvSimApp (lib/app/app.dart) — os repositórios
      // já fazem o próprio fallback (mock/cache local), retry automático
      // por cima seria redundante e esconderia falha real de backend.
      retry: (retryCount, error) => null,
    );
    addTearDown(container.dispose);

    container.listen(provider, (_, _) {});
    // O primeiro retry padrão (se ligado) começaria em ~200ms — espera
    // bem além disso pra dar tempo de um retry acontecer, se fosse ocorrer.
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(callCount, 1);
  });

  test(
    'sem override, o retry padrão do Riverpod 3 re-tenta automaticamente '
    '(controle: prova que o teste acima detectaria retry se ele ocorresse)',
    () async {
      var callCount = 0;
      final provider = FutureProvider<int>((ref) {
        callCount++;
        throw Exception('falha simulada');
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      container.listen(provider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 500));

      expect(callCount, greaterThan(1));
    },
  );
}
