import 'cart.dart';

/// 按成本公式算价（分），凑整到 1 元，和服务器 pricing.apply_formula 一致。
///
/// 全用整数算，避免 40×1.2 变成 48.0000001 再向上凑成 49。
/// mode：mul 成本×n、add 成本+n 元、fixed 固定价 n 元、none 不设。
/// 算不出来（没公式、没填数、没成本、换算是 0）返回 null。
int? formulaPrice({
  required String mode,
  required String value,
  required String round,
  required int? costBig,
  required String perBig,
  required String unit,
}) {
  final v = value.trim();
  if (mode == 'none' || v.isEmpty || !RegExp(r'^\d*\.?\d*$').hasMatch(v) || v == '.') return null;
  final valueMilli = Qty.parse(v);

  // 价格（分）= num / den
  int num, den;
  if (mode == 'fixed') {
    num = valueMilli;
    den = 10;
  } else {
    if (costBig == null) return null;
    // 单位成本（分）= cn / cd
    int cn = costBig, cd = 1;
    if (unit == 'small') {
      final per = Qty.parse(perBig.trim());
      if (per <= 0) return null;
      cn = costBig * 1000;
      cd = per;
    }
    if (mode == 'mul') {
      num = cn * valueMilli;
      den = cd * 1000;
    } else if (mode == 'add') {
      num = cn * 1000 + valueMilli * 100 * cd;
      den = cd * 1000;
    } else {
      return null;
    }
  }
  final d = den * 100; // 换成元
  final yuan = round == 'down' ? num ~/ d : (num + d - 1) ~/ d;
  return yuan * 100;
}
