import 'dart:convert';

import 'package:web/web.dart' as web;

import 'models.dart';

/// Web has no sqflite implementation, and the WASM/worker-based option
/// (sqflite_common_ffi_web) proved fragile in this environment. Since the
/// data here is just a small list of saved quotes — not complex queries —
/// plain JSON in localStorage is simpler and far more reliable. Mobile keeps
/// using the real sqflite-backed AppDatabase in database_io.dart.
///
/// Note: localStorage belongs to this browser on this device; clearing the
/// browser's site data clears the history.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _storageKey = 'exchange_history';

  List<Map<String, dynamic>> _readAll() {
    final raw = web.window.localStorage.getItem(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
    } on FormatException {
      // Damaged data: keep a copy instead of crashing the History tab forever.
      web.window.localStorage.setItem('${_storageKey}_damaged_${DateTime.now().millisecondsSinceEpoch}', raw);
      return [];
    }
  }

  void _writeAll(List<Map<String, dynamic>> records) {
    try {
      web.window.localStorage.setItem(_storageKey, jsonEncode(records));
    } catch (_) {
      throw StateError('The browser storage is full or blocked, so the quote was not saved.');
    }
  }

  int _idOf(Map<String, dynamic> r) => (r['id'] as num?)?.toInt() ?? 0;

  Future<int> saveExchange(Exchange exchange) async {
    final records = _readAll();
    final nextId = records.fold<int>(0, (m, r) => _idOf(r) > m ? _idOf(r) : m) + 1;

    records.add({
      ...exchange.toMap(),
      'id': nextId,
      'items': exchange.items.map((i) => i.toMap()).toList(),
    });
    _writeAll(records);
    return nextId;
  }

  Future<List<Exchange>> loadHistory({int limit = 50, String query = ''}) async {
    final records = _readAll()..sort((a, b) => _idOf(b).compareTo(_idOf(a)));
    return records.map(_exchangeFromRecord).where((e) => e.matches(query)).take(limit).toList();
  }

  Future<Exchange?> getExchange(int id) async {
    for (final r in _readAll()) {
      if (_idOf(r) == id) return _exchangeFromRecord(r);
    }
    return null;
  }

  Future<void> deleteExchange(int id) async {
    final records = _readAll()..removeWhere((r) => _idOf(r) == id);
    _writeAll(records);
  }

  Exchange _exchangeFromRecord(Map<String, dynamic> r) {
    final rawItems = r['items'];
    final items = rawItems is List
        ? rawItems.whereType<Map>().map((m) => ExchangeItem.fromMap(Map<String, dynamic>.from(m))).toList()
        : <ExchangeItem>[];
    return Exchange.fromMap(r, items: items);
  }
}
