import 'dart:typed_data';

import 'package:ai_zhanggui/app.dart';
import 'package:ai_zhanggui/printing/printer.dart';
import 'package:ai_zhanggui/state/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_server.dart';
import 'support/shop_data.dart';

class FakePrinter implements PrinterTransport {
  final sent = <Uint8List>[];
  @override
  Future<void> send(String host, int port, Uint8List bytes) async => sent.add(bytes);
}

Map<String, dynamic> saved(int id, int ticket, {String status = 'credit', int version = 1, int buyerId = 5, String qty = '2'}) {
  final o = orderOut({
    'buyer_id': buyerId,
    'discount': 0,
    'surcharge': 0,
    'paid': status == 'paid' ? 13000 : 0,
    'note': '',
    'lines': [
      {'spec_id': 21, 'sell_unit': 'big', 'qty': qty, 'unit_price': 6500, 'note': '挑大的', 'point_id': 7},
      {'spec_id': 11, 'sell_unit': 'small', 'qty': '3', 'unit_price': 2300, 'note': '', 'point_id': 8},
    ],
  }, id);
  return {...o, 'ticket_no': ticket, 'status': status, 'version': version, 'buyer_name': '四膳鲜'};
}

Future<(FakeServer, FakePrinter)> pump(WidgetTester t) async {
  final s = shopServer();
  final printer = FakePrinter();
  s.on('GET /orders', (r) {
    final st = r.queryParameters['status'];
    final all = [saved(1, 101), saved(2, 102, status: 'paid')];
    return (200, st == null ? all : all.where((o) => o['status'] == st).toList());
  });
  s.on('GET /orders/1', (r) => (200, saved(1, 101)));
  SharedPreferences.setMockInitialValues({...loggedIn, 'printer_host': '192.168.1.80'});
  final prefs = await SharedPreferences.getInstance();
  t.view.physicalSize = const Size(1280, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    ProviderScope(overrides: [prefsProvider.overrideWithValue(prefs), adapterProvider.overrideWithValue(s), printerTransportProvider.overrideWithValue(printer)], child: const AiZhangguiApp()),
  );
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('nav.订单')));
  await t.pumpAndSettle();
  return (s, printer);
}

Future<void> tapKey(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('默认看今天的单：票号、买家、金额、状态', (t) async {
    final (s, _) = await pump(t);
    final q = s.calls.lastWhere((c) => c.path == '/orders').queryParameters;
    final today = DateTime.now();
    final d = '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    expect(q['day_from'], d);
    expect(q['day_to'], d);
    expect(find.byKey(const Key('order.1')), findsOneWidget);
    expect(find.byKey(const Key('order.2')), findsOneWidget);
    expect(find.textContaining('#101'), findsWidgets);
    expect(find.text('赊欠'), findsWidgets);
    expect(find.text('已结'), findsWidgets);
  });

  testWidgets('只看赊欠的', (t) async {
    final (s, _) = await pump(t);
    await tapKey(t, 'filter.credit');
    expect(s.calls.last.queryParameters['status'], 'credit');
    expect(find.byKey(const Key('order.2')), findsNothing);
  });

  testWidgets('点开一张单：明细按收货点分开，重打小票', (t) async {
    final (_, printer) = await pump(t);
    await tapKey(t, 'order.1');
    final detail = find.byKey(const Key('order.detail'));
    expect(find.descendant(of: detail, matching: find.textContaining('天地')), findsWidgets);
    expect(find.descendant(of: detail, matching: find.textContaining('鸡枞')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.textContaining('挑大的')), findsOneWidget);
    await tapKey(t, 'order.reprint');
    expect(printer.sent.length, 1);
  });

  testWidgets('作废：要填原因，作废后显示已作废', (t) async {
    final (s, _) = await pump(t);
    Map? sentBody;
    s.on('POST /orders/1/void', (r) {
      sentBody = r.data as Map;
      s.on('GET /orders', (r) => (200, [saved(1, 101, status: 'void'), saved(2, 102, status: 'paid')]));
      return (200, saved(1, 101, status: 'void'));
    });
    await tapKey(t, 'order.1');
    await tapKey(t, 'order.void');
    await t.enterText(find.byKey(const Key('void.reason')), '开错买家');
    await tapKey(t, 'void.ok');
    expect(sentBody, {'reason': '开错买家'});
    expect(find.descendant(of: find.byKey(const Key('order.detail')), matching: find.text('已作废')), findsOneWidget);
  });

  testWidgets('作废被拒（有还款冲过）：显示服务器的原因', (t) async {
    final (s, _) = await pump(t);
    s.on('POST /orders/1/void', (r) => (409, {'detail': '这张单已经有还款冲过，要先撤销还款才能作废'}));
    await tapKey(t, 'order.1');
    await tapKey(t, 'order.void');
    await t.enterText(find.byKey(const Key('void.reason')), '开错');
    await tapKey(t, 'void.ok');
    expect(find.textContaining('先撤销还款'), findsOneWidget);
  });

  testWidgets('改单：回到收银页编辑，结算时改原单，票号不变', (t) async {
    final (s, _) = await pump(t);
    Map? putBody;
    s.on('PUT /orders/1', (r) {
      putBody = r.data as Map;
      return (200, {...saved(3, 101, version: 2, qty: '5')});
    });
    await tapKey(t, 'order.1');
    await tapKey(t, 'order.edit');
    // 到了收银页，标签写着改单
    expect(find.textContaining('改#101'), findsOneWidget);
    final cart = find.byKey(const Key('cart'));
    expect(find.descendant(of: cart, matching: find.textContaining('天地')), findsWidgets);
    await tapKey(t, 'group.7');
    await tapKey(t, 'line.0');
    await tapKey(t, 'key.5');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'settle');
    await tapKey(t, 'settle.credit');
    expect(putBody!['lines'][0]['qty'], '5');
    expect(putBody!['lines'][0]['point_id'], 7);
    expect(putBody!.containsKey('offline_id'), isFalse);
    expect(find.textContaining('票号 101'), findsOneWidget);
  });

  testWidgets('改单记录：同一个票号的几版', (t) async {
    final (s, _) = await pump(t);
    s.on('GET /orders/ticket/101', (r) => (200, [saved(1, 101, status: 'superseded'), saved(3, 101, version: 2, qty: '5')]));
    await tapKey(t, 'order.1');
    await tapKey(t, 'order.history');
    expect(find.textContaining('第 1 版'), findsOneWidget);
    expect(find.textContaining('第 2 版'), findsOneWidget);
    expect(find.textContaining('已改掉'), findsOneWidget);
  });
}
