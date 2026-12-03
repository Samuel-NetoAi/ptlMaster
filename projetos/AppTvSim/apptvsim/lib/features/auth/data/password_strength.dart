final _hasUppercase = RegExp(r'[A-Z]');
final _hasLowercase = RegExp(r'[a-z]');
final _hasNumber = RegExp(r'\d');
final _hasSymbol = RegExp(r'[^A-Za-z0-9]');

/// Regra de senha forte usada no cadastro e na redefinição de senha:
/// precisa ter ao menos uma maiúscula, uma minúscula, um número e um
/// símbolo (o mínimo de caracteres é checado separadamente por cada tela,
/// já que as mensagens de erro variam).
bool isStrongPassword(String password) {
  return _hasUppercase.hasMatch(password) &&
      _hasLowercase.hasMatch(password) &&
      _hasNumber.hasMatch(password) &&
      _hasSymbol.hasMatch(password);
}
