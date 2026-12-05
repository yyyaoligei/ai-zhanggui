import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

/// 弹窗：走 forui 的弹出动画（淡入 + 轻微放大）和遮罩。
/// builder 里可以放 [AppDialog]（标题 + 内容 + 按钮），也可以放自己画的框。
Future<T?> showAppDialog<T>({required BuildContext context, required WidgetBuilder builder, bool barrierDismissible = true}) =>
    showFDialog<T>(
      context: context,
      barrierDismissible: barrierDismissible,
      builder: (ctx, style, animation) => _DialogAnimation(animation: animation, child: Builder(builder: builder)),
    );

class _DialogAnimation extends InheritedWidget {
  const _DialogAnimation({required this.animation, required super.child});
  final Animation<double> animation;
  @override
  bool updateShouldNotify(_DialogAnimation old) => old.animation != animation;
}

/// 标题、内容、右下角一排按钮。参数名照 Material 的 AlertDialog。
class AppDialog extends StatelessWidget {
  const AppDialog({super.key, this.title, this.content, this.actions = const []});
  final Widget? title;
  final Widget? content;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final animation = context.dependOnInheritedWidgetOfExactType<_DialogAnimation>()?.animation;
    return FDialog(
      animation: animation,
      constraints: const BoxConstraints(minWidth: 320, maxWidth: 480),
      builder: (context, style) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) DefaultTextStyle(style: style.titleTextStyle, child: title!),
            if (title != null && content != null) const SizedBox(height: 10),
            if (content != null) DefaultTextStyle.merge(style: style.bodyTextStyle.copyWith(fontSize: 14), child: content!),
            if (actions.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: 8), a],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
