import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';
import 'support/harness.dart';

FakeServer serverWithLogin() {
  final s = FakeServer();
  s.on('POST /auth/login', (req) {
    final b = req.data as Map;
    if (b['name'] == '妈妈' && b['pin'] == '5678') {
      return (200, {'token': 'tok', 'staff_id': 2, 'name': '妈妈', 'role': 'cashier'});
    }
    return (401, {'detail': '名字或密码不对'});
  });
  return s;
}

Future<void> fillLogin(WidgetTester tester, String name, String pin) async {
  await tester.enterText(find.byKey(const Key('login.server')), 'http://192.168.1.5:8000');
  await tester.enterText(find.byKey(const Key('login.name')), name);
  await tester.enterText(find.byKey(const Key('login.pin')), pin);
  await tester.tap(find.byKey(const Key('login.submit')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('没登录过：打开就是登录页', (tester) async {
    await pumpApp(tester);
    expect(find.byKey(const Key('login.submit')), findsOneWidget);
  });

  testWidgets('密码错：留在登录页，显示服务器给的原因', (tester) async {
    await pumpApp(tester, server: serverWithLogin());
    await fillLogin(tester, '妈妈', '0000');
    expect(find.text('名字或密码不对'), findsOneWidget);
    expect(find.byKey(const Key('login.submit')), findsOneWidget);
  });

  testWidgets('密码不是 4 位数字：不发请求，直接提示', (tester) async {
    final s = await pumpApp(tester, server: serverWithLogin());
    await fillLogin(tester, '妈妈', '12');
    expect(find.text('密码是 4 位数字'), findsOneWidget);
    expect(s.calls, isEmpty);
  });

  testWidgets('连不上服务器：提示检查地址', (tester) async {
    final s = serverWithLogin()..offline = true;
    await pumpApp(tester, server: s);
    await fillLogin(tester, '妈妈', '5678');
    expect(find.textContaining('连不上服务器'), findsOneWidget);
  });

  testWidgets('登录成功：进主界面，左边是导航，记住登录', (tester) async {
    await pumpApp(tester, server: serverWithLogin());
    await fillLogin(tester, '妈妈', '5678');
    for (final t in ['收银', '识图', '订单', '买家', '货品', '入库', '统计', '我的']) {
      expect(find.descendant(of: find.byKey(const Key('nav')), matching: find.text(t)), findsOneWidget, reason: t);
    }
    expect(find.textContaining('妈妈'), findsWidgets);
  });

  testWidgets('上次登录过：直接进主界面', (tester) async {
    await pumpApp(tester, saved: {
      'server': 'http://192.168.1.5:8000',
      'token': 'tok',
      'staff_name': '妈妈',
      'staff_role': 'cashier',
      'staff_id': 2,
    });
    expect(find.text('收银'), findsOneWidget);
    expect(find.byKey(const Key('login.submit')), findsNothing);
  });

  testWidgets('在「我的」里退出登录，回到登录页，服务器地址还在', (tester) async {
    await pumpApp(tester, server: serverWithLogin());
    await fillLogin(tester, '妈妈', '5678');
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('me.logout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login.submit')), findsOneWidget);
    final field = tester.widget<EditableText>(find.descendant(of: find.byKey(const Key('login.server')), matching: find.byType(EditableText)));
    expect(field.controller.text, 'http://192.168.1.5:8000');
  });
}
