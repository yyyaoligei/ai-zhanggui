import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_server.dart';
import 'support/harness.dart';
import 'support/shop_data.dart';

Future<void> tapKey(WidgetTester t, String key) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.pumpAndSettle();
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

Future<void> type(WidgetTester t, String key, String text) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(Key(key)), text);
  await t.pumpAndSettle();
}

/// 金针菇已经补好成本；鸡枞、干香菇没成本（待补）；还有一个下架的。
List<Map<String, dynamic>> list() {
  final ps = [
    for (final p in products)
      {
        ...p,
        'specs': [
          for (final s in p['specs'] as List) {...(s as Map<String, dynamic>)},
        ],
      },
  ];
  for (final s in ps[0]['specs'] as List) {
    (s as Map)['cost_big'] = 20000;
  }
  // 金针菇大包开过单：单位和换算锁住
  ((ps[0]['specs'] as List)[0] as Map)['locked'] = true;
  ps.add({
    'id': 4,
    'name': '旧货',
    'pinyin': 'JH',
    'category_id': 2,
    'graded': false,
    'allow_oversell': true,
    'active': false,
    'specs': [
      {...spec(41, 4, '', '件', '', '1'), 'cost_big': 100},
    ],
  });
  return ps;
}

class Shop {
  Shop(this.s);
  final FakeServer s;
  final puts = <String, Map>{};
  final posts = <String, Map>{};
  Map? query;
}

Future<Shop> open(WidgetTester t) async {
  final s = shopServer();
  final shop = Shop(s);
  final ps = list();
  s.on('GET /products', (r) {
    shop.query = r.queryParameters;
    return (200, ps);
  });
  for (final p in ps) {
    s.on('GET /products/${p['id']}', (r) => (200, p));
    s.on('PUT /products/${p['id']}', (r) {
      shop.puts['/products/${p['id']}'] = r.data as Map;
      return (200, {...p, ...(r.data as Map)}..['specs'] = p['specs']);
    });
  }
  await pumpApp(t, saved: loggedIn, server: s);
  await tapKey(t, 'nav.货品');
  return shop;
}

void main() {
  testWidgets('货品列表：含下架的，按分类筛、按拼音搜、只看待补', (t) async {
    final shop = await open(t);
    expect(shop.query?['include_inactive'], 'true');
    expect(find.byKey(const Key('product.1')), findsOneWidget);
    expect(find.text('已下架'), findsOneWidget);
    // 待补：鸡枞、干香菇没成本
    expect(find.byKey(const Key('product.todo.2')), findsOneWidget);
    expect(find.byKey(const Key('product.todo.1')), findsNothing);

    await tapKey(t, 'cat.2');
    expect(find.byKey(const Key('product.1')), findsNothing);
    expect(find.byKey(const Key('product.3')), findsOneWidget);
    await tapKey(t, 'cat.all');

    await type(t, 'products.search', 'jz');
    expect(find.byKey(const Key('product.1')), findsOneWidget);
    expect(find.byKey(const Key('product.2')), findsOneWidget);
    expect(find.byKey(const Key('product.3')), findsNothing);
    await type(t, 'products.search', '');

    await tapKey(t, 'products.todo');
    expect(find.byKey(const Key('product.1')), findsNothing);
    expect(find.byKey(const Key('product.2')), findsOneWidget);
    expect(find.byKey(const Key('product.3')), findsOneWidget);
    expect(find.textContaining('2 个待补'), findsOneWidget);
  });

  testWidgets('点货品先看详情，点「修改」才进编辑；取消回到详情，保存后也回到详情', (t) async {
    await open(t);
    await tapKey(t, 'product.1');
    expect(find.byKey(const Key('product.detail')), findsOneWidget);
    expect(find.byKey(const Key('product.editor')), findsNothing);
    expect(find.textContaining('1件=10包'), findsWidgets);
    await tapKey(t, 'detail.edit');
    expect(find.byKey(const Key('product.editor')), findsOneWidget);
    await tapKey(t, 'edit.cancel');
    expect(find.byKey(const Key('product.detail')), findsOneWidget);
    await tapKey(t, 'detail.edit');
    await tapKey(t, 'edit.save');
    expect(find.byKey(const Key('product.detail')), findsOneWidget);
  });

  testWidgets('开过单的规格：单位和换算框不能改，详情和编辑都有提示；没开过单的照常', (t) async {
    await open(t);
    await tapKey(t, 'product.1');
    expect(find.textContaining('开过单'), findsOneWidget);
    await tapKey(t, 'detail.edit');
    bool enabled(String k) => t.widget<FTextField>(find.descendant(of: find.byKey(Key(k)), matching: find.byType(FTextField))).enabled;
    for (final k in ['spec.big.0', 'spec.small.0', 'spec.per.0']) {
      expect(enabled(k), false, reason: k);
    }
    expect(enabled('spec.name.0'), true);
    expect(enabled('spec.jin.0'), true);
    expect(enabled('spec.per.1'), true);
    expect(find.textContaining('开过单'), findsOneWidget);
  });

  testWidgets('改换算和默认卖法：别的字段原样带回去', (t) async {
    final shop = await open(t);
    await tapKey(t, 'product.1');
    await tapKey(t, 'detail.edit');
    expect(find.byKey(const Key('product.editor')), findsOneWidget);
    // 大包开过单锁住了，改没开过单的小包
    await type(t, 'spec.per.1', '12');
    await type(t, 'spec.jin.1', '4');
    await tapKey(t, 'spec.def.small.1');
    await tapKey(t, 'edit.save');
    final body = shop.puts['/products/1']!;
    expect(body['name'], '金针菇');
    expect(body['category_id'], 1);
    expect(body['graded'], false);
    expect(body['allow_oversell'], true);
    final specs = body['specs'] as List;
    expect(specs.length, 2);
    expect(specs[0]['id'], 11);
    expect(specs[0]['per_big'], '10');
    expect(specs[0]['cost_big'], 20000);
    expect(specs[1]['id'], 12);
    expect(specs[1]['per_big'], '12');
    expect(specs[1]['small_jin'], '4');
    expect(specs[1]['default_sell'], 'small');
    expect(find.text('保存好了'), findsOneWidget);
  });

  testWidgets('定价公式：当场算出价格；改成本先看哪些价会变，确认才改', (t) async {
    final shop = await open(t);
    Map? preview;
    Map? costPut;
    shop.s.on('POST /specs/21/cost-preview', (r) {
      preview = r.data as Map;
      return (
        200,
        [
          {'where': '默认价', 'pricelist_id': null, 'unit': 'big', 'before': null, 'after': 4800},
          {'where': '连锁店A', 'pricelist_id': 3, 'unit': 'big', 'before': 6500, 'after': 5000},
        ],
      );
    });
    shop.s.on('PUT /specs/21/cost', (r) {
      costPut = r.data as Map;
      return (200, []);
    });
    await tapKey(t, 'product.2');
    await tapKey(t, 'detail.edit');
    await type(t, 'spec.cost.0', '40');
    await tapKey(t, 'spec.bigMode.0.mul');
    await type(t, 'spec.bigValue.0', '1.2');
    expect(find.text('= ¥48'), findsOneWidget);
    await tapKey(t, 'spec.bigRound.0.down');
    await type(t, 'spec.bigValue.0', '1.15');
    expect(find.text('= ¥46'), findsOneWidget);

    await tapKey(t, 'edit.save');
    final specs = shop.puts['/products/2']!['specs'] as List;
    expect(specs[0]['cost_big'], isNull, reason: '成本走「改成本」，先预览');
    expect(specs[0]['big_mode'], 'mul');
    expect(specs[0]['big_value'], '1.15');
    expect(specs[0]['big_round'], 'down');
    expect(preview, {'cost_big': 4000});
    expect(find.text('连锁店A'), findsOneWidget);
    expect(find.text('¥65 → ¥50'), findsOneWidget);
    await tapKey(t, 'cost.ok');
    expect(costPut, {'cost_big': 4000});
  });

  testWidgets('改成本点取消：成本不改，其他照存', (t) async {
    final shop = await open(t);
    var costPut = false;
    shop.s.on(
      'POST /specs/31/cost-preview',
      (r) => (
        200,
        [
          {'where': '默认价', 'pricelist_id': null, 'unit': 'big', 'before': 50000, 'after': 60000},
        ],
      ),
    );
    shop.s.on('PUT /specs/31/cost', (r) {
      costPut = true;
      return (200, []);
    });
    await tapKey(t, 'product.3');
    await tapKey(t, 'detail.edit');
    await type(t, 'spec.cost.0', '500');
    await tapKey(t, 'edit.save');
    expect(shop.puts['/products/3'], isNotNull);
    await tapKey(t, 'cost.cancel');
    expect(costPut, false);
    expect(find.textContaining('成本没改'), findsOneWidget);
  });

  testWidgets('改成本没有价格受影响：直接改，不弹框', (t) async {
    final shop = await open(t);
    Map? costPut;
    shop.s.on('POST /specs/31/cost-preview', (r) => (200, []));
    shop.s.on('PUT /specs/31/cost', (r) {
      costPut = r.data as Map;
      return (200, []);
    });
    await tapKey(t, 'product.3');
    await tapKey(t, 'detail.edit');
    await type(t, 'spec.cost.0', '500');
    await tapKey(t, 'edit.save');
    expect(find.byKey(const Key('cost.ok')), findsNothing);
    expect(costPut, {'cost_big': 50000});
  });

  testWidgets('新增货品：品名必填，可以当场加分类，带期初库存', (t) async {
    final shop = await open(t);
    Map? catBody;
    Map? body;
    shop.s.on('POST /categories', (r) {
      catBody = r.data as Map;
      return (200, {'id': 3, 'name': '鲜菇', 'sort': 0});
    });
    shop.s.on('POST /products', (r) {
      body = r.data as Map;
      return (
        200,
        {
          'id': 9,
          'name': '白玉菇',
          'pinyin': 'BYG',
          'category_id': 3,
          'graded': false,
          'allow_oversell': true,
          'active': true,
          'specs': [spec(91, 9, '', '件', '包', '8')],
        },
      );
    });
    shop.s.on(
      'GET /products/9',
      (r) => (
        200,
        {
          'id': 9,
          'name': '白玉菇',
          'pinyin': 'BYG',
          'category_id': 3,
          'graded': false,
          'allow_oversell': true,
          'active': true,
          'specs': [spec(91, 9, '', '件', '包', '8')],
        },
      ),
    );
    await tapKey(t, 'products.add');
    await tapKey(t, 'edit.save');
    expect(find.text('品名要填'), findsOneWidget);
    await type(t, 'edit.name', '白玉菇');
    await tapKey(t, 'edit.cat.new');
    await t.enterText(find.byKey(const Key('newcat.name')), '鲜菇');
    await tapKey(t, 'newcat.ok');
    expect(catBody, {'name': '鲜菇', 'sort': 0});
    await type(t, 'spec.big.0', '件');
    await type(t, 'spec.small.0', '包');
    await tapKey(t, 'edit.save');
    expect(find.textContaining('1件=几包'), findsWidgets);
    await type(t, 'spec.per.0', '8');
    await tapKey(t, 'spec.def.small.0');
    await type(t, 'spec.cost.0', '64');
    await type(t, 'spec.stock.0', '16');
    await tapKey(t, 'edit.save');
    expect(body!['name'], '白玉菇');
    expect(body!['category_id'], 3);
    final s0 = (body!['specs'] as List)[0] as Map;
    expect(s0['id'], isNull);
    expect(s0['big_unit'], '件');
    expect(s0['small_unit'], '包');
    expect(s0['per_big'], '8');
    expect(s0['default_sell'], 'small');
    expect(s0['cost_big'], 6400);
    expect(s0['opening_stock'], '16');
  });

  testWidgets('规格：新加的可以删掉，原有的只能停用', (t) async {
    final shop = await open(t);
    await tapKey(t, 'product.1');
    await tapKey(t, 'detail.edit');
    await tapKey(t, 'spec.add');
    expect(find.byKey(const Key('spec.big.2')), findsOneWidget);
    await tapKey(t, 'spec.remove.2');
    expect(find.byKey(const Key('spec.big.2')), findsNothing);
    await tapKey(t, 'spec.remove.1');
    expect(find.text('已停用'), findsOneWidget);
    await tapKey(t, 'spec.add');
    await type(t, 'spec.name.2', '散装');
    await type(t, 'spec.big.2', '斤');
    await tapKey(t, 'edit.save');
    final specs = shop.puts['/products/1']!['specs'] as List;
    expect(specs.length, 3);
    expect(specs[1]['id'], 12);
    expect(specs[1]['active'], false);
    expect(specs[2]['id'], isNull);
    expect(specs[2]['name'], '散装');
    expect(specs[2]['big_unit'], '斤');
    expect(specs[2]['small_unit'], '');
  });

  testWidgets('下架货品：软删，active = false', (t) async {
    final shop = await open(t);
    await tapKey(t, 'product.2');
    await tapKey(t, 'detail.edit');
    await tapKey(t, 'edit.active');
    await tapKey(t, 'edit.save');
    expect(shop.puts['/products/2']!['active'], false);
  });

  testWidgets('保存后马上显示服务器上的最新数据（含改过的成本），左边列表也跟着变', (t) async {
    final shop = await open(t);
    var costSaved = false;
    shop.s.on('POST /specs/31/cost-preview', (r) => (200, []));
    shop.s.on('PUT /specs/31/cost', (r) {
      costSaved = true;
      return (200, []);
    });
    final fresh = {
      ...products[2],
      'specs': [
        {...(products[2]['specs'] as List)[0] as Map<String, dynamic>, 'per_big': '25', 'cost_big': 50000},
      ],
    };
    shop.s.on('GET /products/3', (r) => (200, costSaved ? fresh : products[2]));
    await tapKey(t, 'product.3');
    await tapKey(t, 'detail.edit');
    await type(t, 'spec.per.0', '25');
    await type(t, 'spec.cost.0', '500');
    // 服务器列表：保存后返回新数据
    shop.s.on('GET /products', (r) => (200, [products[0], products[1], fresh]));
    await tapKey(t, 'edit.save');
    expect(costSaved, true);
    expect(find.byKey(const Key('product.detail')), findsOneWidget);
    expect(find.textContaining('¥500/件'), findsWidgets);
    expect(find.text('1件=25斤'), findsNWidgets(2)); // 左边列表 + 右边详情
    expect(find.byKey(const Key('product.todo.3')), findsNothing);
  });
}
