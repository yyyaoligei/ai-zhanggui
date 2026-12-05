import 'package:material_ui/material_ui.dart';

import '../theme.dart';

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen(this.title, this.when, {super.key});
  final String title;
  final String when;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text('这一页还没做（$when）', style: const TextStyle(color: C.text3)),
        ],
      ),
    );
  }
}
