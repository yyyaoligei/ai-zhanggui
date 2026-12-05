import 'package:ai_zhanggui/models.dart';
import 'package:ai_zhanggui/state/cart.dart';
import 'package:flutter_test/flutter_test.dart';

Spec spec({int id = 1, String big = '件', String small = '包', num perBig = 10, String def = 'big', int? pb, int? ps}) =>
    Spec(id: id, productId: 100 + id, name: '大包', bigUnit: big, smallUnit: small, perBig: perBig, defaultSell: def, stock: 60, priceBig: pb, priceSmall: ps);

Product product(Spec s, [String name = '金针菇']) => Product(id: s.productId, name: name, pinyin: 'JZG', categoryId: null, specs: [s]);

void main() {
  group('数量', () {
    test('字符串和千分之一整数互换', () {
      expect(Qty.parse('12.5'), 12500);
      expect(Qty.parse('3'), 3000);
      expect(Qty.parse('0.125'), 125);
      expect(Qty.format(12500), '12.5');
      expect(Qty.format(3000), '3');
      expect(Qty.format(125), '0.125');
    });

    test('小计凑到元，四舍五入（1.5 包 × 5 元 = 8 元）', () {
      expect(lineAmount(1500, 500), 800);
      expect(lineAmount(3000, 30000), 90000);
      expect(lineAmount(1250, 2190), 2700); // 27.375 → 27
    });
  });

  group('数字键盘', () {
    test('正常输入、小数点只能一个、最多三位小数', () {
      final k = Keypad();
      for (final c in ['1', '2', '.', '.', '5', '0', '0', '9']) {
        k.press(c);
      }
      expect(k.text, '12.500');
    });

    test('开头按小数点补 0，开头多个 0 只留一个', () {
      final k = Keypad()
        ..press('.')
        ..press('5');
      expect(k.text, '0.5');
      final k2 = Keypad()
        ..press('0')
        ..press('0')
        ..press('7');
      expect(k2.text, '7');
    });

    test('退格删到空', () {
      final k = Keypad()
        ..press('1')
        ..press('2')
        ..backspace()
        ..backspace()
        ..backspace();
      expect(k.text, '');
      expect(k.value, 0);
    });

    test('累加：先称 12.5，再称 8，合计 20.5', () {
      final k = Keypad()
        ..press('1')
        ..press('2')
        ..press('.')
        ..press('5');
      k.accumulate();
      expect(k.text, '');
      expect(k.sumText, '12.5 +');
      k.press('8');
      expect(k.value, 20500);
    });

    test('第一次按数字会替换原来的数，不是接在后面', () {
      final k = Keypad(initial: 3000);
      expect(k.text, '3');
      k.press('5');
      expect(k.text, '5');
      k.press('0');
      expect(k.text, '50');
    });
  });

  group('开单草稿', () {
    test('加货：默认单位、带价、合计、几样货', () {
      final d = Draft();
      final s = spec(def: 'small', ps: 2300);
      d.add(product(s), s, price: 2300, source: 'default');
      d.setQty(0, 3000);
      expect(d.lines.single.unit, 'small');
      expect(d.lines.single.unitName, '包');
      expect(d.lines.single.amount, 6900);
      expect(d.total, 6900);
      expect(d.selected, 0);
    });

    test('数量为 0 的行不算进合计，下单前要拦住', () {
      final d = Draft();
      final s = spec(pb: 24000);
      d.add(product(s), s, price: 24000, source: 'default');
      expect(d.total, 0);
      expect(d.problems(), contains('金针菇 还没填数量'));
    });

    test('没单价的行下单前要拦住', () {
      final d = Draft();
      final s = spec();
      d.add(product(s), s, price: null, source: 'none');
      d.setQty(0, 1000);
      expect(d.problems(), contains('金针菇 还没填单价'));
    });

    test('切换件/包：换算显示正确', () {
      final s = spec(perBig: 10);
      final d = Draft()..add(product(s), s, price: 30000, source: 'pricelist');
      d.setQty(0, 3000);
      expect(d.lines[0].conversionText(), '3件 = 30包');
      d.setUnit(0, 'small', price: 3000, source: 'default');
      expect(d.lines[0].unitName, '包');
      expect(d.lines[0].conversionText(), '3包 = 0.3件');
    });

    test('分收货点：新加的货进当前收货点，按收货点分组算小计', () {
      final d = Draft();
      final s1 = spec(id: 1, pb: 1000);
      final s2 = spec(id: 2, pb: 2000);
      d.activePoint = 7;
      d.add(product(s1, '马蹄笋包'), s1, price: 1000, source: 'default');
      d.setQty(0, 3000);
      d.activePoint = 8;
      d.add(product(s2, '牛肝菌'), s2, price: 2000, source: 'default');
      d.setQty(1, 1000);
      final g = d.groups();
      expect(g.map((x) => x.pointId), [7, 8]);
      expect(g.map((x) => x.total), [3000, 2000]);
      expect(g.map((x) => x.count), [1, 1]);
      expect(d.total, 5000);
    });

    test('单品备注：点一下加上，再点一下取消，可以多个', () {
      final s = spec(pb: 1000);
      final d = Draft()..add(product(s), s, price: 1000, source: 'default');
      d.toggleNote(0, '挑大的');
      d.toggleNote(0, '分开装');
      expect(d.lines[0].note, '挑大的 分开装');
      d.toggleNote(0, '挑大的');
      expect(d.lines[0].note, '分开装');
    });

    test('删一行后选中下一行；删光了就没有选中', () {
      final s = spec(pb: 1000);
      final d = Draft()
        ..add(product(s), s, price: 1000, source: 'default')
        ..add(product(s), s, price: 1000, source: 'default');
      d.remove(0);
      expect(d.selected, 0);
      d.remove(0);
      expect(d.selected, isNull);
    });

    test('转成下单的请求', () {
      final s = spec(def: 'small', ps: 2300);
      final d = Draft(buyerId: 5)..add(product(s), s, price: 2300, source: 'default');
      d.setQty(0, 2500);
      d.toggleNote(0, '挑大的');
      final j = d.toOrderLines();
      expect(j.single, {'spec_id': 1, 'sell_unit': 'small', 'qty': '2.5', 'unit_price': 2300, 'note': '挑大的', 'point_id': null});
    });

    test('草稿能存成 JSON 再读回来（存单 / 程序重开不丢）', () {
      final s = spec(pb: 1000);
      final d = Draft(buyerId: 5, buyerName: '四膳鲜')..add(product(s), s, price: 1000, source: 'last');
      d.setQty(0, 2000);
      final back = Draft.fromJson(d.toJson());
      expect(back.buyerName, '四膳鲜');
      expect(back.lines.single.amount, 2000);
      expect(back.lines.single.product.name, '金针菇');
    });
  });
}
