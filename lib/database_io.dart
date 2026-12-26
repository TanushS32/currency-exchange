import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'models.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;

  Future<Database> get database async {
    _db ??= await _open();
    return _db!;
  }

  Future<Database> _open() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'exchange.db');

    return openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE exchange (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            created_at TEXT NOT NULL,
            deal_type TEXT NOT NULL DEFAULT 'sale',
            no_charges INTEGER NOT NULL DEFAULT 0,
            cn_total REAL NOT NULL,
            service REAL NOT NULL,
            gst_exchange REAL NOT NULL,
            gst_service REAL NOT NULL,
            grand_total REAL NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE exchange_item (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            exchange_id INTEGER NOT NULL,
            name TEXT,
            qty REAL,
            rate REAL,
            amount REAL,
            FOREIGN KEY (exchange_id) REFERENCES exchange (id) ON DELETE CASCADE
          )
        ''');
        await db.execute('CREATE INDEX ix_exchange_item_exchange_id ON exchange_item (exchange_id)');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE exchange ADD COLUMN no_charges INTEGER NOT NULL DEFAULT 0');
          // with charges on, GST on the CN is never 0
          await db.execute('UPDATE exchange SET no_charges = 1 WHERE gst_exchange = 0 AND cn_total > 0');
          await db.execute('CREATE INDEX IF NOT EXISTS ix_exchange_item_exchange_id ON exchange_item (exchange_id)');
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
    );
  }

  Future<int> saveExchange(Exchange exchange) async {
    final db = await database;
    return db.transaction((txn) async {
      final exchangeId = await txn.insert('exchange', exchange.toMap());
      for (final item in exchange.items) {
        await txn.insert('exchange_item', item.toMap(exchangeId: exchangeId));
      }
      return exchangeId;
    });
  }

  /// Newest first. [query] matches a currency name, total, quote number or
  /// sale/purchase (see [Exchange.matches]).
  Future<List<Exchange>> loadHistory({int limit = 50, String query = ''}) async {
    final db = await database;
    final q = query.trim();
    final List<Map<String, Object?>> rows;
    if (q.isEmpty) {
      rows = await db.query('exchange', orderBy: 'id DESC', limit: limit);
    } else {
      // Narrow in SQL, then apply the exact same rule as the web version.
      final digits = q.replaceAll(RegExp(r'[,₹\s#]'), '');
      final n = double.tryParse(digits);
      rows = await db.rawQuery('''
        SELECT * FROM exchange
        WHERE deal_type = ?
           OR id IN (SELECT exchange_id FROM exchange_item WHERE name LIKE ?)
           ${n != null ? 'OR ROUND(grand_total) = ? OR id = ?' : ''}
        ORDER BY id DESC LIMIT ?
      ''', [q.toLowerCase(), '%$q%', if (n != null) ...[n.roundToDouble(), n.toInt()], limit]);
    }
    if (rows.isEmpty) return [];

    // All the lines for these quotes in one query (was one query per quote).
    final ids = rows.map((r) => r['id']).toList();
    final itemRows = await db.query(
      'exchange_item',
      where: 'exchange_id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
      orderBy: 'id',
    );
    final byExchange = <int, List<ExchangeItem>>{};
    for (final r in itemRows) {
      final item = ExchangeItem.fromMap(r);
      byExchange.putIfAbsent(item.exchangeId ?? -1, () => []).add(item);
    }
    return rows
        .map((r) => Exchange.fromMap(r, items: byExchange[(r['id'] as num).toInt()] ?? const []))
        .toList();
  }

  Future<Exchange?> getExchange(int id) async {
    final db = await database;
    final rows = await db.query('exchange', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final itemRows = await db.query('exchange_item', where: 'exchange_id = ?', whereArgs: [id], orderBy: 'id');
    return Exchange.fromMap(rows.first, items: itemRows.map(ExchangeItem.fromMap).toList());
  }

  Future<void> deleteExchange(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('exchange_item', where: 'exchange_id = ?', whereArgs: [id]);
      await txn.delete('exchange', where: 'id = ?', whereArgs: [id]);
    });
  }
}
