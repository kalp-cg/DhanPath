import 'package:dartz/dartz.dart';
import '../models/credit_card_model.dart';
import '../services/database_helper.dart';
import '../core/error/failures.dart';

class CreditCardRepository {
  final DatabaseHelper _dbHelper = DatabaseHelper.instance;

  /// Get all credit cards
  Future<Either<Failure, List<CreditCard>>> getAllCreditCards() async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'credit_cards',
        where: 'is_active = ?',
        whereArgs: [1],
        orderBy: 'created_at DESC',
      );

      final cards = result.map((map) => CreditCard.fromMap(map)).toList();
      return Right(cards);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch credit cards: $e'));
    }
  }

  /// Get credit card by ID
  Future<Either<Failure, CreditCard>> getCreditCardById(int id) async {
    try {
      final db = await _dbHelper.database;
      final result = await db.query(
        'credit_cards',
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );

      if (result.isEmpty) {
        return Left(DatabaseFailure('Credit card not found'));
      }

      return Right(CreditCard.fromMap(result.first));
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch credit card: $e'));
    }
  }

  /// Add a new credit card
  Future<Either<Failure, int>> addCreditCard(CreditCard card) async {
    try {
      final db = await _dbHelper.database;
      final id = await db.insert('credit_cards', card.toMap());
      return Right(id);
    } catch (e) {
      return Left(DatabaseFailure('Failed to add credit card: $e'));
    }
  }

  /// Update credit card
  Future<Either<Failure, void>> updateCreditCard(CreditCard card) async {
    try {
      final db = await _dbHelper.database;
      await db.update(
        'credit_cards',
        card.toMap(),
        where: 'id = ?',
        whereArgs: [card.id],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to update credit card: $e'));
    }
  }

  /// Delete credit card (soft delete)
  Future<Either<Failure, void>> deleteCreditCard(int id) async {
    try {
      final db = await _dbHelper.database;
      await db.update(
        'credit_cards',
        {'is_active': 0, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id = ?',
        whereArgs: [id],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to delete credit card: $e'));
    }
  }

  /// Get cards due soon (within 3 days)
  Future<Either<Failure, List<CreditCard>>> getCardsDueSoon() async {
    try {
      final db = await _dbHelper.database;
      final now = DateTime.now();
      final threeDaysLater = now.add(const Duration(days: 3));

      final result = await db.query(
        'credit_cards',
        where:
            'is_active = ? AND due_date IS NOT NULL AND due_date BETWEEN ? AND ?',
        whereArgs: [1, now.toIso8601String(), threeDaysLater.toIso8601String()],
        orderBy: 'due_date ASC',
      );

      final cards = result.map((map) => CreditCard.fromMap(map)).toList();
      return Right(cards);
    } catch (e) {
      return Left(DatabaseFailure('Failed to fetch cards due soon: $e'));
    }
  }

  /// Update card balance
  Future<Either<Failure, void>> updateCardBalance(
    int cardId,
    double newBalance,
  ) async {
    try {
      final db = await _dbHelper.database;
      await db.update(
        'credit_cards',
        {
          'current_balance': newBalance,
          'updated_at': DateTime.now().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [cardId],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to update card balance: $e'));
    }
  }

  /// Update statement and due dates
  Future<Either<Failure, void>> updateStatementInfo({
    required int cardId,
    DateTime? statementDate,
    DateTime? dueDate,
    double? minimumDue,
  }) async {
    try {
      final db = await _dbHelper.database;
      final updates = <String, dynamic>{
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (statementDate != null) {
        updates['statement_date'] = statementDate.toIso8601String();
      }
      if (dueDate != null) {
        updates['due_date'] = dueDate.toIso8601String();
      }
      if (minimumDue != null) {
        updates['minimum_due'] = minimumDue;
      }

      await db.update(
        'credit_cards',
        updates,
        where: 'id = ?',
        whereArgs: [cardId],
      );
      return const Right(null);
    } catch (e) {
      return Left(DatabaseFailure('Failed to update statement info: $e'));
    }
  }

  /// Get total credit utilization across all cards
  Future<Either<Failure, Map<String, double>>> getCreditUtilization() async {
    try {
      final result = await getAllCreditCards();

      return result.fold((failure) => Left(failure), (cards) {
        double totalLimit = 0;
        double totalBalance = 0;

        for (final card in cards) {
          totalLimit += card.creditLimit;
          totalBalance += card.currentBalance;
        }

        final utilization = totalLimit > 0
            ? (totalBalance / totalLimit * 100)
            : 0.0;

        return Right({
          'total_limit': totalLimit,
          'total_balance': totalBalance,
          'utilization_percentage': utilization.toDouble(),
        });
      });
    } catch (e) {
      return Left(
        DatabaseFailure('Failed to calculate credit utilization: $e'),
      );
    }
  }
}
