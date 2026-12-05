import 'package:ai_zhanggui/state/settle.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('现结买家默认实收 = 应收；赊欠买家默认 0', () {
    expect(SettleCalc(goods: 378000, cash: true).paid, 378000);
    expect(SettleCalc(goods: 378000, cash: false).paid, 0);
  });

  test('抹零建议：个位有零头抹个位，没有就抹到百位', () {
    expect(SettleCalc(goods: 378000, cash: false).roundOffSuggestion, 8000);
    expect(SettleCalc(goods: 85000, cash: false).roundOffSuggestion, 5000);
    expect(SettleCalc(goods: 126300, cash: false).roundOffSuggestion, 300);
    expect(SettleCalc(goods: 120000, cash: false).roundOffSuggestion, 0);
  });

  test('优惠和多收只能二选一，应收跟着变', () {
    final s = SettleCalc(goods: 378000, cash: false)..setAdjust(8000);
    expect(s.receivable, 370000);
    s.adjustMode = 'surcharge';
    expect(s.receivable, 386000);
    expect(s.discount, 0);
    expect(s.surcharge, 8000);
  });

  test('现结买家改了优惠，实收跟着应收走（没手输过实收时）', () {
    final s = SettleCalc(goods: 378000, cash: true)..setAdjust(8000);
    expect(s.paid, 370000);
    s.setPaid(200000);
    s.setAdjust(0);
    expect(s.paid, 200000);
  });

  test('欠款：本单下欠、结完一共欠', () {
    final s = SettleCalc(goods: 378000, cash: false, prevDebt: 428000)
      ..setAdjust(8000)
      ..setPaid(200000);
    expect(s.unpaid, 170000);
    expect(s.debtAfter, 598000);
  });

  test('实收不能比应收多', () {
    final s = SettleCalc(goods: 10000, cash: false)..setPaid(12000);
    expect(s.problem, contains('多收'));
  });

  test('优惠不能比货款多', () {
    final s = SettleCalc(goods: 10000, cash: false)..setAdjust(12000);
    expect(s.problem, contains('优惠'));
  });
}
