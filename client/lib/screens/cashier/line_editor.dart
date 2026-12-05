import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../state/cart.dart';
import '../../state/cashier.dart';
import '../../state/catalog.dart';
import '../../motion.dart';
import '../../theme.dart';
import 'dialogs.dart';

const _muted = Color(0xFF71717A);
const _ink = Color(0xFF3F3F46);

/// 点了一行后右侧变成的键盘：数量、单价、件/包、单品备注。
class LineEditor extends ConsumerWidget {
  const LineEditor({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(cashierProvider);
    final c = ref.read(cashierProvider.notifier);
    // 关掉编辑时，这一页还会淡出一小会儿，那时已经没有正在改的行了
    final l = c.editing;
    final k = c.keypad;
    if (l == null || k == null) return const SizedBox.shrink();
    final presets = ref.watch(notePresetsProvider);
    final words = l.note.split(' ').where((w) => w.isNotEmpty).toSet();
    final extra = words.where((w) => !presets.contains(w));
    final h = c.hint.priceFor(l.spec, l.unit);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 12, 16, 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: Color(0xFFF4F4F5))),
          ),
          child: Row(
            children: [
              IconButton(
                key: const Key('editor.back'),
                tooltip: '返回购物车',
                onPressed: c.ok,
                icon: const Icon(Icons.chevron_left, color: C.accent, size: 28),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.spec.name.isEmpty ? l.product.name : '${l.product.name} · ${l.spec.name}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                    Text(
                      '小计：${money(l.amount)}',
                      style: const TextStyle(fontSize: 13, color: C.warn, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
              if (c.buyer?.activePoints.isNotEmpty ?? false)
                FButton(
                  variant: .ghost,
                  mainAxisSize: .min,
                  key: const Key('line.move'),
                  onPress: () async {
                    final id = await showPointPicker(context, c.buyer!.activePoints, title: '这样货移到哪个收货点', exclude: l.pointId, allowNone: l.pointId != null);
                    if (id != -1) c.moveSelected(id);
                  },
                  child: const Text('换收货点'),
                ),
              FButton(
                variant: .ghost,
                mainAxisSize: .min,
                key: const Key('line.delete'),
                onPress: c.removeSelected,
                child: const Text('删掉', style: TextStyle(color: C.warn)),
              ),
              if (l.spec.hasSmall) _unitToggle(c, l),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: _FieldBox(
                  key: const Key('field.qty'),
                  label: const Text('数量', style: TextStyle(fontSize: 12, color: _ink)),
                  value: c.field == 'qty' ? (k.sumText + (k.text.isEmpty ? (k.sumText.isEmpty ? '0' : '') : k.text)) : Qty.format(l.qty),
                  unit: l.unitName,
                  active: c.field == 'qty',
                  onTap: () => c.setField('qty'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FieldBox(
                  key: const Key('field.price'),
                  label: Text.rich(
                    TextSpan(
                      style: const TextStyle(fontSize: 12, color: _ink),
                      children: [
                        const TextSpan(text: '单价 '),
                        TextSpan(
                          text: sourceLabel[l.source] ?? '',
                          style: const TextStyle(color: C.accent),
                        ),
                      ],
                    ),
                  ),
                  value: c.field == 'price' ? (k.text.isEmpty ? '0' : k.text) : (l.price == null ? '—' : yuan(l.price!)),
                  unit: '元/${l.unitName}',
                  active: c.field == 'price',
                  onTap: () => c.setField('price'),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            [if (l.conversionText().isNotEmpty) '换算：${l.conversionText()}', l.spec.stockText(), if (l.spec.conversion().isNotEmpty) l.spec.conversion()].join('　'),
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              const SizedBox(
                width: double.infinity,
                child: Text('单品备注（不点就是不备注，再点一下取消）', style: TextStyle(fontSize: 13, color: _muted)),
              ),
              for (final w in [...presets, ...extra]) _chip(w, words.contains(w), () => c.toggleNote(w)),
              _chip('+ 手写', false, () async {
                final s = await showNoteInput(context);
                if (s != null && s.isNotEmpty) c.toggleNote(s.replaceAll(' ', ''));
              }, key: const Key('note.custom')),
            ],
          ),
        ),
        const Spacer(),
        _Keypad(hint: h, unitName: l.unitName),
      ],
    );
  }

  Widget _unitToggle(Cashier c, CartLine l) {
    Widget b(String unit) {
      final on = l.unit == unit;
      return InkWell(
        key: Key('unit.$unit'),
        onTap: () => c.setUnit(unit),
        child: Container(
          width: 64,
          height: 44,
          alignment: Alignment.center,
          color: on ? C.accent : C.surface,
          child: Text(l.spec.unitName(unit), style: TextStyle(fontSize: 16, color: on ? Colors.white : _ink)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: C.accent),
        borderRadius: BorderRadius.circular(10),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [b('big'), b('small')]),
    );
  }

  Widget _chip(String w, bool on, VoidCallback onTap, {Key? key}) {
    return InkWell(
      key: key ?? Key('note.$w'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: on ? C.accentSoft : C.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? C.accent : const Color(0xFFD4D4D8)),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            w,
            style: TextStyle(fontSize: 15, color: on ? C.accent : _ink, fontWeight: on ? FontWeight.w600 : FontWeight.w400),
          ),
        ),
      ),
    );
  }
}

class _FieldBox extends StatelessWidget {
  const _FieldBox({super.key, required this.label, required this.value, required this.unit, required this.active, required this.onTap});
  final Widget label;
  final String value;
  final String unit;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFF4F4F5) : C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? C.accent : const Color(0xFFD4D4D8), width: active ? 2 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            label,
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 30, fontWeight: active ? FontWeight.w600 : FontWeight.w400),
                  ),
                ),
                Text(unit, style: const TextStyle(color: _ink)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Keypad extends ConsumerWidget {
  const _Keypad({required this.hint, required this.unitName});
  final PriceHint? hint;
  final String unitName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(cashierProvider.notifier);
    Widget key(String id, Widget child, VoidCallback onTap, {Color color = C.key}) => PressScale(
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('key.$id'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Center(
            child: DefaultTextStyle.merge(
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w600),
              child: child,
            ),
          ),
        ),
      ),
    );
    Widget digit(String d) => key(d, Text(d), () => c.press(d));
    const gap = SizedBox(width: 8, height: 8);
    Widget row(List<Widget> cells) => Expanded(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cells.length; i++) ...[if (i > 0) gap, Expanded(flex: i == 3 ? 9 : 10, child: cells[i])],
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: C.keypadBg, borderRadius: BorderRadius.circular(12)),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(hint == null ? '这个货还没定价，请输单价' : '${sourceLabel[hint!.source]}价 ${money(hint!.price)}/$unitName', style: const TextStyle(color: _muted, fontSize: 15)),
            ),
          ),
          SizedBox(
            height: 62 * 4 + 8 * 3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 30 + 16,
                  child: Column(
                    children: [
                      row([digit('7'), digit('8'), digit('9')]),
                      gap,
                      row([digit('4'), digit('5'), digit('6')]),
                      gap,
                      row([digit('1'), digit('2'), digit('3')]),
                      gap,
                      row([digit('0'), key('.', const Text('.'), () => c.press('.')), key('back', const Icon(Icons.backspace_outlined, color: Colors.white), c.backspace)]),
                    ],
                  ),
                ),
                gap,
                Expanded(
                  flex: 9 * 46 ~/ 30,
                  child: Column(
                    children: [
                      Expanded(
                        child: key('acc', const Text('累加', style: TextStyle(fontSize: 20)), c.accumulate, color: C.keyAlt),
                      ),
                      gap,
                      Expanded(
                        child: key('next', const Text('下一项', style: TextStyle(fontSize: 20)), c.next, color: C.warn),
                      ),
                      gap,
                      Expanded(
                        flex: 2,
                        child: key('ok', const Text('确定', style: TextStyle(fontSize: 22)), c.ok, color: C.accent),
                      ),
                    ],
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
