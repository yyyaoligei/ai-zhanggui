import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models.dart';
import '../printing/printer.dart';
import '../state/cashier.dart';
import '../state/catalog.dart';
import '../state/session.dart';
import '../theme.dart';
import 'shell.dart';
import '../widgets/field.dart';
import '../widgets/dialog.dart';

const _muted = Color(0xFF71717A);
const _line = Color(0xFFE4E4E7);

const statusLabel = {'credit': '赊欠', 'paid': '已结', 'void': '已作废', 'superseded': '已改掉'};
Color statusColor(String s) => switch (s) {
  'credit' => C.warn,
  'paid' => C.accent,
  _ => C.text3,
};

String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String _n(int fen) => money(fen).substring(1);

/// 订单：按日期 / 状态查单，看明细，改单、作废、重打小票、看改单记录。
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  late DateTime from = _today();
  late DateTime to = _today();
  String? status; // null = 全部（不含已改掉的旧版本）
  String query = '';
  List<Map<String, dynamic>> rows = [];
  Map<String, dynamic>? selected;
  String? error;
  bool loading = false;

  static DateTime _today() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    try {
      final r = await ref.read(apiProvider).get('/orders', query: {'day_from': _day(from), 'day_to': _day(to), 'status': ?status}) as List;
      setState(() {
        rows = r.cast<Map<String, dynamic>>();
        error = null;
        if (selected != null) selected = rows.where((o) => o['id'] == selected!['id']).firstOrNull;
      });
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _range(int daysBack) {
    final t = _today();
    setState(() {
      from = t.subtract(Duration(days: daysBack));
      to = daysBack == 1 ? from : t;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final q = query.trim().toUpperCase();
    final shown = q.isEmpty ? rows : rows.where((o) => (o['buyer_name'] as String).toUpperCase().contains(q) || '${o['ticket_no']}'.contains(q)).toList();
    final total = shown.where((o) => o['status'] != 'void').fold<int>(0, (a, o) => a + (o['receivable'] as int));
    return Row(
      children: [
        SizedBox(
          width: 520,
          child: Container(
            decoration: const BoxDecoration(
              color: C.surface,
              border: Border(right: BorderSide(color: _line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      const Text('订单', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      _rangeButton('今天', 0),
                      _rangeButton('昨天', 1),
                      _rangeButton('近7天', 6),
                      FButton(
                        variant: .ghost,
                        mainAxisSize: .min,
                        key: const Key('filter.date'),
                        onPress: () async {
                          final r = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(2026),
                            lastDate: _today(),
                            initialDateRange: DateTimeRange(start: from, end: to),
                          );
                          if (r != null) {
                            setState(() {
                              from = r.start;
                              to = r.end;
                            });
                            _load();
                          }
                        },
                        child: const Text('选日期'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final (k, label) in [(null, '全部'), ('credit', '赊欠'), ('paid', '已结'), ('void', '已作废')])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: FButton(
                            key: Key('filter.${k ?? 'all'}'),
                            variant: status == k ? .primary : .outline,
                            size: .sm,
                            mainAxisSize: .min,
                            onPress: () {
                              setState(() => status = k);
                              _load();
                            },
                            child: Text(label),
                          ),
                        ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: AppField(key: const Key('orders.search'), onChanged: (v) => setState(() => query = v), hint: '买家或票号', prefixIcon: FLucideIcons.search),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Text('${from == to ? _day(from) : '${_day(from)} 到 ${_day(to)}'}　${shown.length} 张　合计 ${money(total)}', style: const TextStyle(color: _muted, fontSize: 13)),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(error!, style: const TextStyle(color: C.warn)),
                  ),
                Expanded(
                  child: loading && rows.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : ListView.builder(
                          itemCount: shown.length,
                          itemBuilder: (_, i) => _OrderRow(order: shown[i], selected: selected?['id'] == shown[i]['id'], onTap: () => setState(() => selected = shown[i])),
                        ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: selected == null
              ? const Center(
                  child: Text('点左边的单看明细', style: TextStyle(color: C.text3)),
                )
              : _OrderDetail(
                  order: selected!,
                  onChanged: (o) {
                    setState(() => selected = o);
                    _load();
                  },
                ),
        ),
      ],
    );
  }

  Widget _rangeButton(String label, int back) {
    final t = _today();
    final f = t.subtract(Duration(days: back));
    final on = from == f && to == (back == 1 ? f : t);
    return FButton(
      variant: .ghost,
      mainAxisSize: .min,
      key: Key('range.$back'),
      onPress: () => _range(back),
      child: Text(
        label,
        style: TextStyle(color: on ? C.accent : _muted, fontWeight: on ? FontWeight.w600 : FontWeight.w400),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.selected, required this.onTap});
  final Map<String, dynamic> order;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final st = order['status'] as String;
    final t = DateTime.parse(order['created_at'] as String).toLocal();
    return InkWell(
      key: Key('order.${order['id']}'),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF4F4F5) : null,
          border: const Border(bottom: BorderSide(color: Color(0xFFF4F4F5))),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text('#${order['ticket_no']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order['buyer_name'] as String, style: const TextStyle(fontSize: 15)),
                  Text(
                    '${t.month}-${t.day} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}　${(order['lines'] as List).length} 样${(order['version'] as int) > 1 ? '　改过' : ''}',
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
            Text(money(order['receivable'] as int), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(width: 12),
            SizedBox(
              width: 52,
              child: Text(
                statusLabel[st] ?? st,
                textAlign: TextAlign.right,
                style: TextStyle(color: statusColor(st)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderDetail extends ConsumerStatefulWidget {
  const _OrderDetail({required this.order, required this.onChanged});
  final Map<String, dynamic> order;
  final void Function(Map<String, dynamic>) onChanged;

  @override
  ConsumerState<_OrderDetail> createState() => _OrderDetailState();
}

class _OrderDetailState extends ConsumerState<_OrderDetail> {
  String? msg;
  bool msgWarn = false;

  void _say(String m, {bool warn = false}) => setState(() {
    msg = m;
    msgWarn = warn;
  });

  Future<void> _reprint() async {
    try {
      await ref.read(printServiceProvider).printOrder(widget.order);
      _say('小票发给打印机了');
    } on PrinterError catch (e) {
      _say(e.message, warn: true);
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    }
  }

  Future<void> _void() async {
    final ctrl = TextEditingController();
    final reason = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        title: Text('作废 #${widget.order['ticket_no']}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('作废后这张单不算钱也不算库存，记录还留着。', style: TextStyle(color: _muted)),
            const SizedBox(height: 12),
            AppField(key: const Key('void.reason'), controller: ctrl, autofocus: true, label: '为什么作废'),
          ],
        ),
        actions: [
          FButton(variant: .ghost, mainAxisSize: .min, onPress: () => Navigator.pop(ctx), child: const Text('不作废')),
          FButton(variant: .destructive, mainAxisSize: .min, key: const Key('void.ok'), onPress: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('作废')),
        ],
      ),
    );
    if (reason == null) return;
    if (reason.isEmpty) {
      _say('要写作废原因', warn: true);
      return;
    }
    try {
      final o = await ref.read(apiProvider).post('/orders/${widget.order['id']}/void', {'reason': reason}) as Map<String, dynamic>;
      _say('作废了');
      widget.onChanged(o);
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    }
  }

  Future<void> _edit() async {
    try {
      final catalog = await ref.read(catalogProvider.future);
      ref.read(cashierProvider.notifier).openForEdit(widget.order, catalog.products);
      ref.read(navIndexProvider.notifier).go(0);
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    }
  }

  Future<void> _history() async {
    try {
      final rows = (await ref.read(apiProvider).get('/orders/ticket/${widget.order['ticket_no']}') as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      await showAppDialog<void>(
        context: context,
        builder: (ctx) => AppDialog(
          title: Text('#${widget.order['ticket_no']} 改单记录'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final o in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('第 ${o['version']} 版　${money(o['receivable'] as int)}　${statusLabel[o['status']] ?? o['status']}', style: const TextStyle(color: C.text, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text([for (final l in o['lines'] as List) '${l['product_name']} ${_qty(l['qty'])}${l['unit_name']}'].join('、'), style: const TextStyle(color: C.muted, fontSize: 13)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          actions: [FButton(mainAxisSize: .min, onPress: () => Navigator.pop(ctx), child: const Text('关'))],
        ),
      );
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final st = o['status'] as String;
    final live = st == 'paid' || st == 'credit';
    final lines = [...(o['lines'] as List).cast<Map<String, dynamic>>()]..sort((a, b) => (a['line_no'] as int).compareTo(b['line_no'] as int));
    final groups = <String?, List<Map<String, dynamic>>>{};
    for (final l in lines) {
      groups.putIfAbsent(l['point_name'] as String?, () => []).add(l);
    }
    final split = groups.keys.any((k) => k != null);
    return Padding(
      key: const Key('order.detail'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('#${o['ticket_no']}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
              const SizedBox(width: 12),
              Text(o['buyer_name'] as String, style: const TextStyle(fontSize: 18)),
              const SizedBox(width: 12),
              Text(
                statusLabel[st] ?? st,
                style: TextStyle(color: statusColor(st), fontWeight: FontWeight.w600),
              ),
              if ((o['version'] as int) > 1) Text('　第 ${o['version']} 版', style: const TextStyle(color: _muted)),
              const Spacer(),
              Text('开单日期 ${o['order_date']}', style: const TextStyle(color: _muted)),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: C.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _line),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListView(
                children: [
                  for (final e in groups.entries) ...[
                    if (split)
                      Semantics(
                        header: true,
                        child: Container(
                          color: C.accentSoft,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          child: Row(
                            children: [
                              const Icon(Icons.place_outlined, color: C.accent, size: 18),
                              const SizedBox(width: 7),
                              Expanded(child: Text(e.key == null ? '不分收货点' : '收货点 · ${e.key}', maxLines: 2, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: C.accent))),
                              const SizedBox(width: 8),
                              Text('小计 ${money(e.value.fold<int>(0, (a, l) => a + (l['amount'] as int)))}', style: const TextStyle(color: C.accent, fontWeight: FontWeight.w600, fontFeatures: tabular)),
                            ],
                          ),
                        ),
                      ),
                    for (final l in e.value)
                      Container(
                        padding: EdgeInsets.fromLTRB(split ? 40 : 16, 10, 16, 10),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Color(0xFFF4F4F5))),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_title(l), style: const TextStyle(fontWeight: FontWeight.w600)),
                                  if ((l['note'] as String?)?.isNotEmpty ?? false) Text('备注：${l['note']}', style: const TextStyle(fontSize: 12, color: _muted)),
                                ],
                              ),
                            ),
                            Expanded(flex: 2, child: Text('${_qty(l['qty'])} ${l['unit_name']}')),
                            Expanded(flex: 2, child: Text('${money(l['unit_price'] as int)}/${l['unit_name']}')),
                            Expanded(
                              flex: 2,
                              child: Text(
                                money(l['amount'] as int),
                                textAlign: TextAlign.right,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            children: [
              Text('货款 ${_n(o['goods_total'] as int)}'),
              if ((o['discount'] as int) > 0) Text('优惠 ${_n(o['discount'] as int)}'),
              if ((o['surcharge'] as int) > 0) Text('多收 ${_n(o['surcharge'] as int)}'),
              Text('应收 ${_n(o['receivable'] as int)}', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('实收 ${_n(o['paid'] as int)}'),
              Text('还欠 ${_n(o['unpaid'] as int)}', style: const TextStyle(color: C.warn)),
              if ((o['note'] as String?)?.isNotEmpty ?? false) Text('备注：${o['note']}'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (live) FButton(mainAxisSize: .min, key: const Key('order.edit'), onPress: _edit, child: const Text('改单')),
              if (live) const SizedBox(width: 12),
              FButton(variant: .outline, mainAxisSize: .min, key: const Key('order.reprint'), onPress: st == 'void' ? null : _reprint, child: const Text('重打小票')),
              const SizedBox(width: 12),
              FButton(variant: .outline, mainAxisSize: .min, key: const Key('order.history'), onPress: _history, child: const Text('改单记录')),
              const Spacer(),
              if (live)
                FButton(
                  variant: .ghost,
                  mainAxisSize: .min,
                  key: const Key('order.void'),
                  onPress: _void,
                  child: const Text('作废', style: TextStyle(color: C.warn)),
                ),
            ],
          ),
          // 提示占的位置一直留着，出提示时按钮不往上跳
          SizedBox(
            height: 28,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: msg == null
                  ? null
                  : Text(
                      msg!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: msgWarn ? C.warn : C.accent),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

String _qty(Object? q) => fmtNum(num.parse(q.toString()));
String _title(Map<String, dynamic> l) {
  final spec = (l['spec_name'] as String?) ?? '';
  return spec.isEmpty ? l['product_name'] as String : '${l['product_name']}($spec)';
}
