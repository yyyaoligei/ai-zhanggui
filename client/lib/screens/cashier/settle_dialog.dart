import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_client.dart';
import '../../state/cart.dart';
import '../../state/cashier.dart';
import '../../state/session.dart';
import '../../state/settle.dart';
import '../../theme.dart';
import 'dialogs.dart';
import '../../widgets/dialog.dart';

const _bg = Color(0xFFF4F4F5);
const _muted = Color(0xFF71717A);
const _ink = Color(0xFF3F3F46);

String _n(int fen) => money(fen).substring(fen < 0 ? 2 : 1);

/// 结算框。下单成功返回服务器的订单，取消返回 null。
Future<Map<String, dynamic>?> showSettle(BuildContext context) => showAppDialog<Map<String, dynamic>>(context: context, barrierDismissible: false, builder: (_) => const SettleDialog());

class SettleDialog extends ConsumerStatefulWidget {
  const SettleDialog({super.key});

  @override
  ConsumerState<SettleDialog> createState() => _SettleDialogState();
}

class _SettleDialogState extends ConsumerState<SettleDialog> {
  late final Cashier c = ref.read(cashierProvider.notifier);
  late final SettleCalc calc;
  late bool printReceipt;
  late bool byItem;
  late bool byPoint;
  DateTime date = DateTime.now();
  String target = 'paid'; // 键盘输到哪：paid 实收 / adjust 优惠或多收
  Keypad pad = Keypad();
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final b = c.buyer;
    final walkIn = c.draft.buyerId == null;
    final d = c.draft;
    // 改单：之前欠里不算这张单原来欠的；实收、优惠照原单
    calc = SettleCalc(goods: d.total, cash: walkIn || (b?.isCash ?? false), prevDebt: (b?.debt ?? 0) - (d.isEdit ? d.origUnpaid : 0));
    if (d.isEdit) {
      calc.setPaid(d.origPaid);
      if (d.origSurcharge > 0) {
        calc.adjustMode = 'surcharge';
        calc.setAdjust(d.origSurcharge);
      } else {
        calc.setAdjust(d.origDiscount);
      }
    }
    printReceipt = ref.read(prefsProvider).getBool('print_receipt') ?? true;
    byItem = b?.labelByItem ?? false;
    byPoint = b?.labelByPoint ?? false;
  }

  void _press(void Function(Keypad) f) {
    setState(() {
      f(pad);
      final fen = pad.value ~/ 10;
      if (target == 'paid') {
        calc.setPaid(fen);
      } else {
        calc.setAdjust(fen);
      }
      error = null;
    });
  }

  void _target(String t) => setState(() {
    target = t;
    pad = Keypad(initial: (t == 'paid' ? calc.paid : calc.adjust) * 10);
  });

  Future<void> _submit({required bool credit}) async {
    if (credit) {
      calc.setPaid(0);
    } else if (calc.paid == 0) {
      calc.setPaid(calc.receivable);
    }
    final p = calc.problem;
    if (p != null) {
      setState(() => error = p);
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(prefsProvider).setBool('print_receipt', printReceipt);
      final order = await c.submit(calc, byItem: byItem, byPoint: byPoint, date: _isToday(date) ? null : date);
      if (mounted) Navigator.pop(context, {...order, 'print_receipt': printReceipt});
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  @override
  Widget build(BuildContext context) {
    final b = c.buyer;
    final d = c.draft;
    final credit = !calc.cash;
    return Dialog(
      key: const Key('settle.dialog'),
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: 1000,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 买家 / 日期 / 关闭
              Row(
                children: [
                  Expanded(
                    flex: 14,
                    child: _pill(
                      Row(
                        children: [
                          Expanded(
                            child: Text(d.buyerName, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                          ),
                          Text(d.buyerId == null ? '散客' : (credit ? '默认赊欠' : '默认现结'), style: const TextStyle(fontSize: 13, color: _muted)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 10,
                    child: InkWell(
                      key: const Key('settle.date'),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: date,
                          firstDate: DateTime.now().subtract(const Duration(days: 60)),
                          lastDate: DateTime.now().add(const Duration(days: 7)),
                        );
                        if (picked != null) setState(() => date = picked);
                      },
                      child: _pill(
                        Row(
                          children: [
                            const Text('开单日期', style: TextStyle(color: _muted)),
                            const Spacer(),
                            Text('${date.month}月${date.day}日${_isToday(date) ? '（今天）' : ''}', style: const TextStyle(fontSize: 16)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: Material(
                      color: _bg,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        key: const Key('settle.close'),
                        borderRadius: BorderRadius.circular(12),
                        onTap: busy ? null : () => Navigator.pop(context),
                        child: const Icon(FLucideIcons.x, color: C.text, size: 22),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // 应收 / 优惠·多收 / 抹零
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 64,
                      child: Text('应收', style: TextStyle(fontSize: 16, color: _ink)),
                    ),
                    SizedBox(
                      width: 120,
                      child: Text(
                        _n(calc.receivable),
                        key: const Key('settle.receivable'),
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [_seg('优惠', 'discount', const Key('settle.mode.discount')), _seg('多收', 'surcharge', const Key('settle.mode.surcharge'))]),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InkWell(
                        key: const Key('settle.adjust'),
                        onTap: () => _target('adjust'),
                        child: Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: C.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: target == 'adjust' ? C.accent : Colors.transparent, width: 2),
                          ),
                          child: Row(
                            children: [
                              Expanded(child: Text(target == 'adjust' && pad.text.isNotEmpty ? pad.text : _n(calc.adjust), style: const TextStyle(fontSize: 18))),
                              const Text('元', style: TextStyle(color: _muted)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      height: 48,
                      child: FButton(
                        variant: .outline,
                        mainAxisSize: .min,
                        key: const Key('settle.round'),
                        onPress: calc.roundOffSuggestion == 0
                            ? null
                            : () => setState(() {
                                calc.adjustMode = 'discount';
                                calc.setAdjust(calc.roundOffSuggestion);
                                if (target == 'adjust') pad = Keypad(initial: calc.adjust * 10);
                              }),
                        child: Text('抹零 ${_n(calc.roundOffSuggestion)}元', style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 100, child: _left(b?.caixmOldDebt ?? 0)),
                  const SizedBox(width: 12),
                  Expanded(flex: 125, child: _right(credit)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(Widget child) => Container(
    height: 48,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(12)),
    child: child,
  );

  Widget _seg(String label, String mode, Key key) {
    final on = calc.adjustMode == mode;
    return InkWell(
      key: key,
      onTap: () => setState(() => calc.adjustMode = mode),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(color: on ? C.accent : Colors.transparent, borderRadius: BorderRadius.circular(8)),
        child: Center(
          widthFactor: 1,
          child: Text(label, style: TextStyle(fontSize: 16, color: on ? Colors.white : _ink)),
        ),
      ),
    );
  }

  Widget _kv(String k, String v, {Key? key, TextStyle? style}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(k, style: const TextStyle(color: _muted)),
        const Spacer(),
        Text(v, key: key, style: style),
      ],
    ),
  );

  Widget _left(int oldDebt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              _kv('货款', _n(calc.goods), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              InkWell(
                key: const Key('settle.paid'),
                onTap: () => _target('paid'),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: target == 'paid' ? C.accent : Colors.transparent, width: 2)),
                  ),
                  child: _kv(
                    '实收',
                    _n(calc.paid),
                    key: const Key('settle.paidText'),
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w600, color: C.warn),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE4E4E7)),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              _kv('之前欠', _n(calc.prevDebt), key: const Key('settle.prevDebt')),
              _kv(
                '本单下欠',
                _n(calc.unpaid),
                key: const Key('settle.unpaid'),
                style: const TextStyle(color: C.warn),
              ),
              const Divider(height: 16, color: Color(0xFFF4F4F5)),
              _kv(
                '结完一共欠',
                _n(calc.debtAfter),
                key: const Key('settle.debtAfter'),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: C.warn),
              ),
              if (oldDebt > 0) _kv('菜小秘旧欠（只看）', _n(oldDebt), style: const TextStyle(color: _muted)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: _check('打小票', printReceipt, (v) => setState(() => printReceipt = v), const Key('settle.print'))),
            const SizedBox(width: 8),
            Expanded(
              child: SizedBox(
                height: 48,
                child: FButton(
                  variant: .outline,
                  mainAxisSize: .min,
                  key: const Key('settle.note'),
                  onPress: () async {
                    final s = await showNoteInput(context);
                    if (s != null) setState(() => c.setOrderNote(s));
                  },
                  child: Text(c.draft.orderNote.isEmpty ? '+ 整单备注' : '备注：${c.draft.orderNote}', overflow: TextOverflow.ellipsis),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const SizedBox(
              width: 48,
              child: Text('打标签', style: TextStyle(fontSize: 13, color: _muted)),
            ),
            Expanded(child: _check('按货品', byItem, (v) => setState(() => byItem = v), const Key('settle.label.item'))),
            const SizedBox(width: 8),
            Expanded(child: _check('按收货点', byPoint, (v) => setState(() => byPoint = v), const Key('settle.label.point'))),
          ],
        ),
        // 错误提示的位置一直留着，弹窗不会突然变高
        SizedBox(
          height: 32,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: error == null
                ? null
                : Text(
                    error!,
                    key: const Key('settle.error'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: C.warn, fontSize: 15),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _check(String label, bool on, ValueChanged<bool> onChanged, Key key) {
    return InkWell(
      key: key,
      onTap: () => onChanged(!on),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: on ? const Color(0xFFF4F4F5) : C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: on ? C.accent : C.line),
        ),
        child: Row(
          children: [
            Icon(on ? FLucideIcons.squareCheck : FLucideIcons.square, size: 20, color: on ? C.accent : _muted),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
  }

  Widget _right(bool credit) {
    Widget key(String id, Widget child, VoidCallback onTap) => Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.line),
      ),
      child: InkWell(
        key: Key('skey.$id'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Center(
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: C.text, fontSize: 28, fontWeight: FontWeight.w500, fontFeatures: tabular),
            child: child,
          ),
        ),
      ),
    );
    Widget digit(String d) => key(d, Text(d), () => _press((p) => p.press(d)));
    const gap = SizedBox(width: 8, height: 8);
    Widget row(List<Widget> cells) => SizedBox(
      height: 64,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[if (i > 0) gap, Expanded(child: cells[i])],
        ],
      ),
    );
    final cashLabel = '收银 ${_n(calc.paid == 0 ? calc.receivable : calc.paid)}';
    return Column(
      children: [
        row([digit('7'), digit('8'), digit('9')]),
        gap,
        row([digit('4'), digit('5'), digit('6')]),
        gap,
        row([digit('1'), digit('2'), digit('3')]),
        gap,
        row([digit('0'), key('.', const Text('.'), () => _press((p) => p.press('.'))), key('back', const Icon(FLucideIcons.delete, color: C.text, size: 26), () => _press((p) => p.backspace()))]),
        gap,
        SizedBox(
          height: 64,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 10,
                child: _actionButton('整单赊欠', const Key('settle.credit'), primary: credit, color: C.warn, onTap: () => _submit(credit: true)),
              ),
              gap,
              Expanded(
                flex: 16,
                child: _actionButton(cashLabel, const Key('settle.cash'), primary: !credit, color: C.accent, onTap: () => _submit(credit: false)),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _actionButton(String label, Key key, {required bool primary, required Color color, required VoidCallback onTap}) {
    return Material(
      color: primary ? color : C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color, width: 2),
      ),
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onTap,
        child: Center(
          child: Text(
            busy ? '正在下单…' : label,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: primary ? Colors.white : color),
          ),
        ),
      ),
    );
  }
}

/// 下单成功的提示：票号；小票没打出来就显示原因，可以再打。
Future<void> showDone(BuildContext context, Map<String, dynamic> order, {String? printError, Future<String?> Function()? onPrint}) {
  return showAppDialog<void>(
    context: context,
    builder: (_) => _DoneDialog(order: order, printError: printError, onPrint: onPrint),
  );
}

class _DoneDialog extends StatefulWidget {
  const _DoneDialog({required this.order, this.printError, this.onPrint});
  final Map<String, dynamic> order;
  final String? printError;
  final Future<String?> Function()? onPrint;

  @override
  State<_DoneDialog> createState() => _DoneDialogState();
}

class _DoneDialogState extends State<_DoneDialog> {
  late String? error = widget.printError;
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: const Text('下单成功'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '票号 ${widget.order['ticket_no']}',
            key: const Key('done.ticket'),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
          ),
          SizedBox(
            height: 32,
            child: Align(
              alignment: Alignment.bottomLeft,
              child: error == null
                  ? null
                  : Text(
                      '小票没打出来：$error',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: C.warn),
                    ),
            ),
          ),
        ],
      ),
      actions: [
        if (widget.onPrint != null)
          FButton(
            variant: .outline,
            mainAxisSize: .min,
            key: const Key('done.print'),
            onPress: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final e = await widget.onPrint!();
                    if (mounted) {
                      setState(() {
                        busy = false;
                        error = e;
                      });
                    }
                  },
            child: Text(error == null ? '再打一张小票' : '再打一次'),
          ),
        FButton(mainAxisSize: .min, key: const Key('done.ok'), onPress: () => Navigator.pop(context), child: const Text('好')),
      ],
    );
  }
}
