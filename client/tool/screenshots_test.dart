// 给用户看的界面截图（不是自动测试）：
//   flutter test tool/screenshots_test.dart --update-goldens
// 图片输出到 tool/shots/。需要本机装了 Noto Sans CJK 字体。
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/fake_server.dart';
import '../test/support/harness.dart';
import '../test/support/shop_data.dart';

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      if (File(f).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  // 程序里打包的思源黑体
  await load('Source Han Sans SC', [for (final w in ['Regular', 'Medium', 'Bold']) 'assets/fonts/SourceHanSansSC-$w.otf']);
  // forui 的图标（lucide）
  final home = Platform.environment['PUB_CACHE'] ?? '${Platform.environment['HOME']}/.pub-cache';
  final lucide = Directory('$home/hosted/pub.dev').listSync().whereType<Directory>().where((d) => d.path.contains('forui_lucide-')).map((d) => '${d.path}/assets/lucide.ttf');
  await load('packages/forui_lucide/ForuiLucideIcons', lucide.toList());
  final mi = File('/opt/flutter-sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  await load('MaterialIcons', [mi.path]);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('登录页', (tester) async {
    await pumpApp(tester, saved: {'server': 'http://192.168.1.5:8000'});
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/01-登录.png'));
  });

  testWidgets('主界面', (tester) async {
    await pumpApp(tester, saved: {
      'server': 'http://192.168.1.5:8000', 'token': 't', 'staff_name': '妈妈', 'staff_role': 'cashier', 'staff_id': 2,
    }, server: FakeServer());
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/02-主界面-我的.png'));
  });

  Future<void> tap(WidgetTester t, String k) async {
    await t.tap(find.byKey(Key(k)));
    await t.pumpAndSettle();
  }

  testWidgets('收银开单', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tap(t, 'buyer.change');
    await tap(t, 'buyer.pick.6');
    for (final (p, q) in [('product.2', '12.5'), ('product.3', '2')]) {
      await tap(t, p);
      for (final c in q.split('')) {
        await tap(t, 'key.$c');
      }
      await tap(t, 'key.ok');
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/03-收银开单.png'));
    await tap(t, 'product.1');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/04-选规格.png'));
    await tap(t, 'spec.11');
    await tap(t, 'key.3');
    await tap(t, 'note.挑大的');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/05-输数量.png'));
  });

  testWidgets('分收货点', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tap(t, 'buyer.change');
    await tap(t, 'buyer.pick.5');
    for (final (pt, p) in [(7, 'product.2'), (7, 'product.3'), (8, 'product.2')]) {
      await tap(t, 'group.add');
      await tap(t, 'point.pick.$pt');
      await tap(t, p);
      await tap(t, 'key.2');
      await tap(t, 'key.ok');
    }
    await tap(t, 'group.7');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/06-分收货点.png'));
  });

  testWidgets('结算框', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tap(t, 'buyer.change');
    await tap(t, 'buyer.pick.6');
    await tap(t, 'product.2');
    for (final c in '12.5'.split('')) {
      await tap(t, 'key.$c');
    }
    await tap(t, 'key.ok');
    await tap(t, 'settle');
    await tap(t, 'settle.round');
    await tap(t, 'settle.paid');
    for (final c in '500'.split('')) {
      await tap(t, 'skey.$c');
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/07-结算框.png'));
  });

  testWidgets('订单', (t) async {
    final s = shopServer();
    Map<String, dynamic> o(int id, int no, String status, String qty) => {
          ...orderOut({
            'buyer_id': 5, 'discount': 0, 'surcharge': 0, 'paid': status == 'paid' ? 21400 : 0, 'note': '',
            'lines': [
              {'spec_id': 21, 'sell_unit': 'big', 'qty': qty, 'unit_price': 6500, 'note': '挑大的', 'point_id': 7},
              {'spec_id': 11, 'sell_unit': 'small', 'qty': '3', 'unit_price': 2300, 'note': '', 'point_id': 8},
            ],
          }, id),
          'ticket_no': no, 'status': status, 'buyer_name': id == 2 ? '王记饭店' : '四膳鲜',
        };
    s.on('GET /orders', (r) => (200, [o(1, 275631, 'credit', '2'), o(2, 275630, 'paid', '2'), o(3, 275629, 'credit', '5')]));
    await pumpApp(t, saved: loggedIn, server: s);
    await tap(t, 'nav.订单');
    await tap(t, 'order.1');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/08-订单.png'));
  });

  testWidgets('买家', (t) async {
    final s = shopServer();
    s.on('GET /buyers/5/summary', (r) => (200, {
          'buyer': sishanxian, 'debt': 278000, 'oldest_days': 15, 'caixm_old_debt': 165000,
          'unpaid_orders': [
            {'order_id': 97, 'ticket_no': 275597, 'order_date': '2026-11-20', 'receivable': 162400, 'unpaid': 128000, 'days': 15, 'goods': '鸡枞 3件、金针菇(大包) 8包'},
            {'order_id': 105, 'ticket_no': 275605, 'order_date': '2026-11-26', 'receivable': 153000, 'unpaid': 150000, 'days': 9, 'goods': '干香菇 10斤、鸡枞 2件'},
          ],
        }));
    s.on('GET /payments', (r) => (200, [
          {'id': 9, 'buyer_id': 5, 'created_at': '2026-12-01T03:00:00Z', 'amount': 34400, 'discount': 0, 'note': '', 'revoked_at': null,
           'allocations': [{'order_id': 97, 'amount': 34400}], 'to_balance': 0},
        ]));
    s.on('GET /pricelists', (r) => (200, <Object>[]));
    await pumpApp(t, saved: loggedIn, server: s);
    await tap(t, 'nav.买家');
    await tap(t, 'buyer.5');
    await tap(t, 'unpaid.97');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/09-买家.png'));
    await tap(t, 'buyer.pay');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/13-还款.png'));
    await tap(t, 'repay.close');
    s.on('GET /orders', (r) => (200, <Object>[]));
    await tap(t, 'orders.range');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/14-时间范围.png'));
    await tap(t, 'range.all');
    await tap(t, 'orders.filter');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/15-筛选.png'));
  });

  testWidgets('货品', (t) async {
    final s = shopServer();
    final ps = [for (final p in products) {...p, 'specs': [for (final x in p['specs'] as List) {...(x as Map<String, dynamic>)}]}];
    final jzg = ps[0]['specs'] as List;
    jzg[0]..['cost_big'] = 20000..['big_mode'] = 'mul'..['big_value'] = '1.2'..['small_mode'] = 'add'..['small_value'] = '3';
    jzg[1]['cost_big'] = 9000;
    ps.add({'id': 5, 'name': '白玉菇', 'pinyin': 'BYG', 'category_id': 1, 'graded': false, 'allow_oversell': true, 'active': true, 'specs': [
      {...spec(51, 5, '', '件', '包', '1'), 'cost_big': null},
    ]});
    s.on('GET /products', (r) => (200, ps));
    await pumpApp(t, saved: loggedIn, server: s);
    await tap(t, 'nav.货品');
    await tap(t, 'product.1');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/10-货品.png'));
    await tap(t, 'detail.edit');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/12-改货品.png'));
  });

  testWidgets('购物车分收货点', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tap(t, 'buyer.change');
    await tap(t, 'buyer.pick.5');
    for (final k in ['product.2', 'product.3']) {
      await tap(t, k);
      await tap(t, 'key.2');
      await tap(t, 'key.ok');
    }
    await tap(t, 'group.add');
    await tap(t, 'point.pick.7');
    await tap(t, 'product.2');
    await tap(t, 'key.5');
    await tap(t, 'key.ok');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/11-购物车收货点.png'));
  });
}
