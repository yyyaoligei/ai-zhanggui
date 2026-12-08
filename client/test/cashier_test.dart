import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';
import 'support/shop_data.dart';

Future<void> tapKey(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

Future<void> typeKeys(WidgetTester t, String s) async {
  for (final c in s.split('')) {
    await tapKey(t, 'key.$c');
  }
}

Finder inCart(String text) => find.descendant(of: find.byKey(const Key('cart')), matching: find.textContaining(text));

Future<void> pickBuyer(WidgetTester t, String id) async {
  await tapKey(t, 'buyer.change');
  await tapKey(t, 'buyer.pick.$id');
}

void main() {
  testWidgets('拼音首字母搜：JZ 搜出 鸡枞 和 金针菇，GXG 只搜出干香菇', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await t.enterText(find.byKey(const Key('search')), 'jz');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('product.1')), findsOneWidget);
    expect(find.byKey(const Key('product.2')), findsOneWidget);
    expect(find.byKey(const Key('product.3')), findsNothing);
    await t.enterText(find.byKey(const Key('search')), '香菇');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('product.3')), findsOneWidget);
    expect(find.byKey(const Key('product.1')), findsNothing);
  });

  testWidgets('单子标签：只有一张不带编号；同名的有几张才编号 临时客户1、临时客户2', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    expect(find.byKey(const Key('tab.label.0')), findsOneWidget);
    String label(int i) => t.widget<Text>(find.byKey(Key('tab.label.$i'))).data!;
    expect(label(0), '临时客户');
    await tapKey(t, 'tab.new');
    expect(label(0), '临时客户1');
    expect(label(1), '临时客户2');
    await pickBuyer(t, '5');
    expect(label(0), '临时客户');
    expect(label(1), '四膳鲜');
  });

  testWidgets('分类筛选', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'cat.2');
    expect(find.byKey(const Key('product.1')), findsNothing);
    expect(find.byKey(const Key('product.3')), findsOneWidget);
    await tapKey(t, 'cat.all');
    expect(find.byKey(const Key('product.1')), findsOneWidget);
  });

  testWidgets('点单规格货品：加进购物车，右边变键盘，输 12.5 确定', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    expect(find.byKey(const Key('key.7')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('product.2')), matching: find.text('录入中')), findsOneWidget);
    await typeKeys(t, '12.5');
    await tapKey(t, 'key.ok');
    expect(find.text('录入中'), findsNothing);
    expect(find.byKey(const Key('key.7')), findsNothing);
    expect(inCart('12.5 斤'), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('cart.total'))).data, '¥850');
  });

  testWidgets('多规格货品弹出选规格：名称、换算、默认价（按开单默认的单位）', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.1');
    expect(find.byKey(const Key('spec.11')), findsOneWidget);
    expect(find.text('1件=10包 · 1包=5斤'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('specPicker')), matching: find.text('¥23/包')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('specPicker')), matching: find.text('¥110/件')), findsOneWidget);
    await tapKey(t, 'spec.11');
    // 大包默认按包卖
    expect(find.text('包'), findsWidgets);
    await typeKeys(t, '3');
    await tapKey(t, 'key.ok');
    expect(inCart('金针菇(大包)'), findsOneWidget);
    expect(inCart('3 包'), findsOneWidget);
  });

  testWidgets('选买家：显示欠款和菜小秘旧欠，上次买的规格排在前面并标出，带报价单价', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await pickBuyer(t, '5');
    expect(find.textContaining('四膳鲜'), findsWidgets);
    expect(find.textContaining('¥350'), findsWidgets);
    expect(find.textContaining('菜小秘旧欠 ¥1,650'), findsOneWidget);
    await tapKey(t, 'product.1');
    expect(find.textContaining('上次买的'), findsOneWidget);
    await tapKey(t, 'spec.12');
    await tapKey(t, 'editor.back');
    await tapKey(t, 'product.2');
    expect(find.textContaining('报价单'), findsWidgets);
    await typeKeys(t, '2');
    await tapKey(t, 'key.ok');
    expect(inCart('¥130'), findsWidgets);
  });

  testWidgets('件/包切换后单价跟着换', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.3');
    await typeKeys(t, '2');
    await tapKey(t, 'unit.small');
    await tapKey(t, 'key.ok');
    expect(inCart('2 斤'), findsOneWidget);
  });

  testWidgets('单品备注点一下加上', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await tapKey(t, 'note.挑大的');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(inCart('挑大的'), findsOneWidget);
  });

  testWidgets('买家的第一个收货点：失败可重试，保存后新货自动归组', (t) async {
    final s = shopServer();
    var attempts = 0;
    s.on('POST /buyers/6/points', (r) {
      expect(r.data, {'name': '新库房'});
      attempts++;
      if (attempts == 1) return (503, {'detail': '稍后重试'});
      return (200, {...wangji, 'points': [point(19, '新库房')]});
    });
    await pumpApp(t, saved: loggedIn, server: s);
    await pickBuyer(t, '6');
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.new');
    await tapKey(t, 'point.new.save');
    expect(attempts, 0);
    await t.enterText(find.byKey(const Key('point.new.name')), ' 新库房 ');
    await tapKey(t, 'point.new.save');
    expect(find.text('稍后重试'), findsOneWidget);
    await tapKey(t, 'point.new.save');
    expect(find.byKey(const Key('group.19')), findsOneWidget);
    await tapKey(t, 'product.2');
    await typeKeys(t, '2');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'group.19');
    expect(find.byKey(const Key('line.0')), findsWidgets);
    await tapKey(t, 'group.add');
    expect(t.widget<ListTile>(find.byKey(const Key('point.pick.19'))).selected, isTrue);
  });

  testWidgets('添加收货点：显示当前选项，关闭保留选择，可切回不分收货点', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await pickBuyer(t, '5');
    expect(find.byKey(const Key('point.pick.7')), findsNothing);
    await tapKey(t, 'group.add');
    final button = t.getRect(find.byKey(const Key('group.add')));
    final panel = t.getRect(find.byKey(const Key('point.add.dialog')));
    expect(panel.left, closeTo(button.left, 12));
    expect(panel.top, closeTo(button.bottom, 12));
    expect(t.widget<ListTile>(find.byKey(const Key('point.pick.none'))).selected, isTrue);
    await tapKey(t, 'point.pick.7');
    expect(find.byKey(const Key('point.add.dialog')), findsNothing);
    await tapKey(t, 'group.add');
    expect(t.widget<ListTile>(find.byKey(const Key('point.pick.7'))).selected, isTrue);
    await tapKey(t, 'point.add.close');
    expect(find.byKey(const Key('group.7')), findsOneWidget);
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.pick.none');
    expect(find.byKey(const Key('group.none')), findsOneWidget);
  });

  testWidgets('分收货点：点组标题切换，加的货进对应组', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await pickBuyer(t, '5');
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.pick.7');
    await tapKey(t, 'product.2');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.pick.8');
    await tapKey(t, 'product.3');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(find.byKey(const Key('group.7')), findsOneWidget);
    expect(find.byKey(const Key('group.8')), findsOneWidget);
    expect(find.textContaining('2 个收货点 · 2 样'), findsOneWidget);
  });

  testWidgets('点了货品没按确定就返回：不进单子', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await typeKeys(t, '5');
    await tapKey(t, 'editor.back');
    expect(find.byKey(const Key('key.7')), findsNothing);
    expect(inCart('鸡枞'), findsNothing);
    expect(t.widget<Text>(find.byKey(const Key('cart.total'))).data, '¥0');
  });

  testWidgets('点了货品没按确定又点另一个：前一个不进单子', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await typeKeys(t, '5');
    await tapKey(t, 'product.3');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(inCart('鸡枞'), findsNothing);
    expect(inCart('干香菇'), findsOneWidget);
  });

  testWidgets('点了货品没按确定，重开程序：不在单子里', (t) async {
    final server = shopServer();
    await pumpApp(t, saved: loggedIn, server: server);
    await tapKey(t, 'product.2');
    await typeKeys(t, '5');
    await t.pumpWidget(const SizedBox());
    await pumpApp(t, server: server, keepPrefs: true);
    expect(inCart('鸡枞'), findsNothing);
  });

  testWidgets('改已经在单子里的货：按返回不算，按确定才算', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await typeKeys(t, '5');
    await tapKey(t, 'key.ok');
    await t.tap(inCart('鸡枞').first);
    await t.pumpAndSettle();
    await typeKeys(t, '8');
    await tapKey(t, 'note.挑大的');
    await tapKey(t, 'editor.back');
    expect(inCart('5 斤'), findsOneWidget);
    expect(inCart('挑大的'), findsNothing);
    await t.tap(inCart('鸡枞').first);
    await t.pumpAndSettle();
    await typeKeys(t, '8');
    await tapKey(t, 'key.ok');
    expect(inCart('8 斤'), findsOneWidget);
  });

  testWidgets('数量没填就下单：提示，不往下走', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'settle');
    expect(find.textContaining('还没填数量'), findsOneWidget);
  });

  testWidgets('多开一单：两张单互不影响，草稿重开程序还在', (t) async {
    final server = shopServer();
    await pumpApp(t, saved: loggedIn, server: server);
    await tapKey(t, 'product.2');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'tab.new');
    expect(inCart('鸡枞'), findsNothing);
    await tapKey(t, 'tab.0');
    expect(inCart('鸡枞'), findsOneWidget);
    // 重开程序
    await t.pumpWidget(const SizedBox());
    await pumpApp(t, server: server, keepPrefs: true);
    expect(inCart('鸡枞'), findsOneWidget);
  });

  testWidgets('购物车每行有 ×：点了先确认，确认才删', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await tapKey(t, 'product.2');
    await typeKeys(t, '3');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'product.3');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(find.byKey(const Key('line.1')), findsOneWidget);
    await tapKey(t, 'line.x.0');
    expect(find.textContaining('删掉「鸡枞」'), findsOneWidget);
    await tapKey(t, 'line.x.no');
    expect(find.byKey(const Key('line.1')), findsOneWidget);
    await tapKey(t, 'line.x.0');
    await tapKey(t, 'line.x.yes');
    expect(find.byKey(const Key('line.1')), findsNothing);
    expect(inCart('鸡枞'), findsNothing);
    expect(inCart('干香菇'), findsOneWidget);
  });

  testWidgets('不分收货点的货：整组改到某个收货点；单行也能移', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await pickBuyer(t, '5');
    await tapKey(t, 'product.2');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'product.3');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(find.byKey(const Key('group.none')), findsOneWidget);
    await tapKey(t, 'group.move.none');
    await tapKey(t, 'point.pick.7');
    expect(find.byKey(const Key('group.none')), findsNothing);
    expect(find.byKey(const Key('group.7')), findsOneWidget);
    expect(find.textContaining('1 个收货点 · 2 样'), findsOneWidget);
    // 单行移到万象
    await tapKey(t, 'line.1');
    await tapKey(t, 'line.move');
    await tapKey(t, 'point.pick.8');
    expect(find.textContaining('2 个收货点 · 2 样'), findsOneWidget);
  });

  testWidgets('收货点组默认都展开，点箭头能单独收起 / 展开', (t) async {
    await pumpApp(t, saved: loggedIn, server: shopServer());
    await pickBuyer(t, '5');
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.pick.7');
    await tapKey(t, 'product.2');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'group.add');
    await tapKey(t, 'point.pick.8');
    await tapKey(t, 'product.3');
    await typeKeys(t, '1');
    await tapKey(t, 'key.ok');
    expect(inCart('鸡枞'), findsOneWidget);
    expect(inCart('干香菇'), findsOneWidget);
    await tapKey(t, 'group.fold.7');
    expect(inCart('鸡枞'), findsNothing);
    expect(inCart('干香菇'), findsOneWidget);
    await tapKey(t, 'group.fold.7');
    expect(inCart('鸡枞'), findsOneWidget);
  });
}
