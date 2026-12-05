import 'fake_server.dart';

Map<String, dynamic> spec(int id, int pid, String name, String big, String small, String per, {String? jin, String def = 'big', int? pb, int? ps, String stock = '0'}) => {
  'id': id,
  'product_id': pid,
  'name': name,
  'big_unit': big,
  'small_unit': small,
  'per_big': per,
  'small_jin': jin,
  'default_sell': def,
  'cost_big': null,
  'big_mode': 'none',
  'big_value': null,
  'big_round': 'up',
  'small_mode': 'none',
  'small_value': null,
  'small_round': 'up',
  'sort': 0,
  'active': true,
  'stock': stock,
  'price_big': pb,
  'price_small': ps,
};

final products = [
  {
    'id': 1,
    'name': '金针菇',
    'pinyin': 'JZG',
    'category_id': 1,
    'graded': false,
    'allow_oversell': true,
    'active': true,
    'specs': [spec(11, 1, '大包', '件', '包', '10', jin: '5', def: 'small', pb: 24000, ps: 2300, stock: '60'), spec(12, 1, '小包', '件', '包', '40', jin: '1', pb: 11000, stock: '120')],
  },
  {
    'id': 2,
    'name': '鸡枞',
    'pinyin': 'JZ',
    'category_id': 1,
    'graded': false,
    'allow_oversell': true,
    'active': true,
    'specs': [spec(21, 2, '', '斤', '', '1', pb: 6800, stock: '46')],
  },
  {
    'id': 3,
    'name': '干香菇',
    'pinyin': 'GXG',
    'category_id': 2,
    'graded': false,
    'allow_oversell': true,
    'active': true,
    'specs': [spec(31, 3, '', '件', '斤', '20', pb: 50000, stock: '9')],
  },
];

Map<String, dynamic> buyer(int id, String name, {List<Map<String, dynamic>> points = const [], int debt = 0, String settle = 'credit', bool walkIn = false}) => {
  'id': id,
  'name': name,
  'pinyin': '',
  'contact': '',
  'phone': '',
  'note': '',
  'settle_mode': settle,
  'label_by_item': false,
  'label_by_point': false,
  'pricelist_id': null,
  'caixm_old_debt': 165000,
  'balance': 0,
  'is_walk_in': walkIn,
  'active': true,
  'points': points,
  'debt': debt,
};

Map<String, dynamic> point(int id, String name) => {'id': id, 'name': name, 'plate': '', 'phone': '', 'note': '', 'sort': 0, 'active': true};

final sishanxian = buyer(5, '四膳鲜', points: [point(7, '天地'), point(8, '万象')], debt: 35000);
final wangji = buyer(6, '王记饭店', debt: 428000, settle: 'cash');

/// 一个有货品、有买家的假服务器，已登录。
FakeServer shopServer() {
  final s = FakeServer();
  s.on(
    'GET /categories',
    (r) => (
      200,
      [
        {'id': 1, 'name': '菌菇', 'sort': 0},
        {'id': 2, 'name': '干货', 'sort': 0},
      ],
    ),
  );
  s.on('GET /products', (r) => (200, products));
  s.on(
    'GET /settings',
    (r) => (
      200,
      {
        'shop_name': '老何菌菇',
        'note_presets': ['挑大的', '分开装'],
      },
    ),
  );
  s.on('GET /buyers', (r) => (200, [sishanxian, wangji]));
  for (final b in [sishanxian, wangji]) {
    s.on('GET /buyers/${b['id']}/summary', (r) => (200, {'buyer': b, 'debt': b['debt'], 'oldest_days': 3, 'caixm_old_debt': 165000, 'unpaid_orders': []}));
  }
  s.on(
    'GET /buyers/5/price-hints',
    (r) => (
      200,
      {
        'last_specs': {'1': 12},
        'prices': [
          {'spec_id': 21, 'unit': 'big', 'price': 6500, 'source': 'pricelist'},
        ],
      },
    ),
  );
  s.on('GET /buyers/6/price-hints', (r) => (200, {'last_specs': {}, 'prices': []}));
  return s;
}

const loggedIn = <String, Object>{'server': 'http://192.168.1.5:8000', 'token': 'tok', 'staff_name': '妈妈', 'staff_role': 'cashier', 'staff_id': 2};

/// 照服务器的样子，把下单请求变成 OrderOut（够打小票用）。
Map<String, dynamic> orderOut(Map body, int no) {
  final specs = {
    for (final p in products)
      for (final s in p['specs'] as List) (s as Map)['id']: (p, s),
  };
  var i = 0;
  final lines = [
    for (final l in body['lines'] as List)
      () {
        i++;
        final (p, s) = specs[l['spec_id']]!;
        final unit = l['sell_unit'] == 'small' ? s['small_unit'] : s['big_unit'];
        final qtyMilli = (double.parse(l['qty'] as String) * 1000).round();
        final amount = ((qtyMilli * (l['unit_price'] as int) + 50000) ~/ 100000) * 100;
        return {
          'id': i,
          'line_no': i,
          'point_id': l['point_id'],
          'spec_id': l['spec_id'],
          'sell_unit': l['sell_unit'],
          'unit_name': unit,
          'qty': l['qty'],
          'unit_price': l['unit_price'],
          'amount': amount,
          'unit_cost': null,
          'price_source': 'manual',
          'note': l['note'] ?? '',
          'label_copies': 1,
          'product_name': p['name'],
          'spec_name': s['name'],
          'point_name': l['point_id'] == null ? null : (l['point_id'] == 7 ? '天地' : '万象'),
        };
      }(),
  ];
  final goods = lines.fold<int>(0, (a, l) => a + (l['amount'] as int));
  final rec = goods - (body['discount'] as int) + (body['surcharge'] as int);
  final paid = body['paid'] as int;
  return {
    'id': no,
    'ticket_no': no,
    'version': 1,
    'buyer_id': body['buyer_id'] ?? 99,
    'buyer_name': '四膳鲜',
    'created_at': '2026-12-05T05:41:00Z',
    'order_date': '2026-12-05',
    'goods_total': goods,
    'discount': body['discount'],
    'surcharge': body['surcharge'],
    'extra_fee': 0,
    'receivable': rec,
    'paid': paid,
    'unpaid': rec - paid,
    'status': rec - paid > 0 ? 'credit' : 'paid',
    'note': body['note'] ?? '',
    'staff_id': 2,
    'source': 'manual',
    'device_id': 'pc',
    'offline_id': body['offline_id'],
    'print_labels': body['print_labels'] ?? {},
    'lines': lines,
  };
}
