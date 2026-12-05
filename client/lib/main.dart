import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'dev/shot_api.dart';
import 'state/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs)]);
  // 开发预览版才开截图接口，正式版不带
  if (kDebugMode && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
    startShotServer(container);
  }
  runApp(UncontrolledProviderScope(container: container, child: const AiZhangguiApp()));
}
