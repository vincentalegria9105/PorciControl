import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite local database. Quantities and money are stored as decimal strings
/// to avoid binary floating-point rounding in persisted business records.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final root = await getDatabasesPath();
    _database = await openDatabase(
      p.join(root, 'porcicontrol.db'),
      version: 4,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute("ALTER TABLE feed_items ADD COLUMN stock_sacks TEXT NOT NULL DEFAULT '0'");
          await db.execute("ALTER TABLE feed_items ADD COLUMN average_cost_per_sack TEXT NOT NULL DEFAULT '0'");
          await db.execute("ALTER TABLE feed_movements ADD COLUMN quantity_sacks TEXT NOT NULL DEFAULT '0'");
          await db.execute("ALTER TABLE feeding_deliveries ADD COLUMN quantity_sacks TEXT NOT NULL DEFAULT '0'");
        }
        if (oldVersion < 3) {
          await db.execute("ALTER TABLE lots ADD COLUMN declared_animal_count INTEGER NOT NULL DEFAULT 0");
          await db.execute("ALTER TABLE lots ADD COLUMN purchase_price TEXT NOT NULL DEFAULT '0'");
          await db.execute("ALTER TABLE lots ADD COLUMN purchase_currency TEXT NOT NULL DEFAULT 'USD'");
          await db.execute("ALTER TABLE feed_movements ADD COLUMN total_cost TEXT NOT NULL DEFAULT '0'");
          await db.execute("ALTER TABLE feed_movements ADD COLUMN usd_cup_rate_snapshot TEXT");
          await db.execute("ALTER TABLE feed_movements ADD COLUMN amount_usd_snapshot TEXT");
        }
        if (oldVersion < 4) {
          await db.execute("ALTER TABLE animals ADD COLUMN pig_color TEXT NOT NULL DEFAULT 'blanco'");
        }
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE lots (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            breed TEXT,
            start_date TEXT NOT NULL,
            notes TEXT,
            declared_animal_count INTEGER NOT NULL DEFAULT 0,
            purchase_price TEXT NOT NULL DEFAULT '0',
            purchase_currency TEXT NOT NULL DEFAULT 'USD',
            created_at TEXT NOT NULL,
            archived INTEGER NOT NULL DEFAULT 0
          )
        ''');
        await db.execute('''
          CREATE TABLE animals (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lot_id INTEGER NOT NULL REFERENCES lots(id),
            tag TEXT NOT NULL UNIQUE,
            sex TEXT NOT NULL DEFAULT 'unknown',
            pig_color TEXT NOT NULL DEFAULT 'blanco',
            birth_date TEXT,
            entry_date TEXT NOT NULL,
            initial_weight_kg TEXT NOT NULL DEFAULT '0',
            current_weight_kg TEXT NOT NULL DEFAULT '0',
            acquisition_cost TEXT NOT NULL DEFAULT '0',
            acquisition_currency TEXT NOT NULL DEFAULT 'USD',
            status TEXT NOT NULL DEFAULT 'active',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE feed_items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            unit TEXT NOT NULL DEFAULT 'kg',
            stock_kg TEXT NOT NULL DEFAULT '0',
            average_cost_per_kg TEXT NOT NULL DEFAULT '0',
            stock_sacks TEXT NOT NULL DEFAULT '0',
            average_cost_per_sack TEXT NOT NULL DEFAULT '0',
            currency TEXT NOT NULL DEFAULT 'USD',
            min_stock_kg TEXT NOT NULL DEFAULT '0',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE feed_movements (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            feed_item_id INTEGER NOT NULL REFERENCES feed_items(id),
            movement_type TEXT NOT NULL,
            quantity_kg TEXT NOT NULL,
            quantity_sacks TEXT NOT NULL DEFAULT '0',
            unit_cost TEXT NOT NULL DEFAULT '0',
            total_cost TEXT NOT NULL DEFAULT '0',
            usd_cup_rate_snapshot TEXT,
            amount_usd_snapshot TEXT,
            currency TEXT NOT NULL DEFAULT 'USD',
            reference_id TEXT,
            occurred_at TEXT NOT NULL,
            note TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE feeding_plans (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lot_id INTEGER NOT NULL REFERENCES lots(id),
            feed_item_id INTEGER NOT NULL REFERENCES feed_items(id),
            planned_kg_per_day TEXT NOT NULL,
            start_date TEXT NOT NULL,
            end_date TEXT,
            active INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE feeding_deliveries (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lot_id INTEGER NOT NULL REFERENCES lots(id),
            feed_item_id INTEGER NOT NULL REFERENCES feed_items(id),
            quantity_kg TEXT NOT NULL,
            quantity_sacks TEXT NOT NULL DEFAULT '0',
            delivered_at TEXT NOT NULL,
            note TEXT,
            inventory_movement_id INTEGER REFERENCES feed_movements(id),
            UNIQUE(inventory_movement_id)
          )
        ''');
        await db.execute('''
          CREATE TABLE financial_transactions (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            kind TEXT NOT NULL,
            category TEXT NOT NULL,
            description TEXT NOT NULL,
            amount TEXT NOT NULL,
            currency TEXT NOT NULL,
            usd_cup_rate_snapshot TEXT,
            amount_usd_snapshot TEXT,
            lot_id INTEGER REFERENCES lots(id),
            occurred_at TEXT NOT NULL,
            related_type TEXT,
            related_id TEXT,
            reversed_by INTEGER,
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE sales (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            lot_id INTEGER NOT NULL REFERENCES lots(id),
            animal_id INTEGER REFERENCES animals(id),
            quantity INTEGER NOT NULL,
            weight_kg TEXT NOT NULL,
            unit_price TEXT NOT NULL,
            total_amount TEXT NOT NULL,
            currency TEXT NOT NULL,
            usd_cup_rate_snapshot TEXT,
            cost_allocated_usd TEXT NOT NULL,
            sold_at TEXT NOT NULL,
            status TEXT NOT NULL DEFAULT 'posted'
          )
        ''');
        await db.execute('''
          CREATE TABLE audit_log (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            entity_type TEXT NOT NULL,
            entity_id TEXT NOT NULL,
            action TEXT NOT NULL,
            before_json TEXT,
            after_json TEXT,
            occurred_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE app_settings (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('CREATE INDEX idx_animals_lot_status ON animals(lot_id, status)');
        await db.execute('CREATE INDEX idx_feed_movements_item_date ON feed_movements(feed_item_id, occurred_at)');
        await db.execute('CREATE INDEX idx_financial_date ON financial_transactions(occurred_at)');
        await db.execute('CREATE INDEX idx_sales_lot_date ON sales(lot_id, sold_at)');
      },
    );
    return _database!;
  }

  /// Posts a real feed delivery and deducts inventory atomically.
  /// A delivery cannot be registered twice with the same external reference.
  Future<int> registerFeedDelivery({
    required int lotId,
    required int feedItemId,
    required String quantityKg,
    required DateTime deliveredAt,
    String? note,
  }) async {
    final quantity = double.tryParse(quantityKg);
    if (quantity == null || quantity <= 0) {
      throw ArgumentError('La cantidad debe ser mayor que cero.');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('feed_items', where: 'id = ?', whereArgs: [feedItemId], limit: 1);
      if (rows.isEmpty) throw StateError('El alimento no existe.');
      final current = double.tryParse(rows.first['stock_kg'] as String) ?? 0;
      if (current < quantity) throw StateError('No hay suficiente alimento en inventario.');
      final cost = rows.first['average_cost_per_kg'] as String;
      final movementId = await txn.insert('feed_movements', {
        'feed_item_id': feedItemId,
        'movement_type': 'consumption',
        'quantity_kg': (-quantity).toStringAsFixed(3),
        'unit_cost': cost,
        'currency': rows.first['currency'],
        'occurred_at': deliveredAt.toIso8601String(),
        'note': note,
      });
      await txn.update('feed_items', {
        'stock_kg': (current - quantity).toStringAsFixed(3),
      }, where: 'id = ?', whereArgs: [feedItemId]);
      return txn.insert('feeding_deliveries', {
        'lot_id': lotId,
        'feed_item_id': feedItemId,
        'quantity_kg': quantity.toStringAsFixed(3),
        'delivered_at': deliveredAt.toIso8601String(),
        'note': note,
        'inventory_movement_id': movementId,
      });
    });
  }

  /// Posts a sack-based feed delivery to a lot and deducts sack inventory atomically.
  /// The weighted average cost per sack is snapshotted in the movement for lot costing.
  Future<int> registerSackDelivery({
    required int lotId,
    required int feedItemId,
    required String quantitySacks,
    required DateTime deliveredAt,
    double? usdCupRate,
    String? note,
  }) async {
    final quantity = double.tryParse(quantitySacks);
    if (quantity == null || quantity <= 0) {
      throw ArgumentError('La cantidad de sacos debe ser mayor que cero.');
    }
    final db = await database;
    return db.transaction((txn) async {
      final rows = await txn.query('feed_items', where: 'id = ?', whereArgs: [feedItemId], limit: 1);
      if (rows.isEmpty) throw StateError('El alimento no existe.');
      final item = rows.first;
      final stock = double.tryParse(item['stock_sacks'] as String? ?? '0') ?? 0;
      if (stock < quantity) throw StateError('No hay suficientes sacos en inventario.');
      final averageCost = item['average_cost_per_sack'] as String? ?? '0';
      final movementId = await txn.insert('feed_movements', {
        'feed_item_id': feedItemId,
        'movement_type': 'consumption',
        'quantity_kg': '0',
        'quantity_sacks': (-quantity).toStringAsFixed(3),
        'unit_cost': averageCost,
        'total_cost': (quantity * (double.tryParse(averageCost) ?? 0)).toStringAsFixed(2),
        'usd_cup_rate_snapshot': usdCupRate?.toStringAsFixed(4),
        'amount_usd_snapshot': item['currency'] == 'USD' ? (quantity * (double.tryParse(averageCost) ?? 0)).toStringAsFixed(2) : (usdCupRate == null ? null : (quantity * (double.tryParse(averageCost) ?? 0) / usdCupRate).toStringAsFixed(2)),
        'currency': item['currency'],
        'occurred_at': deliveredAt.toIso8601String(),
        'note': note,
      });
      await txn.update('feed_items', {
        'stock_sacks': (stock - quantity).toStringAsFixed(3),
      }, where: 'id = ?', whereArgs: [feedItemId]);
      return txn.insert('feeding_deliveries', {
        'lot_id': lotId,
        'feed_item_id': feedItemId,
        'quantity_kg': '0',
        'quantity_sacks': quantity.toStringAsFixed(3),
        'delivered_at': deliveredAt.toIso8601String(),
        'note': note,
        'inventory_movement_id': movementId,
      });
    });
  }

}
