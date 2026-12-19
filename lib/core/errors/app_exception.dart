import 'package:sqlite3/sqlite3.dart' show SqliteException;

/// Base class for all domain errors shown to the user.
sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;
  @override
  String toString() => '$runtimeType: $message';
}

/// The user can fix the input.
class ValidationException extends AppException {
  const ValidationException(super.message);
}

/// A business invariant blocked the action.
class BusinessRuleException extends AppException {
  const BusinessRuleException(
    this.invariant,
    super.message, {
    this.requiresConfirmation = false,
  });
  final String invariant;

  /// True when the owner may explicitly confirm and retry (overselling with
  /// negative stock enabled, exceeding a credit limit). UI code keys off this
  /// flag instead of matching message text.
  final bool requiresConfirmation;
}

/// Conflict such as a price change or duplicate record.
class ConflictException extends AppException {
  const ConflictException(super.message);
}

/// Unexpected storage or file failure.
class StorageException extends AppException {
  const StorageException(super.message);
}

/// Maps SqliteException failures into typed domain exceptions.
AppException mapSqliteException(Object error) {
  if (error is SqliteException) {
    final message = error.message.toLowerCase();
    final extended = (error.extendedResultCode);
    if (message.contains('unique') || extended == 2067 || extended == 1555) {
      return const ConflictException('This record already exists.');
    }
    if (message.contains('foreign key') || extended == 787) {
      return const ValidationException(
        'Related record is missing or still in use.',
      );
    }
    if (message.contains('check') ||
        message.contains('constraint') ||
        extended == 275) {
      return const ValidationException('The value is not allowed.');
    }
    return StorageException(error.message);
  }
  if (error is AppException) return error;
  return StorageException(error.toString());
}
