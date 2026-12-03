import 'dart:io';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../app/network/api_config.dart';

/// Usuário fechou o seletor nativo sem escolher conta — não é um erro de
/// verdade, quem chama não deve mostrar banner de erro nesse caso.
class SocialSignInCancelled implements Exception {}

/// Isola as chamadas de SDK nativo (Google/Apple) — devolve só o id_token
/// pronto pro backend verificar. `AuthRepository` não sabe nada de SDK
/// nativo, só HTTP + persistência, igual ao fluxo de e-mail/senha já
/// existente. Ver .specs/login-social-google-apple.md.
class SocialSignIn {
  SocialSignIn._();

  static final instance = SocialSignIn._();

  bool _googleInitialized = false;

  Future<String> signInWithGoogle() async {
    if (!_googleInitialized) {
      await GoogleSignIn.instance.initialize(
        clientId: Platform.isIOS ? ApiConfig.googleIosClientId : null,
        serverClientId: const String.fromEnvironment(
          'GOOGLE_SERVER_CLIENT_ID',
          defaultValue: ApiConfig.googleServerClientId,
        ),
      );
      _googleInitialized = true;
    }

    try {
      final account = await GoogleSignIn.instance.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw Exception('Google não retornou um id_token.');
      }
      return idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw SocialSignInCancelled();
      }
      rethrow;
    }
  }

  Future<String> signInWithApple() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final idToken = credential.identityToken;
      if (idToken == null) {
        throw Exception('Apple não retornou um identityToken.');
      }
      return idToken;
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) {
        throw SocialSignInCancelled();
      }
      rethrow;
    }
  }
}
