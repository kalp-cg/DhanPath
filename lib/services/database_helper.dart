import 'package:sqflite/sqflite.dart' hide Transaction;
import 'package:path/path.dart';
import '../models/transaction_model.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('pennywise.db');
    return _database!;
  }

  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 13, // Final bump to fix schema for all scenarios
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<int> insertUnrecognizedSms(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert(
      'unrecognized_sms',
      row,
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
  }

  Future _createDB(Database db, int version) async {
    // Transactions table with unique constraint on sms_body
    await db.execute('''
    CREATE TABLE transactions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      amount REAL NOT NULL,
      merchant_name TEXT NOT NULL,
      category TEXT NOT NULL,
      type TEXT NOT NULL,
      date TEXT NOT NULL,
      description TEXT,
      sms_body TEXT UNIQUE,
      bank_name TEXT,
      account_number TEXT,
      is_recurring INTEGER DEFAULT 0,
      is_deleted INTEGER DEFAULT 0,
      reference TEXT,
      balance REAL,
      credit_limit REAL,
      is_from_card INTEGER DEFAULT 0,
      currency TEXT DEFAULT 'INR',
      from_account TEXT,
      to_account TEXT,
      transaction_hash TEXT UNIQUE
    )
    ''');

    // Index for faster queries
    await db.execute(
      'CREATE INDEX idx_transactions_date ON transactions(date)',
    );
    await db.execute(
      'CREATE INDEX idx_transactions_hash ON transactions(transaction_hash)',
    );

    // Holdings table removed for parity with Kotlin app

    // Account balances table
    await db.execute('''
    CREATE TABLE account_balances (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bank_name TEXT NOT NULL,
      account_number TEXT NOT NULL,
      balance REAL NOT NULL,
      timestamp TEXT NOT NULL,
      sms_body TEXT
    )
    ''');

    // Accounts table
    await db.execute('''
    CREATE TABLE accounts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bank_name TEXT NOT NULL,
      account_number TEXT NOT NULL,
      account_type TEXT NOT NULL,
      current_balance REAL,
      icon_name TEXT,
      is_active INTEGER DEFAULT 1
    )
    ''');

    // Subscriptions table
    await db.execute('''
    CREATE TABLE subscriptions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      merchant_name TEXT NOT NULL,
      amount REAL NOT NULL,
      next_payment_date TEXT,
      state TEXT DEFAULT 'active',
      bank_name TEXT,
      umn TEXT,
      category TEXT,
      sms_body TEXT UNIQUE,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');

    // Budgets table
    await db.execute('''\r
    CREATE TABLE budgets (\r
      id INTEGER PRIMARY KEY AUTOINCREMENT,\r
      category TEXT NOT NULL,\r
      amount REAL NOT NULL,\r
      month TEXT NOT NULL,\r
      spent REAL DEFAULT 0,\r
      created_at TEXT NOT NULL,\r
      updated_at TEXT NOT NULL\r
    )\r
    ''');

    await db.execute('CREATE INDEX idx_budgets_month ON budgets(month)');
    await db.execute('CREATE INDEX idx_budgets_category ON budgets(category)');

    // Custom categories table
    await db.execute('''\r
    CREATE TABLE custom_categories (\r
      id INTEGER PRIMARY KEY AUTOINCREMENT,\r
      name TEXT NOT NULL UNIQUE,\r
      icon TEXT NOT NULL,\r
      color TEXT NOT NULL,\r
      type TEXT NOT NULL,\r
      is_default INTEGER DEFAULT 0,\r
      created_at TEXT NOT NULL\r
    )\r
    ''');

    // Rules table
    await db.execute('''\r
    CREATE TABLE rules (\r
      id INTEGER PRIMARY KEY AUTOINCREMENT,\r
      name TEXT NOT NULL,\r
      priority INTEGER DEFAULT 0,\r
      enabled INTEGER DEFAULT 1,\r
      conditions TEXT NOT NULL,\r
      actions TEXT NOT NULL,\r
      created_at TEXT NOT NULL,\r
      updated_at TEXT NOT NULL\r
    )\r
    ''');

    // Unrecognized SMS table
    await db.execute('''
    CREATE TABLE unrecognized_sms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sender TEXT NOT NULL,
      body TEXT NOT NULL,
      reason TEXT,
      received_at TEXT NOT NULL,
      is_processed INTEGER DEFAULT 0,
      created_at TEXT NOT NULL
    )
    ''');
  }

  Future _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('DROP TABLE IF EXISTS transactions');
      await _createDB(db, newVersion);
    }

    if (oldVersion < 3) {
      // Add holdings and balances tables
      await db.execute('''
      CREATE TABLE IF NOT EXISTS holdings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        quantity REAL NOT NULL,
        buy_price REAL NOT NULL,
        current_price REAL,
        purchase_date TEXT NOT NULL,
        broker TEXT,
        sms_body TEXT,
        is_active INTEGER DEFAULT 1
      )
      ''');

      await db.execute('''
      CREATE TABLE IF NOT EXISTS account_balances (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bank_name TEXT NOT NULL,
        account_number TEXT NOT NULL,
        balance REAL NOT NULL,
        timestamp TEXT NOT NULL,
        sms_body TEXT
      )
      ''');
    }

    if (oldVersion < 4) {
      // Add accounts table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS accounts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bank_name TEXT NOT NULL,
        account_number TEXT NOT NULL,
        account_type TEXT NOT NULL,
        current_balance REAL,
        icon_name TEXT,
        is_active INTEGER DEFAULT 1
      )
      ''');
    }

    if (oldVersion < 5) {
      // Recreate transactions table with unique constraint
      await db.execute('ALTER TABLE transactions RENAME TO transactions_old');
      await db.execute('''
      CREATE TABLE transactions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        merchant_name TEXT NOT NULL,
        category TEXT NOT NULL,
        type TEXT NOT NULL,
        date TEXT NOT NULL,
        description TEXT,
        sms_body TEXT UNIQUE,
        bank_name TEXT,
        account_number TEXT,
        is_recurring INTEGER DEFAULT 0,
        is_deleted INTEGER DEFAULT 0
      )
      ''');

      // Copy data, removing duplicates
      await db.execute('''
      INSERT OR IGNORE INTO transactions 
      SELECT * FROM transactions_old
      ''');

      await db.execute('DROP TABLE transactions_old');

      // Add unique constraint to holdings
      await db.execute('ALTER TABLE holdings RENAME TO holdings_old');
      await db.execute('''
      CREATE TABLE holdings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        quantity REAL NOT NULL,
        buy_price REAL NOT NULL,
        current_price REAL,
        purchase_date TEXT NOT NULL,
        broker TEXT,
        sms_body TEXT UNIQUE,
        is_active INTEGER DEFAULT 1
      )
      ''');

      await db.execute('''
      INSERT OR IGNORE INTO holdings 
      SELECT * FROM holdings_old
      ''');

      await db.execute('DROP TABLE holdings_old');
    }

    if (oldVersion < 6) {
      // Add subscriptions table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS subscriptions (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        merchant_name TEXT NOT NULL,
        amount REAL NOT NULL,
        next_payment_date TEXT,
        state TEXT DEFAULT 'ACTIVE',
        bank_name TEXT,
        umn TEXT,
        category TEXT,
        sms_body TEXT UNIQUE,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
    }

    if (oldVersion < 7) {
      // Add budgets table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS budgets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        month TEXT NOT NULL,
        spent REAL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_month ON budgets(month)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_category ON budgets(category)',
      );

      // Add custom_categories table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS custom_categories (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        icon TEXT NOT NULL,
        color TEXT NOT NULL,
        type TEXT NOT NULL,
        is_default INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
      ''');

      // Add rules table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS rules (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        priority INTEGER DEFAULT 0,
        enabled INTEGER DEFAULT 1,
        conditions TEXT NOT NULL,
        actions TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');

      // Add unrecognized_sms table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS unrecognized_sms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sender TEXT NOT NULL,
        body TEXT NOT NULL,
        reason TEXT,
        received_at TEXT NOT NULL,
        is_processed INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
      ''');
    }

    if (oldVersion < 8) {
      // Add reason column to unrecognized_sms if it doesn't exist (for existing v7 users)
      try {
        await db.execute('ALTER TABLE unrecognized_sms ADD COLUMN reason TEXT');
      } catch (e) {
        // Column might already exist if created via v7 block above for fresh installs
        print('Migration v8 error (ignore if column exists): $e');
      }
    }

    if (oldVersion < 9) {
      // Recreate unrecognized_sms to match SmsService schema
      await db.execute(
        'ALTER TABLE unrecognized_sms RENAME TO unrecognized_sms_v8',
      );

      await db.execute('''
      CREATE TABLE unrecognized_sms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sender TEXT NOT NULL,
        body TEXT NOT NULL,
        reason TEXT,
        received_at TEXT NOT NULL,
        is_processed INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
      ''');

      // Migrate data (best effort)
      try {
        await db.execute('''
        INSERT INTO unrecognized_sms (sender, body, reason, received_at, created_at)
        SELECT sender, body, reason, datetime(timestamp / 1000, 'unixepoch'), created_at 
        FROM unrecognized_sms_v8
        ''');
      } catch (e) {
        print('Migration v9 data copy error: $e');
      }

      await db.execute('DROP TABLE unrecognized_sms_v8');
    }

    if (oldVersion < 10) {
      // Add new columns to transactions table for parity with Kotlin version
      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN reference TEXT');
      } catch (e) {
        print('Column reference may already exist: $e');
      }

      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN balance REAL');
      } catch (e) {
        print('Column balance may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN credit_limit REAL',
        );
      } catch (e) {
        print('Column credit_limit may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN is_from_card INTEGER DEFAULT 0',
        );
      } catch (e) {
        print('Column is_from_card may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN currency TEXT DEFAULT \'INR\'',
        );
      } catch (e) {
        print('Column currency may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN from_account TEXT',
        );
      } catch (e) {
        print('Column from_account may already exist: $e');
      }

      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN to_account TEXT');
      } catch (e) {
        print('Column to_account may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN transaction_hash TEXT',
        );
      } catch (e) {
        print('Column transaction_hash may already exist: $e');
      }
    }

    if (oldVersion < 13) {
      // Re-run column additions for users who might be stuck on v10/11 with missing columns
      // due to previous migration failures or development iterations.
      final columnsToAdd = [
        'reference TEXT',
        'balance REAL',
        'credit_limit REAL',
        'is_from_card INTEGER DEFAULT 0',
        'currency TEXT DEFAULT \'INR\'',
        'from_account TEXT',
        'to_account TEXT',
        'transaction_hash TEXT',
      ];

      for (var colDef in columnsToAdd) {
        try {
          // Extract column name to check/log (simple split)
          final colName = colDef.split(' ')[0];
          await db.execute('ALTER TABLE transactions ADD COLUMN $colDef');
          print('Successfully added missing column: $colName');
        } catch (e) {
          // Ignore if exists, but log it
          // print('Column $colDef might already exist or error: $e');
        }
      }

      // Also check for unrecognized_sms columns (received_at, reason, is_processed) which might be missing
      final unrecognizedColsToAdd = [
        'reason TEXT',
        'received_at TEXT DEFAULT \'2024-01-01T00:00:00Z\'', // Add default to avoid null issues on existing rows
        'is_processed INTEGER DEFAULT 0',
      ];

      for (var colDef in unrecognizedColsToAdd) {
        try {
          final colName = colDef.split(' ')[0];
          await db.execute('ALTER TABLE unrecognized_sms ADD COLUMN $colDef');
          print(
            'Successfully added missing column to unrecognized_sms: $colName',
          );
        } catch (e) {
          // Ignore if exists
        }
      }

      // Force UNIQUE constraint via index for deduplication
      try {
        await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_transactions_unique_hash ON transactions(transaction_hash)',
        );
        print('Created unique index on transaction_hash');
      } catch (e) {
        print('Error creating unique index: $e');
      }
    }
  }

  Future<int> create(Transaction transaction) async {
    final db = await instance.database;
    // Replace allows updating existing transactions with better parsed data
    return await db.insert(
      'transactions',
      transaction.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Transaction>> readAllTransactions() async {
    final db = await instance.database;
    final orderBy = 'date DESC';
    final result = await db.query('transactions', orderBy: orderBy);

    return result.map((json) => Transaction.fromMap(json)).toList();
  }

  Future<int> delete(int id) async {
    final db = await instance.database;
    return await db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> createBalance(Map<String, dynamic> balance) async {
    final db = await instance.database;
    return await db.insert('account_balances', balance);
  }

  Future<List<Map<String, dynamic>>> readLatestBalances() async {
    final db = await instance.database;
    // Get latest balance for each account
    return await db.rawQuery('''
      SELECT * FROM account_balances 
      WHERE id IN (
        SELECT MAX(id) FROM account_balances 
        GROUP BY account_number
      )
      ORDER BY timestamp DESC
    ''');
  }

  Future<Map<String, dynamic>?> getLatestBalanceForAccount(
    String accountNumber,
  ) async {
    final db = await instance.database;
    final result = await db.query(
      'account_balances',
      where: 'account_number = ?',
      whereArgs: [accountNumber],
      orderBy: 'timestamp DESC',
      limit: 1,
    );
    return result.isNotEmpty ? result.first : null;
  }

  // Account methods
  Future<int> createAccount(Map<String, dynamic> account) async {
    final db = await instance.database;
    return await db.insert('accounts', account);
  }

  Future<List<Map<String, dynamic>>> readAllAccounts() async {
    final db = await instance.database;
    return await db.query(
      'accounts',
      where: 'is_active = 1',
      orderBy: 'bank_name ASC',
    );
  }

  Future<int> updateAccount(int id, Map<String, dynamic> account) async {
    final db = await instance.database;
    return await db.update(
      'accounts',
      account,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAccount(int id) async {
    final db = await instance.database;
    return await db.update(
      'accounts',
      {'is_active': 0},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getTransactionsByAccount(
    String accountNumber,
  ) async {
    final db = await instance.database;
    return await db.query(
      'transactions',
      where: 'account_number = ? AND is_deleted = 0',
      whereArgs: [accountNumber],
      orderBy: 'date DESC',
    );
  }

  // Subscription methods
  Future<int> createSubscription(Map<String, dynamic> subscription) async {
    final db = await instance.database;
    return await db.insert(
      'subscriptions',
      subscription,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> readActiveSubscriptions() async {
    final db = await instance.database;
    final results = await db.query(
      'subscriptions',
      where: 'state = ?',
      whereArgs: ['ACTIVE'],
      orderBy: 'merchant_name ASC',
    );
    print('📊 Database query returned ${results.length} active subscriptions');
    for (var sub in results) {
      print(
        '  - ${sub['merchant_name']}: ₹${sub['amount']} (state: ${sub['state']})',
      );
    }
    return results;
  }

  Future<int> updateSubscription(
    int id,
    Map<String, dynamic> subscription,
  ) async {
    final db = await instance.database;
    return await db.update(
      'subscriptions',
      subscription,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteSubscription(int id) async {
    final db = await instance.database;
    return await db.update(
      'subscriptions',
      {'state': 'HIDDEN'},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // Additional methods for enhanced functionality
  Future<int> update(Transaction transaction) async {
    final db = await instance.database;
    return await db.update(
      'transactions',
      transaction.toMap(),
      where: 'id = ?',
      whereArgs: [transaction.id],
    );
  }

  Future<int> softDelete(int id) async {
    final db = await instance.database;
    return await db.update(
      'transactions',
      {'is_deleted': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAllTransactions() async {
    final db = await instance.database;
    return await db.delete('transactions');
  }

  Future<List<Map<String, dynamic>>> getUnrecognizedSMS() async {
    final db = await instance.database;
    return await db.query('unrecognized_sms', orderBy: 'created_at DESC');
  }

  Future<int> deleteUnrecognizedSMS(int id) async {
    final db = await instance.database;
    return await db.delete(
      'unrecognized_sms',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<List<Map<String, dynamic>>> getBudgetsForMonth(String month) async {
    final db = await instance.database;
    return await db.query('budgets', where: 'month = ?', whereArgs: [month]);
  }

  Future<int> createOrUpdateBudget(Map<String, dynamic> budget) async {
    final db = await instance.database;
    final month = budget['month'];
    final category = budget['category'];

    // Check if budget exists
    final existing = await db.query(
      'budgets',
      where: 'month = ? AND category = ?',
      whereArgs: [month, category],
    );

    if (existing.isNotEmpty) {
      return await db.update(
        'budgets',
        budget,
        where: 'month = ? AND category = ?',
        whereArgs: [month, category],
      );
    } else {
      return await db.insert('budgets', budget);
    }
  }

  Future<List<Map<String, dynamic>>> getCustomCategories() async {
    final db = await instance.database;
    return await db.query('custom_categories', orderBy: 'name ASC');
  }

  Future<int> createCustomCategory(Map<String, dynamic> category) async {
    final db = await instance.database;
    return await db.insert('custom_categories', category);
  }

  Future<List<Map<String, dynamic>>> getRules() async {
    final db = await instance.database;
    return await db.query('rules', orderBy: 'priority DESC, created_at ASC');
  }

  Future<int> createRule(Map<String, dynamic> rule) async {
    final db = await instance.database;
    return await db.insert('rules', rule);
  }

  Future<int> updateRule(int id, Map<String, dynamic> rule) async {
    final db = await instance.database;
    return await db.update('rules', rule, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteRule(int id) async {
    final db = await instance.database;
    return await db.delete('rules', where: 'id = ?', whereArgs: [id]);
  }
}
