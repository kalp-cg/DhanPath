import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' hide Transaction;
import 'package:path/path.dart';
import '../models/transaction_model.dart';
import 'unrecognized_sms_policy.dart';
import '../core/categories.dart';
import '../core/promo_detector.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static const schemaVersion = 24;
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('dhanpath.db');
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
      version: schemaVersion,
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
      onOpen: _compactIfFragmented,
    );
  }

  /// Reclaim disk after large deletes (e.g. the v19 cleanup). Cheap check;
  /// VACUUM only runs when over a quarter of the file is free pages.
  static Future<void> _compactIfFragmented(Database db) async {
    try {
      final free = (await db.rawQuery('PRAGMA freelist_count')).first.values.first as int;
      final total = (await db.rawQuery('PRAGMA page_count')).first.values.first as int;
      if (total > 256 && free * 4 > total) await db.execute('VACUUM');
    } catch (e) {
      debugPrint('DB compaction skipped: $e');
    }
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
      transaction_hash TEXT,
      receipt_path TEXT,
      transfer_pair_id INTEGER,
      transfer_from_bank TEXT,
      transfer_to_bank TEXT,
      reimbursement_status TEXT,
      group_id INTEGER,
      excluded_from_analytics INTEGER DEFAULT 0
    )
    ''');

    // Performance indexes on transactions
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_date ON transactions(date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_type ON transactions(type)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_deleted ON transactions(is_deleted)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_category ON transactions(category)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_hash ON transactions(transaction_hash)',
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
    await db.execute('''
    CREATE TABLE budgets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      category TEXT NOT NULL,
      amount REAL NOT NULL,
      month TEXT NOT NULL,
      spent REAL DEFAULT 0,
      cycle_type TEXT DEFAULT 'monthly',
      repeat_anchor INTEGER DEFAULT 1,
      rollover_enabled INTEGER DEFAULT 0,
      rollover_since TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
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
      description TEXT,\r
      priority INTEGER DEFAULT 0,\r
      enabled INTEGER DEFAULT 1,\r
      is_system_template INTEGER DEFAULT 0,\r
      conditions TEXT NOT NULL,\r
      actions TEXT NOT NULL,\r
      created_at TEXT NOT NULL,\r
      updated_at TEXT NOT NULL\r
    )\r
    ''');

    // Rule applications audit history table
    await db.execute('''
    CREATE TABLE rule_applications (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      rule_id INTEGER NOT NULL,
      rule_name TEXT NOT NULL,
      transaction_id INTEGER NOT NULL,
      fields_modified TEXT NOT NULL,
      applied_at TEXT NOT NULL,
      FOREIGN KEY (rule_id) REFERENCES rules(id) ON DELETE CASCADE,
      FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
    )
    ''');
    await db.execute(
      'CREATE INDEX idx_rule_app_rule_id ON rule_applications(rule_id)',
    );
    await db.execute(
      'CREATE INDEX idx_rule_app_txn_id ON rule_applications(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX idx_rule_app_applied_at ON rule_applications(applied_at)',
    );

    // Unrecognized SMS table
    await db.execute('''
    CREATE TABLE unrecognized_sms (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sender TEXT NOT NULL,
      body TEXT NOT NULL,
      reason TEXT,
      received_at TEXT NOT NULL DEFAULT '',
      is_processed INTEGER DEFAULT 0,
      created_at TEXT NOT NULL DEFAULT ''
    )
    ''');
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_unrec_unique ON unrecognized_sms(sender, body, received_at)',
    );

    // IPO Mandates table
    await db.execute('''
    CREATE TABLE ipo_mandates (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      company_name TEXT NOT NULL,
      amount REAL NOT NULL,
      status TEXT NOT NULL,
      applied_date TEXT NOT NULL,
      revoked_date TEXT,
      account_number TEXT,
      upi_id TEXT,
      bank_name TEXT NOT NULL,
      sms_body TEXT UNIQUE,
      is_deleted INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');

    await db.execute('CREATE INDEX idx_ipo_status ON ipo_mandates(status)');
    await db.execute('CREATE INDEX idx_ipo_date ON ipo_mandates(applied_date)');

    // Bill Reminders table
    await db.execute('''
    CREATE TABLE bill_reminders (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bill_name TEXT NOT NULL,
      category TEXT NOT NULL,
      amount REAL NOT NULL,
      frequency TEXT NOT NULL,
      day_of_month INTEGER NOT NULL,
      next_due_date TEXT,
      last_paid_date TEXT,
      status TEXT NOT NULL,
      notes TEXT,
      is_active INTEGER DEFAULT 1,
      auto_detected INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    await db.execute('CREATE INDEX idx_bill_status ON bill_reminders(status)');
    await db.execute(
      'CREATE INDEX idx_bill_due ON bill_reminders(next_due_date)',
    );

    // EMI table
    await db.execute('''
    CREATE TABLE emis (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      lender_name TEXT NOT NULL,
      type TEXT NOT NULL,
      principal_amount REAL NOT NULL,
      emi_amount REAL NOT NULL,
      interest_rate REAL NOT NULL,
      tenure_months INTEGER NOT NULL,
      paid_months INTEGER DEFAULT 0,
      start_date TEXT NOT NULL,
      end_date TEXT,
      account_number TEXT,
      current_outstanding REAL,
      is_active INTEGER DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    await db.execute('CREATE INDEX idx_emi_active ON emis(is_active)');

    // Expense Tags table
    await db.execute('''
    CREATE TABLE expense_tags (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL UNIQUE,
      color TEXT NOT NULL,
      icon TEXT,
      is_tax_deductible INTEGER DEFAULT 0,
      is_business_expense INTEGER DEFAULT 0,
      created_at TEXT NOT NULL
    )
    ''');

    // Transaction Tags junction table
    await db.execute('''
    CREATE TABLE transaction_tags (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      transaction_id INTEGER NOT NULL,
      tag_id INTEGER NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
      FOREIGN KEY (tag_id) REFERENCES expense_tags(id) ON DELETE CASCADE,
      UNIQUE(transaction_id, tag_id)
    )
    ''');
    await db.execute(
      'CREATE INDEX idx_transaction_tags ON transaction_tags(transaction_id)',
    );

    // Split Bills table
    await db.execute('''
    CREATE TABLE split_bills (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      bill_name TEXT NOT NULL,
      total_amount REAL NOT NULL,
      transaction_id INTEGER,
      bill_date TEXT NOT NULL,
      notes TEXT,
      is_paid_by_me INTEGER DEFAULT 1,
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
    )
    ''');

    // Split Persons table
    await db.execute('''
    CREATE TABLE split_persons (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      split_bill_id INTEGER NOT NULL,
      person_name TEXT NOT NULL,
      share_amount REAL NOT NULL,
      is_paid INTEGER DEFAULT 0,
      paid_date TEXT,
      payment_method TEXT,
      created_at TEXT NOT NULL,
      FOREIGN KEY (split_bill_id) REFERENCES split_bills(id) ON DELETE CASCADE
    )
    ''');
    await db.execute('CREATE INDEX idx_split_status ON split_bills(status)');
    await db.execute('CREATE INDEX idx_split_txn ON split_bills(transaction_id)');
    await db.execute(
      'CREATE INDEX idx_split_person_bill ON split_persons(split_bill_id)',
    );

    // Savings Goals table
    await db.execute('''
    CREATE TABLE savings_goals (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      goal_name TEXT NOT NULL,
      target_amount REAL NOT NULL,
      current_amount REAL DEFAULT 0,
      monthly_contribution REAL DEFAULT 0,
      target_date TEXT NOT NULL,
      start_date TEXT NOT NULL,
      description TEXT,
      icon TEXT,
      color TEXT DEFAULT 'FF4CAF50',
      status TEXT NOT NULL,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    await db.execute('CREATE INDEX idx_goal_status ON savings_goals(status)');

    // Recurring Bills table
    await db.execute('''
    CREATE TABLE recurring_bills (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      amount REAL NOT NULL,
      category TEXT NOT NULL,
      day_of_month INTEGER NOT NULL,
      is_active INTEGER DEFAULT 1,
      last_paid TEXT,
      created_at TEXT NOT NULL
    )
    ''');
    await db.execute(
      'CREATE INDEX idx_recurring_active ON recurring_bills(is_active)',
    );

    // Assets table
    await db.execute('''
    CREATE TABLE assets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      current_value REAL NOT NULL,
      valuation_date TEXT NOT NULL,
      notes TEXT,
      is_active INTEGER DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');

    // Liabilities table
    await db.execute('''
    CREATE TABLE liabilities (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      type TEXT NOT NULL,
      current_balance REAL NOT NULL,
      balance_date TEXT NOT NULL,
      notes TEXT,
      is_active INTEGER DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');

    // Net Worth Snapshots table
    await db.execute('''
    CREATE TABLE net_worth_snapshots (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      snapshot_date TEXT NOT NULL UNIQUE,
      total_assets REAL NOT NULL,
      total_liabilities REAL NOT NULL,
      net_worth REAL NOT NULL,
      created_at TEXT NOT NULL
    )
    ''');
    await db.execute(
      'CREATE INDEX idx_networth_date ON net_worth_snapshots(snapshot_date)',
    );

    // Credit Cards table
    await db.execute('''
    CREATE TABLE credit_cards (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      card_name TEXT NOT NULL,
      bank_name TEXT NOT NULL,
      last_4_digits TEXT NOT NULL,
      card_type TEXT NOT NULL,
      credit_limit REAL NOT NULL,
      current_balance REAL DEFAULT 0,
      statement_date TEXT,
      due_date TEXT,
      minimum_due REAL,
      reward_points REAL,
      is_active INTEGER DEFAULT 1,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    await db.execute('CREATE INDEX idx_card_active ON credit_cards(is_active)');
    await db.execute('CREATE INDEX idx_card_due ON credit_cards(due_date)');

    // Income table
    await db.execute('''
    CREATE TABLE income (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      amount REAL NOT NULL,
      source TEXT NOT NULL,
      category TEXT NOT NULL,
      date TEXT NOT NULL,
      description TEXT,
      sms_body TEXT,
      bank_name TEXT,
      account_number TEXT,
      reference TEXT,
      is_recurring INTEGER DEFAULT 0,
      recurring_frequency TEXT,
      next_expected_date TEXT,
      currency TEXT DEFAULT 'INR',
      is_deleted INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )
    ''');
    await db.execute('CREATE INDEX idx_income_date ON income(date)');
    await db.execute('CREATE INDEX idx_income_category ON income(category)');

    // Receipts table
    await db.execute('''
    CREATE TABLE receipts (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      image_path TEXT NOT NULL,
      amount REAL,
      merchant_name TEXT,
      receipt_date TEXT,
      extracted_text TEXT,
      category TEXT,
      linked_transaction_id INTEGER,
      is_processed INTEGER DEFAULT 0,
      created_at TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      FOREIGN KEY (linked_transaction_id) REFERENCES transactions(id) ON DELETE SET NULL
    )
    ''');
    await db.execute(
      'CREATE INDEX idx_receipt_processed ON receipts(is_processed)',
    );

    await _createParityV24Tables(db);
    await _seedDefaultTagsIfEmpty(db);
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
        debugPrint('Migration v8 error (ignore if column exists): $e');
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
        debugPrint('Migration v9 data copy error: $e');
      }

      await db.execute('DROP TABLE unrecognized_sms_v8');
    }

    if (oldVersion < 10) {
      // Add new columns to transactions table for parity with Kotlin version
      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN reference TEXT');
      } catch (e) {
        debugPrint('Column reference may already exist: $e');
      }

      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN balance REAL');
      } catch (e) {
        debugPrint('Column balance may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN credit_limit REAL',
        );
      } catch (e) {
        debugPrint('Column credit_limit may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN is_from_card INTEGER DEFAULT 0',
        );
      } catch (e) {
        debugPrint('Column is_from_card may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN currency TEXT DEFAULT \'INR\'',
        );
      } catch (e) {
        debugPrint('Column currency may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN from_account TEXT',
        );
      } catch (e) {
        debugPrint('Column from_account may already exist: $e');
      }

      try {
        await db.execute('ALTER TABLE transactions ADD COLUMN to_account TEXT');
      } catch (e) {
        debugPrint('Column to_account may already exist: $e');
      }

      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN transaction_hash TEXT',
        );
      } catch (e) {
        debugPrint('Column transaction_hash may already exist: $e');
      }
    }

    if (oldVersion < 11) {
      // Add missing indexes from version 10
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_month ON budgets(month)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_budgets_category ON budgets(category)',
      );
    }

    if (oldVersion < 12) {
      // Add IPO Mandates table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS ipo_mandates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        company_name TEXT NOT NULL,
        amount REAL NOT NULL,
        status TEXT NOT NULL,
        applied_date TEXT NOT NULL,
        revoked_date TEXT,
        account_number TEXT,
        upi_id TEXT,
        bank_name TEXT NOT NULL,
        sms_body TEXT UNIQUE,
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');

      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_ipo_status ON ipo_mandates(status)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_ipo_date ON ipo_mandates(applied_date)',
      );
    }

    if (oldVersion < 13) {
      // Clean bad IPO data from overly broad parser
      // Delete Amazon Pay, applno entries, and other subscriptions wrongly marked as IPOs
      await db.delete(
        'ipo_mandates',
        where: '''
          company_name LIKE ? 
          OR company_name LIKE ? 
          OR company_name LIKE ?
          OR company_name LIKE ?
          OR company_name LIKE ?
        ''',
        whereArgs: [
          '%Amazon Pay%',
          'applno%',
          'aplno%',
          '%subscription%',
          'application for%',
        ],
      );

      debugPrint('🧹 Cleaned up bad IPO mandate data from database');
    }

    if (oldVersion < 14) {
      // Add new feature tables
      debugPrint(
        'Adding new feature tables (bills, EMIs, tags, splits, goals, net worth)...',
      );

      // Bill Reminders
      await db.execute('''
      CREATE TABLE IF NOT EXISTS bill_reminders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_name TEXT NOT NULL,
        category TEXT NOT NULL,
        amount REAL NOT NULL,
        frequency TEXT NOT NULL,
        day_of_month INTEGER NOT NULL,
        next_due_date TEXT,
        last_paid_date TEXT,
        status TEXT NOT NULL,
        notes TEXT,
        is_active INTEGER DEFAULT 1,
        auto_detected INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_bill_status ON bill_reminders(status)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_bill_due ON bill_reminders(next_due_date)',
      );

      // EMIs
      await db.execute('''
      CREATE TABLE IF NOT EXISTS emis (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        lender_name TEXT NOT NULL,
        type TEXT NOT NULL,
        principal_amount REAL NOT NULL,
        emi_amount REAL NOT NULL,
        interest_rate REAL NOT NULL,
        tenure_months INTEGER NOT NULL,
        paid_months INTEGER DEFAULT 0,
        start_date TEXT NOT NULL,
        end_date TEXT,
        account_number TEXT,
        current_outstanding REAL,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_emi_active ON emis(is_active)',
      );

      // Expense Tags
      await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL UNIQUE,
        color TEXT NOT NULL,
        icon TEXT,
        is_tax_deductible INTEGER DEFAULT 0,
        is_business_expense INTEGER DEFAULT 0,
        created_at TEXT NOT NULL
      )
      ''');

      // Transaction Tags
      await db.execute('''
      CREATE TABLE IF NOT EXISTS transaction_tags (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        transaction_id INTEGER NOT NULL,
        tag_id INTEGER NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE,
        FOREIGN KEY (tag_id) REFERENCES expense_tags(id) ON DELETE CASCADE,
        UNIQUE(transaction_id, tag_id)
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_transaction_tags ON transaction_tags(transaction_id)',
      );

      // Add receipt_path to transactions
      try {
        await db.execute(
          'ALTER TABLE transactions ADD COLUMN receipt_path TEXT',
        );
      } catch (e) {
        debugPrint('receipt_path column may already exist: $e');
      }

      // Split Bills
      await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bills (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_name TEXT NOT NULL,
        total_amount REAL NOT NULL,
        transaction_id INTEGER NOT NULL,
        bill_date TEXT NOT NULL,
        notes TEXT,
        is_paid_by_me INTEGER DEFAULT 1,
        status TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
      )
      ''');

      await db.execute('''
      CREATE TABLE IF NOT EXISTS split_persons (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        split_bill_id INTEGER NOT NULL,
        person_name TEXT NOT NULL,
        share_amount REAL NOT NULL,
        is_paid INTEGER DEFAULT 0,
        paid_date TEXT,
        payment_method TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (split_bill_id) REFERENCES split_bills(id) ON DELETE CASCADE
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_split_status ON split_bills(status)',
      );

      // Savings Goals
      await db.execute('''
      CREATE TABLE IF NOT EXISTS savings_goals (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        goal_name TEXT NOT NULL,
        target_amount REAL NOT NULL,
        current_amount REAL DEFAULT 0,
        monthly_contribution REAL DEFAULT 0,
        target_date TEXT NOT NULL,
        start_date TEXT NOT NULL,
        description TEXT,
        icon TEXT,
        color TEXT DEFAULT 'FF4CAF50',
        status TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_goal_status ON savings_goals(status)',
      );

      // Assets
      await db.execute('''
      CREATE TABLE IF NOT EXISTS assets (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        current_value REAL NOT NULL,
        valuation_date TEXT NOT NULL,
        notes TEXT,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');

      // Liabilities
      await db.execute('''
      CREATE TABLE IF NOT EXISTS liabilities (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL,
        current_balance REAL NOT NULL,
        balance_date TEXT NOT NULL,
        notes TEXT,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');

      // Net Worth Snapshots
      await db.execute('''
      CREATE TABLE IF NOT EXISTS net_worth_snapshots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        snapshot_date TEXT NOT NULL UNIQUE,
        total_assets REAL NOT NULL,
        total_liabilities REAL NOT NULL,
        net_worth REAL NOT NULL,
        created_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_networth_date ON net_worth_snapshots(snapshot_date)',
      );

      // Add default tags
      final now = DateTime.now().toIso8601String();
      await db.insert('expense_tags', {
        'name': 'Tax Deductible',
        'color': 'FF4CAF50',
        'icon': 'clipboard',
        'is_tax_deductible': 1,
        'is_business_expense': 0,
        'created_at': now,
      });
      await db.insert('expense_tags', {
        'name': 'Business',
        'color': 'FF2196F3',
        'icon': '💼',
        'is_tax_deductible': 0,
        'is_business_expense': 1,
        'created_at': now,
      });
      await db.insert('expense_tags', {
        'name': 'Personal',
        'color': 'FFFF9800',
        'icon': '👤',
        'is_tax_deductible': 0,
        'is_business_expense': 0,
        'created_at': now,
      });

      debugPrint('New feature tables added successfully');
    }

    if (oldVersion < 15) {
      // Nuclear fix: drop and recreate unrecognized_sms with correct schema
      // This is safe because unrecognized SMS data is non-critical and regenerated on next scan
      debugPrint('🔧 Recreating unrecognized_sms with correct schema...');
      try {
        await db.execute('DROP TABLE IF EXISTS unrecognized_sms');
        await db.execute('''
        CREATE TABLE unrecognized_sms (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sender TEXT NOT NULL,
          body TEXT NOT NULL,
          reason TEXT,
          received_at TEXT NOT NULL DEFAULT '',
          is_processed INTEGER DEFAULT 0,
          created_at TEXT NOT NULL DEFAULT ''
        )
        ''');
        debugPrint('unrecognized_sms table recreated successfully');
      } catch (e) {
        debugPrint('unrecognized_sms recreation error: $e');
      }
    }

    // Version 16: Add Credit Cards, Income, and Receipts tables
    if (oldVersion < 16) {
      debugPrint('🔧 Adding Credit Cards, Income, and Receipts tables...');

      // Credit Cards table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS credit_cards (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        card_name TEXT NOT NULL,
        bank_name TEXT NOT NULL,
        last_4_digits TEXT NOT NULL,
        card_type TEXT NOT NULL,
        credit_limit REAL NOT NULL,
        current_balance REAL DEFAULT 0,
        statement_date TEXT,
        due_date TEXT,
        minimum_due REAL,
        reward_points REAL,
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_card_active ON credit_cards(is_active)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_card_due ON credit_cards(due_date)',
      );

      // Income table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS income (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        source TEXT NOT NULL,
        category TEXT NOT NULL,
        date TEXT NOT NULL,
        description TEXT,
        sms_body TEXT,
        bank_name TEXT,
        account_number TEXT,
        reference TEXT,
        is_recurring INTEGER DEFAULT 0,
        recurring_frequency TEXT,
        next_expected_date TEXT,
        currency TEXT DEFAULT 'INR',
        is_deleted INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_income_date ON income(date)',
      );
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_income_category ON income(category)',
      );

      // Receipts table
      await db.execute('''
      CREATE TABLE IF NOT EXISTS receipts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        image_path TEXT NOT NULL,
        amount REAL,
        merchant_name TEXT,
        receipt_date TEXT,
        extracted_text TEXT,
        category TEXT,
        linked_transaction_id INTEGER,
        is_processed INTEGER DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (linked_transaction_id) REFERENCES transactions(id) ON DELETE SET NULL
      )
      ''');
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_receipt_processed ON receipts(is_processed)',
      );

      debugPrint(
        'Credit Cards, Income, and Receipts tables added successfully',
      );
    }

    // Version 17: Fix unrecognized_sms schema (missing reason/received_at/is_processed columns)
    if (oldVersion < 17) {
      debugPrint('🔧 v17: Fixing unrecognized_sms schema...');
      try {
        await db.execute('DROP TABLE IF EXISTS unrecognized_sms');
        await db.execute('''
        CREATE TABLE unrecognized_sms (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sender TEXT NOT NULL,
          body TEXT NOT NULL,
          reason TEXT,
          received_at TEXT NOT NULL DEFAULT '',
          is_processed INTEGER DEFAULT 0,
          created_at TEXT NOT NULL DEFAULT ''
        )
        ''');
        debugPrint('unrecognized_sms schema fixed');
      } catch (e) {
        debugPrint('v17 migration error: $e');
      }
    }

    // v18: Add performance indexes on transactions
    if (oldVersion < 18) {
      debugPrint('🔧 v18: Adding transaction indexes...');
      try {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_txn_date ON transactions(date)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_txn_type ON transactions(type)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_txn_deleted ON transactions(is_deleted)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_txn_category ON transactions(category)',
        );
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_txn_hash ON transactions(transaction_hash)',
        );
        debugPrint('Transaction indexes added');
      } catch (e) {
        debugPrint('v18 migration error: $e');
      }
    }

    if (oldVersion < 19) {
      await migrateUnrecognizedSmsV19(db);
    }
    if (oldVersion < 20) {
      await migrateCategoriesV20(db);
    }
    if (oldVersion < 21) {
      await migratePromotionalTransactionsV21(db);
    }
    if (oldVersion < 22) {
      await migrateSplitBillsV22(db);
    }
    if (oldVersion < 23) {
      await migrateRulesV23(db);
    }
    if (oldVersion < 24) {
      await migrateParityV24(db);
    }
  }

  static Future<void> _createParityV24Tables(DatabaseExecutor db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_transfer_pair ON transactions(transfer_pair_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_txn_group ON transactions(group_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sms_templates (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        sender_pattern TEXT NOT NULL,
        regex_pattern TEXT NOT NULL,
        merchant_group INTEGER NOT NULL DEFAULT 0,
        amount_group INTEGER NOT NULL DEFAULT 1,
        account_group INTEGER NOT NULL DEFAULT 0,
        transaction_type TEXT NOT NULL DEFAULT 'expense',
        category TEXT NOT NULL DEFAULT 'Uncategorized',
        is_active INTEGER DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sms_templates_active ON sms_templates(is_active)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS loans (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        person_name TEXT NOT NULL,
        direction TEXT NOT NULL,
        principal_amount REAL NOT NULL,
        currency TEXT DEFAULT 'INR',
        due_date TEXT,
        notes TEXT,
        status TEXT DEFAULT 'active',
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS loan_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        loan_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        paid_date TEXT NOT NULL,
        notes TEXT,
        transaction_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (loan_id) REFERENCES loans(id) ON DELETE CASCADE,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE SET NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_loan_payments_loan ON loan_payments(loan_id)',
    );

    await db.execute('''
      CREATE TABLE IF NOT EXISTS transaction_groups (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        start_date TEXT NOT NULL,
        end_date TEXT NOT NULL,
        auto_attach INTEGER DEFAULT 0,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS challenges (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        kind TEXT NOT NULL,
        category_name TEXT,
        start_date TEXT NOT NULL,
        length_days INTEGER NOT NULL,
        target_days INTEGER NOT NULL,
        status TEXT DEFAULT 'active',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS card_statement_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bank_name TEXT NOT NULL,
        last4 TEXT NOT NULL,
        statement_date TEXT NOT NULL,
        statement_amount REAL NOT NULL,
        paid_amount REAL DEFAULT 0,
        due_date TEXT,
        created_at TEXT NOT NULL
      )
    ''');
  }

  /// v24: add smart ledger / parity columns on `transactions` & `budgets` and
  /// create tables for taught SMS templates, loans, trips, challenges, and
  /// card statement reconciliation.
  static Future<void> migrateParityV24(DatabaseExecutor db) async {
    Future<void> addColumnIfMissing(
      String table,
      String column,
      String definition,
    ) async {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      final names = rows
          .map((r) => (r['name'] ?? '').toString().toLowerCase())
          .toSet();
      if (!names.contains(column.toLowerCase())) {
        await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
      }
    }

    await addColumnIfMissing('transactions', 'receipt_path', 'TEXT');
    await addColumnIfMissing('transactions', 'transfer_pair_id', 'INTEGER');
    await addColumnIfMissing('transactions', 'transfer_from_bank', 'TEXT');
    await addColumnIfMissing('transactions', 'transfer_to_bank', 'TEXT');
    await addColumnIfMissing('transactions', 'reimbursement_status', 'TEXT');
    await addColumnIfMissing('transactions', 'group_id', 'INTEGER');
    await addColumnIfMissing(
      'transactions',
      'excluded_from_analytics',
      'INTEGER DEFAULT 0',
    );

    await addColumnIfMissing(
      'budgets',
      'cycle_type',
      "TEXT DEFAULT 'monthly'",
    );
    await addColumnIfMissing('budgets', 'repeat_anchor', 'INTEGER DEFAULT 1');
    await addColumnIfMissing(
      'budgets',
      'rollover_enabled',
      'INTEGER DEFAULT 0',
    );
    await addColumnIfMissing('budgets', 'rollover_since', 'TEXT');

    await _createParityV24Tables(db);
  }

  /// v23: extend `rules` with description + template flag, add `rule_applications`
  /// audit log table and ensure default expense tags exist.
  static Future<void> migrateRulesV23(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(rules)');
    final colNames = columns
        .map((r) => (r['name'] ?? '').toString().toLowerCase())
        .toSet();
    if (!colNames.contains('description')) {
      await db.execute('ALTER TABLE rules ADD COLUMN description TEXT');
    }
    if (!colNames.contains('is_system_template')) {
      await db.execute(
        'ALTER TABLE rules ADD COLUMN is_system_template INTEGER DEFAULT 0',
      );
    }

    await db.execute('''
      CREATE TABLE IF NOT EXISTS rule_applications (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        rule_id INTEGER NOT NULL,
        rule_name TEXT NOT NULL,
        transaction_id INTEGER NOT NULL,
        fields_modified TEXT NOT NULL,
        applied_at TEXT NOT NULL,
        FOREIGN KEY (rule_id) REFERENCES rules(id) ON DELETE CASCADE,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_rule_app_rule_id ON rule_applications(rule_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_rule_app_txn_id ON rule_applications(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_rule_app_applied_at ON rule_applications(applied_at)',
    );

    await _seedDefaultTagsIfEmpty(db);
  }

  static Future<void> _seedDefaultTagsIfEmpty(DatabaseExecutor db) async {
    final existing = await db.query('expense_tags', columns: ['id'], limit: 1);
    if (existing.isNotEmpty) return;
    final now = DateTime.now().toIso8601String();
    await db.insert('expense_tags', {
      'name': 'Tax Deductible',
      'color': 'FF14532D',
      'icon': 'clipboard',
      'is_tax_deductible': 1,
      'is_business_expense': 0,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert('expense_tags', {
      'name': 'Business',
      'color': 'FF2196F3',
      'icon': 'briefcase',
      'is_tax_deductible': 0,
      'is_business_expense': 1,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert('expense_tags', {
      'name': 'Personal',
      'color': 'FFD97706',
      'icon': 'person',
      'is_tax_deductible': 0,
      'is_business_expense': 0,
      'created_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  /// v22: allow standalone split/udhaar bills without a backing bank
  /// transaction (`transaction_id` nullable), normalize legacy `'fullPaid'`
  /// status to `'settled'`, and add lookup indexes.
  static Future<void> migrateSplitBillsV22(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS split_bills_v22 (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        bill_name TEXT NOT NULL,
        total_amount REAL NOT NULL,
        transaction_id INTEGER,
        bill_date TEXT NOT NULL,
        notes TEXT,
        is_paid_by_me INTEGER DEFAULT 1,
        status TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (transaction_id) REFERENCES transactions(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      INSERT INTO split_bills_v22 (
        id, bill_name, total_amount, transaction_id, bill_date, notes,
        is_paid_by_me, status, created_at, updated_at
      )
      SELECT
        id, bill_name, total_amount, transaction_id, bill_date, notes,
        is_paid_by_me,
        CASE WHEN status = 'fullPaid' THEN 'settled' ELSE status END,
        created_at, updated_at
      FROM split_bills
    ''');
    await db.execute('DROP TABLE split_bills');
    await db.execute('ALTER TABLE split_bills_v22 RENAME TO split_bills');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_status ON split_bills(status)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_txn ON split_bills(transaction_id)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_split_person_bill ON split_persons(split_bill_id)',
    );
  }

  /// v21: adverts that mention amounts ("get Rs.100 CashBack") were saved as
  /// expenses. Soft-delete them so totals are truthful; rows stay recoverable.
  /// Returns how many were removed.
  static Future<int> migratePromotionalTransactionsV21(
    DatabaseExecutor db,
  ) async {
    final rows = await db.query(
      'transactions',
      columns: ['id', 'sms_body'],
      where: 'is_deleted = 0 AND sms_body IS NOT NULL',
    );
    final ids = [
      for (final r in rows)
        if (PromoDetector.isPromotional(r['sms_body'] as String)) r['id'] as int,
    ];
    for (var i = 0; i < ids.length; i += 500) {
      final chunk = ids.sublist(i, (i + 500).clamp(0, ids.length));
      await db.update(
        'transactions',
        {'is_deleted': 1},
        where: 'id IN (${List.filled(chunk.length, '?').join(',')})',
        whereArgs: chunk,
      );
    }
    return ids.length;
  }

  /// v20: one category vocabulary. Rename legacy/parser-specific names,
  /// categorise placeholder rows from well-known merchants (others stay
  /// Uncategorized), and merge budgets that now share a category.
  static Future<void> migrateCategoriesV20(DatabaseExecutor db) async {
    final distinct = await db.rawQuery(
      'SELECT DISTINCT category FROM transactions',
    );
    for (final row in distinct) {
      final raw = row['category'] as String? ?? '';
      final canonical = Categories.normalize(raw);
      if (canonical != raw) {
        await db.update(
          'transactions',
          {'category': canonical},
          where: 'category = ?',
          whereArgs: [raw],
        );
      }
    }

    final merchants = await db.rawQuery(
      "SELECT DISTINCT merchant_name FROM transactions "
      "WHERE category = ? AND type != 'income'",
      [Categories.uncategorized],
    );
    for (final row in merchants) {
      final merchant = row['merchant_name'] as String? ?? '';
      final category = Categories.fromMerchant(merchant);
      if (category == null) continue;
      await db.update(
        'transactions',
        {'category': category},
        where: "merchant_name = ? AND category = ? AND type != 'income'",
        whereArgs: [merchant, Categories.uncategorized],
      );
    }

    final budgets = await db.query('budgets', orderBy: 'id ASC');
    final kept = <String, Map<String, Object?>>{};
    for (final b in budgets) {
      final canonical = Categories.normalize(b['category'] as String? ?? '');
      final key = '$canonical|${b['month']}';
      final existing = kept[key];
      if (existing == null) {
        kept[key] = {...b, 'category': canonical};
        if (canonical != b['category']) {
          await db.update(
            'budgets',
            {'category': canonical},
            where: 'id = ?',
            whereArgs: [b['id']],
          );
        }
      } else {
        final total =
            ((existing['amount'] as num?) ?? 0) + ((b['amount'] as num?) ?? 0);
        existing['amount'] = total;
        await db.update(
          'budgets',
          {'amount': total},
          where: 'id = ?',
          whereArgs: [existing['id']],
        );
        await db.delete('budgets', where: 'id = ?', whereArgs: [b['id']]);
      }
    }
  }

  /// v19: the inbox scan used to re-insert every unrecognised SMS on each
  /// sync (no unique key) and stored OTPs and personal messages. Remove
  /// duplicates and anything the retention policy rejects, cap the size, and
  /// add the unique key so it cannot recur.
  static Future<void> migrateUnrecognizedSmsV19(DatabaseExecutor db) async {
    await db.execute('''
      DELETE FROM unrecognized_sms WHERE id NOT IN (
        SELECT MIN(id) FROM unrecognized_sms GROUP BY sender, body, received_at
      )
    ''');

    final rows = await db.query(
      'unrecognized_sms',
      columns: ['id', 'sender', 'body'],
    );
    final reject = [
      for (final r in rows)
        if (!UnrecognizedSmsPolicy.shouldKeep(
          sender: r['sender'] as String?,
          body: r['body'] as String?,
        ))
          r['id'] as int,
    ];
    for (var i = 0; i < reject.length; i += 500) {
      final chunk = reject.sublist(i, (i + 500).clamp(0, reject.length));
      await db.delete(
        'unrecognized_sms',
        where: 'id IN (${List.filled(chunk.length, '?').join(',')})',
        whereArgs: chunk,
      );
    }

    await pruneUnrecognizedSms(db);
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_unrec_unique ON unrecognized_sms(sender, body, received_at)',
    );
  }

  /// Keep only the newest [UnrecognizedSmsPolicy.maxRows] rows.
  static Future<void> pruneUnrecognizedSms(DatabaseExecutor db) async {
    await db.execute(
      '''
      DELETE FROM unrecognized_sms WHERE id NOT IN (
        SELECT id FROM unrecognized_sms ORDER BY received_at DESC LIMIT ?
      )
    ''',
      [UnrecognizedSmsPolicy.maxRows],
    );
  }

  /// Auto-creates or updates bank account based on parsed transaction SMS data
  Future<void> upsertAccountFromTransaction(Transaction transaction) async {
    if (transaction.accountNumber == null || transaction.accountNumber!.isEmpty) {
      return;
    }

    final db = await instance.database;
    final accountNum = transaction.accountNumber!;
    final bankName = transaction.bankName ?? 'Unknown Bank';

    // Check if account exists
    final accounts = await db.query(
      'accounts',
      where: 'account_number = ?',
      whereArgs: [accountNum],
    );

    if (accounts.isEmpty) {
      // Auto-create account with null balance so user can enter initial balance later
      await db.insert('accounts', {
        'bank_name': bankName,
        'account_number': accountNum,
        'account_type': transaction.isFromCard ? 'Credit Card' : 'Savings',
        'current_balance': transaction.balance,
        'is_active': 1,
      });
    } else {
      // Account exists, update balance if needed
      final accountMap = accounts.first;
      double? dbBalance = accountMap['current_balance'] as double?;
      double? newBalance;

      // If the SMS explicitly contains the balance exactly, sync it
      if (transaction.balance != null) {
        newBalance = transaction.balance;
      } else if (dbBalance != null) {
        // Dynamically adjust balance if it was already initialized
        if (transaction.type.name == 'expense' ||
            transaction.type.name == 'credit') {
          newBalance = dbBalance - transaction.amount;
        } else if (transaction.type.name == 'income') {
          newBalance = dbBalance + transaction.amount;
        }
      }

      if (newBalance != null && newBalance != dbBalance) {
        await db.update(
          'accounts',
          {'current_balance': newBalance},
          where: 'id = ?',
          whereArgs: [accountMap['id']],
        );
      }
    }
  }

  Future<int> create(Transaction transaction) async {
    await upsertAccountFromTransaction(transaction);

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
    await db.delete(
      'rule_applications',
      where: 'transaction_id = ?',
      whereArgs: [id],
    );
    await db.delete(
      'transaction_tags',
      where: 'transaction_id = ?',
      whereArgs: [id],
    );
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
    debugPrint(
      'Database query returned ${results.length} active subscriptions',
    );
    for (var sub in results) {
      debugPrint(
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
    await db.delete('rule_applications', where: 'rule_id = ?', whereArgs: [id]);
    return await db.delete('rules', where: 'id = ?', whereArgs: [id]);
  }

  /// Records rule applications and caps audit history to the newest 1000 rows.
  Future<void> insertRuleApplications(
    List<Map<String, dynamic>> records, {
    DatabaseExecutor? executor,
  }) async {
    if (records.isEmpty) return;
    final db = executor ?? await instance.database;
    for (final rec in records) {
      final ruleId = (rec['rule_id'] as num?)?.toInt() ?? 0;
      final txnId = (rec['transaction_id'] as num?)?.toInt() ?? 0;
      if (ruleId <= 0 || txnId <= 0) continue;
      await db.insert('rule_applications', rec);
    }
    await db.execute('''
      DELETE FROM rule_applications WHERE id NOT IN (
        SELECT id FROM rule_applications ORDER BY applied_at DESC, id DESC LIMIT 1000
      )
    ''');
  }

  Future<Map<int, int>> getRuleApplicationCounts({
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await instance.database;
    final rows = await db.rawQuery(
      'SELECT rule_id, COUNT(*) AS cnt FROM rule_applications GROUP BY rule_id',
    );
    return {
      for (final row in rows)
        (row['rule_id'] as num).toInt(): (row['cnt'] as num).toInt(),
    };
  }

  Future<List<Map<String, dynamic>>> getRuleApplications({
    int? ruleId,
    int limit = 100,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await instance.database;
    return await db.query(
      'rule_applications',
      where: ruleId != null ? 'rule_id = ?' : null,
      whereArgs: ruleId != null ? [ruleId] : null,
      orderBy: 'applied_at DESC, id DESC',
      limit: limit,
    );
  }

  Future<void> clearRuleApplications({
    int? ruleId,
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await instance.database;
    if (ruleId != null) {
      await db.delete(
        'rule_applications',
        where: 'rule_id = ?',
        whereArgs: [ruleId],
      );
    } else {
      await db.delete('rule_applications');
    }
  }

  /// Ensures each tag in [add] exists in `expense_tags` and attaches/detaches them
  /// atomically. Returns true if any link on [transactionId] changed.
  Future<bool> ensureAndApplyTagChanges(
    int transactionId, {
    List<String> add = const [],
    List<String> remove = const [],
    DatabaseExecutor? executor,
  }) async {
    if (transactionId <= 0 || (add.isEmpty && remove.isEmpty)) return false;
    final db = executor ?? await instance.database;
    var changed = false;

    for (final rawName in add) {
      final name = rawName.trim();
      if (name.isEmpty) continue;
      final rows = await db.query(
        'expense_tags',
        columns: ['id'],
        where: 'LOWER(TRIM(name)) = ?',
        whereArgs: [name.toLowerCase()],
        limit: 1,
      );
      int tagId;
      if (rows.isNotEmpty) {
        tagId = (rows.first['id'] as num).toInt();
      } else {
        tagId = await db.insert('expense_tags', {
          'name': name,
          'color': 'FF14532D',
          'icon': 'label',
          'is_tax_deductible':
              name.toLowerCase().contains('tax') || name.toLowerCase().contains('gst')
                  ? 1
                  : 0,
          'is_business_expense':
              name.toLowerCase().contains('business') ? 1 : 0,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
      final existingLink = await db.query(
        'transaction_tags',
        columns: ['id'],
        where: 'transaction_id = ? AND tag_id = ?',
        whereArgs: [transactionId, tagId],
        limit: 1,
      );
      if (existingLink.isEmpty) {
        await db.insert('transaction_tags', {
          'transaction_id': transactionId,
          'tag_id': tagId,
          'created_at': DateTime.now().toIso8601String(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        changed = true;
      }
    }

    for (final rawName in remove) {
      final name = rawName.trim();
      if (name.isEmpty) continue;
      final rows = await db.query(
        'expense_tags',
        columns: ['id'],
        where: 'LOWER(TRIM(name)) = ?',
        whereArgs: [name.toLowerCase()],
        limit: 1,
      );
      if (rows.isEmpty) continue;
      final tagId = (rows.first['id'] as num).toInt();
      final deleted = await db.delete(
        'transaction_tags',
        where: 'transaction_id = ? AND tag_id = ?',
        whereArgs: [transactionId, tagId],
      );
      if (deleted > 0) changed = true;
    }

    return changed;
  }

  /// Batch-fetches attached tag names per transaction ID in one SQL query.
  Future<Map<int, List<String>>> getTagNamesForTransactions(
    List<int> transactionIds, {
    DatabaseExecutor? executor,
  }) async {
    if (transactionIds.isEmpty) return const {};
    final db = executor ?? await instance.database;
    final placeholders = List.filled(transactionIds.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT tt.transaction_id, et.name
      FROM transaction_tags tt
      INNER JOIN expense_tags et ON et.id = tt.tag_id
      WHERE tt.transaction_id IN ($placeholders)
      ORDER BY et.name ASC
    ''', transactionIds);
    final result = <int, List<String>>{};
    for (final row in rows) {
      final txId = (row['transaction_id'] as num).toInt();
      final name = (row['name'] ?? '').toString();
      result.putIfAbsent(txId, () => []).add(name);
    }
    return result;
  }

  Future<int?> getMaxLiveTransactionId({DatabaseExecutor? executor}) async {
    final db = executor ?? await instance.database;
    final rows = await db.rawQuery(
      'SELECT MAX(id) AS max_id FROM transactions WHERE is_deleted = 0',
    );
    return (rows.first['max_id'] as num?)?.toInt();
  }

  Future<int> countLiveTransactions({DatabaseExecutor? executor}) async {
    final db = executor ?? await instance.database;
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM transactions WHERE is_deleted = 0',
    );
    return (rows.first['cnt'] as num?)?.toInt() ?? 0;
  }

  Future<List<Transaction>> getTransactionsPageAfter(
    int afterId,
    int upToId,
    int limit, {
    DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await instance.database;
    final rows = await db.query(
      'transactions',
      where: 'id > ? AND id <= ? AND is_deleted = 0',
      whereArgs: [afterId, upToId],
      orderBy: 'id ASC',
      limit: limit,
    );
    return rows.map(Transaction.fromMap).toList();
  }

  Future<Set<int>> getSplitLinkedTransactionIds(
    List<int> transactionIds, {
    DatabaseExecutor? executor,
  }) async {
    if (transactionIds.isEmpty) return const {};
    final db = executor ?? await instance.database;
    final placeholders = List.filled(transactionIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT DISTINCT transaction_id FROM split_bills '
      'WHERE transaction_id IS NOT NULL AND transaction_id IN ($placeholders)',
      transactionIds,
    );
    return {
      for (final r in rows)
        if (r['transaction_id'] != null) (r['transaction_id'] as num).toInt(),
    };
  }

  // ==================== Bill Reminders ====================
  Future<int> insertBillReminder(Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.insert('bill_reminders', bill);
  }

  Future<List<Map<String, dynamic>>> getAllBillReminders() async {
    final db = await instance.database;
    return await db.query(
      'bill_reminders',
      where: 'is_active = 1',
      orderBy: 'next_due_date ASC',
    );
  }

  Future<List<Map<String, dynamic>>> getUpcomingBills(int days) async {
    final db = await instance.database;
    final futureDate = DateTime.now()
        .add(Duration(days: days))
        .toIso8601String();
    return await db.query(
      'bill_reminders',
      where: 'is_active = 1 AND status = ? AND next_due_date <= ?',
      whereArgs: ['pending', futureDate],
      orderBy: 'next_due_date ASC',
    );
  }

  Future<int> updateBillReminder(int id, Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.update(
      'bill_reminders',
      bill,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteBillReminder(int id) async {
    final db = await instance.database;
    return await db.delete('bill_reminders', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== EMIs ====================
  Future<int> insertEmi(Map<String, dynamic> emi) async {
    final db = await instance.database;
    return await db.insert('emis', emi);
  }

  Future<List<Map<String, dynamic>>> getAllEmis() async {
    final db = await instance.database;
    return await db.query(
      'emis',
      where: 'is_active = 1',
      orderBy: 'start_date DESC',
    );
  }

  Future<int> updateEmi(int id, Map<String, dynamic> emi) async {
    final db = await instance.database;
    return await db.update('emis', emi, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteEmi(int id) async {
    final db = await instance.database;
    return await db.delete('emis', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== Expense Tags ====================
  Future<int> insertExpenseTag(Map<String, dynamic> tag) async {
    final db = await instance.database;
    return await db.insert('expense_tags', tag);
  }

  Future<List<Map<String, dynamic>>> getAllExpenseTags() async {
    final db = await instance.database;
    return await db.query('expense_tags', orderBy: 'name ASC');
  }

  Future<int> addTagToTransaction(int transactionId, int tagId) async {
    final db = await instance.database;
    return await db.insert('transaction_tags', {
      'transaction_id': transactionId,
      'tag_id': tagId,
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<int> removeTagFromTransaction(int transactionId, int tagId) async {
    final db = await instance.database;
    return await db.delete(
      'transaction_tags',
      where: 'transaction_id = ? AND tag_id = ?',
      whereArgs: [transactionId, tagId],
    );
  }

  Future<List<Map<String, dynamic>>> getTransactionTags(
    int transactionId,
  ) async {
    final db = await instance.database;
    return await db.rawQuery(
      '''
      SELECT et.* FROM expense_tags et
      INNER JOIN transaction_tags tt ON et.id = tt.tag_id
      WHERE tt.transaction_id = ?
    ''',
      [transactionId],
    );
  }

  Future<Map<String, double>> getTaggedExpensesSummary() async {
    final db = await instance.database;
    final results = await db.rawQuery('''
      SELECT et.name, SUM(t.amount) as total
      FROM transactions t
      INNER JOIN transaction_tags tt ON t.id = tt.transaction_id
      INNER JOIN expense_tags et ON tt.tag_id = et.id
      WHERE t.type = 'expense' AND t.is_deleted = 0
      GROUP BY et.id, et.name
    ''');

    return Map.fromEntries(
      results.map(
        (row) =>
            MapEntry(row['name'] as String, (row['total'] as num).toDouble()),
      ),
    );
  }

  // ==================== Split Bills ====================
  Future<int> insertSplitBill(Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.insert('split_bills', bill);
  }

  Future<int> insertSplitPerson(Map<String, dynamic> person) async {
    final db = await instance.database;
    return await db.insert('split_persons', person);
  }

  static const String _activeSplitBillFilter =
      '(sb.transaction_id IS NULL OR EXISTS (SELECT 1 FROM transactions t WHERE t.id = sb.transaction_id AND t.is_deleted = 0))';

  Future<List<Map<String, dynamic>>> getAllSplitBills() async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT sb.*
      FROM split_bills sb
      WHERE $_activeSplitBillFilter
      ORDER BY sb.bill_date DESC
    ''');
  }

  Future<List<Map<String, dynamic>>> getSplitPersons(int splitBillId) async {
    final db = await instance.database;
    return await db.query(
      'split_persons',
      where: 'split_bill_id = ?',
      whereArgs: [splitBillId],
    );
  }

  Future<double> getTotalOwedToMe() async {
    final db = await instance.database;
    final result = await db.rawQuery('''
      SELECT SUM(sp.share_amount) as total
      FROM split_persons sp
      INNER JOIN split_bills sb ON sp.split_bill_id = sb.id
      WHERE sb.is_paid_by_me = 1
        AND sp.is_paid = 0
        AND sb.status != 'settled'
        AND $_activeSplitBillFilter
    ''');
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<double> getTotalIOweToOthers() async {
    final db = await instance.database;
    final result = await db.rawQuery('''
      SELECT COALESCE(SUM(
        CASE
          WHEN EXISTS (SELECT 1 FROM split_persons sp WHERE sp.split_bill_id = sb.id)
          THEN COALESCE((
            SELECT SUM(sp.share_amount)
            FROM split_persons sp
            WHERE sp.split_bill_id = sb.id AND sp.is_paid = 0
          ), 0.0)
          ELSE sb.total_amount
        END
      ), 0.0) as total
      FROM split_bills sb
      WHERE sb.is_paid_by_me = 0
        AND sb.status != 'settled'
        AND $_activeSplitBillFilter
    ''');
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<Map<String, dynamic>?> getSplitBillByTransactionId(
    int transactionId,
  ) async {
    final db = await instance.database;
    final rows = await db.rawQuery('''
      SELECT sb.*
      FROM split_bills sb
      WHERE sb.transaction_id = ?
        AND EXISTS (
          SELECT 1 FROM transactions t
          WHERE t.id = sb.transaction_id AND t.is_deleted = 0
        )
      ORDER BY sb.id DESC
      LIMIT 1
    ''', [transactionId]);
    return rows.isNotEmpty ? rows.first : null;
  }

  Future<int> deleteSplitBill(int id) async {
    final db = await instance.database;
    return await db.transaction((txn) async {
      await txn.delete(
        'split_persons',
        where: 'split_bill_id = ?',
        whereArgs: [id],
      );
      return await txn.delete('split_bills', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<int> updateSplitPerson(int id, Map<String, dynamic> person) async {
    final db = await instance.database;
    return await db.update(
      'split_persons',
      person,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateSplitBill(int id, Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.update(
      'split_bills',
      bill,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ==================== Savings Goals ====================
  Future<int> insertSavingsGoal(Map<String, dynamic> goal) async {
    final db = await instance.database;
    return await db.insert('savings_goals', goal);
  }

  Future<List<Map<String, dynamic>>> getAllSavingsGoals() async {
    final db = await instance.database;
    return await db.query(
      'savings_goals',
      where: 'status = ?',
      whereArgs: ['active'],
      orderBy: 'target_date ASC',
    );
  }

  Future<int> updateSavingsGoal(int id, Map<String, dynamic> goal) async {
    final db = await instance.database;
    return await db.update(
      'savings_goals',
      goal,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteSavingsGoal(int id) async {
    final db = await instance.database;
    return await db.delete('savings_goals', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== Recurring Bills ====================
  Future<int> insertRecurringBill(Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.insert('recurring_bills', bill);
  }

  Future<List<Map<String, dynamic>>> getAllRecurringBills() async {
    final db = await instance.database;
    return await db.query('recurring_bills', orderBy: 'day_of_month ASC');
  }

  Future<int> updateRecurringBill(int id, Map<String, dynamic> bill) async {
    final db = await instance.database;
    return await db.update(
      'recurring_bills',
      bill,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteRecurringBill(int id) async {
    final db = await instance.database;
    return await db.delete('recurring_bills', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== Net Worth ====================
  Future<int> insertAsset(Map<String, dynamic> asset) async {
    final db = await instance.database;
    return await db.insert('assets', asset);
  }

  Future<int> insertLiability(Map<String, dynamic> liability) async {
    final db = await instance.database;
    return await db.insert('liabilities', liability);
  }

  Future<List<Map<String, dynamic>>> getAllAssets() async {
    final db = await instance.database;
    return await db.query(
      'assets',
      where: 'is_active = 1',
      orderBy: 'current_value DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getAllLiabilities() async {
    final db = await instance.database;
    return await db.query(
      'liabilities',
      where: 'is_active = 1',
      orderBy: 'current_balance DESC',
    );
  }

  Future<double> getTotalAssets() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT SUM(current_value) as total FROM assets WHERE is_active = 1',
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<double> getTotalLiabilities() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT SUM(current_balance) as total FROM liabilities WHERE is_active = 1',
    );
    return (result.first['total'] as num?)?.toDouble() ?? 0.0;
  }

  Future<int> createNetWorthSnapshot() async {
    final db = await instance.database;
    final assets = await getTotalAssets();
    final liabilities = await getTotalLiabilities();
    final netWorth = assets - liabilities;

    return await db.insert('net_worth_snapshots', {
      'snapshot_date': DateTime.now().toIso8601String().split('T')[0],
      'total_assets': assets,
      'total_liabilities': liabilities,
      'net_worth': netWorth,
      'created_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, dynamic>>> getNetWorthHistory(int months) async {
    final db = await instance.database;
    return await db.query(
      'net_worth_snapshots',
      orderBy: 'snapshot_date DESC',
      limit: months,
    );
  }

  Future<int> updateAsset(int id, Map<String, dynamic> asset) async {
    final db = await instance.database;
    return await db.update('assets', asset, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateLiability(int id, Map<String, dynamic> liability) async {
    final db = await instance.database;
    return await db.update(
      'liabilities',
      liability,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteAsset(int id) async {
    final db = await instance.database;
    return await db.delete('assets', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteLiability(int id) async {
    final db = await instance.database;
    return await db.delete('liabilities', where: 'id = ?', whereArgs: [id]);
  }
}
