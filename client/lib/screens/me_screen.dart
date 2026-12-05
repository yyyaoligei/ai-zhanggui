import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../state/session.dart';
import '../theme.dart';

class MeScreen extends ConsumerWidget {
  const MeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final me = s.me!;
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('我的', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const SizedBox(height: 24),
          Container(
            width: 480,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: C.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: C.line)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row('员工', '${me.name}（${me.isOwner ? '档主' : '收银员'}）'),
                _row('服务器', s.server),
                const SizedBox(height: 16),
                OutlinedButton(
                  key: const Key('me.logout'),
                  onPressed: () => ref.read(sessionProvider.notifier).logout(),
                  child: const Text('退出登录'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(width: 72, child: Text(k, style: const TextStyle(color: C.text2))),
          Expanded(child: Text(v)),
        ]),
      );
}
