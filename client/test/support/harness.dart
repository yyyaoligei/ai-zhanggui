import 'package:ai_zhanggui/app.dart';
import 'package:ai_zhanggui/state/session.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_server.dart';

/// 把整个程序装进测试：假服务器 + 内存里的本地设置，窗口 1280×800。
Future<FakeServer> pumpApp(WidgetTester tester, {Map<String, Object> saved = const {}, FakeServer? server, bool keepPrefs = false}) async {
  server ??= FakeServer();
  if (!keepPrefs) SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      adapterProvider.overrideWithValue(server),
    ],
    child: const AiZhangguiApp(),
  ));
  await tester.pumpAndSettle();
  return server;
}
