import 'package:ai_zhanggui/models.dart';
import 'package:ai_zhanggui/printing/receipt.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> ln(int no, String name, String qty, String unit, int price, int amount, {int? point, String? pointName, String spec = '', String note = ''}) => {
  'id': no,
  'line_no': no,
  'point_id': point,
  'spec_id': no,
  'sell_unit': 'big',
  'unit_name': unit,
  'qty': qty,
  'unit_price': price,
  'amount': amount,
  'unit_cost': null,
  'price_source': 'default',
  'note': note,
  'label_copies': 1,
  'product_name': name,
  'spec_name': spec,
  'point_name': pointName,
};

Map<String, dynamic> order({required List<Map<String, dynamic>> lines, int discount = 0, int paid = 0, String status = 'credit'}) {
  final goods = lines.fold<int>(0, (a, l) => a + (l['amount'] as int));
  final rec = goods - discount;
  return {
    'id': 1,
    'ticket_no': 275629,
    'version': 1,
    'buyer_id': 5,
    'buyer_name': '四膳鲜(孝感董永路店)',
    'created_at': '2026-12-05T05:41:00Z',
    'order_date': '2026-12-05',
    'goods_total': goods,
    'discount': discount,
    'surcharge': 0,
    'extra_fee': 0,
    'receivable': rec,
    'paid': paid,
    'unpaid': rec - paid,
    'status': status,
    'note': '',
    'staff_id': 2,
    'source': 'manual',
    'device_id': 'pc',
    'offline_id': null,
    'print_labels': {},
    'lines': lines,
  };
}

ReceiptInput input(Map<String, dynamic> o, {int totalDebt = 35000, List<DeliveryPoint> points = const []}) => ReceiptInput(
  order: o,
  shopName: '福建古田克叶商行',
  marketLine: '新华南蔬菜交易中心农贸交易区',
  addressPhone: '新华南 A 区 12 号 13900000000',
  cashier: '妈妈',
  totalDebt: totalDebt,
  points: points,
  utcOffset: const Duration(hours: 8),
);

final simple = order(lines: [ln(1, '大盒绣球菌', '2', '盒', 3500, 7000), ln(2, '鸡枞菌', '5', '斤', 2200, 11000), ln(3, '蟹味菇', '3', '包', 250, 800)]);

void main() {
  test('普通赊欠单：照菜小秘的小票内容', () {
    final docs = buildReceipts(input(simple));
    expect(docs.length, 1);
    final t = docs.single.preview().join('\n');
    expect(t, contains('赊欠'));
    expect(t, contains('票号：275629'));
    expect(t, contains('新华南蔬菜交易中心农贸交易区·买家联'));
    expect(t, contains('福建古田克叶商行'));
    expect(t, contains('买家：四膳鲜(孝感董永路店)'));
    expect(t, contains('时间：2026-12-05 13:41')); // 北京时间
    expect(t, contains('总　计：188'));
    expect(t, contains('本单下欠：188'));
    expect(t, contains('总欠：350'));
    expect(t, contains('收银员：妈妈'));
    expect(t, contains('地址电话：新华南 A 区 12 号 13900000000'));
  });

  test('明细一行：序号品名、数量、单位、单价、小计，小数单价照写', () {
    final rows = buildReceipts(input(simple)).single.preview();
    final row = rows.firstWhere((r) => r.contains('蟹味菇'));
    expect(row.trim(), matches(RegExp(r'^3\.蟹味菇\s+3\s+包\s+2\.5\s+8$')));
  });

  test('每一行都不超过 80 毫米纸宽（48 个半角字，汉字算 2）', () {
    final long = order(lines: [ln(1, '野生美味牛肝菌特级大朵精选装', '12.5', '斤', 12345, 154300, note: '挑大的 分开装')]);
    for (final r in buildReceipts(input(long)).single.preview()) {
      expect(displayWidth(r), lessThanOrEqualTo(48), reason: r);
    }
  });

  test('品名太长：品名单独一行，数字另起一行', () {
    final long = order(lines: [ln(1, '野生美味牛肝菌特级大朵精选装', '12.5', '斤', 12345, 154300)]);
    final rows = buildReceipts(input(long)).single.preview();
    final i = rows.indexWhere((r) => r.contains('野生美味牛肝菌特级大朵精选装'));
    expect(rows[i].trim(), '1.野生美味牛肝菌特级大朵精选装');
    expect(rows[i + 1], contains('12.5'));
  });

  test('单品备注印在货品下面', () {
    final o = order(lines: [ln(1, '鸡枞菌', '5', '斤', 2200, 11000, note: '挑大的')]);
    final rows = buildReceipts(input(o)).single.preview();
    final i = rows.indexWhere((r) => r.contains('鸡枞菌'));
    expect(rows[i + 1].trim(), '备注：挑大的');
  });

  test('规格写在品名后面括号里', () {
    final o = order(lines: [ln(1, '金针菇', '3', '包', 2300, 6900, spec: '大包')]);
    expect(buildReceipts(input(o)).single.preview().join('\n'), contains('1.金针菇(大包)'));
  });

  test('现结单：标「现结」，写实收，有优惠写优惠，不写本单下欠', () {
    final o = order(lines: [ln(1, '鸡枞菌', '5', '斤', 2200, 11000)], discount: 1000, paid: 10000, status: 'paid');
    final t = buildReceipts(input(o)).single.preview().join('\n');
    expect(t, contains('现结'));
    expect(t, contains('优　惠：10'));
    expect(t, contains('实　收：100'));
    expect(t, isNot(contains('本单下欠')));
  });

  final split = order(
    lines: [
      ln(1, '马蹄笋包', '3', '包', 1000, 3000, point: 7, pointName: '天地'),
      ln(2, '牛肝菌', '5', '斤', 2900, 14500, point: 7, pointName: '天地'),
      ln(3, '马蹄笋包', '2', '包', 1000, 2000, point: 8, pointName: '万象'),
    ],
  );
  final pts = [DeliveryPoint(id: 7, name: '天地', plate: '鄂A·D2741', phone: '13900002208'), DeliveryPoint(id: 8, name: '万象')];

  test('分收货点：一张长单，每段「—— 天地 ——」，序号每段重排，有小计', () {
    final rows = buildReceipts(input(split, points: pts)).single.preview();
    final t = rows.join('\n');
    expect(t, contains('—— 天地 ——'));
    expect(t, contains('天地小计：175'));
    expect(t, contains('—— 万象 ——'));
    expect(t, contains('万象小计：20'));
    expect(t, contains('总　计：195'));
    final wan = rows.indexWhere((r) => r.contains('—— 万象 ——'));
    expect(rows[wan + 1].trim(), startsWith('1.马蹄笋包'));
  });

  test('每个收货点一张装货单（不写钱），最后一张带钱的总单', () {
    final docs = buildReceipts(input(split, points: pts), slipsPerPoint: true);
    expect(docs.length, 3);
    final first = docs[0].preview().join('\n');
    expect(first, contains('装货单'));
    expect(first, contains('天地'));
    expect(first, contains('车牌 鄂A·D2741'));
    expect(first, contains('手机 13900002208'));
    expect(first, contains('第 1 / 2 张'));
    expect(first, isNot(contains('145'))); // 不写钱
    expect(first, isNot(contains('单价')));
    expect(first, isNot(contains('小计')));
    expect(docs[2].preview().join('\n'), contains('总　计：195'));
  });

  test('ESC/POS：初始化开头、切纸结尾、汉字按 GBK 编码', () {
    final bytes = encodeEscPos(buildReceipts(input(simple)));
    expect(bytes.sublist(0, 2), [0x1B, 0x40]);
    expect(bytes.sublist(bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);
    // 「票」的 GBK 是 C6 B1
    final i = bytes.indexOf(0xC6);
    expect(bytes[i + 1], 0xB1);
  });
}
