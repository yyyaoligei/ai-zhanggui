import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

/// 配色：forui / shadcn 的中性灰（zinc），主按钮近黑，提醒用红橙。
/// 名字沿用以前的（accent 等），各页面不用跟着改。
class C {
  static const accent = Color(0xFF18181B); // 主色：主要按钮、选中（近黑）
  static const accentSoft = Color(0xFFF4F4F5); // 选中行、浅底
  static const warn = Color(0xFFDC4A1A); // 欠款、提醒（红橙）
  static const warnSoft = Color(0xFFFDF0EA);
  static const nav = Color(0xFF18181B); // 左侧导航
  static const navActive = Color(0xFF3F3F46);
  static const bg = Color(0xFFF4F4F5);
  static const surface = Colors.white;
  static const line = Color(0xFFE4E4E7); // 细分隔线
  static const text = Color(0xFF09090B);
  static const text2 = Color(0xFF52525B);
  static const text3 = Color(0xFFA1A1AA);
  // 数字键盘
  static const key = Color(0xFF27272A);
  static const keyAlt = Color(0xFFE4E4E7);
  static const keypadBg = Color(0xFFF4F4F5);
  static const hairline = Color(0xFFE4E4E7); // 卡片、面板的细边
  static const rowLine = Color(0xFFF4F4F5); // 列表行之间
  static const muted = Color(0xFF71717A); // 次要文字
  static const ok = Color(0xFF16A34A); // 已结、成功
}

/// 金额、数量用等宽数字，竖着对得齐，滚动时也不抖。
const tabular = [FontFeature.tabularFigures()];

/// 思源黑体，打包在 assets/fonts 里，哪台电脑上都一样。
const font = 'Source Han Sans SC';
const fontFallback = ['Microsoft YaHei UI', 'Microsoft YaHei', 'MiSans', 'Noto Sans CJK SC', 'PingFang SC'];

/// forui 的主题：中性灰 + 红橙提醒 + 思源黑体。桌面尺寸（平板以后再切 touch）。
FThemeData buildFTheme({bool touch = false}) {
  final colors = FColors.neutralLight.copyWith(
    background: C.surface,
    foreground: C.text,
    primary: C.accent,
    primaryForeground: Colors.white,
    destructive: C.warn,
    error: C.warn,
    border: C.line,
    mutedForeground: C.muted,
  );
  final face = FTypeface.inherit(colors: colors, touch: touch, fontFamily: font, fontFamilyFallback: fontFallback);
  return FThemeData(
    touch: touch,
    debugLabel: 'AI掌柜',
    colors: colors,
    typography: FTypography(display: face, body: face),
  );
}

ThemeData buildTheme() {
  // 还没换成 forui 的老控件（Material）也用同一套颜色和字体
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(seedColor: C.accent, primary: C.accent, onPrimary: Colors.white, surface: C.surface, error: C.warn, dynamicSchemeVariant: DynamicSchemeVariant.monochrome),
    scaffoldBackgroundColor: C.bg,
    fontFamily: font,
    fontFamilyFallback: fontFallback,
  );
  final text = base.textTheme.apply(bodyColor: C.text, displayColor: C.text);
  return base.copyWith(
    textTheme: text,
    dialogTheme: const DialogThemeData(backgroundColor: C.surface, surfaceTintColor: Colors.transparent),
    // 选中不加对勾：加了对勾整排会往右挤
    chipTheme: const ChipThemeData(showCheckmark: false),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: C.surface,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: C.accent, width: 1.5),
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
