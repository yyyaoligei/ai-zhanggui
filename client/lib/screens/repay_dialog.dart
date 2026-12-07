import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../motion.dart';
import '../state/cart.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/dialog.dart';

const _bg = Color(0xFFF4F4F5);
const _muted = Color(0xFF71717A);

/// 还款框（照菜小秘：买家详情里勾单子，点「还款」弹出来）。
/// 应收 = 勾的单子合计；没勾就是全部欠款，从最早的单冲起。
/// 优惠和实收都用右边的键盘输；不选付款方式（店里都按现金记）。
/// 记好了返回这次还的钱（分），取消返回 null。
Future<int?> showRepay(BuildContext context, {required int buyerId, required String buyerName, required int debt, required int due, required List<int> orderIds}) => showAppDialog<int>(
  context: context,
  barrierDismissible: false,
  builder: (_) => RepayDialog(buyerId: buyerId, buyerName: buyerName, debt: debt, due: due, orderIds: orderIds),
);

class RepayDialog extends ConsumerStatefulWidget {
  const RepayDialog({super.key, required this.buyerId, required this.buyerName, required this.debt, required this.due, required this.orderIds});
  final int buyerId;
  final String buyerName;
  final int debt; // 总欠（分）
  final int due; // 这次应收（分）
  final List<int> orderIds; // 空 = 从最早的单冲起

  @override
  ConsumerState<RepayDialog> createState() => _RepayDialogState();
}

class _RepayDialogState extends ConsumerState<RepayDialog> {
  int discount = 0; // 分
  int? paidTyped; // 人输过实收就按输的，没输就是 应收 − 优惠
  String target = 'paid'; // 键盘在输哪个：paid / discount
  late Keypad pad = Keypad(initial: widget.due * 10);
  String? error;
  bool busy = false;

  int get paid => paidTyped ?? (widget.due - discount).clamp(0, 1 << 40);

  /// 抹零：跟结算框一样，先抹不到 10 元的零头，没有就抹不到 100 元的
  int get roundOff {
    final r10 = widget.due % 1000;
    return r10 > 0 ? r10 : widget.due % 10000;
  }

  void _target(String t) => setState(() {
    target = t;
    pad = Keypad(initial: (t == 'paid' ? paid : discount) * 10);
  });

  void _apply() {
    final fen = pad.value ~/ 10; // 千分之一元 → 分
    if (target == 'paid') {
      paidTyped = fen;
    } else {
      discount = fen;
    }
  }

  void _press(void Function(Keypad) f) => setState(() {
    f(pad);
    _apply();
    error = null;
  });

  Future<void> _submit() async {
    if (busy) return;
    if (paid + discount <= 0) {
      setState(() => error = '填一下这次还多少');
      return;
    }
    final submittedAmount = paid;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(apiProvider).post('/payments', {
        'buyer_id': widget.buyerId,
        'amount': submittedAmount,
        'discount': discount,
        'order_ids': widget.orderIds.isEmpty ? null : widget.orderIds,
        'note': '',
      });
      if (mounted) Navigator.pop(context, submittedAmount);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.message;
        busy = false;
      });
    }
  }

  String _n(int fen) => yuan(fen);

  @override
  Widget build(BuildContext context) {
    final after = widget.debt - paid - discount;
    return PopScope(
      canPop: !busy,
      child: Dialog(
        key: const Key('repay.dialog'),
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: SizedBox(
          width: 860,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${widget.buyerName} · 还款',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '当前欠款 ${money(widget.debt)}　·　${widget.orderIds.isEmpty ? '从最早的欠单冲起' : '已选 ${widget.orderIds.length} 张欠单'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: C.text2, fontFeatures: tabular),
                          ),
                        ],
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
                          key: const Key('repay.close'),
                          borderRadius: BorderRadius.circular(12),
                          onTap: busy ? null : () => Navigator.pop(context),
                          child: const Icon(FLucideIcons.x, color: C.text, size: 22),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 100, child: _left(after)),
                    const SizedBox(width: 12),
                    Expanded(flex: 110, child: _keypad()),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _box(String label, String value, {required String id, required bool on, double size = 24}) => InkWell(
    key: Key('repay.$id'),
    onTap: busy ? null : () => _target(id),
    borderRadius: BorderRadius.circular(10),
    child: AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.press,
      curve: Motion.ease,
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: on ? C.accentSoft : C.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: on ? C.accent : C.line, width: on ? 2 : 1),
      ),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: _muted)),
          const Spacer(),
          Text(
            value,
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w600, color: C.text, fontFeatures: tabular),
          ),
          const SizedBox(width: 4),
          const Text('元', style: TextStyle(color: _muted)),
        ],
      ),
    ),
  );

  Widget _left(int after) {
    final paidText = target == 'paid' && pad.text.isNotEmpty ? pad.text : _n(paid);
    final discText = target == 'discount' && pad.text.isNotEmpty ? pad.text : _n(discount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: _bg, borderRadius: BorderRadius.circular(10)),
          child: Row(
            children: [
              const Text('应收', style: TextStyle(color: _muted)),
              const Spacer(),
              Text(
                _n(widget.due),
                key: const Key('repay.due'),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, fontFeatures: tabular),
              ),
              const SizedBox(width: 4),
              const Text('元', style: TextStyle(color: _muted)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _box('优惠', discText, id: 'discount', on: target == 'discount', size: 20),
            ),
            const SizedBox(width: 8),
            SizedBox(
              height: 64,
              child: FButton(
                variant: .outline,
                mainAxisSize: .min,
                key: const Key('repay.round'),
                onPress: busy || roundOff == 0
                    ? null
                    : () => setState(() {
                        discount = roundOff;
                        if (target == 'discount') pad = Keypad(initial: discount * 10);
                      }),
                child: Text('抹零 ${_n(roundOff)}元'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _box('实收', paidText, id: 'paid', on: target == 'paid', size: 28),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: C.line),
          ),
          child: Row(
            children: [
              const Text('还完还欠', style: TextStyle(color: _muted)),
              const Spacer(),
              Text(
                money(after < 0 ? 0 : after),
                key: const Key('repay.after'),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: after > 0 ? C.warn : C.text, fontFeatures: tabular),
              ),
            ],
          ),
        ),
        // 错误提示的位置一直留着，弹窗不会突然变高
        SizedBox(
          height: 32,
          child: Align(
            alignment: Alignment.bottomLeft,
            child: error == null
                ? null
                : Semantics(
                    liveRegion: true,
                    child: Tooltip(
                      message: error!,
                      excludeFromSemantics: true,
                      child: Text(
                        error!,
                        key: const Key('repay.error'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: C.warn),
                      ),
                    ),
                  ).enter(),
          ),
        ),
      ],
    );
  }

  Widget _keypad() {
    Widget key(String id, Widget child, VoidCallback onTap) => Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.line),
      ),
      child: InkWell(
        key: Key('rkey.$id'),
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onTap,
        child: Center(
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: C.text, fontSize: 26, fontWeight: FontWeight.w500, fontFeatures: tabular),
            child: child,
          ),
        ),
      ),
    );
    Widget digit(String d) => key(d, Text(d), () => _press((p) => p.press(d)));
    const gap = SizedBox(width: 8, height: 8);
    Widget row(List<Widget> cells) => SizedBox(
      height: 56,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[if (i > 0) gap, Expanded(child: cells[i])],
        ],
      ),
    );
    return Column(
      children: [
        row([digit('7'), digit('8'), digit('9')]),
        gap,
        row([digit('4'), digit('5'), digit('6')]),
        gap,
        row([digit('1'), digit('2'), digit('3')]),
        gap,
        row([digit('0'), key('.', const Text('.'), () => _press((p) => p.press('.'))), key('back', const Icon(FLucideIcons.delete, color: C.text, size: 24), () => _press((p) => p.backspace()))]),
        gap,
        SizedBox(
          height: 56,
          width: double.infinity,
          child: FButton(
            key: const Key('repay.ok'),
            onPress: busy ? null : _submit,
            prefix: busy ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)) : null,
            child: Text(busy ? '正在确认收款' : '收款 ${_n(paid)}', style: const TextStyle(fontSize: 20, fontFeatures: tabular)),
          ),
        ),
      ],
    );
  }
}
