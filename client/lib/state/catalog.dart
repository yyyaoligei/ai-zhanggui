import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import 'session.dart';

class Catalog {
  Catalog(this.categories, this.products);
  final List<Category> categories;
  final List<Product> products;
}

/// 分类和货品，开单页打开时拿一次；改了货品后 ref.invalidate(catalogProvider)。
final catalogProvider = FutureProvider<Catalog>((ref) async {
  final api = ref.watch(apiProvider);
  final cats = await api.get('/categories') as List;
  final prods = await api.get('/products') as List;
  return Catalog(
    [for (final c in cats) Category.fromJson(c as Map<String, dynamic>)],
    [for (final p in prods) Product.fromJson(p as Map<String, dynamic>)].where((p) => p.activeSpecs.isNotEmpty).toList(),
  );
});

/// 店铺设置（店名、单品备注常用词……）
final shopSettingsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final api = ref.watch(apiProvider);
  return (await api.get('/settings') as Map).cast<String, dynamic>();
});

final notePresetsProvider = Provider<List<String>>((ref) {
  final s = ref.watch(shopSettingsProvider).value;
  final list = s?['note_presets'];
  return list is List ? list.cast<String>() : const [];
});
