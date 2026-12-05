import 'dart:typed_data';

import 'package:ai_zhanggui/printing/printer.dart';
import 'package:charset/charset.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ai_zhanggui/app.dart';
import 'package:ai_zhanggui/state/session.dart';

import 'support/fake_server.dart';
import 'support/shop_data.dart';

class FakePrinter implements PrinterTransport {
  final sent = <(String, int, Uint8List)>[];
  String? failWith;

  @override
  Future<void> send(String host, int port, Uint8List bytes) async {
    if (failWith != null) throw PrinterError(failWith!);
    sent.add((host, port, bytes));
  }
}

bool hasText(Uint8List bytes, String s) {
  final needle = gbk.encode(s);
  outer:
  for (var i = 0; i + needle.length <= bytes.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (bytes[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

Future<(FakeServer, FakePrinter)> pump(WidgetTester t, {Map<String, Object> extra = const {}}) async {
  final s = shopServer();
  var no = 100;
  s.on('POST /orders', (r) => (200, orderOut(r.data as Map, ++no)));
  final printer = FakePrinter();
  SharedPreferences.setMockInitialValues({...loggedIn, ...extra});
  final prefs = await SharedPreferences.getInstance();
  t.view.physicalSize = const Size(1280, 800);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(overrides: [
    prefsProvider.overrideWithValue(prefs),
    adapterProvider.overrideWithValue(s),
    printerTransportProvider.overrideWithValue(printer),
  ], child: const AiZhangguiApp()));
  await t.pumpAndSettle();
  return (s, printer);
}

Future<void> tapKey(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

Future<void> sellOne(WidgetTester t) async {
  await tapKey(t, 'buyer.change');
  await tapKey(t, 'buyer.pick.5');
  await tapKey(t, 'product.2');
  await tapKey(t, 'key.2');
  await tapKey(t, 'key.ok');
  await tapKey(t, 'settle');
  await tapKey(t, 'settle.credit');
}

void main() {
  testWidgets('「我的」里设小票打印机，测试打印', (t) async {
    final (_, printer) = await pump(t);
    await tapKey(t, 'nav.我的');
    await t.enterText(find.byKey(const Key('printer.host')), '192.168.1.80');
    await tapKey(t, 'printer.save');
    await tapKey(t, 'printer.test');
    expect(printer.sent.single.$1, '192.168.1.80');
    expect(printer.sent.single.$2, 9100);
    expect(hasText(printer.sent.single.$3, '测试'), isTrue);
  });

  testWidgets('下单后自动打小票：票号、货品、总欠都在', (t) async {
    final (_, printer) = await pump(t, extra: {'printer_host': '192.168.1.80'});
    await sellOne(t);
    expect(printer.sent.length, 1);
    final bytes = printer.sent.single.$3;
    expect(hasText(bytes, '票号：101'), isTrue);
    expect(hasText(bytes, '鸡枞'), isTrue);
    expect(hasText(bytes, '老何菌菇'), isTrue);
    expect(hasText(bytes, '收银员：妈妈'), isTrue);
    expect(find.textContaining('票号 101'), findsOneWidget);
  });

  testWidgets('结算框里关了打小票：不打', (t) async {
    final (_, printer) = await pump(t, extra: {'printer_host': '192.168.1.80'});
    await tapKey(t, 'buyer.change');
    await tapKey(t, 'buyer.pick.5');
    await tapKey(t, 'product.2');
    await tapKey(t, 'key.2');
    await tapKey(t, 'key.ok');
    await tapKey(t, 'settle');
    await tapKey(t, 'settle.print');
    await tapKey(t, 'settle.credit');
    expect(printer.sent, isEmpty);
  });

  testWidgets('打印机连不上：单照样下好，提示原因，可以再打', (t) async {
    final (_, printer) = await pump(t, extra: {'printer_host': '192.168.1.80'});
    printer.failWith = '连不上小票打印机 192.168.1.80';
    await sellOne(t);
    expect(find.textContaining('连不上小票打印机'), findsOneWidget);
    printer.failWith = null;
    await tapKey(t, 'done.print');
    expect(printer.sent.length, 1);
  });

  testWidgets('没设打印机：提示去「我的」里设', (t) async {
    await pump(t);
    await sellOne(t);
    expect(find.textContaining('还没设小票打印机'), findsOneWidget);
  });
}
