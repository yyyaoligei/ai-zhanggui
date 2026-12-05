import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

/// 选项按钮（选中 / 没选中）：forui 的按钮，选中是实心黑，没选中是描边。
/// 宽度跟着字走，选中前后一样宽，不会把旁边的挤走。
class AppChip extends StatelessWidget {
  const AppChip({super.key, required this.label, required this.on, required this.onTap, this.big = false});
  final String label;
  final bool on;
  final VoidCallback? onTap;
  final bool big; // 开单页手指点的地方用大一号

  @override
  Widget build(BuildContext context) => FButton(
        variant: on ? .primary : .outline,
        size: big ? .md : .sm,
        mainAxisSize: .min,
        onPress: onTap,
        child: Text(label, maxLines: 1, softWrap: false),
      );
}
