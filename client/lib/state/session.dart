import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api_client.dart';

/// 本地设置（服务器地址、登录令牌）。main() 里换成真的。
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider 没有设置'));

/// 测试时换成假服务器；正常运行为 null。
final adapterProvider = Provider<HttpClientAdapter?>((ref) => null);

class Session {
  const Session({this.server = '', this.me});
  final String server;
  final Me? me;
  bool get loggedIn => me != null;
}

class SessionController extends Notifier<Session> {
  SharedPreferences get _prefs => ref.read(prefsProvider);

  @override
  Session build() {
    final p = ref.read(prefsProvider);
    final server = p.getString('server') ?? '';
    final token = p.getString('token');
    if (token == null) return Session(server: server);
    return Session(
      server: server,
      me: Me(
        staffId: p.getInt('staff_id') ?? 0,
        name: p.getString('staff_name') ?? '',
        role: p.getString('staff_role') ?? 'cashier',
        token: token,
      ),
    );
  }

  /// 地址没写 http:// 就补上，没写端口就用 8000。
  static String normalizeServer(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    s = s.replaceAll(RegExp(r'/+$'), '');
    // Uri 会把 https 的 443 当成「没写端口」，所以直接看原文里有没有 :端口
    final hasPort = RegExp(r'^https?://[^/]+:\d+').hasMatch(s);
    if (hasPort) return s;
    final m = RegExp(r'^(https?://[^/]+)(.*)$').firstMatch(s)!;
    return '${m[1]}:8000${m[2]}';
  }

  Future<void> login(String serverRaw, String name, String pin) async {
    final server = normalizeServer(serverRaw);
    final api = ApiClient(baseUrl: server, adapter: ref.read(adapterProvider));
    final me = await api.login(name.trim(), pin);
    await _prefs.setString('server', server);
    await _prefs.setString('token', me.token);
    await _prefs.setString('staff_name', me.name);
    await _prefs.setString('staff_role', me.role);
    await _prefs.setInt('staff_id', me.staffId);
    state = Session(server: server, me: me);
  }

  Future<void> logout() async {
    for (final k in ['token', 'staff_name', 'staff_role', 'staff_id']) {
      await _prefs.remove(k);
    }
    state = Session(server: state.server);
  }
}

final sessionProvider = NotifierProvider<SessionController, Session>(SessionController.new);

/// 当前登录身份的服务器连接。
final apiProvider = Provider<ApiClient>((ref) {
  final s = ref.watch(sessionProvider);
  return ApiClient(baseUrl: s.server, token: s.me?.token, adapter: ref.watch(adapterProvider));
});
