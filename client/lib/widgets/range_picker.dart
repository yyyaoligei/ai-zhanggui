import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';

/// 选出来的日期范围。from / to 都是 null = 不限时间。label 是按钮上显示的字。
typedef DayRange = ({DateTime? from, DateTime? to, String label});

const DayRange allDays = (from: null, to: null, label: '');

DateTime _d(DateTime x) => DateTime(x.year, x.month, x.day);

/// 照菜小秘：按钮下面落下一个小日历（上个月 + 这个月），点两下选起止日期；
/// 底下有「近一周」「近一月」「不限」快捷键。点外面关掉，返回 null（不变）。
Future<DayRange?> showRangePicker(BuildContext context, {required Rect anchor, DayRange current = allDays}) {
  return showGeneralDialog<DayRange>(
    context: context,
    barrierDismissible: true,
    barrierLabel: '关闭',
    barrierColor: const Color(0x14000000),
    transitionDuration: Motion.pop,
    transitionBuilder: (_, a, _, child) => fadeDrop(child, a),
    pageBuilder: (ctx, _, _) {
      final screen = MediaQuery.of(ctx).size;
      const w = 340.0;
      final left = (anchor.left).clamp(8.0, screen.width - w - 8);
      return Stack(
        children: [
          Positioned(
            left: left,
            top: anchor.bottom + 6,
            child: _RangePanel(current: current),
          ),
        ],
      );
    },
  );
}

class _RangePanel extends StatefulWidget {
  const _RangePanel({required this.current});
  final DayRange current;
  @override
  State<_RangePanel> createState() => _RangePanelState();
}

class _RangePanelState extends State<_RangePanel> {
  DateTime? start;
  final today = _d(DateTime.now());

  void _quick(int days, String label) => Navigator.pop(context, (from: today.subtract(Duration(days: days - 1)), to: today, label: label));

  void _tapDay(DateTime day) {
    if (start == null) {
      setState(() => start = day);
      return;
    }
    final a = day.isBefore(start!) ? day : start!;
    final b = day.isBefore(start!) ? start! : day;
    String f(DateTime x) => '${x.month}/${x.day}';
    Navigator.pop(context, (from: a, to: b, label: a == b ? f(a) : '${f(a)}–${f(b)}'));
  }

  @override
  Widget build(BuildContext context) {
    final thisMonth = DateTime(today.year, today.month);
    final lastMonth = DateTime(today.year, today.month - 1);
    return Material(
      key: const Key('range.popover'),
      color: C.surface,
      elevation: 6,
      shadowColor: const Color(0x1F000000),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.line),
      ),
      child: SizedBox(
        width: 340,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(start == null ? '点开始那天' : '再点结束那天', style: const TextStyle(fontSize: 13, color: C.text3)),
            ),
            _month(lastMonth),
            _month(thisMonth),
            const Divider(height: 1),
            Row(
              children: [
                _quickBtn('近一周', const Key('range.week'), () => _quick(7, '近一周')),
                _quickBtn('近一月', const Key('range.month'), () => _quick(30, '近一月')),
                _quickBtn('不限时间', const Key('range.all'), () => Navigator.pop(context, allDays)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickBtn(String label, Key key, VoidCallback onTap) => Expanded(
    child: InkWell(
      key: key,
      onTap: onTap,
      child: SizedBox(
        height: 44,
        child: Center(
          child: Text(
            label,
            style: const TextStyle(color: C.accent, fontWeight: FontWeight.w500),
          ),
        ),
      ),
    ),
  );

  Widget _month(DateTime m) {
    final first = DateTime(m.year, m.month);
    final days = DateTime(m.year, m.month + 1, 0).day;
    final lead = first.weekday - 1; // 周一开头
    final cells = <Widget>[for (var i = 0; i < lead; i++) const SizedBox(), for (var d = 1; d <= days; d++) _day(DateTime(m.year, m.month, d))];
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('${m.year}年${m.month}月', style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          GridView.count(crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), childAspectRatio: 1.9, children: cells),
        ],
      ),
    );
  }

  Widget _day(DateTime day) {
    final future = day.isAfter(today);
    final picked = start == day;
    final isToday = day == today;
    return InkWell(
      key: Key('range.day.${day.month}-${day.day}'),
      borderRadius: BorderRadius.circular(8),
      onTap: future ? null : () => _tapDay(day),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(color: picked ? C.accent : null, borderRadius: BorderRadius.circular(8)),
        alignment: Alignment.center,
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontFeatures: tabular,
            color: picked ? Colors.white : (future ? const Color(0xFFD4D4D8) : C.text),
            fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
            decoration: isToday && !picked ? TextDecoration.underline : null,
          ),
        ),
      ),
    );
  }
}
