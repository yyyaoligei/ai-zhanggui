/// 从服务器拿到的数据。金额是「分」，库存是小单位数。
num _n(Object? v) => v == null ? 0 : num.parse(v.toString());
num? _nn(Object? v) => v == null ? null : num.parse(v.toString());

class Spec {
  Spec({
    required this.id,
    required this.productId,
    required this.name,
    required this.bigUnit,
    required this.smallUnit,
    required this.perBig,
    required this.defaultSell,
    this.smallJin,
    this.stock = 0,
    this.priceBig,
    this.priceSmall,
    this.active = true,
  });

  factory Spec.fromJson(Map<String, dynamic> j) => Spec(
        id: j['id'] as int,
        productId: j['product_id'] as int,
        name: j['name'] as String? ?? '',
        bigUnit: j['big_unit'] as String,
        smallUnit: j['small_unit'] as String? ?? '',
        perBig: _n(j['per_big']),
        smallJin: _nn(j['small_jin']),
        defaultSell: j['default_sell'] as String? ?? 'big',
        stock: _n(j['stock']),
        priceBig: j['price_big'] as int?,
        priceSmall: j['price_small'] as int?,
        active: j['active'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id, 'product_id': productId, 'name': name, 'big_unit': bigUnit, 'small_unit': smallUnit,
        'per_big': perBig.toString(), 'small_jin': smallJin?.toString(), 'default_sell': defaultSell,
        'stock': stock.toString(), 'price_big': priceBig, 'price_small': priceSmall, 'active': active,
      };

  final int id;
  final int productId;
  final String name;
  final String bigUnit;
  final String smallUnit;
  final num perBig;
  final num? smallJin;
  final String defaultSell;
  final num stock;
  final int? priceBig;
  final int? priceSmall;
  final bool active;

  bool get hasSmall => smallUnit.isNotEmpty;
  String unitName(String unit) => unit == 'small' && hasSmall ? smallUnit : bigUnit;
  int? defaultPrice(String unit) => unit == 'small' ? priceSmall : priceBig;

  /// 「1件=10包 · 1包=5斤」
  String conversion() {
    if (!hasSmall) return '';
    final parts = ['1$bigUnit=${_fmt(perBig)}$smallUnit'];
    if (smallJin != null && smallUnit != '斤') parts.add('1$smallUnit=${_fmt(smallJin!)}斤');
    return parts.join(' · ');
  }

  /// 库存显示：有小单位按小单位。
  String stockText() => '库存 ${_fmt(stock)}${hasSmall ? smallUnit : bigUnit}';
}

String _fmt(num v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  var s = v.toStringAsFixed(3);
  s = s.replaceAll(RegExp(r'0+$'), '');
  return s.endsWith('.') ? s.substring(0, s.length - 1) : s;
}

String fmtNum(num v) => _fmt(v);

class Product {
  Product({required this.id, required this.name, required this.pinyin, required this.categoryId, required this.specs});

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: j['id'] as int,
        name: j['name'] as String,
        pinyin: j['pinyin'] as String? ?? '',
        categoryId: j['category_id'] as int?,
        specs: [for (final s in (j['specs'] as List)) Spec.fromJson(s as Map<String, dynamic>)],
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'pinyin': pinyin, 'category_id': categoryId, 'specs': [for (final s in specs) s.toJson()]};

  final int id;
  final String name;
  final String pinyin;
  final int? categoryId;
  final List<Spec> specs;

  List<Spec> get activeSpecs => specs.where((s) => s.active).toList();
}

class Category {
  Category({required this.id, required this.name});
  factory Category.fromJson(Map<String, dynamic> j) => Category(id: j['id'] as int, name: j['name'] as String);
  final int id;
  final String name;
}

class DeliveryPoint {
  DeliveryPoint({required this.id, required this.name, this.plate = '', this.phone = '', this.note = '', this.active = true});
  factory DeliveryPoint.fromJson(Map<String, dynamic> j) => DeliveryPoint(
        id: j['id'] as int,
        name: j['name'] as String,
        plate: j['plate'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        note: j['note'] as String? ?? '',
        active: j['active'] as bool? ?? true,
      );
  final int id;
  final String name;
  final String plate;
  final String phone;
  final String note;
  final bool active;
}

class Buyer {
  Buyer({
    required this.id,
    required this.name,
    this.pinyin = '',
    this.settleMode = 'credit',
    this.debt = 0,
    this.caixmOldDebt = 0,
    this.balance = 0,
    this.pricelistId,
    this.points = const [],
    this.labelByItem = false,
    this.labelByPoint = false,
    this.isWalkIn = false,
    this.phone = '',
    this.contact = '',
    this.note = '',
  });

  factory Buyer.fromJson(Map<String, dynamic> j) => Buyer(
        id: j['id'] as int,
        name: j['name'] as String,
        pinyin: j['pinyin'] as String? ?? '',
        settleMode: j['settle_mode'] as String? ?? 'credit',
        debt: j['debt'] as int? ?? 0,
        caixmOldDebt: j['caixm_old_debt'] as int? ?? 0,
        balance: j['balance'] as int? ?? 0,
        pricelistId: j['pricelist_id'] as int?,
        points: [for (final p in (j['points'] as List? ?? [])) DeliveryPoint.fromJson(p as Map<String, dynamic>)],
        labelByItem: j['label_by_item'] as bool? ?? false,
        labelByPoint: j['label_by_point'] as bool? ?? false,
        isWalkIn: j['is_walk_in'] as bool? ?? false,
        phone: j['phone'] as String? ?? '',
        contact: j['contact'] as String? ?? '',
        note: j['note'] as String? ?? '',
      );

  final int id;
  final String name;
  final String pinyin;
  final String settleMode;
  final int debt;
  final int caixmOldDebt;
  final int balance;
  final int? pricelistId;
  final List<DeliveryPoint> points;
  final bool labelByItem;
  final bool labelByPoint;
  final bool isWalkIn;
  final String phone;
  final String contact;
  final String note;

  List<DeliveryPoint> get activePoints => points.where((p) => p.active).toList();
  bool get isCash => settleMode == 'cash';
}

class PriceHint {
  PriceHint(this.price, this.source);
  final int price;
  final String source; // pricelist / last / default
}

/// 某个买家的带价提示：上次买的规格、报价单价、上次价。
class PriceHints {
  PriceHints({this.lastSpecs = const {}, this.prices = const {}});

  factory PriceHints.fromJson(Map<String, dynamic> j) => PriceHints(
        lastSpecs: {for (final e in (j['last_specs'] as Map).entries) int.parse(e.key.toString()): e.value as int},
        prices: {
          for (final p in (j['prices'] as List))
            '${p['spec_id']}:${p['unit']}': PriceHint(p['price'] as int, p['source'] as String),
        },
      );

  final Map<int, int> lastSpecs;
  final Map<String, PriceHint> prices;

  /// 报价单 / 上次价，没有就用规格默认价。
  PriceHint? priceFor(Spec s, String unit) {
    final h = prices['${s.id}:$unit'];
    if (h != null) return h;
    final d = s.defaultPrice(unit);
    return d == null ? null : PriceHint(d, 'default');
  }

  Spec defaultSpec(Product p) {
    final specs = p.activeSpecs;
    final last = lastSpecs[p.id];
    return specs.firstWhere((s) => s.id == last, orElse: () => specs.first);
  }
}

const sourceLabel = {'pricelist': '报价单', 'last': '上次', 'default': '默认', 'manual': '手改', 'none': ''};
