/// 结算框里的算账。金额都是分。
class SettleCalc {
  SettleCalc({required this.goods, required this.cash, this.prevDebt = 0});

  final int goods; // 货款合计
  final bool cash; // 买家默认现结
  final int prevDebt; // 之前欠（AI掌柜里的）

  String adjustMode = 'discount'; // discount 优惠 / surcharge 多收
  int adjust = 0;
  int? _paid; // null = 没手输过，跟默认走

  int get discount => adjustMode == 'discount' ? adjust : 0;
  int get surcharge => adjustMode == 'surcharge' ? adjust : 0;
  int get receivable => goods - discount + surcharge;
  int get paid => _paid ?? (cash ? receivable : 0);
  bool get paidTouched => _paid != null;
  int get unpaid => receivable - paid;
  int get debtAfter => prevDebt + unpaid;

  /// 抹零：个位有零头就抹个位，没有就抹到百位。
  int get roundOffSuggestion {
    final r10 = goods % 1000;
    return r10 > 0 ? r10 : goods % 10000;
  }

  void setAdjust(int fen) => adjust = fen;
  void setPaid(int fen) => _paid = fen;
  void resetPaid() => _paid = null;

  String? get problem {
    if (discount > goods) return '优惠比货款还多';
    if (paid > receivable) return '实收比应收多，多出来的请填在「多收」里';
    return null;
  }
}
