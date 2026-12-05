import 'package:material_ui/material_ui.dart';

/// 动效：一条缓动曲线、几档时长，全程序统一。
/// 只做说明发生了什么的动效：换页、弹出、展开收起、数字变化、按下。不做循环、弹跳。
class Motion {
  static const ease = Cubic(0.22, 1, 0.36, 1);
  static const press = Duration(milliseconds: 120); // 按下、切换
  static const pop = Duration(milliseconds: 180); // 弹出的小框
  static const enter = Duration(milliseconds: 300); // 换页、展开收起
}

/// 淡入 + 往上升 8px。用在 AnimatedSwitcher 和弹出框里。
Widget fadeRise(Widget child, Animation<double> a) {
  final curved = CurvedAnimation(parent: a, curve: Motion.ease);
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(curved), child: child),
  );
}

/// 内容换了就淡入淡出（旧的直接淡出，新的淡入上升），不叠成两层错位。
class FadeSwitch extends StatelessWidget {
  const FadeSwitch({super.key, required this.child, this.duration = Motion.enter});
  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: duration,
        switchInCurve: Motion.ease,
        switchOutCurve: Motion.ease,
        transitionBuilder: fadeRise,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topLeft, children: [...previous, ?current]),
        child: child,
      );
}

/// 按下时轻轻缩到 0.97，松手弹回。用在键盘按键这种要手感的地方。
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child});
  final Widget child;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool down = false;

  void _set(bool v) {
    if (v != down) setState(() => down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(scale: down ? 0.97 : 1, duration: Motion.press, curve: Motion.ease, child: widget.child),
      );
}

/// 金额变化时数字滚过去（300ms）。
class MoneyTween extends StatelessWidget {
  const MoneyTween(this.fen, {super.key, required this.format, this.style, this.textKey});
  final int fen;
  final String Function(int) format;
  final TextStyle? style;
  final Key? textKey;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: fen.toDouble()),
        duration: Motion.enter,
        curve: Motion.ease,
        builder: (_, v, _) => Text(format(v.round()), key: textKey, style: style),
      );
}
