import 'package:shared_preferences/shared_preferences.dart';
import 'serial_queue.dart';

/// Remembers only an email; passwords belong to the system autofill service.
abstract final class LoginPreferences {
  static final _queue = SerialQueue();
  static const _enabled = 'remember_login_email_v1';
  static const _email = 'remembered_login_email_v1';
  static Future<bool> enabled() async =>
      (await SharedPreferences.getInstance()).getBool(_enabled) ?? false;
  static Future<String?> email() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_enabled) == true ? p.getString(_email) : null;
  }

  static Future<void> setEnabled(bool value, {String? email}) =>
      _queue.run(() async {
        final p = await SharedPreferences.getInstance();
        await p.setBool(_enabled, value);
        if (!value) {
          await p.remove(_email);
        } else if (email != null && email.trim().isNotEmpty) {
          await p.setString(_email, email.trim());
        }
      });
}
