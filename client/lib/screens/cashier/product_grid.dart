import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../motion.dart';
import '../../theme.dart';

class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.products, required this.hints, this.editingProductId, required this.onTap});
  final List<Product> products;
  final PriceHints hints;
  final int? editingProductId;
  final void Function(Product, Rect? anchor) onTap; // anchor = 点的那张卡片在屏幕上的位置

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const Center(
        child: Text('没有这样的货品', style: TextStyle(color: C.text3)),
      );
    }
    return GridView.builder(
      // 右边留出滚动条的位置，滚动条不压在卡片上
      padding: const EdgeInsets.only(right: 14, bottom: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 92),
      itemCount: products.length,
      itemBuilder: (_, i) => _ProductCard(product: products[i], hints: hints, editing: products[i].id == editingProductId, onTap: (r) => onTap(products[i], r)),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.hints, required this.editing, required this.onTap});
  final Product product;
  final bool editing;
  final PriceHints hints;
  final void Function(Rect?) onTap;

  @override
  Widget build(BuildContext context) {
    final specs = product.activeSpecs;
    final multi = specs.length > 1;
    final s = hints.defaultSpec(product);
    final String tag;
    final String line2; // 规格 / 单位换算
    String line3; // 多规格：库存；单规格：价格
    var line3Accent = false;
    String corner; // 第一行右边：单规格放库存，多规格放上次买的
    var cornerAccent = false;
    if (multi) {
      tag = '${specs.length} 种规格';
      line2 = specs.map((x) => x.name).join(' / ');
      line3 = '库存 ${specs.map((x) => '${fmtNum(x.stock)}${x.hasSmall ? x.smallUnit : x.bigUnit}').join(' / ')}';
      final last = hints.lastSpecs[product.id];
      corner = last == null ? '' : '上次 ${s.name}';
      cornerAccent = true;
    } else {
      tag = s.hasSmall ? '拆' : '散';
      line2 = [s.hasSmall ? '${s.bigUnit} / ${s.smallUnit}' : s.bigUnit, if (s.hasSmall) s.conversion()].join('　');
      corner = s.stockText();
      final unit = s.hasSmall ? s.defaultSell : 'big';
      final h = hints.priceFor(s, unit);
      line3 = h == null ? '没定价，开单时手填' : '${sourceLabel[h.source]} ${money(h.price)}/${s.unitName(unit)}';
      line3Accent = h?.source == 'last' || h?.source == 'pricelist';
    }
    const muted = Color(0xFF71717A);
    return _HoverCard(
      editing: editing,
      child: InkWell(
        key: Key('product.${product.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          onTap(box == null ? null : box.localToGlobal(Offset.zero) & box.size);
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            product.name,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FBadge(variant: .secondary, child: Text(tag, maxLines: 1)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      corner,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 12, color: cornerAccent ? C.accent : muted),
                    ),
                  ),
                ],
              ),
              Text(
                line2,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: muted),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      line3,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: line3Accent ? C.accent : muted),
                    ),
                  ),
                  if (editing) ...[
                    const SizedBox(width: 6),
                    const Text(
                      '录入中',
                      style: TextStyle(fontSize: 12, color: C.text, fontWeight: FontWeight.w600),
                    ).enter(),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 鼠标移上去边框变深、轻轻浮起一点；按下缩一下
class _HoverCard extends StatefulWidget {
  const _HoverCard({required this.child, required this.editing});
  final Widget child;
  final bool editing;
  @override
  State<_HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<_HoverCard> {
  var _hover = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: PressScale(
      child: AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.press,
        curve: Motion.ease,
        decoration: BoxDecoration(
          color: widget.editing ? C.accentSoft : C.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: widget.editing
                ? C.accent
                : _hover
                ? const Color(0xFFA1A1AA)
                : C.line,
          ),
          boxShadow: [if (_hover) const BoxShadow(color: Color(0x0F000000), blurRadius: 8, offset: Offset(0, 2))],
        ),
        child: Material(type: MaterialType.transparency, child: widget.child),
      ),
    ),
  );
}
