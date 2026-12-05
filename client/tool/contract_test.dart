// 跟真服务器对一遍数据格式（不是自动测试，要先在本机起服务器）：
//   cd server && uvicorn app.main:app --port 8077
//   AIZG_URL=http://localhost:8077 AIZG_USER=测试档主 AIZG_PIN=1234 flutter test tool/contract_test.dart
import 'dart:io';

import 'package:ai_zhanggui/api/api_client.dart';
import 'package:ai_zhanggui/models.dart';
import 'package:ai_zhanggui/state/cart.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final env = Platform.environment;
  final url = env['AIZG_URL'];

  test('货品、买家、带价、下单、改单的数据格式和服务器对得上', () async {
    final api = ApiClient(baseUrl: url!);
    await api.login(env['AIZG_USER']!, env['AIZG_PIN']!);
    final products = [for (final p in await api.get('/products') as List) Product.fromJson(p as Map<String, dynamic>)];
    expect(products, isNotEmpty);
    final buyers = [for (final b in await api.get('/buyers', query: {'q': 'WQE'}) as List) Buyer.fromJson(b as Map<String, dynamic>)];
    final b = buyers.first;
    final hints = PriceHints.fromJson(await api.get('/buyers/${b.id}/price-hints') as Map<String, dynamic>);
    final p = products.firstWhere((x) => x.activeSpecs.first.hasSmall);
    final s = hints.defaultSpec(p);
    final d = Draft(buyerId: b.id, buyerName: b.name)..add(p, s, price: 1250, source: 'manual', unit: 'small');
    d.setQty(0, 2500);
    d.toggleNote(0, '挑大的');
    final order = await api.post('/orders', {
      'buyer_id': d.buyerId, 'lines': d.toOrderLines(), 'discount': 0, 'surcharge': 0, 'paid': 0, 'note': '',
      'source': 'manual', 'device_id': 'contract', 'offline_id': 'contract-${DateTime.now().millisecondsSinceEpoch}',
      'print_labels': {'by_item': true, 'by_point': false},
    }) as Map<String, dynamic>;
    // 2.5 × 12.5 = 31.25 → 31
    expect(order['goods_total'], d.total);
    expect(order['lines'][0]['note'], '挑大的');
    final again = PriceHints.fromJson(await api.get('/buyers/${b.id}/price-hints') as Map<String, dynamic>);
    expect(again.lastSpecs[p.id], s.id);
    expect(again.priceFor(s, 'small')!.source, 'last');
    final voided = await api.post('/orders/${order['id']}/void', {'reason': '对格式用的测试单'}) as Map<String, dynamic>;
    expect(voided['status'], 'void');
  }, skip: url == null ? '没设 AIZG_URL' : false);
}
