import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../theme.dart';

class ProductGrid extends StatelessWidget {
  const ProductGrid({super.key, required this.products, required this.hints, required this.onTap});
  final List<Product> products;
  final PriceHints hints;
  final void Function(Product, Rect? anchor) onTap; // anchor = 点的那张卡片在屏幕上的位置

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) {
      return const Center(child: Text('没有这样的货品', style: TextStyle(color: C.text3)));
    }
    return GridView.builder(
      padding: const EdgeInsets.only(bottom: 16),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 92),
      itemCount: products.length,
      itemBuilder: (_, i) => _ProductCard(product: products[i], hints: hints, onTap: (r) => onTap(products[i], r)),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.hints, required this.onTap});
  final Product product;
  final PriceHints hints;
  final void Function(Rect?) onTap;

  @override
  Widget build(BuildContext context) {
    final specs = product.activeSpecs;
    final multi = specs.length > 1;
    final s = hints.defaultSpec(product);
    final String tag;
    final String line2;
    String line3;
    var line3Accent = false;
    if (multi) {
      tag = '${specs.length} 种规格';
      line2 = '${specs.map((x) => x.name).join(' / ')}　库存 ${specs.map((x) => '${fmtNum(x.stock)}${x.hasSmall ? x.smallUnit : x.bigUnit}').join(' / ')}';
      final last = hints.lastSpecs[product.id];
      line3 = last == null ? '' : '上次买的：${s.name}';
    } else {
      tag = s.hasSmall ? '拆' : '散';
      line2 = [s.hasSmall ? '${s.bigUnit} / ${s.smallUnit}' : s.bigUnit, if (s.hasSmall) s.conversion(), s.stockText()].join('　');
      final unit = s.hasSmall ? s.defaultSell : 'big';
      final h = hints.priceFor(s, unit);
      line3 = h == null ? '没定价，开单时手填' : '${sourceLabel[h.source]} ${money(h.price)}/${s.unitName(unit)}';
      line3Accent = h?.source == 'last' || h?.source == 'pricelist';
    }
    return Material(
      color: C.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: Color(0xFFE1E6E3))),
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
              Row(children: [
                Flexible(child: Text(product.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  decoration: BoxDecoration(color: const Color(0xFFEEF1EF), borderRadius: BorderRadius.circular(4)),
                  child: Text(tag, style: const TextStyle(fontSize: 12, color: Color(0xFF3C4A43))),
                ),
              ]),
              Text(line2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0xFF5B6B63))),
              Text(line3, maxLines: 1, style: TextStyle(fontSize: 13, color: line3Accent ? C.accent : const Color(0xFF5B6B63))),
            ],
          ),
        ),
      ),
    );
  }
}
