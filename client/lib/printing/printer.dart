import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../models.dart';
import '../state/catalog.dart';
import '../state/session.dart';
import 'receipt.dart';

class PrinterError implements Exception {
  PrinterError(this.message);
  final String message;
  @override
  String toString() => message;
}

/// 把字节发给打印机。测试时换成假的。
abstract class PrinterTransport {
  Future<void> send(String host, int port, Uint8List bytes);
}

/// 局域网小票打印机：TCP 9100 端口直接收 ESC/POS。
class SocketPrinter implements PrinterTransport {
  @override
  Future<void> send(String host, int port, Uint8List bytes) async {
    Socket? s;
    try {
      s = await Socket.connect(host, port, timeout: const Duration(seconds: 4));
      s.add(bytes);
      await s.flush();
    } on SocketException {
      throw PrinterError('连不上小票打印机 $host，请看打印机开着没有、IP 对不对');
    } finally {
      await s?.close();
    }
  }
}

final printerTransportProvider = Provider<PrinterTransport>((ref) => SocketPrinter());

class PrintSettings {
  PrintSettings({this.host = '', this.port = 9100, this.slipsPerPoint = false});
  final String host;
  final int port;
  final bool slipsPerPoint; // 分收货点时每点一张装货单
}

PrintSettings readPrintSettings(Ref ref) {
  final p = ref.read(prefsProvider);
  return PrintSettings(
    host: p.getString('printer_host') ?? '',
    port: p.getInt('printer_port') ?? 9100,
    slipsPerPoint: p.getBool('slips_per_point') ?? false,
  );
}

Future<void> savePrintSettings(Ref ref, PrintSettings s) async {
  final p = ref.read(prefsProvider);
  await p.setString('printer_host', s.host.trim());
  await p.setInt('printer_port', s.port);
  await p.setBool('slips_per_point', s.slipsPerPoint);
}

/// 打印相关的动作，界面里用 ref.read(printServiceProvider)。
class PrintService {
  PrintService(this.ref);
  final Ref ref;

  Future<void> _send(Uint8List bytes) async {
    final s = readPrintSettings(ref);
    if (s.host.isEmpty) throw PrinterError('还没设小票打印机，到「我的」里填打印机 IP');
    await ref.read(printerTransportProvider).send(s.host, s.port, bytes);
  }

  Future<void> testPrint() async {
    final d = Doc()
      ..text('AI掌柜 测试打印', align: Align.center, bold: true, big: true)
      ..text('看到这几行字，说明打印机连好了', align: Align.center)
      ..text('汉字 English 123.45', align: Align.center);
    await _send(encodeEscPos([d]));
  }

  /// 打一张订单的小票。order 是服务器返回的 OrderOut。
  Future<void> printOrder(Map<String, dynamic> order) async {
    final api = ref.read(apiProvider);
    final shop = await ref.read(shopSettingsProvider.future).catchError((_) => <String, dynamic>{});
    int? totalDebt;
    var points = <DeliveryPoint>[];
    try {
      final sum = await api.get('/buyers/${order['buyer_id']}/summary') as Map<String, dynamic>;
      final b = Buyer.fromJson(Map<String, dynamic>.from(sum['buyer'] as Map));
      if (!b.isWalkIn) totalDebt = sum['debt'] as int;
      points = b.points;
    } on ApiError {
      // 拿不到总欠就不印这一行
    }
    final input = ReceiptInput(
      order: order,
      shopName: (shop['shop_name'] as String?) ?? '',
      marketLine: (shop['market_line'] as String?) ?? '',
      addressPhone: (shop['address_phone'] as String?) ?? '',
      cashier: ref.read(sessionProvider).me?.name ?? '',
      totalDebt: totalDebt,
      points: points,
    );
    await _send(encodeEscPos(buildReceipts(input, slipsPerPoint: readPrintSettings(ref).slipsPerPoint)));
  }
}

final printServiceProvider = Provider<PrintService>((ref) => PrintService(ref));
