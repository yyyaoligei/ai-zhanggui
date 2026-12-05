import 'package:material_ui/material_ui.dart';

/// 颜色和字体，照界面样稿。
class C {
  static const accent = Color(0xFF1F7A4D); // 主色：主要按钮、选中
  static const accentSoft = Color(0xFFE6F2EC);
  static const warn = Color(0xFFB4410C); // 欠款、提醒
  static const warnSoft = Color(0xFFFBEDE5);
  static const nav = Color(0xFF16352A); // 左侧导航
  static const navActive = Color(0xFF24493B);
  static const bg = Color(0xFFF4F5F3);
  static const surface = Colors.white;
  static const line = Color(0x14161A17); // 细分隔线
  static const text = Color(0xFF161A17);
  static const text2 = Color(0xFF545B56);
  static const text3 = Color(0xFF8A918C);
  // 数字键盘：偏绿的深灰，和整体的灰一个色调
  static const key = Color(0xFF46524C);
  static const keyAlt = Color(0xFF5C6A63);
  static const keypadBg = Color(0xFFEEF1EF);
  static const hairline = Color(0xFFE1E6E3); // 卡片、面板的细边
  static const rowLine = Color(0xFFEEF1EF); // 列表行之间
  static const muted = Color(0xFF5B6B63); // 次要文字
}

/// 金额、数量用等宽数字，竖着对得齐，滚动时也不抖。
const tabular = [FontFeature.tabularFigures()];

const fontFallback = ['Microsoft YaHei UI', 'Microsoft YaHei', 'MiSans', 'Noto Sans CJK SC', 'PingFang SC'];

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: C.accent, primary: C.accent, surface: C.surface),
    scaffoldBackgroundColor: C.bg,
    fontFamily: 'Noto Sans SC',
    fontFamilyFallback: fontFallback,
  );
  return base.copyWith(
    dialogTheme: const DialogThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    textTheme: base.textTheme.apply(bodyColor: C.text, displayColor: C.text),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(), TargetPlatform.android: FadeForwardsPageTransitionsBuilder()}),
    // 选中不加对勾：加了对勾整排会往右挤
    chipTheme: const ChipThemeData(showCheckmark: false),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0x29161A17))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0x29161A17))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: C.accent, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: C.accent,
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, fontFamily: 'Noto Sans SC', fontFamilyFallback: fontFallback),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: C.text,
        minimumSize: const Size(0, 44),
        side: const BorderSide(color: Color(0x29161A17)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 15, fontFamily: 'Noto Sans SC', fontFamilyFallback: fontFallback),
      ),
    ),
  );
}

/// 金额（分）→ 显示用的元，整数元不带小数。
String yuan(int fen) {
  final neg = fen < 0;
  final a = fen.abs();
  var s = a % 100 == 0 ? '${a ~/ 100}' : (a / 100).toStringAsFixed(2);
  if (s.contains('.')) s = s.replaceAll(RegExp(r'0+$'), '');
  return neg ? '-$s' : s;
}

/// 「¥3,780」：金额带千分位，整数元不带小数。
String money(int fen) {
  final neg = fen < 0;
  var s = yuan(fen.abs());
  final parts = s.split('.');
  final whole = parts[0].replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},');
  s = parts.length > 1 ? '$whole.${parts[1]}' : whole;
  return '${neg ? '-' : ''}¥$s';
}
