import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../models.dart';
import 'cart.dart';
import 'settle.dart';
import 'session.dart';

/// 开单页的状态：几张单（标签页）、当前买家、右侧键盘。
/// state 只是个版本号，数据放在 notifier 里；每次改动 _bump() 通知界面并存草稿。
class Cashier extends Notifier<int> {
  final List<Draft> drafts = [];
  int current = 0;
  final Map<int, Buyer> buyers = {};
  final Map<int, PriceHints> hints = {};

  /// 右侧键盘：不为 null 时表示正在改当前选中的行。
  Keypad? keypad;
  String field = 'qty'; // qty / price

  /// 改单子里已有的货时，先记下原样；按「确定」才算，返回就恢复。
  (CartLine, Map<String, dynamic>)? _backup;

  /// 返回 / 切单：新点的货扔掉，改了的旧货恢复原样。
  void _discardEdit() {
    final b = _backup;
    if (b != null) {
      final (l, j) = b;
      l
        ..unit = j['unit'] as String
        ..qty = j['qty'] as int
        ..price = j['price'] as int?
        ..source = j['source'] as String
        ..note = j['note'] as String
        ..pointId = j['point_id'] as int?;
      _backup = null;
    }
    draft.dropPending();
  }

  @override
  int build() {
    final raw = ref.read(prefsProvider).getString('drafts');
    if (raw != null) {
      try {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        drafts.addAll([for (final d in j['drafts'] as List) Draft.fromJson(d as Map<String, dynamic>)]);
        current = (j['current'] as int).clamp(0, drafts.isEmpty ? 0 : drafts.length - 1);
      } catch (_) {
        drafts.clear();
      }
    }
    for (final d in drafts) {
      d.dropPending();
    }
    if (drafts.isEmpty) drafts.add(Draft());
    for (final d in drafts) {
      if (d.buyerId != null) _loadBuyer(d.buyerId!);
    }
    return 0;
  }

  Draft get draft => drafts[current];

  /// 标签页上显示的名字：只有一张同名的单就只写名字，同名有几张才编号（临时客户1、临时客户2）。
  String tabName(int i) {
    final base = drafts[i].tabLabel;
    final same = [
      for (var j = 0; j < drafts.length; j++)
        if (drafts[j].tabLabel == base) j,
    ];
    return same.length > 1 ? '$base${same.indexOf(i) + 1}' : base;
  }

  Buyer? get buyer => draft.buyerId == null ? null : buyers[draft.buyerId];
  PriceHints get hint => (draft.buyerId == null ? null : hints[draft.buyerId]) ?? PriceHints();
  CartLine? get editing => keypad == null || draft.selected == null ? null : draft.lines[draft.selected!];

  void _bump() {
    ref
        .read(prefsProvider)
        .setString(
          'drafts',
          jsonEncode({
            'current': current,
            'drafts': [for (final d in drafts) d.toJson()],
          }),
        );
    state++;
  }

  // ---------- 标签页 ----------

  void newTab() {
    _discardEdit();
    keypad = null;
    drafts.add(Draft());
    current = drafts.length - 1;
    _bump();
  }

  void switchTab(int i) {
    _discardEdit();
    keypad = null;
    current = i;
    _bump();
  }

  void closeTab(int i) {
    _discardEdit();
    keypad = null;
    drafts.removeAt(i);
    if (drafts.isEmpty) drafts.add(Draft());
    current = current.clamp(0, drafts.length - 1);
    _bump();
  }

  /// 改单：把服务器上的订单放进一个新标签页。catalog 里找不到的规格（停用了）不能改。
  void openForEdit(Map<String, dynamic> order, List<Product> catalog) {
    final specs = {
      for (final p in catalog)
        for (final s in p.specs) s.id: (p, s),
    };
    final d = Draft(buyerId: order['buyer_id'] as int, buyerName: order['buyer_name'] as String, editingOrderId: order['id'] as int, ticketNo: order['ticket_no'] as int)
      ..origPaid = order['paid'] as int
      ..origUnpaid = order['unpaid'] as int
      ..origDiscount = order['discount'] as int
      ..origSurcharge = order['surcharge'] as int
      ..orderNote = (order['note'] as String?) ?? '';
    final lines = [...(order['lines'] as List).cast<Map<String, dynamic>>()]..sort((a, b) => (a['line_no'] as int).compareTo(b['line_no'] as int));
    for (final l in lines) {
      final ps = specs[l['spec_id']];
      if (ps == null) throw ApiError('${l['product_name']} 这个货品已经停用，不能改单');
      d.lines.add(
        CartLine(
          product: ps.$1,
          spec: ps.$2,
          unit: l['sell_unit'] as String,
          qty: Qty.parse(l['qty'].toString()),
          price: l['unit_price'] as int,
          source: 'manual',
          note: (l['note'] as String?) ?? '',
          pointId: l['point_id'] as int?,
        ),
      );
    }
    d.activePoint = d.lines.isEmpty ? null : d.lines.first.pointId;
    _backup = null;
    keypad = null;
    drafts.add(d);
    current = drafts.length - 1;
    _bump();
    _loadBuyer(d.buyerId!);
  }

  /// 下单成功后：关掉这张单。
  void finishCurrent() => closeTab(current);

  // ---------- 买家 ----------

  /// 拿买家欠款和带价提示。拿不到（断网）就先用已有的，不打断开单。
  Future<void> _loadBuyer(int id) async {
    final api = ref.read(apiProvider);
    try {
      final sum = await api.get('/buyers/$id/summary') as Map<String, dynamic>;
      final b = Map<String, dynamic>.from(sum['buyer'] as Map)..['debt'] = sum['debt'];
      buyers[id] = Buyer.fromJson(b);
      hints[id] = PriceHints.fromJson(await api.get('/buyers/$id/price-hints') as Map<String, dynamic>);
    } on ApiError {
      return;
    }
    _bump();
  }

  /// 别的页面改了买家（还款、改资料）后刷新欠款。
  Future<void> refreshBuyer(int id) => _loadBuyer(id);

  /// 买家页「给他开单」：当前单是空的就用它，不然新开一单。
  Future<void> sellTo(Buyer b) async {
    if (!draft.isEmpty || draft.isEdit || draft.buyerId != null) newTab();
    await setBuyer(b);
  }

  Future<void> setBuyer(Buyer? b) async {
    draft.setBuyer(b?.id, b?.name ?? '临时客户');
    if (b != null) buyers[b.id] = b;
    _bump();
    if (b != null) await _loadBuyer(b.id);
    _repriceAll();
  }

  /// 换了买家：没手改过的价格按新买家重新带。
  void _repriceAll() {
    for (final l in draft.lines) {
      if (l.source == 'manual') continue;
      final h = hint.priceFor(l.spec, l.unit);
      l
        ..price = h?.price
        ..source = h?.source ?? 'none';
    }
    _bump();
  }

  // ---------- 加货 / 改行 ----------

  void addSpec(Product p, Spec s) {
    _discardEdit();
    final unit = s.hasSmall ? s.defaultSell : 'big';
    final h = hint.priceFor(s, unit);
    draft.add(p, s, price: h?.price, source: h?.source ?? 'none', unit: unit);
    keypad = Keypad();
    field = 'qty';
    _bump();
  }

  void selectLine(int i) {
    final l = draft.lines[i];
    _discardEdit();
    i = draft.lines.indexOf(l);
    if (i < 0) return;
    _backup = (l, l.toJson());
    draft.selected = i;
    field = 'qty';
    keypad = Keypad(initial: draft.lines[i].qty);
    _bump();
  }

  void setField(String f) {
    final l = editing;
    if (l == null) return;
    field = f;
    keypad = f == 'qty' ? Keypad(initial: l.qty) : Keypad(initial: (l.price ?? 0) * 10);
    _bump();
  }

  void _apply() {
    final l = editing;
    if (l == null) return;
    final i = draft.selected!;
    if (field == 'qty') {
      draft.setQty(i, keypad!.value);
    } else {
      draft.setPrice(i, keypad!.value ~/ 10); // 千分之一元 → 分
    }
  }

  void press(String c) {
    keypad?.press(c);
    _apply();
    _bump();
  }

  void backspace() {
    keypad?.backspace();
    _apply();
    _bump();
  }

  void accumulate() {
    keypad?.accumulate();
    _bump();
  }

  void ok() {
    _apply();
    editing?.pending = false;
    _backup = null;
    keypad = null;
    _bump();
  }

  /// 下一项：数量 → 单价 → 收起键盘。
  void next() {
    _apply();
    if (field == 'qty') {
      setField('price');
    } else {
      ok();
    }
  }

  void closeEditor() {
    _discardEdit();
    keypad = null;
    _bump();
  }

  void setUnit(String unit) {
    final l = editing;
    if (l == null || l.unit == unit) return;
    final h = hint.priceFor(l.spec, unit);
    draft.setUnit(draft.selected!, unit, price: h?.price, source: h?.source ?? 'none');
    if (field == 'price') keypad = Keypad(initial: (l.price ?? 0) * 10);
    _bump();
  }

  void toggleNote(String word) {
    if (draft.selected == null) return;
    draft.toggleNote(draft.selected!, word);
    _bump();
  }

  void removeSelected() {
    if (draft.selected == null) return;
    draft.remove(draft.selected!);
    _backup = null;
    keypad = null;
    _bump();
  }

  /// 购物车里点 × 删一行（已经确认过），删完回到购物车。
  void removeLine(int i) {
    draft.lines.removeAt(i);
    draft.selected = null;
    _backup = null;
    keypad = null;
    _bump();
  }

  /// 把一整组（某个收货点或「不分收货点」）的货改到另一个收货点。
  void moveGroup(int? from, int? to) {
    for (final l in draft.lines) {
      if (l.pointId == from) l.pointId = to;
    }
    draft.activePoint = to;
    _bump();
  }

  /// 正在改的这一行移到另一个收货点，回到购物车。
  void moveSelected(int? to) {
    final i = draft.selected;
    if (i == null) return;
    draft.lines[i]
      ..pointId = to
      ..pending = false;
    draft.activePoint = to;
    draft.selected = null;
    _backup = null;
    keypad = null;
    _bump();
  }

  void toggleFold(int? id) {
    if (!draft.folded.remove(id)) draft.folded.add(id);
    _bump();
  }

  Future<void> createPoint(Draft target, int buyerId, String name) async {
    final json = await ref.read(apiProvider).post('/buyers/$buyerId/points', {'name': name}) as Map<String, dynamic>;
    final updated = Buyer.fromJson(json);
    final point = updated.activePoints.firstWhere((p) => p.name == name);
    buyers[buyerId] = updated;
    if (drafts.contains(target) && target.buyerId == buyerId) {
      target.activePoint = point.id;
      target.folded.remove(point.id);
    }
    _bump();
  }

  void setActivePoint(int? id) {
    draft.activePoint = id;
    draft.folded.remove(id);
    _bump();
  }

  void setOrderNote(String s) {
    draft.orderNote = s;
    _bump();
  }

  String get deviceId {
    final p = ref.read(prefsProvider);
    var id = p.getString('device_id');
    if (id == null) {
      id = 'pc-${_rand(8)}';
      p.setString('device_id', id);
    }
    return id;
  }

  static String _rand(int n) {
    const chars = 'abcdefghijkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(n, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// 下单。成功返回服务器的订单，并关掉这张单、刷新买家欠款。
  Future<Map<String, dynamic>> submit(SettleCalc calc, {required bool byItem, required bool byPoint, DateTime? date}) async {
    final d = draft;
    d.offlineId ??= '$deviceId-${DateTime.now().millisecondsSinceEpoch}-${_rand(4)}';
    _bump();
    final paid = calc.paid;
    final body = {
      'buyer_id': d.buyerId,
      'lines': d.toOrderLines(),
      'discount': calc.discount,
      'surcharge': calc.surcharge,
      'paid': paid,
      if (date != null) 'order_date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      'note': d.orderNote,
      'source': 'manual',
      'device_id': deviceId,
      'offline_id': d.offlineId,
      'print_labels': {'by_item': byItem, 'by_point': byPoint},
    };
    final api = ref.read(apiProvider);
    final order = (d.editingOrderId == null ? await api.post('/orders', body) : await api.put('/orders/${d.editingOrderId}', body..remove('offline_id'))) as Map<String, dynamic>;
    final buyerId = d.buyerId;
    finishCurrent();
    if (buyerId != null) _loadBuyer(buyerId);
    return order;
  }

  /// 收货点 id → 名称（当前买家）
  String pointName(int? id) {
    if (id == null) return '还没分收货点';
    for (final p in buyer?.points ?? const <DeliveryPoint>[]) {
      if (p.id == id) return p.name;
    }
    return '收货点';
  }
}

final cashierProvider = NotifierProvider<Cashier, int>(Cashier.new);
