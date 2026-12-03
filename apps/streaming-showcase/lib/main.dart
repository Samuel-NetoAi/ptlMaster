import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'demo/demo_library.dart';
import 'demo/showcase_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final library = DemoLibrary(await SharedPreferences.getInstance());
  await library.load();
  runApp(ShowcaseApp(library: library));
}
