import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_server.dart';
import 'support/harness.dart';
import 'support/shop_data.dart';

class _PendingPayments extends FakeServer {
  final reply = Completer<void>();

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.path == '/payments' && options.method == 'POST') await reply.future;
    return super.fetch(options, requestStream, cancelFuture);
  }
}

Future<void> tapKey(WidgetTester t, String key) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

FakeServer server() {
  final s = shopServer();
  s.on(
    'GET /buyers/5/summary',
    (r) => (
      200,
      {
        'buyer': sishanxian,
        'debt': 278000,
        'oldest_days': 15,
        'caixm_old_debt': 165000,
        'unpaid_orders': [
          {'order_id': 97, 'ticket_no': 97, 'order_date': '2026-11-20', 'receivable': 162400, 'unpaid': 128000, 'days': 15, 'goods': '牛肝菌 3件、鸡枞 8斤'},
          {'order_id': 105, 'ticket_no': 105, 'order_date': '2026-11-26', 'receivable': 153000, 'unpaid': 150000, 'days': 9, 'goods': '松茸 10盒'},
        ],
      },
    ),
  );
  s.on(
    'GET /payments',
    (r) => (
      200,
      [
        {
          'id': 9,
          'buyer_id': 5,
          'created_at': '2026-12-01T03:00:00Z',
          'amount': 34400,
          'discount': 0,
          'note': '',
          'revoked_at': null,
          'allocations': [
            {'order_id': 97, 'amount': 34400},
          ],
          'to_balance': 0,
        },
      ],
    ),
  );
  s.on(
    'GET /pricelists',
    (r) => (
      200,
      [
        {
          'id': 3,
          'name': '连锁店A',
          'active': true,
          'start_date': null,
          'end_date': null,
          'buyer_ids': [5],
          'items': [],
        },
      ],
    ),
  );
  return s;
}

Future<FakeServer> open(WidgetTester t) async {
  final s = server();
  await pumpApp(t, saved: loggedIn, server: s);
  await tapKey(t, 'nav.买家');
  return s;
}

void main() {
  testWidgets('买家列表：切走再回来，先显示上次的列表，不用等', (t) async {
    final s = await open(t);
    expect(find.text('四膳鲜'), findsWidgets);
    await tapKey(t, 'nav.收银');
    s.offline = true; // 这次读不到也照样显示上次的
    await t.tap(find.byKey(const Key('nav.买家')));
    await t.pump();
    expect(find.text('四膳鲜'), findsWidgets);
    await t.pumpAndSettle();
    expect(find.text('四膳鲜'), findsWidgets);
  });

  testWidgets('买家列表：搜名字，显示欠款', (t) async {
    final s = await open(t);
    expect(find.byKey(const Key('buyer.5')), findsOneWidget);
    expect(find.textContaining('¥4,280'), findsWidgets);
    await t.enterText(find.byKey(const Key('buyers.search')), 'SSX');
    await t.pumpAndSettle();
    expect(s.calls.last.queryParameters['q'], 'SSX');
  });

  testWidgets('买家详情：总欠、最久欠几天、菜小秘旧欠、未结的单', (t) async {
    await open(t);
    await tapKey(t, 'buyer.5');
    final d = find.byKey(const Key('buyer.detail'));
    expect(find.descendant(of: d, matching: find.text('¥2,780')), findsOneWidget);
    expect(find.descendant(of: d, matching: find.text('15 天')), findsOneWidget);
    expect(find.descendant(of: d, matching: find.text('¥1,650')), findsOneWidget);
    expect(find.descendant(of: d, matching: find.textContaining('牛肝菌 3件')), findsOneWidget);
  });

  Future<void> keys(WidgetTester t, String s) async {
    for (final c in s.split('')) {
      await tapKey(t, 'rkey.$c');
    }
  }

  testWidgets('还款：不勾单点「还款」，应收是全部欠款，输实收，从最早的单冲', (t) async {
    final s = await open(t);
    Map? body;
    s.on('POST /payments', (r) {
      body = r.data as Map;
      return (200, {'id': 10, 'buyer_id': 5, 'created_at': '2026-12-05T03:00:00Z', 'amount': 100000, 'discount': 0, 'note': '', 'revoked_at': null, 'allocations': [], 'to_balance': 0});
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'buyer.pay');
    expect(find.byKey(const Key('repay.dialog')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('repay.due'))).data, '2780');
    await keys(t, '1000');
    expect(t.widget<Text>(find.byKey(const Key('repay.after'))).data, '¥1,780');
    await tapKey(t, 'repay.ok');
    expect(body, {'buyer_id': 5, 'amount': 100000, 'discount': 0, 'order_ids': null, 'note': ''});
    expect(find.byKey(const Key('repay.dialog')), findsNothing);
    expect(find.text('已收款 ¥1,000'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
  });

  testWidgets('还款被拒时保留金额和错误，修正后以实际提交金额显示成功', (t) async {
    final s = await open(t);
    s.on('POST /payments', (r) => (400, {'detail': '欠单已更新'}));
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'buyer.pay');
    await keys(t, '50');
    await tapKey(t, 'repay.ok');
    expect(find.text('欠单已更新'), findsOneWidget);
    expect(find.text('收款 50'), findsOneWidget);
    expect(find.textContaining('已收款'), findsNothing);
    s.on('POST /payments', (r) => (200, {'amount': (r.data as Map)['amount']}));
    await tapKey(t, 'repay.paid');
    await keys(t, '25');
    await tapKey(t, 'repay.ok');
    expect(find.text('已收款 ¥25'), findsOneWidget);
  });

  testWidgets('等回执期间锁定金额，只提交一次', (t) async {
    final s = _PendingPayments()..routes.addAll(server().routes);
    s.on('POST /payments', (r) => (200, {'amount': (r.data as Map)['amount']}));
    await pumpApp(t, saved: loggedIn, server: s);
    await tapKey(t, 'nav.买家');
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'buyer.pay');
    await keys(t, '50');
    await t.tap(find.byKey(const Key('repay.ok')));
    await t.pump();
    expect(find.text('正在确认收款'), findsOneWidget);
    await t.tap(find.byKey(const Key('rkey.9')), warnIfMissed: false);
    await t.tap(find.byKey(const Key('repay.ok')), warnIfMissed: false);
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.byKey(const Key('repay.dialog')), findsOneWidget);
    s.reply.complete();
    await t.pumpAndSettle();
    expect(find.text('已收款 ¥50'), findsOneWidget);
    expect(s.calls.where((r) => r.path == '/payments' && r.method == 'POST'), hasLength(1));
  });

  testWidgets('还款：勾单子再点「还款」，应收是勾的合计；输优惠，实收自动减', (t) async {
    final s = await open(t);
    Map? body;
    s.on('POST /payments', (r) {
      body = r.data as Map;
      return (200, {'id': 10, 'buyer_id': 5, 'created_at': '2026-12-05T03:00:00Z', 'amount': 127000, 'discount': 1000, 'note': '', 'revoked_at': null, 'allocations': [], 'to_balance': 0});
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'unpaid.97');
    expect(find.text('已选 1 单'), findsOneWidget);
    expect(find.text('¥1,280'), findsWidgets);
    await tapKey(t, 'buyer.pay');
    expect(t.widget<Text>(find.byKey(const Key('repay.due'))).data, '1280');
    await tapKey(t, 'repay.discount');
    await keys(t, '10');
    await tapKey(t, 'repay.ok');
    expect(body!['order_ids'], [97]);
    expect(body!['amount'], 127000);
    expect(body!['discount'], 1000);
  });

  testWidgets('全选：一下勾上全部未结的单，再点取消', (t) async {
    await open(t);
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'unpaid.all');
    expect(find.text('已选 2 单'), findsOneWidget);
    expect(find.text('¥2,780'), findsWidgets);
    await tapKey(t, 'unpaid.all');
    expect(find.text('全选'), findsOneWidget);
  });

  Map<String, dynamic> order(int id, String date, {int receivable = 10000, int unpaid = 0, String status = 'credit', String note = ''}) => {
    'id': id,
    'ticket_no': id,
    'version': 1,
    'buyer_id': 5,
    'buyer_name': '四膳鲜',
    'created_at': '${date}T03:00:00Z',
    'order_date': date,
    'goods_total': receivable,
    'discount': 0,
    'surcharge': 0,
    'extra_fee': 0,
    'receivable': receivable,
    'paid': receivable - unpaid,
    'unpaid': unpaid,
    'status': status,
    'note': note,
    'staff_id': 1,
    'source': 'manual',
    'device_id': '',
    'offline_id': null,
    'print_labels': {},
    'lines': [
      {'id': id * 10, 'line_no': 1, 'point_id': null, 'spec_id': 21, 'sell_unit': 'big', 'unit_name': '斤', 'qty': '2', 'unit_price': 5000, 'amount': 10000, 'unit_cost': null, 'price_source': 'manual', 'note': '', 'label_copies': 1, 'product_name': '鸡枞', 'spec_name': ''},
    ],
  };

  testWidgets('筛选：右边滑出筛选，选「已结清」和「有备注」，按确定后只列这些单（已结清的没有勾选框）', (t) async {
    final s = await open(t);
    Map<String, dynamic>? query;
    s.on('GET /orders', (r) {
      query = r.queryParameters;
      return (
        200,
        [
          order(201, '2026-12-01', unpaid: 5000),
          order(202, '2026-12-02', note: '送到后门'),
          order(203, '2026-12-03'),
          order(204, '2026-12-04', status: 'void', note: '错了'),
        ],
      );
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'orders.filter');
    expect(find.byKey(const Key('filter.sheet')), findsOneWidget);
    await tapKey(t, 'filter.status.credit'); // 默认选着赊欠，点掉
    await tapKey(t, 'filter.status.settled');
    await tapKey(t, 'filter.note.has');
    await tapKey(t, 'filter.ok');
    expect(query!['buyer_id'].toString(), '5');
    expect(find.byKey(const Key('order.row.202')), findsOneWidget);
    expect(find.byKey(const Key('order.row.201')), findsNothing);
    expect(find.byKey(const Key('order.row.203')), findsNothing);
    expect(find.byKey(const Key('order.row.204')), findsNothing);
    expect(find.text('已结清'), findsWidgets);
    expect(find.byKey(const Key('unpaid.202')), findsNothing);
    // 重置回到默认：只看赊欠
    await tapKey(t, 'orders.filter');
    await tapKey(t, 'filter.reset');
    await tapKey(t, 'filter.ok');
    expect(find.byKey(const Key('unpaid.97')), findsOneWidget);
  });

  testWidgets('时间范围：点「近一周」只查这一周的单', (t) async {
    final s = await open(t);
    Map<String, dynamic>? query;
    s.on('GET /orders', (r) {
      query = r.queryParameters;
      return (200, [order(301, '2026-12-04', unpaid: 3000)]);
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'orders.range');
    expect(find.byKey(const Key('range.popover')), findsOneWidget);
    await tapKey(t, 'range.week');
    final today = DateTime.now();
    String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    expect(query!['day_to'], d(today));
    expect(query!['day_from'], d(today.subtract(const Duration(days: 6))));
    expect(find.byKey(const Key('unpaid.301')), findsOneWidget);
    expect(find.textContaining('近一周'), findsOneWidget);
  });

  testWidgets('还款记录：可以撤销', (t) async {
    final s = await open(t);
    var revoked = false;
    s.on('POST /payments/9/revoke', (r) {
      revoked = true;
      return (
        200,
        {'id': 9, 'buyer_id': 5, 'created_at': '2026-12-01T03:00:00Z', 'amount': 34400, 'discount': 0, 'note': '', 'revoked_at': '2026-12-05T03:00:00Z', 'allocations': [], 'to_balance': 0},
      );
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'tab.payments');
    expect(find.textContaining('¥344'), findsWidgets);
    await tapKey(t, 'payment.revoke.9');
    await tapKey(t, 'revoke.yes');
    expect(revoked, isTrue);
  });

  testWidgets('编辑资料：改结算方式、加收货点、停用收货点', (t) async {
    final s = await open(t);
    Map? body;
    s.on('PUT /buyers/5', (r) {
      body = r.data as Map;
      return (200, sishanxian);
    });
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'buyer.edit');
    await tapKey(t, 'edit.settle.cash');
    await tapKey(t, 'edit.labelByPoint');
    await tapKey(t, 'point.add');
    await t.enterText(find.byKey(const Key('point.name.2')), '华发');
    await t.enterText(find.byKey(const Key('point.plate.2')), '鄂A·12345');
    await tapKey(t, 'point.remove.1');
    await tapKey(t, 'edit.save');
    expect(body!['settle_mode'], 'cash');
    expect(body!['label_by_point'], isTrue);
    final pts = (body!['points'] as List).cast<Map>();
    expect(pts.map((p) => [p['id'], p['name'], p['active']]).toList(), [
      [7, '天地', true],
      [8, '万象', false],
      [null, '华发', true],
    ]);
    expect(pts[2]['plate'], '鄂A·12345');
  });

  testWidgets('新增买家：名字必填', (t) async {
    final s = await open(t);
    Map? body;
    s.on('POST /buyers', (r) {
      body = r.data as Map;
      return (200, buyer(9, '华润万家'));
    });
    await tapKey(t, 'buyers.add');
    await tapKey(t, 'edit.save');
    expect(find.text('买家名称要填'), findsOneWidget);
    await t.enterText(find.byKey(const Key('edit.name')), '华润万家');
    await tapKey(t, 'edit.save');
    expect(body!['name'], '华润万家');
    expect(body!['settle_mode'], 'credit');
  });

  testWidgets('给他开单：回收银页，买家已选好', (t) async {
    await open(t);
    await tapKey(t, 'buyer.5');
    await tapKey(t, 'buyer.sell');
    expect(find.byKey(const Key('buyer.change')), findsOneWidget);
    expect(find.text('四膳鲜'), findsWidgets);
  });

  testWidgets('买家详情读不到：显示错误，可以重新加载', (t) async {
    final s = await open(t);
    s.on('GET /buyers/5/summary', (r) => (500, {'detail': '服务器出错了'}));
    await tapKey(t, 'buyer.5');
    expect(find.text('服务器出错了'), findsOneWidget);
    expect(find.byKey(const Key('buyer.retry')), findsOneWidget);
  });
}
