import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../theme.dart';

const _muted = Color(0xFF71717A);

String _n(Object? v) => v == null ? '' : fmtNum(num.parse(v.toString()));

/// 货品详情：点左边货品先看这个，只读；要改点右上角「修改」。
/// 顶栏和编辑页一样高，「修改」和编辑页的「保存」在同一个位置，切换时不跳。
class ProductDetail extends StatelessWidget {
  const ProductDetail({super.key, required this.product, required this.categories, required this.onEdit, this.note});
  final Map<String, dynamic> product;
  final List<Category> categories;
  final VoidCallback onEdit;
  final String? note; // 刚保存完的提示

  @override
  Widget build(BuildContext context) {
    final p = product;
    final specs = (p['specs'] as List).cast<Map<String, dynamic>>();
    final live = specs.where((s) => s['active'] == true).toList();
    final catId = p['category_id'] as int?;
    final cat = catId == null ? '不分类' : categories.where((c) => c.id == catId).map((c) => c.name).firstOrNull ?? '不分类';
    final active = p['active'] == true;
    final tag = live.length > 1 ? '${live.length} 种规格' : (live.isNotEmpty && (live.first['small_unit'] as String? ?? '').isNotEmpty ? '拆' : '散');
    return Column(
      key: const Key('product.detail'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          // 详情和编辑的顶栏一样高，切换时不跳
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: const BoxDecoration(
            color: C.surface,
            border: Border(bottom: BorderSide(color: C.line)),
          ),
          child: Row(
            children: [
              const Text('货品详情', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  note ?? '',
                  key: const Key('detail.note'),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: C.accent),
                ),
              ),
              FButton(mainAxisSize: .min, key: const Key('detail.edit'), onPress: onEdit, prefix: const Icon(FLucideIcons.pencil, size: 16), child: const Text('修改')),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              p['name'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 10),
                          FBadge(variant: .secondary, child: Text(tag, maxLines: 1)),
                          if (!active) ...[const SizedBox(width: 6), FBadge(variant: .outline, child: const Text('已下架'))],
                        ],
                      ),
                      const SizedBox(height: 8),
                      _kv('分类', cat),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < specs.length; i++) ...[_specCard(i, specs[i], specs.length > 1), const SizedBox(height: 12)],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(Widget child, {bool dim = false}) => Opacity(
    opacity: dim ? 0.5 : 1,
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: C.line),
      ),
      child: child,
    ),
  );

  Widget _kv(String k, String v, {Color? color, Key? key}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 88,
          child: Text(k, style: const TextStyle(color: _muted)),
        ),
        Expanded(
          child: Text(
            v,
            key: key,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color ?? C.text, fontFeatures: tabular),
          ),
        ),
      ],
    ),
  );

  String _formula(Map<String, dynamic> s, String unit) {
    final mode = s['${unit}_mode'] as String? ?? 'none';
    final v = _n(s['${unit}_value']);
    final round = s['${unit}_round'] == 'down' ? '向下凑整' : '向上凑整';
    return switch (mode) {
      'mul' => '成本×$v，$round',
      'add' => '成本+$v元，$round',
      'fixed' => '固定价',
      _ => '',
    };
  }

  Widget _specCard(int i, Map<String, dynamic> s, bool many) {
    final big = s['big_unit'] as String;
    final small = s['small_unit'] as String? ?? '';
    final hasSmall = small.isNotEmpty;
    final name = s['name'] as String? ?? '';
    final conv = [if (hasSmall) '1$big=${_n(s['per_big'])}$small', if (s['small_jin'] != null) '1${hasSmall ? small : big}=${_n(s['small_jin'])}斤'].join(' · ');
    final cost = s['cost_big'] as int?;
    Widget price(String unit) {
      final u = unit == 'big' ? big : small;
      final fen = s['price_$unit'] as int?;
      final f = _formula(s, unit);
      return _kv('$u价', fen == null ? '开单时手填' : '${money(fen)}/$u${f.isEmpty ? '' : '（$f）'}', color: fen == null ? C.text3 : null, key: Key('detail.price.$unit.$i'));
    }

    return _card(
      dim: s['active'] != true,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(many || name.isNotEmpty ? (name.isEmpty ? '规格 ${i + 1}' : name) : '规格', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
              if (s['active'] != true) ...[const SizedBox(width: 8), const Text('已停用', style: TextStyle(color: C.text3))],
            ],
          ),
          const SizedBox(height: 8),
          if (s['locked'] == true)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: Text('已经开过单，单位和换算不能改', style: TextStyle(fontSize: 12, color: _muted)),
            ),
          _kv('单位', hasSmall ? '$big / $small' : big),
          if (conv.isNotEmpty) _kv('换算', conv),
          if (hasSmall) _kv('开单默认', '按${s['default_sell'] == 'small' ? small : big}'),
          _kv('库存', '${_n(s['stock'] ?? 0)}${hasSmall ? small : big}'),
          _kv('$big成本', cost == null ? '没填' : '${money(cost)}/$big', color: cost == null ? C.warn : null),
          price('big'),
          if (hasSmall) price('small'),
        ],
      ),
    );
  }
}
