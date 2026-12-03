import 'package:apptvsim/app/router/app_router.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('usuário autenticado pode abrir qualquer canal', () {
    expect(
      authenticationRedirectFor(isAuthenticated: true, location: '/main'),
      isNull,
    );
  });

  test('visitante não pode abrir nenhum canal sem autenticação', () {
    expect(
      authenticationRedirectFor(isAuthenticated: false, location: '/main'),
      '/login',
    );
  });

  test('visitante no launcher é enviado ao login', () {
    expect(
      authenticationRedirectFor(isAuthenticated: false, location: '/welcome'),
      '/login',
    );
  });

  test('visitante pode continuar na tela de login', () {
    expect(
      authenticationRedirectFor(isAuthenticated: false, location: '/login'),
      isNull,
    );
  });

  test('usuário autenticado sai do login para o canal principal', () {
    expect(
      authenticationRedirectFor(isAuthenticated: true, location: '/login'),
      '/main',
    );
  });
}
