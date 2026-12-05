import 'package:ai_zhanggui/state/session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('服务器地址：补 http:// 和默认端口 8000，去掉结尾斜杠', () {
    expect(SessionController.normalizeServer('192.168.1.5'), 'http://192.168.1.5:8000');
    expect(SessionController.normalizeServer(' 192.168.1.5:9000/ '), 'http://192.168.1.5:9000');
    expect(SessionController.normalizeServer('https://nas.example:443'), 'https://nas.example:443');
  });
}
