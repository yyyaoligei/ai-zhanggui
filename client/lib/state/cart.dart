import '../models.dart';

/// 数量用「千分之一」的整数存，避免小数误差（服务器是 3 位小数）。
class Qty {
  static int parse(String s) {
    if (s.isEmpty || s == '.') return 0;
    final parts = s.split('.');
    final whole = int.parse(parts[0].isEmpty ? '0' : parts[0]);
    var frac = parts.length > 1 ? parts[1] : '';
    frac = '${frac}000'.substring(0, 3);
    return whole * 1000 + int.parse(frac);
  }

  static String format(int milli) {
    final whole = milli ~/ 1000;
    final frac = (milli % 1000).toString().padLeft(3, '0').replaceAll(RegExp(r'0+$'), '');
    return frac.isEmpty ? '$whole' : '$whole.$frac';
  }
}

/// 一行的小计（分）：凑到元，四舍五入，和服务器一致。
int lineAmount(int qtyMilli, int priceFen) {
  final fen10 = qtyMilli * priceFen; // 千分之一分
  final yuan = (fen10 + 50000) ~/ 100000;
  return yuan * 100;
}

/// 右侧数字键盘的输入。
class Keypad {
  Keypad({int initial = 0}) : text = initial > 0 ? Qty.format(initial) : '', _fresh = initial > 0;

  String text;
  bool _fresh;
  int _sum = 0;

  int get value => _sum + Qty.parse(text);
  String get sumText => _sum > 0 ? '${Qty.format(_sum)} +' : '';

  void press(String c) {
    if (_fresh) {
      text = '';
      _fresh = false;
    }
    if (c == '.') {
      if (text.contains('.')) return;
      text = text.isEmpty ? '0.' : '$text.';
      return;
    }
    final dot = text.indexOf('.');
    if (dot >= 0 && text.length - dot > 3) return; // 最多 3 位小数
    if (text == '0') text = '';
    if (text.replaceAll('.', '').length >= 7) return;
    text += c;
  }

  void backspace() {
    _fresh = false;
    if (text.isNotEmpty) text = text.substring(0, text.length - 1);
  }

  /// 累加：把现在的数记下来，接着输下一个。
  void accumulate() {
    _sum += Qty.parse(text);
    text = '';
    _fresh = false;
  }

  void clear() {
    text = '';
    _sum = 0;
    _fresh = false;
  }
}

class CartLine {
  CartLine({required this.product, required this.spec, required this.unit, this.qty = 0, this.price, this.source = 'none', this.note = '', this.pointId, this.pending = false});

  factory CartLine.fromJson(Map<String, dynamic> j) {
    final p = Product.fromJson(j['product'] as Map<String, dynamic>);
    return CartLine(
      product: p,
      spec: p.specs.firstWhere((s) => s.id == j['spec_id']),
      unit: j['unit'] as String,
      qty: j['qty'] as int,
      price: j['price'] as int?,
      source: j['source'] as String,
      note: j['note'] as String,
      pointId: j['point_id'] as int?,
      pending: j['pending'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'product': product.toJson(),
    'spec_id': spec.id,
    'unit': unit,
    'qty': qty,
    'price': price,
    'source': source,
    'note': note,
    'point_id': pointId,
    if (pending) 'pending': true,
  };

  final Product product;
  final Spec spec;
  String unit; // big / small
  int qty; // 千分之一
  int? price; // 分
  String source;
  String note;
  int? pointId;

  /// 刚点的货，还没按「确定」：不算进单子，返回或点别的货就扔掉。
  bool pending;

  String get unitName => spec.unitName(unit);
  int get amount => price == null ? 0 : lineAmount(qty, price!);

  /// 品名（规格），只有一个规格且没名字时只显示品名。
  String get title => spec.name.isEmpty ? product.name : '${product.name}(${spec.name})';

  /// 「3件 = 30包 = 150斤」
  String conversionText() {
    if (!spec.hasSmall) return '';
    final q = qty / 1000;
    final small = unit == 'big' ? q * spec.perBig : q;
    final big = unit == 'big' ? q : (spec.perBig == 0 ? 0 : q / spec.perBig);
    final parts = unit == 'big' ? ['${fmtNum(q)}${spec.bigUnit}', '${fmtNum(small)}${spec.smallUnit}'] : ['${fmtNum(q)}${spec.smallUnit}', '${fmtNum(big)}${spec.bigUnit}'];
    if (spec.smallJin != null && spec.smallUnit != '斤') parts.add('${fmtNum(small * spec.smallJin!)}斤');
    return parts.join(' = ');
  }
}

class PointGroup {
  PointGroup(this.pointId, this.indexes, this.total);
  final int? pointId;
  final List<int> indexes; // 在 lines 里的位置
  final int total;
  int get count => indexes.length;
}

/// 一张正在开的单（一个标签页）。
class Draft {
  Draft({this.buyerId, this.buyerName = '临时客户', this.editingOrderId, this.ticketNo});

  factory Draft.fromJson(Map<String, dynamic> j) =>
      Draft(buyerId: j['buyer_id'] as int?, buyerName: j['buyer_name'] as String? ?? '临时客户', editingOrderId: j['editing_order_id'] as int?, ticketNo: j['ticket_no'] as int?)
        ..lines.addAll([for (final l in (j['lines'] as List)) CartLine.fromJson(l as Map<String, dynamic>)])
        ..activePoint = j['active_point'] as int?
        ..orderNote = j['order_note'] as String? ?? ''
        ..offlineId = j['offline_id'] as String?
        ..origPaid = j['orig_paid'] as int? ?? 0
        ..origUnpaid = j['orig_unpaid'] as int? ?? 0
        ..origDiscount = j['orig_discount'] as int? ?? 0
        ..origSurcharge = j['orig_surcharge'] as int? ?? 0;

  Map<String, dynamic> toJson() => {
    'buyer_id': buyerId,
    'buyer_name': buyerName,
    'editing_order_id': editingOrderId,
    'ticket_no': ticketNo,
    'lines': [for (final l in lines) l.toJson()],
    'active_point': activePoint,
    'order_note': orderNote,
    'offline_id': offlineId,
    'orig_paid': origPaid,
    'orig_unpaid': origUnpaid,
    'orig_discount': origDiscount,
    'orig_surcharge': origSurcharge,
  };

  int? buyerId;
  String buyerName;
  int? editingOrderId; // 改单时是原订单 id
  int? ticketNo;
  final List<CartLine> lines = [];
  int? selected;
  int? activePoint;
  final Set<int?> folded = {}; // 收起来的收货点组（只在界面上用，不存）
  String orderNote = '';

  /// 下单时给服务器的编号：网断了重发也只会有一张单。第一次下单时生成。
  String? offlineId;

  // 改单时原单的钱，结算框用来算「之前欠」和默认值
  int origPaid = 0;
  int origUnpaid = 0;
  int origDiscount = 0;
  int origSurcharge = 0;

  bool get isEdit => editingOrderId != null;
  String get tabLabel => isEdit ? '改#$ticketNo $buyerName' : buyerName;

  int get total => lines.fold(0, (a, l) => a + l.amount);
  bool get isEmpty => lines.isEmpty;

  int add(Product p, Spec s, {required int? price, required String source, String? unit}) {
    lines.add(CartLine(product: p, spec: s, unit: unit ?? (s.hasSmall ? s.defaultSell : 'big'), price: price, source: source, pointId: activePoint, pending: true));
    selected = lines.length - 1;
    return selected!;
  }

  /// 扔掉还没确定的货。
  void dropPending() {
    final had = lines.any((l) => l.pending);
    lines.removeWhere((l) => l.pending);
    if (had) selected = null;
  }

  void setQty(int i, int milli) => lines[i].qty = milli;

  void setPrice(int i, int fen) {
    lines[i].price = fen;
    lines[i].source = 'manual';
  }

  void setUnit(int i, String unit, {required int? price, required String source}) {
    lines[i]
      ..unit = unit
      ..price = price
      ..source = source;
  }

  void toggleNote(int i, String word) {
    final words = lines[i].note.split(' ').where((w) => w.isNotEmpty).toList();
    words.contains(word) ? words.remove(word) : words.add(word);
    lines[i].note = words.join(' ');
  }

  void remove(int i) {
    lines.removeAt(i);
    if (lines.isEmpty) {
      selected = null;
    } else {
      selected = i >= lines.length ? lines.length - 1 : i;
    }
  }

  /// 换买家后收货点不再有效，全部清掉。
  void setBuyer(int? id, String name) {
    buyerId = id;
    buyerName = name;
    activePoint = null;
    for (final l in lines) {
      l.pointId = null;
    }
  }

  List<PointGroup> groups() {
    final order = <int?>[];
    final idx = <int?, List<int>>{};
    for (var i = 0; i < lines.length; i++) {
      final p = lines[i].pointId;
      if (!idx.containsKey(p)) order.add(p);
      idx.putIfAbsent(p, () => []).add(i);
    }
    return [for (final p in order) PointGroup(p, idx[p]!, idx[p]!.fold(0, (a, i) => a + lines[i].amount))];
  }

  List<String> problems() => [
    if (lines.isEmpty) '还没加货',
    for (final l in lines) ...[if (l.qty <= 0) '${l.product.name} 还没填数量', if (l.price == null) '${l.product.name} 还没填单价'],
  ];

  List<Map<String, dynamic>> toOrderLines() => [
    for (final l in lines) {'spec_id': l.spec.id, 'sell_unit': l.unit, 'qty': Qty.format(l.qty), 'unit_price': l.price, 'note': l.note, 'point_id': l.pointId},
  ];
}
