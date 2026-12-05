import 'package:ai_zhanggui/state/pricing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('成本×n：件成本 40 元 ×1.2 = 48 元，不能因为小数误差变 49', () {
    expect(formulaPrice(mode: 'mul', value: '1.2', round: 'up', costBig: 4000, perBig: '1', unit: 'big'), 4800);
  });

  test('向上 / 向下凑整到元', () {
    expect(formulaPrice(mode: 'mul', value: '1.15', round: 'up', costBig: 4000, perBig: '1', unit: 'big'), 4600);
    expect(formulaPrice(mode: 'mul', value: '1.15', round: 'down', costBig: 4100, perBig: '1', unit: 'big'), 4700);
    expect(formulaPrice(mode: 'mul', value: '1.15', round: 'up', costBig: 4100, perBig: '1', unit: 'big'), 4800);
  });

  test('小单位成本 = 件成本 ÷ 换算', () {
    // 1件=10包，件成本 50 元 → 包成本 5 元，+1 元 = 6 元
    expect(formulaPrice(mode: 'add', value: '1', round: 'up', costBig: 5000, perBig: '10', unit: 'small'), 600);
    // 1件=3包，件成本 10 元 → 包成本 3.333 元 ×1.5 = 5 元，向上 = 5，向下 = 4
    expect(formulaPrice(mode: 'mul', value: '1.5', round: 'up', costBig: 1000, perBig: '3', unit: 'small'), 500);
    expect(formulaPrice(mode: 'mul', value: '1.4', round: 'down', costBig: 1000, perBig: '3', unit: 'small'), 400);
  });

  test('固定价不看成本', () {
    expect(formulaPrice(mode: 'fixed', value: '23', round: 'up', costBig: null, perBig: '1', unit: 'big'), 2300);
    expect(formulaPrice(mode: 'fixed', value: '2.5', round: 'up', costBig: null, perBig: '1', unit: 'big'), 300);
  });

  test('算不出来返回 null：没设公式、没填数、没成本、换算是 0', () {
    expect(formulaPrice(mode: 'none', value: '1', round: 'up', costBig: 4000, perBig: '1', unit: 'big'), isNull);
    expect(formulaPrice(mode: 'mul', value: '', round: 'up', costBig: 4000, perBig: '1', unit: 'big'), isNull);
    expect(formulaPrice(mode: 'mul', value: '1.2', round: 'up', costBig: null, perBig: '1', unit: 'big'), isNull);
    expect(formulaPrice(mode: 'mul', value: '1.2', round: 'up', costBig: 4000, perBig: '0', unit: 'small'), isNull);
  });
}
