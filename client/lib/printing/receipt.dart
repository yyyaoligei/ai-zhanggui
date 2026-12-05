import 'dart:typed_data';

import 'package:charset/charset.dart';

import '../models.dart';
import '../theme.dart';

/// 80 毫米小票：每行 48 个半角字（汉字占 2 个）。
const paperWidth = 48;

/// 显示宽度：汉字等全角字符算 2。
int displayWidth(String s) => s.runes.fold(0, (a, r) => a + (r > 0x2E7F ? 2 : 1));

String _padRight(String s, int w) => s + ' ' * (w - displayWidth(s)).clamp(0, w);
String _padLeft(String s, int w) => ' ' * (w - displayWidth(s)).clamp(0, w) + s;

/// 按显示宽度折行。
List<String> _wrap(String s, int w) {
  final out = <String>[];
  var cur = StringBuffer();
  var cw = 0;
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final dw = r > 0x2E7F ? 2 : 1;
    if (cw + dw > w) {
      out.add(cur.toString());
      cur = StringBuffer();
      cw = 0;
    }
    cur.write(ch);
    cw += dw;
  }
  if (cur.isNotEmpty || out.isEmpty) out.add(cur.toString());
  return out;
}

enum Align { left, center, right }

class Cmd {
  const Cmd(this.text, {this.align = Align.left, this.bold = false, this.big = false});
  final String text;
  final Align align;
  final bool bold;
  final bool big; // 倍高倍宽
}

/// 一张纸（打完切一刀）。
class Doc {
  final List<Cmd> cmds = [];

  void text(String s, {Align align = Align.left, bool bold = false, bool big = false}) {
    final w = big ? paperWidth ~/ 2 : paperWidth;
    for (final part in _wrap(s, w)) {
      cmds.add(Cmd(part, align: align, bold: bold, big: big));
    }
  }

  void divider() => cmds.add(Cmd('-' * paperWidth));

  /// 左右两头对齐的一行。
  void spread(String left, String right, {bool bold = false}) {
    final gap = paperWidth - displayWidth(left) - displayWidth(right);
    cmds.add(Cmd('$left${' ' * (gap < 1 ? 1 : gap)}$right', bold: bold));
  }

  /// 预览（测试和屏幕上看）：居中的行按纸宽补空格。
  List<String> preview() => [
        for (final c in cmds)
          switch (c.align) {
            Align.left => c.text,
            Align.center => _padLeft(c.text, (paperWidth + displayWidth(c.text) * (c.big ? 1 : 1)) ~/ 2),
            Align.right => _padLeft(c.text, paperWidth),
          },
      ];
}

class ReceiptInput {
  ReceiptInput({
    required this.order,
    required this.shopName,
    this.marketLine = '',
    this.addressPhone = '',
    this.cashier = '',
    this.totalDebt,
    this.points = const [],
    Duration? utcOffset,
  }) : utcOffset = utcOffset ?? DateTime.now().timeZoneOffset;

  final Map<String, dynamic> order; // 服务器的 OrderOut
  final String shopName;
  final String marketLine;
  final String addressPhone;
  final String cashier;
  final int? totalDebt; // 下完这单后这个买家一共欠（AI掌柜里的）
  final List<DeliveryPoint> points;
  final Duration utcOffset;
}

String _n(int fen) => money(fen).substring(fen < 0 ? 2 : 1);
String _qty(Object q) => fmtNum(num.parse(q.toString()));

// 明细列宽：货品 18 | 数量 7 | 单位 5 | 单价 9 | 小计 9 = 48
const _wName = 18, _wQty = 7, _wUnit = 5, _wPrice = 9, _wAmt = 9;

String _cols(String name, String qty, String unit, String price, String amt) =>
    _padRight(name, _wName) + _padLeft(qty, _wQty) + _padLeft(unit, _wUnit) + _padLeft(price, _wPrice) + _padLeft(amt, _wAmt);

class _Group {
  _Group(this.pointId, this.name);
  final int? pointId;
  final String name;
  final List<Map<String, dynamic>> lines = [];
  int get total => lines.fold(0, (a, l) => a + (l['amount'] as int));
}

List<_Group> _groups(Map<String, dynamic> o) {
  final groups = <int?, _Group>{};
  final lines = [...(o['lines'] as List).cast<Map<String, dynamic>>()]..sort((a, b) => (a['line_no'] as int).compareTo(b['line_no'] as int));
  for (final l in lines) {
    final pid = l['point_id'] as int?;
    groups.putIfAbsent(pid, () => _Group(pid, (l['point_name'] as String?) ?? '')).lines.add(l);
  }
  return groups.values.toList();
}

String _title(Map<String, dynamic> l) {
  final spec = (l['spec_name'] as String?) ?? '';
  return spec.isEmpty ? l['product_name'] as String : '${l['product_name']}($spec)';
}

String _time(ReceiptInput r) {
  final t = DateTime.parse(r.order['created_at'] as String).toUtc().add(r.utcOffset);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

/// 生成要打的纸：默认一张；slipsPerPoint 时每个收货点一张装货单，最后一张带钱的总单。
List<Doc> buildReceipts(ReceiptInput r, {bool slipsPerPoint = false}) {
  final groups = _groups(r.order);
  final split = groups.any((g) => g.pointId != null);
  final docs = <Doc>[];
  if (slipsPerPoint && split) {
    for (var i = 0; i < groups.length; i++) {
      docs.add(_slip(r, groups[i], i + 1, groups.length));
    }
  }
  docs.add(_main(r, groups, split));
  return docs;
}

Doc _main(ReceiptInput r, List<_Group> groups, bool split) {
  final o = r.order;
  final d = Doc();
  final unpaid = o['unpaid'] as int;
  final when = _time(r);
  d.spread(unpaid > 0 ? '【赊欠】' : '【现结】', '票号：${o['ticket_no']}', bold: true);
  if (r.marketLine.isNotEmpty) d.text('${r.marketLine}·买家联', align: Align.center);
  d.text(r.shopName, align: Align.center, bold: true, big: true);
  d.text('买家：${o['buyer_name']}', bold: true);
  d.text('时间：$when');
  d.divider();
  d.cmds.add(Cmd(_cols('货品', '数量', '单位', '单价', '小计')));
  d.divider();
  for (final g in groups) {
    if (split) d.text('—— ${g.pointId == null ? '没分收货点' : g.name} ——', align: Align.center, bold: true);
    var no = 0;
    for (final l in g.lines) {
      no++;
      final name = '$no.${_title(l)}';
      final nums = [_qty(l['qty']!), l['unit_name'] as String, yuan(l['unit_price'] as int), yuan(l['amount'] as int)];
      if (displayWidth(name) > _wName - 1) {
        d.text(name);
        d.cmds.add(Cmd(_cols('', nums[0], nums[1], nums[2], nums[3])));
      } else {
        d.cmds.add(Cmd(_cols(name, nums[0], nums[1], nums[2], nums[3])));
      }
      final note = (l['note'] as String?) ?? '';
      if (note.isNotEmpty) d.text('   备注：$note');
    }
    if (split) d.text('${g.pointId == null ? '没分收货点' : g.name}小计：${_n(g.total)}', align: Align.right);
  }
  d.divider();
  final discount = o['discount'] as int;
  final surcharge = (o['surcharge'] as int) + (o['extra_fee'] as int? ?? 0);
  if (discount > 0) d.text('优　惠：${_n(discount)}');
  if (surcharge > 0) d.text('多　收：${_n(surcharge)}');
  d.text('总　计：${_n(o['receivable'] as int)}', bold: true, big: true);
  final paid = o['paid'] as int;
  if (paid > 0) d.text('实　收：${_n(paid)}');
  if (unpaid > 0) d.text('本单下欠：${_n(unpaid)}', bold: true);
  final note = (o['note'] as String?) ?? '';
  if (note.isNotEmpty) d.text('备注：$note');
  if (r.totalDebt != null) {
    d.text('截止 $when 您在本商行：');
    d.text('总欠：${_n(r.totalDebt!)}', bold: true, big: true);
  }
  d.divider();
  if (r.cashier.isNotEmpty) d.text('收银员：${r.cashier}');
  if (r.addressPhone.isNotEmpty) d.text('地址电话：${r.addressPhone}');
  return d;
}

Doc _slip(ReceiptInput r, _Group g, int i, int n) {
  final o = r.order;
  final d = Doc();
  d.spread('装货单', '票号：${o['ticket_no']}', bold: true);
  d.text(o['buyer_name'] as String, align: Align.center, bold: true);
  d.text(g.pointId == null ? '没分收货点' : g.name, align: Align.center, bold: true, big: true);
  DeliveryPoint? p;
  for (final x in r.points) {
    if (x.id == g.pointId) p = x;
  }
  final contact = [if (p != null && p.plate.isNotEmpty) '车牌 ${p.plate}', if (p != null && p.phone.isNotEmpty) '手机 ${p.phone}'].join('　');
  if (contact.isNotEmpty) d.text(contact, align: Align.center);
  d.divider();
  var no = 0;
  for (final l in g.lines) {
    no++;
    d.spread('$no. ${_title(l)}', '${_qty(l['qty']!)} ${l['unit_name']}', bold: true);
    final note = (l['note'] as String?) ?? '';
    if (note.isNotEmpty) d.text('   备注：$note');
  }
  d.divider();
  d.text('第 $i / $n 张　${_time(r)}', align: Align.center);
  return d;
}

/// 编成 ESC/POS 指令（国产热敏打印机，汉字用 GBK）。
Uint8List encodeEscPos(List<Doc> docs) {
  final b = BytesBuilder();
  b.add([0x1B, 0x40]); // 初始化
  b.add([0x1C, 0x26]); // 汉字模式
  for (var di = 0; di < docs.length; di++) {
    for (final c in docs[di].cmds) {
      b.add([0x1B, 0x61, c.align.index]);
      b.add([0x1B, 0x45, c.bold ? 1 : 0]);
      b.add([0x1D, 0x21, c.big ? 0x11 : 0x00]);
      b.add(gbk.encode(c.text));
      b.addByte(0x0A);
    }
    b.add([0x1B, 0x61, 0, 0x1D, 0x21, 0, 0x1B, 0x45, 0]);
    b.add([0x1B, 0x64, 4]); // 走纸 4 行
    b.add([0x1D, 0x56, 0x42, 0x00]); // 切纸
  }
  return b.toBytes();
}
