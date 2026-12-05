import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/session.dart';
import '../motion.dart';
import '../theme.dart';
import 'buyers_screen.dart';
import 'cashier/cashier_screen.dart';
import 'me_screen.dart';
import 'orders_screen.dart';
import 'products_screen.dart';
import 'placeholder_screen.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.builder);
  final String label;
  final IconData icon;
  final WidgetBuilder builder;
}

final navItems = <NavItem>[
  NavItem('收银', Icons.point_of_sale_outlined, (_) => const CashierScreen()),
  NavItem('识图', Icons.document_scanner_outlined, (_) => const PlaceholderScreen('识图开单', '第 4 步做')),
  NavItem('订单', Icons.receipt_long_outlined, (_) => const OrdersScreen()),
  NavItem('买家', Icons.people_outline, (_) => const BuyersScreen()),
  NavItem('货品', Icons.inventory_2_outlined, (_) => const ProductsScreen()),
  NavItem('入库', Icons.move_to_inbox_outlined, (_) => const PlaceholderScreen('采购入库', '第 4 步做')),
  NavItem('统计', Icons.bar_chart_outlined, (_) => const PlaceholderScreen('统计', '第 4 步做')),
  NavItem('我的', Icons.person_outline, (_) => const MeScreen()),
];

final navIndexProvider = NotifierProvider<NavIndex, int>(NavIndex.new);

class NavIndex extends Notifier<int> {
  @override
  int build() => 0;
  void go(int i) => state = i;
}

class Shell extends ConsumerWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final idx = ref.watch(navIndexProvider);
    final me = ref.watch(sessionProvider).me;
    Widget nav(int i) => _NavButton(item: navItems[i], active: i == idx, onTap: () => ref.read(navIndexProvider.notifier).go(i));
    return Scaffold(
      body: Row(
        children: [
          Container(
            key: const Key('nav'),
            width: 76,
            color: C.nav,
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Column(
              children: [
                const Text('AI\n掌柜', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600, height: 1.2)),
                const SizedBox(height: 12),
                for (var i = 0; i < navItems.length - 1; i++) nav(i),
                const Spacer(),
                nav(navItems.length - 1),
                const SizedBox(height: 4),
                Text(me?.name ?? '', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12)),
              ],
            ),
          ),
          Expanded(child: FadeSwitch(child: KeyedSubtree(key: ValueKey(idx), child: navItems[idx].builder(context)))),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.item, required this.active, required this.onTap});
  final NavItem item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: Motion.press,
        curve: Motion.ease,
        decoration: BoxDecoration(color: active ? C.accent : Colors.transparent, borderRadius: BorderRadius.circular(10)),
        child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('nav.${item.label}'),
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            width: 64,
            height: 56,
            child: Center(
              child: Text(item.label, style: TextStyle(color: active ? Colors.white : const Color(0xFFC9D8D0), fontSize: 13, fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
            ),
          ),
        ),
      ),
      ),
    );
  }
}
