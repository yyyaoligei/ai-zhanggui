import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import 'cart.dart';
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
    if (drafts.isEmpty) drafts.add(Draft());
    for (final d in drafts) {
      if (d.buyerId != null) _loadBuyer(d.buyerId!);
    }
    return 0;
  }

  Draft get draft => drafts[current];
  Buyer? get buyer => draft.buyerId == null ? null : buyers[draft.buyerId];
  PriceHints get hint => (draft.buyerId == null ? null : hints[draft.buyerId]) ?? PriceHints();
  CartLine? get editing => keypad == null || draft.selected == null ? null : draft.lines[draft.selected!];

  void _bump() {
    ref.read(prefsProvider).setString(
          'drafts',
          jsonEncode({'current': current, 'drafts': [for (final d in drafts) d.toJson()]}),
        );
    state++;
  }

  // ---------- 标签页 ----------

  void newTab() {
    keypad = null;
    drafts.add(Draft());
    current = drafts.length - 1;
    _bump();
  }

  void switchTab(int i) {
    keypad = null;
    current = i;
    _bump();
  }

  void closeTab(int i) {
    keypad = null;
    drafts.removeAt(i);
    if (drafts.isEmpty) drafts.add(Draft());
    current = current.clamp(0, drafts.length - 1);
    _bump();
  }

  /// 下单成功后：关掉这张单。
  void finishCurrent() => closeTab(current);

  // ---------- 买家 ----------

  Future<void> _loadBuyer(int id) async {
    final api = ref.read(apiProvider);
    final sum = await api.get('/buyers/$id/summary') as Map<String, dynamic>;
    final b = Map<String, dynamic>.from(sum['buyer'] as Map)..['debt'] = sum['debt'];
    buyers[id] = Buyer.fromJson(b);
    hints[id] = PriceHints.fromJson(await api.get('/buyers/$id/price-hints') as Map<String, dynamic>);
    _bump();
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
    final unit = s.hasSmall ? s.defaultSell : 'big';
    final h = hint.priceFor(s, unit);
    draft.add(p, s, price: h?.price, source: h?.source ?? 'none', unit: unit);
    keypad = Keypad();
    field = 'qty';
    _bump();
  }

  void selectLine(int i) {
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
    keypad = null;
    _bump();
  }

  void setActivePoint(int? id) {
    draft.activePoint = id;
    _bump();
  }

  void setOrderNote(String s) {
    draft.orderNote = s;
    _bump();
  }

  /// 收货点 id → 名称（当前买家）
  String pointName(int? id) {
    if (id == null) return '不分收货点';
    for (final p in buyer?.points ?? const <DeliveryPoint>[]) {
      if (p.id == id) return p.name;
    }
    return '收货点';
  }
}

final cashierProvider = NotifierProvider<Cashier, int>(Cashier.new);
