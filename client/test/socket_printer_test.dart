import 'dart:io';
import 'dart:typed_data';

import 'package:ai_zhanggui/printing/printer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('字节原样发到打印机的 9100 端口（用本机假打印机）', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final got = <int>[];
    final done = server.first.then((s) => s.listen(got.addAll).asFuture<void>());
    await SocketPrinter().send('127.0.0.1', server.port, Uint8List.fromList([0x1B, 0x40, 0x41, 0x0A]));
    await done;
    await server.close();
    expect(got, [0x1B, 0x40, 0x41, 0x0A]);
  });

  test('打印机没开：报看得懂的错', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close(); // 端口关掉，模拟打印机没开
    expect(
      () => SocketPrinter().send('127.0.0.1', port, Uint8List(1)),
      throwsA(isA<PrinterError>().having((e) => e.message, 'message', contains('连不上小票打印机'))),
    );
  });
}
