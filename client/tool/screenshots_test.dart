// 给用户看的界面截图（不是自动测试）：
//   flutter test tool/screenshots_test.dart --update-goldens
// 图片输出到 tool/shots/。需要本机装了 Noto Sans CJK 字体。
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/support/fake_server.dart';
import '../test/support/harness.dart';

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      if (File(f).existsSync()) loader.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
    }
    await loader.load();
  }

  const noto = '/usr/share/fonts/opentype/noto';
  await load('Noto Sans SC', ['$noto/NotoSansCJK-Regular.ttc', '$noto/NotoSansCJK-Bold.ttc']);
  final mi = File('/opt/flutter-sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  await load('MaterialIcons', [mi.path]);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('登录页', (tester) async {
    await pumpApp(tester, saved: {'server': 'http://192.168.1.5:8000'});
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/01-登录.png'));
  });

  testWidgets('主界面', (tester) async {
    await pumpApp(tester, saved: {
      'server': 'http://192.168.1.5:8000', 'token': 't', 'staff_name': '妈妈', 'staff_role': 'cashier', 'staff_id': 2,
    }, server: FakeServer());
    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/02-主界面-我的.png'));
  });
}
