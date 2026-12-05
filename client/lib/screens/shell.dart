import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/session.dart';
import '../theme.dart';
import 'me_screen.dart';
import 'placeholder_screen.dart';

class NavItem {
  const NavItem(this.label, this.icon, this.builder);
  final String label;
  final IconData icon;
  final WidgetBuilder builder;
}

final navItems = <NavItem>[
  NavItem('收银', Icons.point_of_sale_outlined, (_) => const PlaceholderScreen('收银开单', '下一个任务就做')),
  NavItem('识图', Icons.document_scanner_outlined, (_) => const PlaceholderScreen('识图开单', '第 4 步做')),
  NavItem('订单', Icons.receipt_long_outlined, (_) => const PlaceholderScreen('订单', '本步任务 5')),
  NavItem('买家', Icons.people_outline, (_) => const PlaceholderScreen('买家', '本步任务 6')),
  NavItem('货品', Icons.inventory_2_outlined, (_) => const PlaceholderScreen('货品', '本步任务 7')),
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
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 88,
            color: C.nav,
            child: Column(
              children: [
                const SizedBox(height: 16),
                const Text('AI掌柜', style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 16),
                for (var i = 0; i < navItems.length; i++)
                  _NavButton(item: navItems[i], active: i == idx, onTap: () => ref.read(navIndexProvider.notifier).go(i)),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(me?.name ?? '', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13)),
                ),
              ],
            ),
          ),
          Expanded(child: navItems[idx].builder(context)),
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
    final color = active ? Colors.white : const Color(0xA6FFFFFF);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Material(
        color: active ? C.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            height: 64,
            width: double.infinity,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(item.icon, color: color, size: 22),
                const SizedBox(height: 4),
                Text(item.label, style: TextStyle(color: color, fontSize: 13, fontWeight: active ? FontWeight.w600 : FontWeight.w400)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
