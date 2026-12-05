import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../models.dart';
import '../state/cart.dart';
import '../state/catalog.dart';
import '../state/pricing.dart';
import '../state/session.dart';
import '../theme.dart';
import '../widgets/field.dart';
import '../widgets/dialog.dart';
import '../widgets/chip.dart';
import 'product_detail.dart';

const _muted = Color(0xFF71717A);
const _line = Color(0xFFE4E4E7);
final _numFmt = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))];

/// 「64」「64.5」元 → 分；空 → null。
int? _fen(String t) {
  final s = t.trim();
  if (s.isEmpty || !RegExp(r'^\d*\.?\d*$').hasMatch(s) || s == '.') return null;
  return (Qty.parse(s) + 5) ~/ 10;
}

/// 服务器的 "10.000" → "10"
String _num(Object? v) => v == null ? '' : fmtNum(num.parse(v.toString()));

/// 要补资料：没成本，或者有小单位但换算还是导入时的 1。
bool needsWork(Map<String, dynamic> p) {
  if (p['active'] != true) return false;
  for (final s in (p['specs'] as List).cast<Map<String, dynamic>>()) {
    if (s['active'] != true) continue;
    if (s['cost_big'] == null) return true;
    if ((s['small_unit'] as String? ?? '').isNotEmpty && num.parse(s['per_big'].toString()) == 1) return true;
  }
  return false;
}

/// 货品：分类 → 品名 → 规格。改换算、默认卖法、成本、定价公式。
class ProductsScreen extends ConsumerStatefulWidget {
  const ProductsScreen({super.key});

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  List<Map<String, dynamic>> all = [];
  List<Category> cats = [];
  int? catFilter; // null = 全部
  bool todoOnly = false;
  String q = '';
  Map<String, dynamic>? editing; // 选中的货品
  bool editMode = false; // false = 看详情，true = 正在改
  bool creating = false;
  int gen = 0; // 换一个货品编辑时换 key
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider);
    try {
      final c = await api.get('/categories') as List;
      final p = await api.get('/products', query: {'include_inactive': 'true'}) as List;
      if (!mounted) return;
      setState(() {
        cats = [for (final x in c) Category.fromJson(x as Map<String, dynamic>)];
        all = p.cast<Map<String, dynamic>>();
        error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  List<Map<String, dynamic>> get rows {
    final key = q.trim().toUpperCase();
    return all.where((p) {
      if (catFilter != null && p['category_id'] != catFilter) return false;
      if (todoOnly && !needsWork(p)) return false;
      if (key.isNotEmpty && !(p['name'] as String).toUpperCase().contains(key) && !(p['pinyin'] as String? ?? '').contains(key)) return false;
      return true;
    }).toList()..sort((a, b) => (a['active'] == b['active']) ? 0 : (a['active'] == true ? -1 : 1));
  }

  Widget _chip(String label, bool on, VoidCallback onTap, Key key) => Padding(
    padding: const EdgeInsets.only(right: 6, bottom: 6),
    child: AppChip(key: key, label: label, on: on, onTap: onTap),
  );

  String? savedNote; // 刚保存完回到详情时，顶栏显示一句

  void _onSaved(Map<String, dynamic> p, String note) {
    ref.invalidate(catalogProvider);
    setState(() {
      savedNote = note;
      creating = false;
      editMode = false;
      editing = p;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    final todo = all.where(needsWork).length;
    final Widget right = (!creating && editing != null && !editMode)
        ? ProductDetail(
            key: ValueKey('detail$gen'),
            product: editing!,
            categories: cats,
            note: savedNote,
            onEdit: () => setState(() {
              savedNote = null;
              editMode = true;
              gen++;
            }),
          )
        : (creating || editing != null)
        ? ProductEditor(
            key: ValueKey(gen),
            product: creating ? null : editing,
            onCancel: () => setState(() {
              if (creating) {
                creating = false;
              } else {
                editMode = false;
              }
              gen++;
            }),
            categories: cats,
            onCategoryAdded: (c) {
              ref.invalidate(catalogProvider);
              setState(() => cats = [...cats, c]);
            },
            onSaved: _onSaved,
          )
        : const Center(
            child: Text('点左边的货品看详情，或者「新增货品」', style: TextStyle(color: C.text3)),
          );
    return Row(
      children: [
        Material(
          color: C.surface,
          child: Container(
            width: 340,
            decoration: const BoxDecoration(
              border: Border(right: BorderSide(color: _line)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      const Text('货品', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      FButton(
                        mainAxisSize: .min,
                        key: const Key('products.add'),
                        onPress: () => setState(() {
                          creating = true;
                          editing = null;
                          gen++;
                        }),
                        prefix: const Icon(Icons.add, size: 18),
                        child: const Text('新增货品'),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AppField(key: const Key('products.search'), onChanged: (v) => setState(() => q = v), hint: '品名或拼音首字母', prefixIcon: FLucideIcons.search),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 0),
                  child: Wrap(
                    children: [
                      _chip('全部', catFilter == null, () => setState(() => catFilter = null), const Key('cat.all')),
                      for (final c in cats) _chip(c.name, catFilter == c.id, () => setState(() => catFilter = c.id), Key('cat.${c.id}')),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                  child: Row(
                    children: [
                      Text('${list.length} 个货品　$todo 个待补', style: const TextStyle(fontSize: 13, color: _muted)),
                      const Spacer(),
                      _chip('只看待补', todoOnly, () => setState(() => todoOnly = !todoOnly), const Key('products.todo')),
                    ],
                  ),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(error!, style: const TextStyle(color: C.warn)),
                  ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(itemCount: list.length, itemBuilder: (_, i) => _row(list[i])),
                ),
              ],
            ),
          ),
        ),
        Expanded(child: right),
      ],
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final id = p['id'] as int;
    final on = !creating && editing?['id'] == id;
    final specs = (p['specs'] as List).cast<Map<String, dynamic>>().where((s) => s['active'] == true).toList();
    final sub = specs
        .map((s) {
          final n = (s['name'] as String? ?? '').isEmpty ? '' : '${s['name']} ';
          final small = s['small_unit'] as String? ?? '';
          return small.isEmpty ? '$n${s['big_unit']}' : '${n}1${s['big_unit']}=${_num(s['per_big'])}$small';
        })
        .join('　');
    final active = p['active'] == true;
    return InkWell(
      key: Key('product.$id'),
      onTap: () => setState(() {
        savedNote = null;
        editing = p;
        creating = false;
        editMode = false;
        gen++;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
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
                  Text(p['name'] as String, style: TextStyle(fontSize: 15, color: active ? C.text : C.text3)),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: _muted),
                  ),
                ],
              ),
            ),
            if (!active) const Text('已下架', style: TextStyle(fontSize: 12, color: C.text3)),
            if (needsWork(p)) FBadge(key: Key('product.todo.$id'), variant: .destructive, child: const Text('待补')),
          ],
        ),
      ),
    );
  }
}

// ---------------- 编辑 ----------------

class _Formula {
  _Formula(this.mode, String value, this.round) : value = TextEditingController(text: value);
  String mode;
  final TextEditingController value;
  String round;
}

class _SpecForm {
  _SpecForm(Map<String, dynamic>? s)
    : orig = s,
      name = TextEditingController(text: s?['name'] as String? ?? ''),
      big = TextEditingController(text: s?['big_unit'] as String? ?? ''),
      small = TextEditingController(text: s?['small_unit'] as String? ?? ''),
      per = TextEditingController(text: s == null ? '' : _num(s['per_big'])),
      jin = TextEditingController(text: _num(s?['small_jin'])),
      cost = TextEditingController(text: s?['cost_big'] == null ? '' : yuan(s!['cost_big'] as int)),
      stock = TextEditingController(),
      defaultSell = s?['default_sell'] as String? ?? 'big',
      active = s?['active'] as bool? ?? true,
      locked = s?['locked'] as bool? ?? false,
      bigF = _Formula(s?['big_mode'] as String? ?? 'none', _num(s?['big_value']), s?['big_round'] as String? ?? 'up'),
      smallF = _Formula(s?['small_mode'] as String? ?? 'none', _num(s?['small_value']), s?['small_round'] as String? ?? 'up');

  final Map<String, dynamic>? orig;
  final TextEditingController name, big, small, per, jin, cost, stock;
  String defaultSell;
  final bool locked; // 开过单：单位和换算锁住
  bool active;
  final _Formula bigF, smallF;

  int? get id => orig?['id'] as int?;
  int? get origCost => orig?['cost_big'] as int?;
  String get bigName => big.text.trim().isEmpty ? '大单位' : big.text.trim();
  String get smallName => small.text.trim().isEmpty ? '小单位' : small.text.trim();
  bool get hasSmall => small.text.trim().isNotEmpty;

  int? price(String unit) {
    final f = unit == 'big' ? bigF : smallF;
    return formulaPrice(mode: f.mode, value: f.value.text, round: f.round, costBig: _fen(cost.text), perBig: hasSmall ? per.text : '1', unit: unit);
  }
}

class ProductEditor extends ConsumerStatefulWidget {
  const ProductEditor({super.key, required this.product, required this.categories, required this.onCategoryAdded, required this.onSaved, this.onCancel});
  final Map<String, dynamic>? product;
  final List<Category> categories;
  final void Function(Category) onCategoryAdded;
  final void Function(Map<String, dynamic> fresh, String note) onSaved;
  final VoidCallback? onCancel;

  @override
  ConsumerState<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends ConsumerState<ProductEditor> {
  late Map<String, dynamic>? p = widget.product;
  late final name = TextEditingController(text: p?['name'] as String? ?? '');
  late int? categoryId = p?['category_id'] as int?;
  late bool active = p?['active'] as bool? ?? true;
  late List<_SpecForm> specs = _specsOf(p);
  String? msg;
  bool msgWarn = false;
  bool busy = false;

  static List<_SpecForm> _specsOf(Map<String, dynamic>? p) => p == null ? [_SpecForm(null)] : [for (final s in (p['specs'] as List).cast<Map<String, dynamic>>()) _SpecForm(s)];

  void _say(String m, {bool warn = false}) => setState(() {
    msg = m;
    msgWarn = warn;
  });

  String? _problem() {
    if (name.text.trim().isEmpty) return '品名要填';
    final used = specs.where((s) => s.active).toList();
    if (used.isEmpty) return '至少留一个规格';
    for (final s in used) {
      final label = specs.length > 1 && s.name.text.trim().isNotEmpty ? '「${s.name.text.trim()}」' : '';
      if (s.big.text.trim().isEmpty) return '$label大单位要填（件、箱、斤……）';
      if (s.hasSmall && (Qty.parse(s.per.text.trim().isEmpty ? '0' : s.per.text.trim()) <= 0)) {
        return '${label}1${s.bigName}=几${s.smallName}要填';
      }
      if (s.defaultSell == 'small' && !s.hasSmall) return '$label没有小单位，只能按${s.bigName}开单';
      for (final f in [s.bigF, if (s.hasSmall) s.smallF]) {
        if (f.mode != 'none' && _fen(f.value.text) == null) return '$label定价公式里的数要填';
      }
      if (s.cost.text.trim().isNotEmpty && _fen(s.cost.text) == null) return '$label成本填得不对';
    }
    return null;
  }

  Map<String, dynamic> _body() => {
    'name': name.text.trim(),
    'pinyin': p == null ? null : p!['pinyin'],
    'category_id': categoryId,
    'graded': p?['graded'] ?? false,
    'allow_oversell': p?['allow_oversell'] ?? true,
    'active': active,
    'specs': [
      for (var i = 0; i < specs.length; i++)
        {
          'id': specs[i].id,
          'name': specs[i].name.text.trim(),
          'big_unit': specs[i].big.text.trim(),
          'small_unit': specs[i].small.text.trim(),
          'per_big': specs[i].hasSmall ? specs[i].per.text.trim() : '1',
          'small_jin': specs[i].hasSmall && specs[i].jin.text.trim().isNotEmpty ? specs[i].jin.text.trim() : null,
          'default_sell': specs[i].hasSmall ? specs[i].defaultSell : 'big',
          // 原有规格的成本走「改成本」，先看价格变化
          'cost_big': specs[i].id == null ? _fen(specs[i].cost.text) : specs[i].origCost,
          'big_mode': specs[i].bigF.mode,
          'big_value': specs[i].bigF.mode == 'none' ? null : specs[i].bigF.value.text.trim(),
          'big_round': specs[i].bigF.round,
          'small_mode': specs[i].hasSmall ? specs[i].smallF.mode : 'none',
          'small_value': specs[i].hasSmall && specs[i].smallF.mode != 'none' ? specs[i].smallF.value.text.trim() : null,
          'small_round': specs[i].smallF.round,
          'sort': i,
          'active': specs[i].active,
          if (specs[i].id == null && specs[i].stock.text.trim().isNotEmpty) 'opening_stock': specs[i].stock.text.trim(),
        },
    ],
  };

  Future<void> _save() async {
    final problem = _problem();
    if (problem != null) return _say(problem, warn: true);
    final api = ref.read(apiProvider);
    // 原有规格里改了成本的
    final costChanges = [
      for (final s in specs)
        if (s.id != null && _fen(s.cost.text) != null && _fen(s.cost.text) != s.origCost) (s, _fen(s.cost.text)!),
    ];
    setState(() => busy = true);
    try {
      final r = (p == null ? await api.post('/products', _body()) : await api.put('/products/${p!['id']}', _body())) as Map<String, dynamic>;
      var note = '保存好了';
      if (costChanges.isNotEmpty) {
        final rows = <(String, Map<String, dynamic>)>[];
        for (final (s, cost) in costChanges) {
          final ch = await api.post('/specs/${s.id}/cost-preview', {'cost_big': cost}) as List;
          final label = s.name.text.trim().isEmpty ? name.text.trim() : '${name.text.trim()}(${s.name.text.trim()})';
          for (final c in ch) {
            rows.add((label, (c as Map<String, dynamic>)..['unit_name'] = c['unit'] == 'small' ? s.smallName : s.bigName));
          }
        }
        final ok = rows.isEmpty || await _confirmCost(rows);
        if (ok) {
          for (final (s, cost) in costChanges) {
            await api.put('/specs/${s.id}/cost', {'cost_big': cost});
          }
          if (rows.isNotEmpty) note = '保存好了，成本和 ${rows.length} 个价格已改';
        } else {
          note = '保存好了，成本没改';
        }
      }
      // 改成本是在存货品之后单独改的，所以重新读一遍，界面显示服务器上的最新数据
      final fresh = await api.get('/products/${r['id']}') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        p = fresh;
        specs = _specsOf(fresh);
      });
      widget.onSaved(fresh, note);
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirmCost(List<(String, Map<String, dynamic>)> rows) async {
    String m(Object? fen) => fen == null ? '没价' : money(fen as int);
    final r = await showAppDialog<bool>(
      context: context,
      builder: (ctx) => AppDialog(
        title: const Text('改成本，这些价格会跟着变'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (label, c) in rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      SizedBox(width: 110, child: Text(c['where'] as String)),
                      SizedBox(
                        width: 40,
                        child: Text(c['unit_name'] as String, style: const TextStyle(color: _muted)),
                      ),
                      SizedBox(width: 120, child: Text('${m(c['before'])} → ${m(c['after'])}', textAlign: TextAlign.right)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              const Text('以前开的单子不变。', style: TextStyle(fontSize: 12, color: _muted)),
            ],
          ),
        ),
        actions: [
          FButton(variant: .outline, mainAxisSize: .min, key: const Key('cost.cancel'), onPress: () => Navigator.pop(ctx, false), child: const Text('取消')),
          FButton(mainAxisSize: .min, key: const Key('cost.ok'), onPress: () => Navigator.pop(ctx, true), child: const Text('确定改')),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _newCategory() async {
    final c = TextEditingController();
    final n = await showAppDialog<String>(
      context: context,
      builder: (ctx) => AppDialog(
        title: const Text('新分类'),
        content: AppField(key: const Key('newcat.name'), controller: c, autofocus: true, label: '分类名称'),
        actions: [
          FButton(variant: .outline, mainAxisSize: .min, onPress: () => Navigator.pop(ctx), child: const Text('取消')),
          FButton(mainAxisSize: .min, key: const Key('newcat.ok'), onPress: () => Navigator.pop(ctx, c.text.trim()), child: const Text('加上')),
        ],
      ),
    );
    if (n == null || n.isEmpty) return;
    try {
      final r = await ref.read(apiProvider).post('/categories', {'name': n, 'sort': 0});
      final cat = Category.fromJson(r as Map<String, dynamic>);
      widget.onCategoryAdded(cat);
      setState(() => categoryId = cat.id);
    } on ApiError catch (e) {
      _say(e.message, warn: true);
    }
  }

  Widget _chip(String label, bool on, VoidCallback? onTap, Key key) => Padding(
    padding: const EdgeInsets.only(right: 6),
    child: AppChip(key: key, label: label, on: on, onTap: onTap),
  );

  Widget _field(String label, TextEditingController c, Key key, {bool number = false, String? hint, double? width, bool enabled = true}) {
    final f = AppField(key: key, controller: c, inputFormatters: number ? _numFmt : null, onChanged: (_) => setState(() {}), label: label, hint: hint, enabled: enabled);
    return width == null ? Expanded(child: f) : SizedBox(width: width, child: f);
  }

  Widget _formulaRow(int i, _SpecForm s, String unit) {
    final f = unit == 'big' ? s.bigF : s.smallF;
    final k = unit == 'big' ? 'big' : 'small';
    final uName = unit == 'big' ? s.bigName : s.smallName;
    final price = s.price(unit);
    final String result;
    if (f.mode == 'none') {
      result = '开单时手填';
    } else if (price != null) {
      result = '= ${money(price)}';
    } else if (f.mode != 'fixed' && _fen(s.cost.text) == null) {
      result = '先填成本';
    } else {
      result = '';
    }
    void set(String m) => setState(() => f.mode = m);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: Text('$uName价', style: const TextStyle(color: _muted)),
          ),
          _chip('不设', f.mode == 'none', () => set('none'), Key('spec.${k}Mode.$i.none')),
          _chip('成本×', f.mode == 'mul', () => set('mul'), Key('spec.${k}Mode.$i.mul')),
          _chip('成本+', f.mode == 'add', () => set('add'), Key('spec.${k}Mode.$i.add')),
          _chip('固定', f.mode == 'fixed', () => set('fixed'), Key('spec.${k}Mode.$i.fixed')),
          const SizedBox(width: 6),
          // 选「不设」时这块只是看不见、位置照占，切换时整行不跳
          Visibility(
            visible: f.mode != 'none',
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 96,
                  child: AppField(
                    key: Key('spec.${k}Value.$i'),
                    controller: f.value,
                    inputFormatters: _numFmt,
                    onChanged: (_) => setState(() {}),
                    hint: switch (f.mode) {
                      'mul' => '乘几倍',
                      'add' => '加几元',
                      _ => '几元',
                    },
                  ),
                ),
                const SizedBox(width: 10),
                _chip('向上凑整', f.round == 'up', () => setState(() => f.round = 'up'), Key('spec.${k}Round.$i.up')),
                _chip('向下', f.round == 'down', () => setState(() => f.round = 'down'), Key('spec.${k}Round.$i.down')),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            result,
            key: Key('spec.${k}Price.$i'),
            style: TextStyle(color: price != null ? C.accent : C.text3, fontWeight: price != null ? FontWeight.w600 : FontWeight.w400),
          ),
        ],
      ),
    );
  }

  Widget _specCard(int i) {
    final s = specs[i];
    final isNew = s.id == null;
    return Opacity(
      opacity: s.active ? 1 : 0.5,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('规格 ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 16),
                _field('规格名（大包、小包……只有一种就空着）', s.name, Key('spec.name.$i'), width: 300),
                const Spacer(),
                if (!s.active)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Text('已停用', style: TextStyle(color: C.warn)),
                  ),
                FButton(
                  variant: .ghost,
                  mainAxisSize: .min,
                  key: Key('spec.remove.$i'),
                  onPress: () => setState(() {
                    if (isNew) {
                      specs.removeAt(i);
                    } else {
                      s.active = !s.active;
                    }
                  }),
                  child: Text(isNew ? '删掉' : (s.active ? '停用' : '恢复'), style: const TextStyle(color: C.warn)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                // 小单位一填，换算框接在最后面出现，前面的框不挪位置
                _field('大单位', s.big, Key('spec.big.$i'), hint: '件', width: 96, enabled: !s.locked),
                const SizedBox(width: 10),
                _field('${s.bigName}成本（元）', s.cost, Key('spec.cost.$i'), number: true, width: 120),
                if (isNew) ...[const SizedBox(width: 10), _field('现有库存（${s.hasSmall ? s.smallName : s.bigName}）', s.stock, Key('spec.stock.$i'), number: true, width: 130)],
                const SizedBox(width: 10),
                _field('小单位', s.small, Key('spec.small.$i'), hint: '没有就空着', width: 110, enabled: !s.locked),
                if (s.hasSmall) ...[
                  const SizedBox(width: 10),
                  _field('1${s.bigName}=几${s.smallName}', s.per, Key('spec.per.$i'), number: true, width: 120, enabled: !s.locked),
                  const SizedBox(width: 10),
                  _field('1${s.smallName}=几斤', s.jin, Key('spec.jin.$i'), number: true, hint: '看斤数用', width: 120),
                ],
              ],
            ),
            if (s.locked)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('已经开过单，单位和换算不能改；要改请停用这个规格，再加一个新规格', style: TextStyle(fontSize: 12, color: _muted)),
              ),
            if (s.hasSmall)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    const SizedBox(
                      width: 72,
                      child: Text('开单默认', style: TextStyle(color: _muted)),
                    ),
                    _chip('按${s.bigName}', s.defaultSell == 'big', () => setState(() => s.defaultSell = 'big'), Key('spec.def.big.$i')),
                    _chip('按${s.smallName}', s.defaultSell == 'small', () => setState(() => s.defaultSell = 'small'), Key('spec.def.small.$i')),
                    if (s.hasSmall && _fen(s.cost.text) != null && Qty.parse(s.per.text.isEmpty ? '0' : s.per.text) > 0)
                      Text('　${s.smallName}成本 ¥${fmtNum((_fen(s.cost.text)! * 1000 / Qty.parse(s.per.text)) / 100)}', style: const TextStyle(fontSize: 12, color: _muted)),
                  ],
                ),
              ),
            _formulaRow(i, s, 'big'),
            if (s.hasSmall) _formulaRow(i, s, 'small'),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const Key('product.editor'),
          // 详情和编辑的顶栏一样高，切换时不跳
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: const BoxDecoration(
            color: C.surface,
            border: Border(bottom: BorderSide(color: _line)),
          ),
          child: Row(
            children: [
              Text(p == null ? '新增货品' : '改货品', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(width: 16),
              // 提示文字占满中间，保存按钮固定在最右边，不会跟着字数左右挪
              Expanded(
                child: Text(
                  msg ?? '',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: msgWarn ? C.warn : C.accent),
                ),
              ),
              const Text('在卖', style: TextStyle(color: _muted)),
              FSwitch(key: const Key('edit.active'), value: active, onChange: (v) => setState(() => active = v)),
              const SizedBox(width: 12),
              if (widget.onCancel != null) ...[
                FButton(variant: .outline, mainAxisSize: .min, key: const Key('edit.cancel'), onPress: busy ? null : widget.onCancel, child: const Text('取消')),
                const SizedBox(width: 8),
              ],
              FButton(mainAxisSize: .min, key: const Key('edit.save'), onPress: busy ? null : _save, child: const Text('保存')),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [_field('品名', name, const Key('edit.name'), width: 300)]),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const SizedBox(
                      width: 72,
                      child: Text('分类', style: TextStyle(color: _muted)),
                    ),
                    Expanded(
                      child: Wrap(
                        runSpacing: 6,
                        children: [
                          _chip('不分类', categoryId == null, () => setState(() => categoryId = null), const Key('edit.cat.none')),
                          for (final c in widget.categories) _chip(c.name, categoryId == c.id, () => setState(() => categoryId = c.id), Key('edit.cat.${c.id}')),
                          _chip('＋ 新分类', false, _newCategory, const Key('edit.cat.new')),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                for (var i = 0; i < specs.length; i++) _specCard(i),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FButton(
                    variant: .outline,
                    mainAxisSize: .min,
                    key: const Key('spec.add'),
                    onPress: () => setState(() => specs.add(_SpecForm(null))),
                    prefix: const Icon(Icons.add, size: 18),
                    child: const Text('加规格'),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('成本是一个大单位的进价；小单位成本自动按换算除。定价公式算出来的是默认价，凑整到元；买家有报价单或上次价时，开单先用那些。', style: TextStyle(fontSize: 12, color: _muted)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
