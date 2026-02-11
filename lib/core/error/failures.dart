/// Base class for all failures in the application
/// Similar to Kotlin's sealed classes for error handling
abstract class Failure {
  final String message;
  final dynamic error;

  const Failure(this.message, [this.error]);

  @override
  String toString() => message;
}

/// Database operation failures
class DatabaseFailure extends Failure {
  const DatabaseFailure(String message, [dynamic error])
    : super(message, error);
}

/// Network operation failures
class NetworkFailure extends Failure {
  const NetworkFailure(String message, [dynamic error]) : super(message, error);
}

/// Validation failures
class ValidationFailure extends Failure {
  const ValidationFailure(String message, [dynamic error])
    : super(message, error);
}

/// SMS parsing failures
class ParsingFailure extends Failure {
  const ParsingFailure(String message, [dynamic error]) : super(message, error);
}

/// Cache failures
class CacheFailure extends Failure {
  const CacheFailure(String message, [dynamic error]) : super(message, error);
}

/// Permission failures
class PermissionFailure extends Failure {
  const PermissionFailure(String message, [dynamic error])
    : super(message, error);
}

/// Unknown/unexpected failures
class UnexpectedFailure extends Failure {
  const UnexpectedFailure(String message, [dynamic error])
    : super(message, error);
}
