import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../state/session.dart';
import '../theme.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late final _server = TextEditingController(text: ref.read(sessionProvider).server);
  final _name = TextEditingController();
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _server.dispose();
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final err = _check();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).login(_server.text, _name.text, _pin.text);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _check() {
    if (_server.text.trim().isEmpty) return '请填服务器地址';
    if (_name.text.trim().isEmpty) return '请填名字';
    if (!RegExp(r'^\d{4}$').hasMatch(_pin.text)) return '密码是 4 位数字';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: C.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: C.line),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'AI掌柜',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600, color: C.nav),
              ),
              const SizedBox(height: 4),
              const Text('员工登录', style: TextStyle(fontSize: 14, color: C.text2)),
              const SizedBox(height: 24),
              _label('服务器地址'),
              TextField(
                key: const Key('login.server'),
                controller: _server,
                decoration: const InputDecoration(hintText: '例如 192.168.1.5:8000'),
              ),
              const SizedBox(height: 16),
              _label('名字'),
              TextField(key: const Key('login.name'), controller: _name, textInputAction: TextInputAction.next),
              const SizedBox(height: 16),
              _label('密码'),
              TextField(
                key: const Key('login.pin'),
                controller: _pin,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                decoration: const InputDecoration(hintText: '4 位数字'),
                onSubmitted: (_) => _submit(),
              ),
              SizedBox(
                height: 40,
                child: _error == null
                    ? null
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: Text(_error!, style: const TextStyle(color: C.warn, fontSize: 14)),
                      ),
              ),
              FButton(mainAxisSize: .min, key: const Key('login.submit'), onPress: _busy ? null : _submit, child: Text(_busy ? '正在登录…' : '登录')),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(t, style: const TextStyle(fontSize: 14, color: C.text2)),
  );
}
