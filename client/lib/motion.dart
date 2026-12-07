import 'package:animations/animations.dart';
import 'package:flutter_animate/flutter_animate.dart';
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
    child: SlideTransition(
      position: Tween(begin: const Offset(0, 0.012), end: Offset.zero).animate(curved),
      child: child,
    ),
  );
}

/// 从上往下落：淡入 + 从上方 10px 落下 + 顶边为轴微微展开。用在锚在卡片下的小窗。
Widget fadeDrop(Widget child, Animation<double> a) {
  final curved = CurvedAnimation(parent: a, curve: Motion.ease);
  return AnimatedBuilder(
    animation: curved,
    child: child,
    builder: (_, c) => Opacity(
      opacity: curved.value,
      child: Transform.translate(
        offset: Offset(0, -10 * (1 - curved.value)),
        child: Transform(alignment: Alignment.topCenter, transform: Matrix4.diagonal3Values(1, 0.94 + 0.06 * curved.value, 1), child: c),
      ),
    ),
  );
}

/// 换整页：旧页立刻拿掉，新页快速淡入。不叠两层，不会看着像残影、卡顿。
class PageFade extends StatelessWidget {
  const PageFade({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: Motion.pop,
    reverseDuration: Duration.zero,
    switchInCurve: Motion.ease,
    transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
    layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
    child: child,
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

/// 同一块区域里「往里走 / 退回来」：旧的先往一边淡出，新的再从另一边滑进来，两层不叠在一起。
/// 用 Google 官方 animations 包里 Material 的「共享轴」动效。reverse = 退回来（反方向）。
class AxisSwitch extends StatelessWidget {
  const AxisSwitch({super.key, required this.child, this.reverse = false, this.duration = Motion.enter});
  final Widget child;
  final bool reverse;
  final Duration duration;

  @override
  Widget build(BuildContext context) => PageTransitionSwitcher(
    duration: duration,
    reverse: reverse,
    transitionBuilder: (child, a, b) => SharedAxisTransition(animation: a, secondaryAnimation: b, transitionType: SharedAxisTransitionType.horizontal, fillColor: Colors.white, child: child),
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
    child: AnimatedScale(scale: down && !MediaQuery.disableAnimationsOf(context) ? 0.97 : 1, duration: Motion.press, curve: Motion.ease, child: widget.child),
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

/// flutter_animate 的统一入口：以后列表、卡片出现都用这个，时长和曲线跟上面一致。
/// [i] 是第几个，前 12 个依次晚 20ms 出来（一条条往上浮），后面的不等。
extension EnterMotion on Widget {
  Widget enter({int i = 0}) => Builder(
    builder: (context) {
      if (MediaQuery.disableAnimationsOf(context)) return this;
      return animate(delay: Duration(milliseconds: 20 * (i < 12 ? i : 12))).fadeIn(duration: Motion.pop, curve: Motion.ease).slideY(begin: 0.06, end: 0, duration: Motion.pop, curve: Motion.ease);
    },
  );
}
