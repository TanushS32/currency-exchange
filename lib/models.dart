class ExchangeItem {
  final int? id;
  final int? exchangeId;
  final String name;
  final double qty;
  final double rate;

  const ExchangeItem({
    this.id,
    this.exchangeId,
    required this.name,
    required this.qty,
    required this.rate,
  });

  double get amount => qty * rate;

  ExchangeItem copyWith({String? name, double? qty, double? rate}) {
    return ExchangeItem(
      id: id,
      exchangeId: exchangeId,
      name: name ?? this.name,
      qty: qty ?? this.qty,
      rate: rate ?? this.rate,
    );
  }

  Map<String, dynamic> toMap({int? exchangeId}) {
    return {
      if (id != null) 'id': id,
      'exchange_id': exchangeId ?? this.exchangeId,
      'name': name,
      'qty': qty,
      'rate': rate,
      'amount': amount,
    };
  }

  factory ExchangeItem.fromMap(Map<String, dynamic> map) {
    return ExchangeItem(
      id: (map['id'] as num?)?.toInt(),
      exchangeId: (map['exchange_id'] as num?)?.toInt(),
      name: (map['name'] ?? '').toString(),
      qty: (map['qty'] as num?)?.toDouble() ?? 0,
      rate: (map['rate'] as num?)?.toDouble() ?? 0,
    );
  }
}

class Exchange {
  final int? id;
  final DateTime createdAt;
  final String dealType; // 'sale' | 'purchase'
  final bool noCharges;
  final double cnTotal;
  final double service;
  final double gstExchange;
  final double gstService;
  final double grandTotal;
  final List<ExchangeItem> items;

  const Exchange({
    this.id,
    required this.createdAt,
    required this.dealType,
    this.noCharges = false,
    required this.cnTotal,
    required this.service,
    required this.gstExchange,
    required this.gstService,
    required this.grandTotal,
    required this.items,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'created_at': createdAt.toIso8601String(),
      'deal_type': dealType,
      'no_charges': noCharges ? 1 : 0,
      'cn_total': cnTotal,
      'service': service,
      'gst_exchange': gstExchange,
      'gst_service': gstService,
      'grand_total': grandTotal,
    };
  }

  factory Exchange.fromMap(Map<String, dynamic> map, {List<ExchangeItem> items = const []}) {
    final cnTotal = (map['cn_total'] as num?)?.toDouble() ?? 0;
    final gstExchange = (map['gst_exchange'] as num?)?.toDouble() ?? 0;
    final rawNoCharges = map['no_charges'];
    return Exchange(
      id: (map['id'] as num?)?.toInt(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0),
      dealType: map['deal_type'] == 'purchase' ? 'purchase' : 'sale',
      // Quotes saved before no_charges was stored: with charges on, GST on
      // the CN is never 0, so a 0 means No Charges was on.
      noCharges: rawNoCharges == null ? (gstExchange == 0 && cnTotal > 0) : (rawNoCharges == true || rawNoCharges == 1),
      cnTotal: cnTotal,
      service: (map['service'] as num?)?.toDouble() ?? 0,
      gstExchange: gstExchange,
      gstService: (map['gst_service'] as num?)?.toDouble() ?? 0,
      grandTotal: (map['grand_total'] as num?)?.toDouble() ?? 0,
      items: items,
    );
  }

  /// True when the quote mentions [query] in a currency name, its number,
  /// its total or its deal type.
  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    if (dealType == q) return true;
    if (items.any((i) => i.name.toLowerCase().contains(q))) return true;
    final digits = q.replaceAll(RegExp(r'[,₹\s#]'), '');
    final n = double.tryParse(digits);
    if (n != null && (grandTotal.round() == n.round() || id == n.toInt())) return true;
    return false;
  }
}
