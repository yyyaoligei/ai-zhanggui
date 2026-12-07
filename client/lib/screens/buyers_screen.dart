import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models.dart';
import '../state/cashier.dart';
import '../state/session.dart';
import '../motion.dart';
import '../theme.dart';
import 'repay_dialog.dart';
import 'shell.dart';
import '../widgets/field.dart';
import '../widgets/dialog.dart';
import '../widgets/chip.dart';
import '../widgets/range_picker.dart';

const _muted = Color(0xFF71717A);
const _line = Color(0xFFE4E4E7);

int _fen(String yuanText) => ((double.tryParse(yuanText.trim()) ?? 0) * 100).round();
String _yuanText(int fen) => fen == 0 ? '' : yuan(fen);

/// 上次读到的买家列表。切页回来先显示它，后台再刷新，不用干等。
final buyersCacheProvider = NotifierProvider<BuyersCache, List<Buyer>?>(BuyersCache.new);

class BuyersCache extends Notifier<List<Buyer>?> {
  @override
  List<Buyer>? build() => null;
  void set(List<Buyer> v) => state = v;
}

/// 买家：列表、详情（欠款、未结的单、还款）、新增和修改资料（含收货点）。
class BuyersScreen extends ConsumerStatefulWidget {
  const BuyersScreen({super.key});

  @override
  ConsumerState<BuyersScreen> createState() => _BuyersScreenState();
}

class _BuyersScreenState extends ConsumerState<BuyersScreen> {
  late List<Buyer> rows = ref.read(buyersCacheProvider) ?? [];
  late bool loaded = ref.read(buyersCacheProvider) != null;
  int? selected;
  Buyer? editing; // 正在改的买家
  bool creating = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load('');
  }

  Future<void> _load(String q) async {
    try {
      final r = await ref.read(apiProvider).get('/buyers', query: {if (q.isNotEmpty) 'q': q}) as List;
      if (!mounted) return;
      final list = [for (final b in r) Buyer.fromJson(b as Map<String, dynamic>)].where((b) => !b.isWalkIn).toList();
      if (q.isEmpty) ref.read(buyersCacheProvider.notifier).set(list);
      setState(() {
        rows = list;
        loaded = true;
        error = null;
      });
    } on ApiError catch (e) {
      // 手上有上次的列表就接着用，不整页报错
      if (mounted && !loaded) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget right;
    if (creating || editing != null) {
      right = BuyerEditor(
        key: ValueKey(editing?.id ?? 'new'),
        buyer: editing,
        onDone: (saved) {
          setState(() {
            creating = false;
            editing = null;
            if (saved != null) selected = saved.id;
          });
          _load('');
          if (saved != null) ref.read(cashierProvider.notifier).refreshBuyer(saved.id);
        },
      );
    } else if (selected != null) {
      right = BuyerDetail(key: ValueKey(selected), buyerId: selected!, onEdit: (b) => setState(() => editing = b), onPaid: () => _load(''));
    } else {
      right = const Center(
        child: Text('点左边的买家看详情', style: TextStyle(color: C.text3)),
      );
    }
    return Row(
      children: [
        Container(
          width: 360,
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
                    const Text('买家', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    FButton(
                      mainAxisSize: .min,
                      key: const Key('buyers.add'),
                      onPress: () => setState(() {
                        creating = true;
                        editing = null;
                      }),
                      prefix: const Icon(Icons.add, size: 18),
                      child: const Text('新增买家'),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AppField(key: const Key('buyers.search'), onChanged: _load, hint: '名字或拼音首字母', prefixIcon: FLucideIcons.search),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(!loaded ? '正在读买家…' : '${rows.length} 个买家　一共欠 ${money(rows.fold(0, (a, b) => a + b.debt))}', style: const TextStyle(fontSize: 13, color: _muted)),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(error!, style: const TextStyle(color: C.warn)),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) {
                    final b = rows[i];
                    final on = b.id == selected;
                    return InkWell(
                      key: Key('buyer.${b.id}'),
                      onTap: () => setState(() {
                        selected = b.id;
                        editing = null;
                        creating = false;
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: on ? const Color(0xFFF4F4F5) : null,
                          border: const Border(bottom: BorderSide(color: Color(0xFFF4F4F5))),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(b.name, style: const TextStyle(fontSize: 15)),
                                  Text(
                                    [b.isCash ? '现结' : '赊欠', if (b.activePoints.isNotEmpty) '${b.activePoints.length} 个收货点', if (b.phone.isNotEmpty) b.phone].join(' · '),
                                    style: const TextStyle(fontSize: 12, color: _muted),
                                  ),
                                ],
                              ),
                            ),
                            if (b.debt > 0)
                              Text(
                                money(b.debt),
                                style: const TextStyle(color: C.warn, fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Expanded(child: right),
      ],
    );
  }
}

// ---------------- 详情 + 还款 ----------------

class BuyerDetail extends ConsumerStatefulWidget {
  const BuyerDetail({super.key, required this.buyerId, required this.onEdit, required this.onPaid});
  final int buyerId;
  final void Function(Buyer) onEdit;
  final VoidCallback onPaid;

  @override
  ConsumerState<BuyerDetail> createState() => _BuyerDetailState();
}

class _BuyerDetailState extends ConsumerState<BuyerDetail> {
  Map<String, dynamic>? sum;
  List<Map<String, dynamic>> payments = [];
  String tab = 'unpaid';
  final checked = <int>{};
  String? msg;
  bool msgWarn = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider);
    try {
      final s = await api.get('/buyers/${widget.buyerId}/summary') as Map<String, dynamic>;
      final p = await api.get('/payments', query: {'buyer_id': widget.buyerId}) as List;
      if (!mounted) return;
      setState(() {
        sum = s;
        payments = p.cast<Map<String, dynamic>>();
      });
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          msg = sum == null ? e.message : '买家账目刷新失败：${e.message}';
          msgWarn = true;
        });
      }
    }
  }

  List<Map<String, dynamic>> get unpaid => ((sum?['unpaid_orders'] as List?) ?? []).cast<Map<String, dynamic>>();

  // ---- 时间范围 + 筛选（照菜小秘）。默认：不限时间、只看赊欠、不管备注 ----
  DayRange range = allDays;
  Set<String> statuses = {'credit'}; // credit 赊欠 / settled 已结清 / void 作废
  String? noteFilter; // has 有备注 / none 无备注 / null 不管
  List<Map<String, dynamic>>? found; // 有筛选时从 /orders 查来的单

  bool get filtering => range.from != null || noteFilter != null || !(statuses.length == 1 && statuses.contains('credit'));

  /// 现在列表里显示的单。每张单都有 order_id / ticket_no / order_date / receivable / unpaid / days / goods / status。
  List<Map<String, dynamic>> get rows {
    if (!filtering || found == null) {
      return [
        for (final o in unpaid) {...o, 'status': 'credit'},
      ];
    }
    return found!.where((o) {
      if (!statuses.contains(o['status'])) return false;
      if (noteFilter == 'has' && !(o['has_note'] as bool)) return false;
      if (noteFilter == 'none' && (o['has_note'] as bool)) return false;
      return true;
    }).toList();
  }

  List<Map<String, dynamic>> get creditRows => rows.where((o) => o['status'] == 'credit').toList();
  int get checkedSum => creditRows.where((o) => checked.contains(o['order_id'])).fold(0, (a, o) => a + (o['unpaid'] as int));

  String _day(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _search() async {
    checked.clear();
    if (!filtering) {
      setState(() => found = null);
      return;
    }
    try {
      final list =
          await ref
                  .read(apiProvider)
                  .get('/orders', query: {'buyer_id': widget.buyerId, if (range.from != null) 'day_from': _day(range.from!), if (range.to != null) 'day_to': _day(range.to!), 'limit': 1000})
              as List;
      final today = DateTime.now();
      if (!mounted) return;
      setState(() {
        found = [
          for (final o in list.cast<Map<String, dynamic>>())
            {
              'order_id': o['id'],
              'ticket_no': o['ticket_no'],
              'order_date': o['order_date'],
              'receivable': o['receivable'],
              'unpaid': o['unpaid'],
              'days': DateTime(today.year, today.month, today.day).difference(DateTime.parse(o['order_date'] as String)).inDays,
              'goods': [
                for (final l in (o['lines'] as List).cast<Map<String, dynamic>>())
                  '${l['product_name']}${(l['spec_name'] as String? ?? '').isEmpty ? '' : '(${l['spec_name']})'} ${fmtNum(num.parse(l['qty'].toString()))}${l['unit_name']}',
              ].join('、'),
              'status': o['status'] == 'void' ? 'void' : ((o['unpaid'] as int) > 0 ? 'credit' : 'settled'),
              'has_note': (o['note'] as String? ?? '').isNotEmpty || (o['lines'] as List).any((l) => ((l as Map)['note'] as String? ?? '').isNotEmpty),
            },
        ]..sort((a, b) => (a['order_date'] as String).compareTo(b['order_date'] as String));
      });
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          msg = e.message;
          msgWarn = true;
        });
      }
    }
  }

  Future<void> _pickRange(BuildContext btn) async {
    final box = btn.findRenderObject() as RenderBox?;
    final anchor = box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size;
    final r = await showRangePicker(context, anchor: anchor, current: range);
    if (r == null) return;
    range = r;
    await _search();
  }

  Future<void> _openFilter() async {
    var st = {...statuses};
    var nf = noteFilter;
    final ok = await showFSheet<bool>(
      context: context,
      side: .rtl,
      mainAxisMaxRatio: null,
      constraints: const BoxConstraints(maxWidth: 420),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Widget chip(String label, bool on, VoidCallback tap, Key key) => SizedBox(
            width: 112,
            child: AppChip(key: key, label: label, on: on, onTap: () => set(tap), big: true),
          );
          return Material(
            key: const Key('filter.sheet'),
            color: C.surface,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('筛选', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 24),
                    const Text('状态（可以多选）', style: TextStyle(color: _muted)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (k, label) in [('credit', '赊欠'), ('settled', '已结清'), ('void', '作废')])
                          chip(label, st.contains(k), () => st.contains(k) ? st.remove(k) : st.add(k), Key('filter.status.$k')),
                      ],
                    ),
                    const SizedBox(height: 24),
                    const Text('备注', style: TextStyle(color: _muted)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        chip('有备注', nf == 'has', () => nf = nf == 'has' ? null : 'has', const Key('filter.note.has')),
                        chip('无备注', nf == 'none', () => nf = nf == 'none' ? null : 'none', const Key('filter.note.none')),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FButton(
                              variant: .outline,
                              key: const Key('filter.reset'),
                              onPress: () => set(() {
                                st = {'credit'};
                                nf = null;
                              }),
                              child: const Text('重置'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FButton(key: const Key('filter.ok'), onPress: () => Navigator.pop(ctx, true), child: const Text('确定')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
    if (ok != true) return;
    statuses = st.isEmpty ? {'credit'} : st;
    noteFilter = nf;
    await _search();
  }

  /// 点「还款」：弹出还款框，应收 = 勾的单子合计，没勾就是全部欠款。
  Future<void> _pay(Buyer b, int debt) async {
    final ids = [
      for (final o in creditRows)
        if (checked.contains(o['order_id'])) o['order_id'] as int,
    ];
    final paid = await showRepay(context, buyerId: b.id, buyerName: b.name, debt: debt, due: ids.isEmpty ? debt : checkedSum, orderIds: ids);
    if (paid == null || !mounted) return;
    checked.clear();
    setState(() {
      msg = '已收款 ${money(paid)}';
      msgWarn = false;
    });
    await _load();
    await _search();
    widget.onPaid();
    ref.read(cashierProvider.notifier).refreshBuyer(widget.buyerId);
  }

  Future<void> _revoke(Map<String, dynamic> p) async {
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        content: Text('撤销这笔 ${money(p['amount'] as int)} 的还款？冲掉的欠款会退回到原来的单上。'),
        actions: [
          FButton(variant: .ghost, mainAxisSize: .min, onPress: () => Navigator.pop(ctx, false), child: const Text('不撤销')),
          FButton(variant: .destructive, mainAxisSize: .min, key: const Key('revoke.yes'), onPress: () => Navigator.pop(ctx, true), child: const Text('撤销')),
        ],
      ),
    );
    if (yes != true) return;
    try {
      await ref.read(apiProvider).post('/payments/${p['id']}/revoke');
      setState(() {
        msg = '撤销了';
        msgWarn = false;
      });
      await _load();
      widget.onPaid();
      ref.read(cashierProvider.notifier).refreshBuyer(widget.buyerId);
    } on ApiError catch (e) {
      setState(() {
        msg = e.message;
        msgWarn = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = sum;
    if (s == null) {
      if (msg == null) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(msg!, style: const TextStyle(color: C.warn)),
            const SizedBox(height: 12),
            FButton(
              variant: .outline,
              mainAxisSize: .min,
              key: const Key('buyer.retry'),
              onPress: () {
                setState(() => msg = null);
                _load();
              },
              child: const Text('重新加载'),
            ),
          ],
        ),
      );
    }
    final b = Buyer.fromJson(Map<String, dynamic>.from(s['buyer'] as Map));
    final debt = s['debt'] as int;
    return Padding(
      key: const Key('buyer.detail'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(
                      [
                        if (b.contact.isNotEmpty) b.contact,
                        if (b.phone.isNotEmpty) b.phone,
                        '默认结算：${b.isCash ? '现结' : '赊欠'}',
                        if (b.activePoints.isNotEmpty) '收货点：${b.activePoints.map((p) => p.name).join('、')}',
                      ].join(' · '),
                      style: const TextStyle(color: _muted),
                    ),
                  ],
                ),
              ),
              FButton(variant: .outline, mainAxisSize: .min, key: const Key('buyer.edit'), onPress: () => widget.onEdit(b), child: const Text('编辑资料')),
              const SizedBox(width: 12),
              FButton(
                variant: .outline,
                mainAxisSize: .min,
                key: const Key('buyer.sell'),
                onPress: () async {
                  await ref.read(cashierProvider.notifier).sellTo(b);
                  ref.read(navIndexProvider.notifier).go(0);
                },
                child: const Text('给他开单'),
              ),
              const SizedBox(width: 12),
              FButton(mainAxisSize: .min, key: const Key('buyer.pay'), onPress: debt <= 0 ? null : () => _pay(b, debt), child: const Text('还款')),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _stat('总赊欠（AI掌柜）', money(debt), warn: true),
              const SizedBox(width: 12),
              _stat('最久一笔欠了', s['oldest_days'] == null ? '—' : '${s['oldest_days']} 天'),
              const SizedBox(width: 12),
              _stat('菜小秘旧欠（只看）', money(s['caixm_old_debt'] as int)),
              if (b.balance > 0) ...[const SizedBox(width: 12), _stat('多还的余额', money(b.balance))],
            ],
          ),
          const SizedBox(height: 16),
          Expanded(child: _lists()),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, {bool warn = false}) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: _muted)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: warn ? C.warn : C.text),
          ),
        ],
      ),
    ),
  );

  Widget _checkIcon(bool on) => Icon(on ? FLucideIcons.squareCheck : FLucideIcons.square, size: 22, color: on ? C.accent : _muted);

  /// 列表上面那一行：左边全选（已选几单、合计），右边时间范围、筛选。
  Widget _toolbar() {
    final credit = creditRows;
    final all = credit.isNotEmpty && credit.every((o) => checked.contains(o['order_id']));
    return Container(
      height: 56,
      padding: const EdgeInsets.only(left: 16, right: 12),
      decoration: const BoxDecoration(
        color: Color(0xFFFAFAFA),
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          if (credit.isNotEmpty)
            InkWell(
              key: const Key('unpaid.all'),
              onTap: () => setState(() {
                all ? checked.clear() : checked.addAll(credit.map((o) => o['order_id'] as int));
              }),
              child: Row(
                children: [
                  _checkIcon(all),
                  const SizedBox(width: 12),
                  Text(
                    checked.isEmpty ? '全选' : '已选 ${checked.length} 单',
                    key: const Key('unpaid.selected'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              credit.isEmpty ? '' : (checked.isEmpty ? '不勾就从最早的单冲起' : money(checkedSum)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: checked.isEmpty ? _muted : C.warn, fontWeight: checked.isEmpty ? FontWeight.w400 : FontWeight.w600, fontSize: checked.isEmpty ? 13 : 18),
            ),
          ),
          Builder(
            builder: (btn) => FButton(
              variant: range.from == null ? .outline : .secondary,
              mainAxisSize: .min,
              key: const Key('orders.range'),
              onPress: () => _pickRange(btn),
              prefix: const Icon(FLucideIcons.calendar, size: 16),
              child: Text(range.from == null ? '选择时间范围' : range.label, maxLines: 1),
            ),
          ),
          const SizedBox(width: 8),
          FButton(
            variant: (noteFilter != null || !(statuses.length == 1 && statuses.contains('credit'))) ? .secondary : .outline,
            mainAxisSize: .min,
            key: const Key('orders.filter'),
            onPress: _openFilter,
            prefix: const Icon(FLucideIcons.listFilter, size: 16),
            child: const Text('筛选'),
          ),
        ],
      ),
    );
  }

  Widget _unpaidRow(Map<String, dynamic> o) {
    final id = o['order_id'] as int;
    final on = checked.contains(id);
    final st = o['status'] as String;
    final credit = st == 'credit';
    return InkWell(
      key: credit ? Key('unpaid.$id') : Key('order.row.$id'),
      onTap: credit ? () => setState(() => on ? checked.remove(id) : checked.add(id)) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFFF4F4F5))),
        ),
        child: Row(
          children: [
            // 赊欠的单能勾；已结清 / 作废的写个字，占同样的宽度，后面的列对齐
            SizedBox(
              width: 48,
              child: credit ? Align(alignment: Alignment.centerLeft, child: _checkIcon(on)) : Text(st == 'void' ? '作废' : '已结清', style: TextStyle(fontSize: 12, color: st == 'void' ? C.text3 : C.ok)),
            ),
            SizedBox(
              width: 108,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${o['ticket_no']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: tabular),
                  ),
                  Text((o['order_date'] as String).substring(5), style: const TextStyle(fontSize: 12, color: _muted)),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${o['goods'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  Text('共 ${money(o['receivable'] as int)}　欠了 ${o['days']} 天', style: const TextStyle(fontSize: 12, color: _muted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(credit ? '下欠' : '共', style: const TextStyle(fontSize: 12, color: _muted)),
                Text(
                  money(credit ? o['unpaid'] as int : o['receivable'] as int),
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: credit ? C.warn : (st == 'void' ? C.text3 : C.text),
                    fontFeatures: tabular,
                    decoration: st == 'void' ? TextDecoration.lineThrough : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _lists() {
    Widget tabBtn(String k, String label) => FButton(
      variant: .ghost,
      mainAxisSize: .min,
      key: Key('tab.$k'),
      onPress: () => setState(() => tab = k),
      child: Text(
        label,
        style: TextStyle(fontSize: 15, color: tab == k ? C.accent : _muted, fontWeight: tab == k ? FontWeight.w600 : FontWeight.w400),
      ),
    );
    return Material(
      color: C.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              tabBtn('unpaid', filtering ? '筛出的单 ${rows.length}' : '未结的单 ${unpaid.length}'),
              tabBtn('payments', '还款记录'),
              const SizedBox(width: 12),
              // 提示写在标签右边，不占新的一行
              Expanded(
                child: Semantics(
                  liveRegion: true,
                  child: msg == null
                      ? const SizedBox.shrink()
                      : Align(
                          alignment: Alignment.centerRight,
                          child: Tooltip(
                            message: msg!,
                            excludeFromSemantics: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(msgWarn ? Icons.error_outline : Icons.check_circle_outline, size: 16, color: msgWarn ? C.warn : C.ok),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    msg!,
                                    key: const Key('buyer.msg'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: msgWarn ? C.warn : C.text, fontWeight: FontWeight.w600, fontFeatures: tabular),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ).enter(),
                ),
              ),
              const SizedBox(width: 16),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: tab == 'unpaid'
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _toolbar(),
                      Expanded(
                        child: ListView(
                          children: [
                            for (final (i, o) in rows.indexed) _unpaidRow(o).enter(i: i),
                            if (rows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  filtering ? '没有符合条件的单' : '没有欠款的单',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: C.text3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView(
                    children: [
                      for (final p in payments)
                        ListTile(
                          title: Text(
                            '${money(p['amount'] as int)}${(p['discount'] as int) > 0 ? '　优惠 ${money(p['discount'] as int)}' : ''}',
                            style: TextStyle(decoration: p['revoked_at'] != null ? TextDecoration.lineThrough : null),
                          ),
                          subtitle: Text(
                            '${DateTime.parse(p['created_at'] as String).toLocal().toString().substring(0, 16)}　冲了 ${(p['allocations'] as List).length} 张单${p['revoked_at'] != null ? '　已撤销' : ''}',
                          ),
                          trailing: p['revoked_at'] != null
                              ? null
                              : FButton(
                                  variant: .ghost,
                                  mainAxisSize: .min,
                                  key: Key('payment.revoke.${p['id']}'),
                                  onPress: () => _revoke(p),
                                  child: const Text('撤销', style: TextStyle(color: C.warn)),
                                ),
                        ),
                      if (payments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            '还没有还款记录',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: C.text3),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ---------------- 新增 / 修改资料 ----------------

class _PointRow {
  _PointRow({this.id, String name = '', String plate = '', String phone = '', String note = '', this.active = true})
    : name = TextEditingController(text: name),
      plate = TextEditingController(text: plate),
      phone = TextEditingController(text: phone),
      note = TextEditingController(text: note);
  final int? id;
  final TextEditingController name, plate, phone, note;
  bool active;
}

class BuyerEditor extends ConsumerStatefulWidget {
  const BuyerEditor({super.key, required this.buyer, required this.onDone});
  final Buyer? buyer; // null = 新增
  final void Function(Buyer? saved) onDone;

  @override
  ConsumerState<BuyerEditor> createState() => _BuyerEditorState();
}

class _BuyerEditorState extends ConsumerState<BuyerEditor> {
  late final b = widget.buyer;
  late final name = TextEditingController(text: b?.name ?? '');
  late final pinyin = TextEditingController(text: b?.pinyin ?? '');
  late final contact = TextEditingController(text: b?.contact ?? '');
  late final phone = TextEditingController(text: b?.phone ?? '');
  late final note = TextEditingController(text: b?.note ?? '');
  late final oldDebt = TextEditingController(text: _yuanText(b?.caixmOldDebt ?? 0));
  late String settle = b?.settleMode ?? 'credit';
  late bool byItem = b?.labelByItem ?? false;
  late bool byPoint = b?.labelByPoint ?? false;
  late int? pricelistId = b?.pricelistId;
  late final points = [for (final p in b?.points ?? const <DeliveryPoint>[]) _PointRow(id: p.id, name: p.name, plate: p.plate, phone: p.phone, note: p.note, active: p.active)];
  List<(int, String)> pricelists = [];
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    ref
        .read(apiProvider)
        .get('/pricelists')
        .then((r) {
          if (mounted) setState(() => pricelists = [for (final p in r as List) (p['id'] as int, p['name'] as String)]);
        })
        .catchError((_) {});
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => error = '买家名称要填');
      return;
    }
    final emptyPoint = points.any((p) => p.active && p.name.text.trim().isEmpty);
    if (emptyPoint) {
      setState(() => error = '收货点名称要填，不要的点「删掉」');
      return;
    }
    final body = {
      'name': name.text.trim(),
      'pinyin': pinyin.text.trim().isEmpty ? null : pinyin.text.trim().toUpperCase(),
      'contact': contact.text.trim(),
      'phone': phone.text.trim(),
      'note': note.text.trim(),
      'settle_mode': settle,
      'label_by_item': byItem,
      'label_by_point': byPoint,
      'pricelist_id': pricelistId,
      'caixm_old_debt': _fen(oldDebt.text),
      'active': true,
      'points': [
        for (var i = 0; i < points.length; i++)
          if (points[i].id != null || points[i].active)
            {
              'id': points[i].id,
              'name': points[i].name.text.trim(),
              'plate': points[i].plate.text.trim(),
              'phone': points[i].phone.text.trim(),
              'note': points[i].note.text.trim(),
              'sort': i,
              'active': points[i].active,
            },
      ],
    };
    setState(() => busy = true);
    try {
      final api = ref.read(apiProvider);
      final r = b == null ? await api.post('/buyers', body) : await api.put('/buyers/${b!.id}', body);
      widget.onDone(Buyer.fromJson(r as Map<String, dynamic>));
    } on ApiError catch (e) {
      setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String label, TextEditingController c, Key key, {String? hint}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: AppField(key: key, controller: c, label: label, hint: hint),
  );

  Widget _toggle(String label, bool on, VoidCallback onTap, Key key) => AppChip(key: key, label: label, on: on, onTap: onTap, big: true);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          decoration: const BoxDecoration(
            color: C.surface,
            border: Border(bottom: BorderSide(color: _line)),
          ),
          child: Row(
            children: [
              Text(b == null ? '新增买家' : '买家资料', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: Text(error!, style: const TextStyle(color: C.warn)),
                ),
              FButton(variant: .outline, mainAxisSize: .min, key: const Key('edit.cancel'), onPress: () => widget.onDone(null), child: const Text('取消')),
              const SizedBox(width: 12),
              FButton(mainAxisSize: .min, key: const Key('edit.save'), onPress: busy ? null : _save, child: const Text('保存')),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('买家（算钱的这一级）', style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 12),
                      _field('买家名称', name, const Key('edit.name')),
                      _field('拼音首字母（不填自动生成）', pinyin, const Key('edit.pinyin')),
                      Row(
                        children: [
                          Expanded(child: _field('联系人', contact, const Key('edit.contact'))),
                          const SizedBox(width: 12),
                          Expanded(child: _field('电话', phone, const Key('edit.phone'))),
                        ],
                      ),
                      DropdownButtonFormField<int?>(
                        key: const Key('edit.pricelist'),
                        initialValue: pricelists.any((p) => p.$1 == pricelistId) ? pricelistId : null,
                        decoration: const InputDecoration(labelText: '报价单'),
                        items: [
                          const DropdownMenuItem<int?>(value: null, child: Text('不用报价单')),
                          for (final p in pricelists) DropdownMenuItem<int?>(value: p.$1, child: Text(p.$2)),
                        ],
                        onChanged: (v) => setState(() => pricelistId = v),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          const SizedBox(
                            width: 96,
                            child: Text('默认结算', style: TextStyle(color: _muted)),
                          ),
                          _toggle('赊欠', settle == 'credit', () => setState(() => settle = 'credit'), const Key('edit.settle.credit')),
                          const SizedBox(width: 8),
                          _toggle('现结', settle == 'cash', () => setState(() => settle = 'cash'), const Key('edit.settle.cash')),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          const SizedBox(
                            width: 96,
                            child: Text('默认打标签', style: TextStyle(color: _muted)),
                          ),
                          _toggle('按货品', byItem, () => setState(() => byItem = !byItem), const Key('edit.labelByItem')),
                          const SizedBox(width: 8),
                          _toggle('按收货点', byPoint, () => setState(() => byPoint = !byPoint), const Key('edit.labelByPoint')),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _field('备注', note, const Key('edit.note')),
                      _field('菜小秘旧欠（只看，不参与算账，元）', oldDebt, const Key('edit.oldDebt')),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('收货点', style: TextStyle(fontWeight: FontWeight.w600)),
                      const Text('送到哪、装给谁；欠款和价格都算在买家身上。没有收货点就跟普通买家一样。', style: TextStyle(fontSize: 12, color: _muted)),
                      const SizedBox(height: 12),
                      for (var i = 0; i < points.length; i++)
                        if (points[i].active) _pointCard(i),
                      FButton(
                        variant: .outline,
                        mainAxisSize: .min,
                        key: const Key('point.add'),
                        onPress: () => setState(() => points.add(_PointRow())),
                        prefix: const Icon(Icons.add, size: 18),
                        child: const Text('加一个收货点'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _pointCard(int i) {
    final p = points[i];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: AppField(key: Key('point.name.$i'), controller: p.name, label: '收货点名称'),
              ),
              FButton(
                variant: .ghost,
                mainAxisSize: .min,
                key: Key('point.remove.$i'),
                onPress: () => setState(() => p.active = false),
                child: const Text('删掉', style: TextStyle(color: C.warn)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AppField(key: Key('point.plate.$i'), controller: p.plate, label: '车牌号'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppField(key: Key('point.phone.$i'), controller: p.phone, label: '手机'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          AppField(key: Key('point.note.$i'), controller: p.note, label: '备注'),
        ],
      ),
    );
  }
}
