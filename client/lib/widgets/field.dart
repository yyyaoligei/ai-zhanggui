import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

/// 输入框：forui 的 FTextField，参数照以前 TextField 的叫法，页面里好换。
/// 标签写在框的上面（forui 的样子），提示写在框里。
/// onChanged 跟以前 TextField 一样：只在人打字时调，程序改 controller 不调。
class AppField extends StatelessWidget {
  const AppField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.onChanged,
    this.onSubmitted,
    this.inputFormatters,
    this.keyboardType,
    this.autofocus = false,
    this.obscureText = false,
    this.prefixIcon,
    this.style,
    this.maxLines = 1,
    this.enabled = true,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputType? keyboardType;
  final bool autofocus;
  final bool obscureText;
  final IconData? prefixIcon;
  final TextStyle? style;
  final int? maxLines;
  final bool enabled;

  @override
  Widget build(BuildContext context) => FTextField(
    control: .managed(controller: controller),
    label: label == null ? null : Text(label!, maxLines: 1, overflow: TextOverflow.ellipsis),
    hint: hint,
    onSubmit: onSubmitted,
    inputFormatters: [...?inputFormatters, if (onChanged != null) _UserEdit(onChanged!)],
    keyboardType: keyboardType,
    autofocus: autofocus,
    obscureText: obscureText,
    maxLines: maxLines,
    enabled: enabled,
    // 想要大字（比如还款金额）就把 style 的字号、粗细、颜色套到所有状态上
    style: style == null
        ? const .context()
        : .delta(
            contentTextStyle: .delta([.all(.delta(fontSize: style!.fontSize, fontWeight: style!.fontWeight, color: style!.color))]),
          ),
    prefixBuilder: prefixIcon == null
        ? null
        : (context, style, variants) => Padding(
            padding: const EdgeInsetsDirectional.only(start: 10, end: 2),
            child: Icon(prefixIcon, size: 16, color: const Color(0xFF71717A)),
          ),
  );
}

/// 只有人打字才会经过输入格式器，借它来判断「是人改的」。等控件把新字放进去以后再通知。
class _UserEdit extends TextInputFormatter {
  _UserEdit(this.onChanged);
  final ValueChanged<String> onChanged;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text != oldValue.text) Future.microtask(() => onChanged(newValue.text));
    return newValue;
  }
}
