import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_client.dart';
import '../../models.dart';
import '../../state/session.dart';
import '../../motion.dart';
import '../../theme.dart';
import '../../widgets/field.dart';
import '../../widgets/dialog.dart';

/// 选规格：只显示名称和换算，不显示价格；默认（上次买的）排第一个并标出。
/// 选规格：贴着点的那张货品卡片弹出来（下面放不下就往上），不挡住右边的购物车。
Future<Spec?> showSpecPicker(BuildContext context, Product p, int? lastSpecId, {Rect? anchor, (String, String)? Function(Spec)? price}) {
  final specs = [...p.activeSpecs]..sort((a, b) => (a.id == lastSpecId ? 0 : 1).compareTo(b.id == lastSpecId ? 0 : 1));
  Widget panel(BuildContext ctx, double width) => Material(
    key: const Key('specPicker'),
    color: C.surface,
    elevation: 6,
    shadowColor: const Color(0x1F000000),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: C.line),
    ),
    child: SizedBox(
      width: width,
      child: Padding(
        // 外边距 6 + 按钮里 6 = 12，和货品卡片里文字的位置对齐
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${p.name} · 选规格', style: const TextStyle(fontSize: 14, color: Color(0xFF71717A))),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(ctx),
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(FLucideIcons.x, size: 16, color: C.text3),
                ),
              ],
            ),
            for (final s in specs) ...[_SpecButton(spec: s, isLast: s.id == lastSpecId, price: price?.call(s), onTap: () => Navigator.pop(ctx, s)), if (s != specs.last) const SizedBox(height: 6)],
          ],
        ),
      ),
    ),
  );
  final screen0 = MediaQuery.of(context).size;
  final below0 = anchor == null || anchor.bottom + 6 + 56.0 + specs.length * 72 <= screen0.height - 8;
  return showGeneralDialog<Spec>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: const Color(0x14000000),
    transitionDuration: Motion.pop,
    // 在卡片下面就从上往下落，放不下改到卡片上面就从下往上升
    transitionBuilder: (_, a, _, child) => below0 ? fadeDrop(child, a) : fadeRise(child, a),
    pageBuilder: (ctx, _, _) {
      if (anchor == null) return Center(child: panel(ctx, 380));
      final screen = MediaQuery.of(ctx).size;
      final estH = 56.0 + specs.length * 72;
      final below = anchor.bottom + 6 + estH <= screen.height - 8;
      return Stack(
        children: [Positioned(left: anchor.left, top: below ? anchor.bottom + 6 : null, bottom: below ? null : screen.height - anchor.top + 6, child: panel(ctx, anchor.width))],
      );
    },
  );
}

class _SpecButton extends StatelessWidget {
  const _SpecButton({required this.spec, required this.isLast, required this.onTap, this.price});
  final Spec spec;
  final bool isLast;
  final (String, String)? price; // （¥23/包, 默认）
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isLast ? const Color(0xFFF4F4F5) : C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: isLast ? C.accent : C.line, width: isLast ? 1.5 : 1),
      ),
      child: InkWell(
        key: Key('spec.${spec.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          height: 64,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            // 名字一行、换算一行，都不在半中间折行
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        spec.name.isEmpty ? spec.bigUnit : spec.name,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                      ),
                      if (spec.conversion().isNotEmpty)
                        Text(
                          spec.conversion(),
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF3F3F46)),
                        ),
                    ],
                  ),
                ),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      price?.$1 ?? '没定价',
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: price == null ? 13 : 16, fontWeight: price == null ? FontWeight.w400 : FontWeight.w600, color: price == null ? C.text3 : C.text),
                    ),
                    Text(
                      [if (isLast) '上次买的', if (price != null && price!.$2.isNotEmpty) price!.$2].join(' · '),
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(fontSize: 12, color: isLast ? C.accent : const Color(0xFF71717A)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 换买家：拼音首字母或名字搜。返回 null 表示取消；返回 walkIn 表示临时客户。
class BuyerChoice {
  BuyerChoice(this.buyer);
  final Buyer? buyer; // null = 临时客户
}

Future<BuyerChoice?> showBuyerPicker(BuildContext context) => showAppDialog<BuyerChoice>(context: context, builder: (_) => const _BuyerPicker());

class _BuyerPicker extends ConsumerStatefulWidget {
  const _BuyerPicker();

  @override
  ConsumerState<_BuyerPicker> createState() => _BuyerPickerState();
}

class _BuyerPickerState extends ConsumerState<_BuyerPicker> {
  List<Buyer> _rows = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String q) async {
    try {
      final rows = await ref.read(apiProvider).get('/buyers', query: {if (q.isNotEmpty) 'q': q}) as List;
      if (!mounted) return;
      setState(() {
        _rows = [for (final r in rows) Buyer.fromJson(r as Map<String, dynamic>)].where((b) => !b.isWalkIn).toList();
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SizedBox(
        width: 520,
        height: 600,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('选买家', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(FLucideIcons.x, size: 16, color: C.text3),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              AppField(key: const Key('buyer.search'), autofocus: true, onChanged: _search, hint: '名字或拼音首字母', prefixIcon: FLucideIcons.search),
              const SizedBox(height: 8),
              ListTile(key: const Key('buyer.pick.walkin'), title: const Text('临时客户'), subtitle: const Text('散客，默认现结'), onTap: () => Navigator.pop(context, BuyerChoice(null))),
              const Divider(height: 1),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!, style: const TextStyle(color: C.warn)),
                ),
              Expanded(
                child: ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (_, i) {
                    final b = _rows[i];
                    return ListTile(
                      key: Key('buyer.pick.${b.id}'),
                      title: Text(b.name),
                      subtitle: Text([if (b.activePoints.isNotEmpty) '${b.activePoints.length} 个收货点', b.isCash ? '现结' : '赊欠'].join(' · ')),
                      trailing: b.debt > 0 ? Text('欠 ${money(b.debt)}', style: const TextStyle(color: C.warn)) : null,
                      onTap: () => Navigator.pop(context, BuyerChoice(b)),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 浮层跟随购物车里的添加按钮，空间不足时由 FPopover 翻转位置。
class AddPointButton extends StatelessWidget {
  const AddPointButton({super.key, required this.points, required this.current, required this.onSelected, required this.onCreate});
  final List<DeliveryPoint> points;
  final int? current;
  final ValueChanged<int?> onSelected;
  final Future<void> Function(String) onCreate;

  @override
  Widget build(BuildContext context) => FPopover(
    semanticsLabel: '选择收货点',
    childAnchor: Alignment.bottomLeft,
    popoverAnchor: Alignment.topLeft,
    autofocus: true,
    constraints: const FPortalConstraints(maxWidth: 288, maxHeight: 320),
    builder: (_, controller, _) => FButton(
      variant: .outline,
      mainAxisSize: .min,
      key: const Key('group.add'),
      onPress: controller.toggle,
      prefix: const Icon(Icons.add, size: 16),
      child: const Text('收货点'),
    ),
    popoverBuilder: (_, controller) {
      Widget option(int? id, String name) {
        final selected = current == id;
        return Semantics(
          selected: selected,
          child: ListTile(
            key: Key('point.pick.${id ?? 'none'}'),
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            selected: selected,
            selectedTileColor: C.accentSoft,
            selectedColor: C.accent,
            leading: Icon(id == null ? Icons.layers_outlined : Icons.place_outlined, size: 18),
            title: Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: selected ? const Icon(Icons.check, size: 18) : null,
            onTap: () {
              controller.hide();
              onSelected(id);
            },
          ),
        );
      }
      return Material(
        key: const Key('point.add.dialog'),
        type: MaterialType.transparency,
        child: SizedBox(
          width: 272,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  const SizedBox(width: 10),
                  const Expanded(child: Text('选择收货点', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
                  IconButton(key: const Key('point.add.close'), tooltip: '关闭', visualDensity: VisualDensity.compact, icon: const Icon(Icons.close, size: 17), onPressed: controller.hide),
                ]),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    children: [
                      for (final p in points) option(p.id, p.name),
                      if (points.isNotEmpty) const Divider(height: 8, color: C.line),
                      option(null, '不分收货点'),
                    ],
                  ),
                ),
                const Divider(height: 8, color: C.line),
                _NewPointEntry(onCreate: onCreate, onSaved: controller.hide),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _NewPointEntry extends StatefulWidget {
  const _NewPointEntry({required this.onCreate, required this.onSaved});
  final Future<void> Function(String) onCreate;
  final VoidCallback onSaved;

  @override
  State<_NewPointEntry> createState() => _NewPointEntryState();
}

class _NewPointEntryState extends State<_NewPointEntry> {
  final name = TextEditingController();
  bool editing = false;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    final value = name.text.trim();
    if (value.isEmpty || value.runes.length > 64) {
      setState(() => error = '请输入 1 至 64 个字的收货点名称');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.onCreate(value);
      if (mounted) widget.onSaved();
    } on ApiError catch (e) {
      if (mounted) setState(() {
        busy = false;
        error = e.status == 404 ? '服务器尚未支持新建收货点，请更新服务端' : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!editing) {
      return FButton(key: const Key('point.new'), variant: .ghost, prefix: const Icon(Icons.add, size: 16),
        onPress: () => setState(() => editing = true), child: const Text('新建收货点'));
    }
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        AppField(key: const Key('point.new.name'), controller: name, autofocus: true, enabled: !busy,
          hint: '收货点名称', onSubmitted: (_) => save()),
        if (error != null) Text(error!, style: const TextStyle(color: C.warn, fontSize: 12)),
        const SizedBox(height: 6),
        FButton(key: const Key('point.new.save'), onPress: busy ? null : save, child: Text(busy ? '正在保存…' : '保存并选用')),
      ]),
    );
  }
}

/// 移动已有货品或整组时选择目标收货点。返回 -1 = 取消，null = 不分收货点。
Future<int?> showPointPicker(BuildContext context, List<DeliveryPoint> points, {String title = '加到哪个收货点', int? exclude, bool allowNone = true}) async {
  final r = await showAppDialog<int>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(title),
      children: [
        for (final p in points.where((p) => p.id != exclude))
          SimpleDialogOption(
            key: Key('point.pick.${p.id}'),
            onPressed: () => Navigator.pop(ctx, p.id),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(p.name, style: const TextStyle(fontSize: 16)),
            ),
          ),
        if (allowNone)
          SimpleDialogOption(
            key: const Key('point.pick.none'),
            onPressed: () => Navigator.pop(ctx, 0),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('不分收货点', style: TextStyle(fontSize: 16, color: C.text2)),
            ),
          ),
      ],
    ),
  );
  if (r == null) return -1;
  return r == 0 ? null : r;
}

/// 手写一条备注。
Future<String?> showNoteInput(BuildContext context) {
  final ctrl = TextEditingController();
  return showAppDialog<String>(
    context: context,
    builder: (ctx) => AppDialog(
      title: const Text('手写备注'),
      content: AppField(key: const Key('note.input'), controller: ctrl, autofocus: true, onSubmitted: (v) => Navigator.pop(ctx, v.trim())),
      actions: [
        FButton(variant: .ghost, mainAxisSize: .min, onPress: () => Navigator.pop(ctx), child: const Text('取消')),
        FButton(mainAxisSize: .min, key: const Key('note.save'), onPress: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('加上')),
      ],
    ),
  );
}
