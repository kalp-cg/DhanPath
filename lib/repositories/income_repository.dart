import 'package:dartz/dartz.dart';
import '../models/income_model.dart';
import '../services/database_helper.dart';
import '../core/error/failures.dart';

class IncomeRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Get all income records
  Future<Either<Failure, List<Income>>> getAllIncome() async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'income',
        where: 'is_deleted = ?',
        whereArgs: [0],
        orderBy: 'date DESC',
      );

      final incomes = result.map((map) => Income.fromMap(map)).toList();
      return Right(incomes);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch income: $e'));
    }
  }

  /// Get income for a specific month
  Future<Either<Failure, List<Income>>> getIncomeForMonth(
    DateTime month,
  ) async {
    try {
      final db = await _dbHelper.database;
      final startOfMonth = DateTime(month.year, month.month, 1);
      final endOfMonth = DateTime(month.year, month.month + 1, 0, 23, 59, 59);

      final result = await db.query(
        'income',
        where: 'is_deleted = ? AND date BETWEEN ? AND ?',
        whereArgs: [
          0,
          startOfMonth.toIso8601String(),
          endOfMonth.toIso8601String(),
        ],
        orderBy: 'date DESC',
      );

      final incomes = result.map((map) => Income.fromMap(map)).toList();
      return Right(incomes);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch monthly income: $e'));
    }
  }

  /// Get income by category
  Future<Either<Failure, List<Income>>> getIncomeByCategory(
    IncomeCategory category,
  ) async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'income',
        where: 'is_deleted = ? AND category = ?',
        whereArgs: [0, category.name],
        orderBy: 'date DESC',
      );

      final incomes = result.map((map) => Income.fromMap(map)).toList();
      return Right(incomes);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch income by category: $e'));
    }
  }

  /// Add new income
  Future<Either<Failure, int>> addIncome(Income income) async {
    try {
      final db = await _dbHelper.database;
      final id = await db.insert('income', income.toMap());
      return Right(id);
    } catch (e) {
      return Left(DatabaseFailure('Failed to add income: $e'));
    }
  }

  /// Update income
  Future<Either<Failure, void>> updateIncome(Income income) async {
    try {
      final db = await _dbHelper.database;
      await db.update(
        'income',
        income.toMap(),
        where: 'id = ?',
        whereArgs: [income.id],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to update income: $e'));
    }
  }

  /// Delete income (soft delete)
  Future<Either<Failure, void>> deleteIncome(int id) async {
    try {
      final db = await _dbHelper.database;
      await db.update(
        'income',
        {'is_deleted': 1, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to delete income: $e'));
    }
  }

  /// Get total income for a month
  Future<Either<Failure, double>> getTotalIncomeForMonth(DateTime month) async {
    try {
      final result = await getIncomeForMonth(month);

      return result.fold((failure) => Left(failure), (incomes) {
        final total = incomes.fold<double>(
          0,
          (sum, income) => sum + income.amount,
        );
        return Right(total);
      });
    } catch (e) {
      return Left(DatabaseFailure('Failed to calculate total income: $e'));
    }
  }

  /// Get recurring income
  Future<Either<Failure, List<Income>>> getRecurringIncome() async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'income',
        where: 'is_deleted = ? AND is_recurring = ?',
        whereArgs: [0, 1],
        orderBy: 'date DESC',
      );

      final incomes = result.map((map) => Income.fromMap(map)).toList();
      return Right(incomes);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch recurring income: $e'));
    }
  }

  /// Get income statistics by category for a date range
  Future<Either<Failure, Map<IncomeCategory, double>>> getIncomeStatsByCategory(
    DateTime startDate,
    DateTime endDate,
  ) async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'income',
        where: 'is_deleted = ? AND date BETWEEN ? AND ?',
        whereArgs: [0, startDate.toIso8601String(), endDate.toIso8601String()],
      );

      final incomes = result.map((map) => Income.fromMap(map)).toList();
      final stats = <IncomeCategory, double>{};

      for (final income in incomes) {
        stats[income.category] = (stats[income.category] ?? 0) + income.amount;
      }

      return Right(stats);
    } catch (e) {
      return Left(DatabaseFailure('Failed to get income stats: $e'));
    }
  }

  /// Auto-detect salary from SMS (salary credited pattern)
  Future<Either<Failure, Income?>> detectSalaryFromSMS(
    String smsBody,
    double amount,
    DateTime date,
    String? bankName,
    String? accountNumber,
  ) async {
    try {
      // Check if SMS contains salary keywords
      final lowerBody = smsBody.toLowerCase();
      if (lowerBody.contains('salary') ||
          lowerBody.contains('sal cred') ||
          (lowerBody.contains('credited') && amount > 10000)) {
        final income = Income(
          amount: amount,
          source: 'Salary',
          category: IncomeCategory.salary,
          date: date,
          smsBody: smsBody,
          bankName: bankName,
          accountNumber: accountNumber,
          isRecurring: true,
          recurringFrequency: 'monthly',
        );

        final id = await addIncome(income);
        return id.fold((failure) => Left(failure), (incomeId) async {
          final database = await _dbHelper.database;
          final result = await database.query(
            'income',
            where: 'id = ?',
            whereArgs: [incomeId],
            limit: 1,
          );
          return Right(result.isNotEmpty ? Income.fromMap(result.first) : null);
        });
      }

      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to detect salary: $e'));
    }
  }
}
