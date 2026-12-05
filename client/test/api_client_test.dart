import 'package:ai_zhanggui/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_server.dart';

void main() {
  late FakeServer server;
  late ApiClient api;

  setUp(() {
    server = FakeServer();
    api = ApiClient(baseUrl: 'http://nas:8000', adapter: server);
  });

  test('登录成功拿到令牌，之后的请求都带上', () async {
    server.on('POST /auth/login', (req) => (200, {'token': 't1', 'staff_id': 1, 'name': '老板', 'role': 'owner'}));
    server.on('GET /settings', (req) => (200, {'shop_name': '老何菌菇'}));
    final me = await api.login('老板', '1234');
    expect(me.name, '老板');
    expect(me.role, 'owner');
    expect(api.token, 't1');
    await api.get('/settings');
    expect(server.calls.last.headers['Authorization'], 'Bearer t1');
  });

  test('服务器返回的中文错误原样给出来', () async {
    server.on('POST /auth/login', (req) => (401, {'detail': '名字或密码不对'}));
    expect(() => api.login('老板', '0000'), throwsA(isA<ApiError>().having((e) => e.message, 'message', '名字或密码不对')));
  });

  test('连不上服务器时提示检查地址', () async {
    server.offline = true;
    expect(() => api.get('/health'), throwsA(isA<ApiError>().having((e) => e.offline, 'offline', true)));
  });

  test('字段校验错误也给出能看懂的话', () async {
    server.on(
      'POST /auth/login',
      (req) => (
        422,
        {
          'detail': [
            {
              'loc': ['body', 'pin'],
              'msg': 'String should match pattern',
            },
          ],
        },
      ),
    );
    expect(() => api.login('老板', '12'), throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('填写的内容不对'))));
  });
}
