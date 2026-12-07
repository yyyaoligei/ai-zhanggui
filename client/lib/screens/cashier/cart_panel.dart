import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models.dart' show DeliveryPoint;
import '../../state/cart.dart';
import '../../state/cashier.dart';
import '../../motion.dart';
import '../../theme.dart';
import 'dialogs.dart';
import '../../widgets/dialog.dart';

const _line = C.line;
const _soft = C.bg;
const _muted = C.muted;

/// 右侧：标签页、买家、购物车、合计和按钮。
class CartPanel extends ConsumerWidget {
  const CartPanel({super.key, required this.onSettle});
  final VoidCallback onSettle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(cashierProvider);
    final c = ref.read(cashierProvider.notifier);
    final d = c.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabs(context, c),
        _buyerHeader(context, c),
        Expanded(child: _cart(context, c)),
        _footer(c, d),
      ],
    );
  }

  Widget _tabs(BuildContext context, Cashier c) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < c.drafts.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  key: Key('tab.$i'),
                  onTap: () => c.switchTab(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: i == c.current ? C.surface : const Color(0xFFF4F4F5),
                      border: i == c.current
                          ? const Border(
                              top: BorderSide(color: _line),
                              left: BorderSide(color: _line),
                              right: BorderSide(color: _line),
                            )
                          : null,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          c.tabName(i),
                          key: Key('tab.label.$i'),
                          style: TextStyle(fontWeight: i == c.current ? FontWeight.w600 : FontWeight.w400, color: i == c.current ? C.text : _muted),
                        ),
                        if (c.drafts.length > 1) ...[
                          const SizedBox(width: 4),
                          InkWell(
                            key: Key('tab.close.$i'),
                            onTap: () => _closeTab(context, c, i),
                            child: const Icon(Icons.close, size: 14, color: _muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            IconButton(
              key: const Key('tab.new'),
              tooltip: '新开一单',
              onPressed: c.newTab,
              icon: const Icon(Icons.add, color: C.accent),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _closeTab(BuildContext context, Cashier c, int i) async {
    if (!c.drafts[i].isEmpty) {
      final yes = await showAppDialog<bool>(
        context: context,
        builder: (ctx) => AppDialog(
          content: Text('「${c.tabName(i)}」里还有货，确定不要了？'),
          actions: [
            FButton(variant: .ghost, mainAxisSize: .min, onPress: () => Navigator.pop(ctx, false), child: const Text('留着')),
            FButton(mainAxisSize: .min, key: const Key('tab.close.yes'), onPress: () => Navigator.pop(ctx, true), child: const Text('不要了')),
          ],
        ),
      );
      if (yes != true) return;
    }
    c.closeTab(i);
  }

  Widget _buyerHeader(BuildContext context, Cashier c) {
    final b = c.buyer;
    final d = c.draft;
    final sub = <InlineSpan>[];
    if (b != null) {
      if (b.activePoints.isNotEmpty) sub.add(TextSpan(text: '${b.activePoints.length} 个收货点 · '));
      sub.add(TextSpan(text: b.isCash ? '默认现结' : '默认赊欠'));
    } else if (d.buyerId == null) {
      sub.add(const TextSpan(text: '散客 · 现结'));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _soft)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${d.buyerName} ',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        children: sub,
                        style: const TextStyle(fontSize: 12, color: _muted),
                      ),
                    ],
                  ),
                ),
                if (b != null && (b.debt > 0 || b.caixmOldDebt > 0))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 13, color: _muted),
                        children: [
                          const TextSpan(text: '欠 '),
                          TextSpan(
                            text: money(b.debt),
                            style: const TextStyle(color: C.warn, fontWeight: FontWeight.w600),
                          ),
                          if (b.caixmOldDebt > 0) TextSpan(text: '　菜小秘旧欠 ${money(b.caixmOldDebt)}（只看）'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          FButton(
            variant: .outline,
            mainAxisSize: .min,
            key: const Key('buyer.change'),
            onPress: () async {
              final r = await showBuyerPicker(context);
              if (r != null) await c.setBuyer(r.buyer);
            },
            child: Text(d.buyerId == null ? '选买家' : '换买家'),
          ),
        ],
      ),
    );
  }

  Widget _cart(BuildContext context, Cashier c) {
    final d = c.draft;
    final b = c.buyer;
    final usePoints = (b?.activePoints.isNotEmpty ?? false) || d.lines.any((l) => l.pointId != null);
    final children = <Widget>[
      if (usePoints)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('接下来加到', style: TextStyle(fontSize: 13, color: C.text2, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final point in b?.activePoints ?? const <DeliveryPoint>[])
                    _destination(c, point.id, point.name),
                  _destination(c, null, '不分收货点'),
                ],
              ),
            ],
          ),
        ),
      Container(
        color: const Color(0xFFFAFAFA),
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
        child: const _Row(
          cells: ['货品', '数量', '单价', '小计'],
          style: TextStyle(color: _muted, fontSize: 12),
        ),
      ),
    ];
    if (!usePoints) {
      for (var i = 0; i < d.lines.length; i++) {
        children.add(_LineRow(line: d.lines[i], index: i, onTap: () => c.selectLine(i), onRemove: () => _confirmRemove(context, c, i)));
      }
    } else {
      final groups = d.groups();
      final ids = groups.map((g) => g.pointId).toList();
      if (!ids.contains(d.activePoint)) groups.add(PointGroup(d.activePoint, [], 0));
      for (final g in groups) {
        final active = g.pointId == d.activePoint;
        final canMove = g.indexes.isNotEmpty && (b?.activePoints.any((p) => p.id != g.pointId) ?? false);
        children.add(
          _GroupHeader(
            name: c.pointName(g.pointId),
            group: g,
            active: active,
            folded: d.folded.contains(g.pointId),
            onFold: () => c.toggleFold(g.pointId),
            onTap: () => c.setActivePoint(g.pointId),
            onMove: !canMove
                ? null
                : () async {
                    final id = await showPointPicker(context, b!.activePoints, title: '这一组的货改到哪个收货点', exclude: g.pointId, allowNone: g.pointId != null);
                    if (id != -1) c.moveGroup(g.pointId, id);
                  },
          ),
        );
        // 展开 / 收起：高度平滑变化
        children.add(
          AnimatedSize(
            duration: Motion.enter,
            curve: Motion.ease,
            alignment: Alignment.topCenter,
            child: d.folded.contains(g.pointId)
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [for (final i in g.indexes) _LineRow(line: d.lines[i], index: i, indent: true, onTap: () => c.selectLine(i), onRemove: () => _confirmRemove(context, c, i))],
                  ),
          ),
        );
      }
    }
    if (d.lines.isEmpty && !usePoints) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '点左边的货品加进来',
            textAlign: TextAlign.center,
            style: TextStyle(color: C.text3),
          ),
        ),
      );
    }
    return ListView(key: const Key('cart'), children: children);
  }

  Widget _destination(Cashier cashier, int? id, String label) {
    final selected = cashier.draft.activePoint == id;
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: ChoiceChip(
        key: Key('cart.point.${id ?? 'none'}'),
        selected: selected,
        showCheckmark: true,
        checkmarkColor: C.accent,
        selectedColor: C.accentSoft,
        backgroundColor: C.surface,
        side: BorderSide(color: selected ? C.accent : C.line),
        labelStyle: TextStyle(color: selected ? C.accent : C.text2, fontWeight: selected ? FontWeight.w600 : FontWeight.normal),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        onSelected: (_) => cashier.setActivePoint(id),
      ),
    );
  }

  Future<void> _confirmRemove(BuildContext context, Cashier c, int i) async {
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        content: Text('删掉「${c.draft.lines[i].title}」？', style: const TextStyle(fontSize: 17)),
        actions: [
          FButton(variant: .ghost, mainAxisSize: .min, key: const Key('line.x.no'), onPress: () => Navigator.pop(ctx, false), child: const Text('不删')),
          FButton(variant: .destructive, mainAxisSize: .min, key: const Key('line.x.yes'), onPress: () => Navigator.pop(ctx, true), child: const Text('删掉')),
        ],
      ),
    );
    if (yes == true) c.removeLine(i);
  }

  Widget _footer(Cashier c, dynamic d) {
    final draft = c.draft;
    final groups = draft.groups().where((g) => g.pointId != null).length;
    final countText = groups > 0 ? '$groups 个收货点 · ${draft.lines.length} 样' : '${draft.lines.length} 样货';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _line)),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(countText, style: const TextStyle(color: _muted)),
              const Spacer(),
              const Text('合计 '),
              // 合计像秤上的读数：等宽数字，变了就滚到新值
              MoneyTween(
                draft.total,
                format: money,
                textKey: const Key('cart.total'),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600, fontFeatures: tabular),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _bigOutlined('存单', const Key('draft.save'), c.newTab)),
              const SizedBox(width: 12),
              // 「打标签」等标签机（平板蓝牙）接上再放回来；现在结算框里可以勾要不要打
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 52,
                  child: FButton(
                    mainAxisSize: .min,
                    key: const Key('settle'),
                    onPress: onSettle,
                    child: const Text('下单结算', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bigOutlined(String label, Key key, VoidCallback? onTap) => SizedBox(
    height: 52,
    child: FButton(
      variant: .outline,
      mainAxisSize: .min,
      key: key,
      onPress: onTap,
      child: Text(label, style: const TextStyle(fontSize: 16)),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.cells, this.style, this.widgets, this.trailing});
  final List<String> cells;
  final TextStyle? style;
  final List<Widget>? widgets;
  final Widget? trailing; // 最右边留 36 宽给 ×，表头也留空对齐

  @override
  Widget build(BuildContext context) {
    final w = widgets ?? [for (final c in cells) Text(c, style: style)];
    return Row(
      children: [
        Expanded(flex: 14, child: w[0]),
        Expanded(flex: 10, child: w[1]),
        Expanded(flex: 10, child: w[2]),
        Expanded(
          flex: 9,
          child: Align(alignment: Alignment.centerRight, child: w[3]),
        ),
        SizedBox(width: 36, child: trailing),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.index, required this.onTap, required this.onRemove, this.indent = false});
  final CartLine line;
  final int index;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  final bool indent; // 在收货点下面：往里缩，看得出是这一组的货

  @override
  Widget build(BuildContext context) {
    final noQty = line.qty <= 0;
    final noPrice = line.price == null;
    return InkWell(
      key: Key('line.$index'),
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(indent ? 32 : 16, 10, 4, 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: _soft)),
        ),
        child: _Row(
          cells: const [],
          trailing: IconButton(
            key: Key('line.x.$index'),
            tooltip: '删掉这样货',
            onPressed: onRemove,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18, color: C.text3),
          ),
          widgets: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  line.title,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (line.note.isNotEmpty)
                  Text(
                    '备注：${line.note}',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
              ],
            ),
            Text(noQty ? '没填' : '${Qty.format(line.qty)} ${line.unitName}', style: TextStyle(color: noQty ? C.warn : null)),
            Text(noPrice ? '没价' : '${money(line.price!)}/${line.unitName}', style: TextStyle(color: noPrice ? C.warn : null)),
            Text(money(line.amount), style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.name, required this.group, required this.active, required this.folded, required this.onFold, required this.onTap, this.onMove});
  final String name;
  final PointGroup group;
  final bool active;
  final bool folded;
  final VoidCallback onFold;
  final VoidCallback onTap;
  final VoidCallback? onMove;

  @override
  Widget build(BuildContext context) {
    final none = group.pointId == null;
    final ink = active ? C.accent : (none ? _muted : C.text);
    return InkWell(
      key: Key('group.${group.pointId ?? 'none'}'),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: active ? const Color(0xFFE4E4E7) : const Color(0xFFF4F4F5),
          border: Border(left: BorderSide(color: active ? C.accent : const Color(0xFFD4D4D8), width: 4)),
        ),
        child: Row(
          children: [
            Icon(none ? Icons.help_outline : Icons.place_outlined, size: 18, color: ink),
            const SizedBox(width: 6),
            Text(none ? '' : '收货点  ', style: TextStyle(fontSize: 12, color: ink)),
            Text(
              name,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: ink),
            ),
            if (active)
              const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Text('正在加货', style: TextStyle(fontSize: 12, color: C.accent)),
              ),
            const Spacer(),
            if (onMove != null)
              FButton(
                variant: .ghost,
                mainAxisSize: .min,
                key: Key('group.move.${group.pointId ?? 'none'}'),
                onPress: onMove,
                child: Text(none ? '分到收货点' : '换收货点', style: const TextStyle(fontSize: 13)),
              ),
            Text('${group.count} 样', style: const TextStyle(color: _muted, fontSize: 13)),
            const SizedBox(width: 12),
            Text(money(group.total), style: const TextStyle(fontWeight: FontWeight.w600)),
            IconButton(
              key: Key('group.fold.${group.pointId ?? 'none'}'),
              tooltip: folded ? '展开' : '收起',
              onPressed: onFold,
              visualDensity: VisualDensity.compact,
              icon: AnimatedRotation(
                turns: folded ? 0.5 : 0,
                duration: Motion.enter,
                curve: Motion.ease,
                child: const Icon(Icons.expand_less, size: 20, color: _muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
