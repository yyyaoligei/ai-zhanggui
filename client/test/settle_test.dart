import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_server.dart';
import 'support/harness.dart';
import 'support/shop_data.dart';

Future<void> tapKey(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

Future<void> addItem(WidgetTester t, String product, String qty) async {
  await tapKey(t, product);
  for (final c in qty.split('')) {
    await tapKey(t, 'key.$c');
  }
  await tapKey(t, 'key.ok');
}

Future<FakeServer> openSettle(WidgetTester t, {String? buyer, List<Map<String, dynamic>>? bodies}) async {
  final s = shopServer();
  var no = 100;
  s.on('POST /orders', (r) {
    bodies?.add(Map<String, dynamic>.from(r.data is String ? jsonDecode(r.data as String) as Map : r.data as Map));
    no++;
    return (200, {'id': no, 'ticket_no': no, 'version': 1, 'status': 'credit'});
  });
  await pumpApp(t, saved: loggedIn, server: s);
  if (buyer != null) {
    await tapKey(t, 'buyer.change');
    await tapKey(t, 'buyer.pick.$buyer');
  }
  await addItem(t, 'product.2', '12.5'); // 鸡枞 12.5 斤
  await tapKey(t, 'settle');
  return s;
}

String textOf(WidgetTester t, String key) => t.widget<Text>(find.byKey(Key(key))).data!;

void main() {
  testWidgets('赊欠买家：显示之前欠和结完一共欠，整单赊欠下单', (t) async {
    final bodies = <Map<String, dynamic>>[];
    await openSettle(t, buyer: '5', bodies: bodies);
    // 四膳鲜报价单 65/斤 × 12.5 = 812.5 → 813
    expect(textOf(t, 'settle.receivable'), '813');
    expect(textOf(t, 'settle.prevDebt'), '350');
    expect(textOf(t, 'settle.debtAfter'), '1,163');
    await tapKey(t, 'settle.credit');
    expect(bodies.single['buyer_id'], 5);
    expect(bodies.single['paid'], 0);
    expect(bodies.single['lines'][0]['qty'], '12.5');
    expect(bodies.single['offline_id'], isNotEmpty);
    expect(find.textContaining('票号 101'), findsOneWidget);
    await tapKey(t, 'done.ok');
    expect(find.descendant(of: find.byKey(const Key('cart')), matching: find.textContaining('鸡枞')), findsNothing);
  });

  testWidgets('现结买家：抹零，输实收，收银', (t) async {
    final bodies = <Map<String, dynamic>>[];
    await openSettle(t, buyer: '6', bodies: bodies); // 王记 现结，鸡枞默认 68 × 12.5 = 850
    expect(textOf(t, 'settle.paidText'), '850');
    await tapKey(t, 'settle.round'); // 抹零 50
    expect(textOf(t, 'settle.receivable'), '800');
    expect(textOf(t, 'settle.paidText'), '800');
    await tapKey(t, 'settle.paid');
    for (final c in '500'.split('')) {
      await tapKey(t, 'skey.$c');
    }
    expect(textOf(t, 'settle.unpaid'), '300');
    await tapKey(t, 'settle.cash');
    expect(bodies.single['discount'], 5000);
    expect(bodies.single['paid'], 50000);
  });

  testWidgets('实收比应收多：拦住，不发请求', (t) async {
    final bodies = <Map<String, dynamic>>[];
    await openSettle(t, buyer: '6', bodies: bodies);
    await tapKey(t, 'settle.paid');
    for (final c in '9000'.split('')) {
      await tapKey(t, 'skey.$c');
    }
    await tapKey(t, 'settle.cash');
    expect(bodies, isEmpty);
    expect(find.textContaining('多收'), findsWidgets);
  });

  testWidgets('打标签两个开关和整单备注一起发过去', (t) async {
    final bodies = <Map<String, dynamic>>[];
    await openSettle(t, buyer: '5', bodies: bodies);
    await tapKey(t, 'settle.label.point');
    await tapKey(t, 'settle.note');
    await t.enterText(find.byKey(const Key('note.input')), '下午送');
    await tapKey(t, 'note.save');
    await tapKey(t, 'settle.credit');
    expect(bodies.single['print_labels'], {'by_item': false, 'by_point': true});
    expect(bodies.single['note'], '下午送');
  });

  testWidgets('服务器报错：显示原因，单子还在', (t) async {
    final s = await openSettle(t, buyer: '5');
    s.on('POST /orders', (r) => (400, {'detail': '第 1 行：货品规格不存在或已停用'}));
    await tapKey(t, 'settle.credit');
    expect(find.textContaining('规格不存在'), findsOneWidget);
    await tapKey(t, 'settle.close');
    expect(find.descendant(of: find.byKey(const Key('cart')), matching: find.textContaining('鸡枞')), findsOneWidget);
  });

  testWidgets('连不上服务器后重试：用同一个编号，不会变成两张单', (t) async {
    final bodies = <Map<String, dynamic>>[];
    final s = await openSettle(t, buyer: '5', bodies: bodies);
    s.offline = true;
    await tapKey(t, 'settle.credit');
    expect(find.textContaining('连不上服务器'), findsOneWidget);
    s.offline = false;
    await tapKey(t, 'settle.credit');
    await tapKey(t, 'done.ok');
    await tapKey(t, 'tab.new');
    // 换个单再开，编号不同
    await addItem(t, 'product.2', '1');
    await tapKey(t, 'settle');
    await tapKey(t, 'settle.cash');
    expect(bodies.length, 2);
    expect(bodies[0]['offline_id'], isNot(bodies[1]['offline_id']));
    final posts = s.calls.where((c) => c.method == 'POST' && c.path == '/orders').toList();
    expect(posts.length, 3); // 断网那次 + 重试 + 第二张单
    expect((posts[0].data as Map)['offline_id'], (posts[1].data as Map)['offline_id']);
  });
}
