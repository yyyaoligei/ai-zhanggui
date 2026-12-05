import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../printing/printer.dart';
import '../state/session.dart';
import '../theme.dart';

class MeScreen extends ConsumerStatefulWidget {
  const MeScreen({super.key});

  @override
  ConsumerState<MeScreen> createState() => _MeScreenState();
}

class _MeScreenState extends ConsumerState<MeScreen> {
  late final PrintSettings _ps = readPrintSettings(_ref);
  late final _host = TextEditingController(text: _ps.host);
  late final _port = TextEditingController(text: '${_ps.port}');
  late bool _slips = _ps.slipsPerPoint;
  String? _msg;
  bool _msgOk = false;

  Ref get _ref => ref.read(_refProvider);

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await savePrintSettings(_ref, PrintSettings(host: _host.text, port: int.tryParse(_port.text) ?? 9100, slipsPerPoint: _slips));
    setState(() {
      _msg = '保存好了';
      _msgOk = true;
    });
  }

  Future<void> _test() async {
    setState(() => _msg = '正在打…');
    try {
      await ref.read(printServiceProvider).testPrint();
      setState(() {
        _msg = '发出去了，看看打印机出纸没有';
        _msgOk = true;
      });
    } on PrinterError catch (e) {
      setState(() {
        _msg = e.message;
        _msgOk = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sessionProvider);
    final me = s.me!;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('我的', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          const SizedBox(height: 24),
          _card('账号', [
            _row('员工', '${me.name}（${me.isOwner ? '档主' : '收银员'}）'),
            _row('服务器', s.server),
            const SizedBox(height: 16),
            FButton(variant: .outline, mainAxisSize: .min, key: const Key('me.logout'), onPress: () => ref.read(sessionProvider.notifier).logout(), child: const Text('退出登录')),
          ]),
          const SizedBox(height: 16),
          _card('小票打印机（局域网 80 毫米）', [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: const Key('printer.host'),
                    controller: _host,
                    decoration: const InputDecoration(labelText: '打印机 IP', hintText: '例如 192.168.1.80'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    key: const Key('printer.port'),
                    controller: _port,
                    decoration: const InputDecoration(labelText: '端口'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              key: const Key('printer.slips'),
              contentPadding: EdgeInsets.zero,
              value: _slips,
              onChanged: (v) => setState(() => _slips = v),
              title: const Text('分收货点的单：每个收货点多打一张装货单（不写钱）'),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                FButton(mainAxisSize: .min, key: const Key('printer.save'), onPress: _save, child: const Text('保存')),
                const SizedBox(width: 12),
                FButton(variant: .outline, mainAxisSize: .min, key: const Key('printer.test'), onPress: _test, child: const Text('测试打印')),
                const SizedBox(width: 16),
                if (_msg != null)
                  Flexible(
                    child: Text(_msg!, style: TextStyle(color: _msgOk ? C.accent : C.warn)),
                  ),
              ],
            ),
          ]),
        ],
      ),
    );
  }

  Widget _card(String title, List<Widget> children) => SizedBox(
    width: 560,
    child: Material(
      color: C.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    ),
  );

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(k, style: const TextStyle(color: C.text2)),
        ),
        Expanded(child: Text(v)),
      ],
    ),
  );
}

/// 让界面拿到一个 Ref 去读写打印设置。
final _refProvider = Provider<Ref>((ref) => ref);
