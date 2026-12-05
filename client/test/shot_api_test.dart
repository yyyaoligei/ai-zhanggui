import 'dart:convert';
import 'dart:io';

import 'package:ai_zhanggui/app.dart';
import 'package:ai_zhanggui/dev/shot_api.dart';
import 'package:ai_zhanggui/screens/shell.dart';
import 'package:ai_zhanggui/state/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';

void main() {
  Future<ShotApi> boot(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'server': 'http://x:8000', 'token': 't', 'staff_name': '妈妈', 'staff_role': 'cashier', 'staff_id': 2});
    final prefs = await SharedPreferences.getInstance();
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(overrides: [prefsProvider.overrideWithValue(prefs), adapterProvider.overrideWithValue(FakeServer())]);
    addTearDown(c.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: c, child: const AiZhangguiApp()));
    await tester.pumpAndSettle();
    return ShotApi(c, wait: () => tester.pumpAndSettle());
  }

  testWidgets('截图接口：列出页面、切页', (tester) async {
    final api = await boot(tester);
    expect(api.pages()['current'], '收银');
    expect(await api.go('我的'), isTrue);
    expect(api.pages()['current'], '我的');
    expect(find.text('退出登录'), findsOneWidget);
    expect(await api.go('没这页'), isFalse);
  });

  testWidgets('截图接口：列出 Key、按 Key 点', (tester) async {
    final api = await boot(tester);
    expect(api.keys(), contains('nav.订单'));
    expect(await api.tap('nav.我的'), isTrue);
    expect(api.pages()['current'], '我的');
    expect(await api.tap('没有这个'), isFalse);
  });

  testWidgets('截图接口：截出 PNG', (tester) async {
    final api = await boot(tester);
    final png = await tester.runAsync(() => api.capture());
    expect(png!.sublist(1, 4), [0x50, 0x4E, 0x47]); // "PNG"
  });

  testWidgets('截图接口：HTTP 只听本机，/pages 能读', (tester) async {
    await boot(tester);
    final c = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    await tester.runAsync(() async {
      final server = await startShotServer(c, port: 0, dir: Directory.systemTemp.createTempSync().path);
      addTearDown(() => server?.close(force: true));
      expect(server!.address.isLoopback, isTrue);
      // 第二个绑同一个端口会失败，要自动换一个
      final second = await startShotServer(c, port: server.port, dir: Directory.systemTemp.createTempSync().path);
      addTearDown(() => second?.close(force: true));
      expect(second, isNotNull);
      expect(second!.port, isNot(server.port));
      // flutter_test 默认把 HttpClient 换成假的，这里要真连
      final saved = HttpOverrides.current;
      HttpOverrides.global = null;
      addTearDown(() => HttpOverrides.global = saved);
      final client = HttpClient();
      final res = await (await client.get('127.0.0.1', server.port, '/pages')).close();
      final body = jsonDecode(await res.transform(utf8.decoder).join()) as Map;
      expect(body['current'], '收银');
      client.close();
    });
  });

  test('导航页名字不重复', () {
    final labels = navItems.map((n) => n.label).toList();
    expect(labels.toSet().length, labels.length);
  });
}
