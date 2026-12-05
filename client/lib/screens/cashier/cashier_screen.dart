import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../api/api_client.dart';
import '../../models.dart';
import '../../printing/printer.dart';
import '../../state/cashier.dart';
import '../../state/catalog.dart';
import '../../motion.dart';
import '../../theme.dart';
import 'cart_panel.dart';
import 'dialogs.dart';
import 'line_editor.dart';
import 'product_grid.dart';
import 'settle_dialog.dart';

/// 收银开单：分类 | 货品 | 右侧购物车（点一行变键盘）。
class CashierScreen extends ConsumerStatefulWidget {
  const CashierScreen({super.key, this.onSettle});

  /// 下单结算（结算框在下一个任务接上）。
  final void Function(BuildContext context)? onSettle;

  @override
  ConsumerState<CashierScreen> createState() => _CashierScreenState();
}

class _CashierScreenState extends ConsumerState<CashierScreen> {
  int? _category; // null = 全部
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    ref.watch(cashierProvider);
    final c = ref.read(cashierProvider.notifier);
    return Row(
      children: [
        _categories(catalog.value?.categories ?? const []),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              children: [
                _searchBar(),
                const SizedBox(height: 12),
                Expanded(
                  child: catalog.when(
                    data: (cat) => ProductGrid(products: _filter(cat.products), hints: c.hint, onTap: (p, anchor) => _addProduct(p, anchor)),
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (e, _) => Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(e is ApiError ? e.message : '货品没拿到：$e', style: const TextStyle(color: C.warn)),
                          const SizedBox(height: 12),
                          FButton(variant: .outline, mainAxisSize: .min, onPress: () => ref.invalidate(catalogProvider), child: const Text('重试')),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          width: 470,
          decoration: const BoxDecoration(
            color: C.surface,
            border: Border(left: BorderSide(color: Color(0xFFE4E4E7))),
          ),
          child: FadeSwitch(
            duration: Motion.pop,
            child: c.editing != null ? const LineEditor(key: ValueKey('editor')) : CartPanel(key: const ValueKey('cart'), onSettle: () => _settle(context)),
          ),
        ),
      ],
    );
  }

  List<Product> _filter(List<Product> all) {
    final q = _query.trim().toUpperCase();
    return all.where((p) {
      if (_category != null && p.categoryId != _category) return false;
      if (q.isEmpty) return true;
      return p.pinyin.toUpperCase().startsWith(q) || p.name.toUpperCase().contains(q);
    }).toList();
  }

  Future<void> _addProduct(Product p, Rect? anchor) async {
    final c = ref.read(cashierProvider.notifier);
    final specs = p.activeSpecs;
    Spec? s = specs.first;
    if (specs.length > 1) {
      s = await showSpecPicker(
        context,
        p,
        c.hint.lastSpecs[p.id],
        anchor: anchor,
        price: (sp) {
          final unit = sp.hasSmall ? sp.defaultSell : 'big';
          final h = c.hint.priceFor(sp, unit);
          return h == null ? null : ('${money(h.price)}/${sp.unitName(unit)}', sourceLabel[h.source] ?? '');
        },
      );
      if (s == null) return;
    }
    c.addSpec(p, s);
  }

  void _settle(BuildContext context) {
    final problems = ref.read(cashierProvider.notifier).draft.problems();
    if (problems.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(problems.take(3).join('；'))));
      return;
    }
    if (widget.onSettle != null) {
      widget.onSettle!(context);
      return;
    }
    _openSettle(context);
  }

  Future<void> _openSettle(BuildContext context) async {
    final order = await showSettle(context);
    if (order == null || !context.mounted) return;
    final printer = ref.read(printServiceProvider);
    Future<String?> print() async {
      try {
        await printer.printOrder(order);
        return null;
      } on PrinterError catch (e) {
        return e.message;
      } on ApiError catch (e) {
        return e.message;
      }
    }

    final err = order['print_receipt'] == true ? await print() : null;
    if (!context.mounted) return;
    await showDone(context, order, printError: err, onPrint: print);
  }

  Widget _categories(List<Category> cats) {
    Widget item(String label, int? id, Key key) {
      final active = _category == id;
      return InkWell(
        key: key,
        onTap: () => setState(() => _category = id),
        child: Container(
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? const Color(0xFFF4F4F5) : C.surface,
            border: Border(left: BorderSide(color: active ? C.accent : Colors.transparent, width: 4)),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 14, color: active ? C.accent : const Color(0xFF3F3F46), fontWeight: active ? FontWeight.w600 : FontWeight.w400),
          ),
        ),
      );
    }

    return Container(
      width: 104,
      decoration: const BoxDecoration(
        color: C.surface,
        border: Border(right: BorderSide(color: Color(0xFFE4E4E7))),
      ),
      child: ListView(padding: const EdgeInsets.only(top: 64), children: [item('全部', null, const Key('cat.all')), for (final c in cats) item(c.name, c.id, Key('cat.${c.id}'))]),
    );
  }

  Widget _searchBar() {
    return SizedBox(
      height: 44,
      child: TextField(
        key: const Key('search'),
        onChanged: (v) => setState(() => _query = v),
        decoration: InputDecoration(
          hintText: '搜货品（拼音首字母也行）',
          prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF71717A)),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFD4D4D8)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Color(0xFFD4D4D8)),
          ),
        ),
      ),
    );
  }
}
