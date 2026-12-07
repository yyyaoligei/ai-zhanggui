import 'package:forui/forui.dart';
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
  NavItem('收银', FLucideIcons.shoppingCart, (_) => const CashierScreen()),
  NavItem('识图', FLucideIcons.scanText, (_) => const PlaceholderScreen('识图开单', '第 4 步做')),
  NavItem('订单', FLucideIcons.receiptText, (_) => const OrdersScreen()),
  NavItem('买家', FLucideIcons.users, (_) => const BuyersScreen()),
  NavItem('货品', FLucideIcons.package, (_) => const ProductsScreen()),
  NavItem('入库', FLucideIcons.packagePlus, (_) => const PlaceholderScreen('采购入库', '第 4 步做')),
  NavItem('统计', FLucideIcons.chartColumn, (_) => const PlaceholderScreen('统计', '第 4 步做')),
  NavItem('我的', FLucideIcons.user, (_) => const MeScreen()),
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
    // 导航尺寸固定，选中块按位置算出来，切换时滑过去
    const top = 16.0, header = 32.0, gap = 12.0, step = 64.0, footer = 16.0 + 4 + 16;
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const Key('nav'),
            width: 76,
            decoration: const BoxDecoration(
              color: C.nav,
              border: Border(right: BorderSide(color: C.line)),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final last = navItems.length - 1;
                final y = idx < last ? top + header + gap + idx * step : box.maxHeight - footer - step;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedPositioned(
                      key: const Key('nav.indicator'),
                      duration: Motion.enter,
                      curve: Motion.ease,
                      left: 6,
                      top: y,
                      width: 64,
                      height: 56,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: C.accentSoft,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: C.line),
                          boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 3, offset: Offset(0, 1))],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: top),
                      child: Column(
                        children: [
                          const SizedBox(
                            height: header,
                            child: Text(
                              'AI\n掌柜',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, height: 1.2),
                            ),
                          ),
                          const SizedBox(height: gap),
                          for (var i = 0; i < last; i++) nav(i),
                          const Spacer(),
                          nav(last),
                          const SizedBox(height: 4),
                          SizedBox(
                            height: 16,
                            child: Text(me?.name ?? '', maxLines: 1, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.2)),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          Expanded(
            child: PageFade(
              child: KeyedSubtree(key: ValueKey(idx), child: navItems[idx].builder(context)),
            ),
          ),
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
      child: SizedBox(
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            key: Key('nav.${item.label}'),
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 18, color: active ? C.accent : Colors.white),
                  const SizedBox(height: 4),
                  Text(
                    item.label,
                    maxLines: 1,
                    style: TextStyle(color: active ? C.accent : Colors.white, fontSize: 12, fontWeight: active ? FontWeight.w600 : FontWeight.w400, height: 1.2),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
