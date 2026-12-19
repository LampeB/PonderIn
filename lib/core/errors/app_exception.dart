sealed class AppException implements Exception {
  const AppException(this.message);
  final String message;
}

final class NetworkException extends AppException {
  const NetworkException([super.message = 'No internet connection']);
}

enum AuthFailureReason {
  invalidCredentials,
  usernameTaken,
  emailTaken,
  emailNotConfirmed,
  rateLimited,
  unknown,
}

final class AuthException extends AppException {
  const AuthException([super.message = 'Authentication error'])
    : reason = AuthFailureReason.unknown;

  const AuthException.forReason(this.reason) : super('Authentication error');

  final AuthFailureReason reason;
}

final class NotFoundException extends AppException {
  const NotFoundException([super.message = 'Resource not found']);
}

final class PermissionException extends AppException {
  const PermissionException([super.message = 'Permission denied']);
}

final class ValidationException extends AppException {
  const ValidationException([super.message = 'Validation failed']);
}

final class StorageException extends AppException {
  const StorageException([super.message = 'Storage error']);
}

final class QuotaExceededException extends AppException {
  const QuotaExceededException([super.message = 'Free plan limit reached']);
}

final class UnknownException extends AppException {
  const UnknownException([super.message = 'An unexpected error occurred']);
}

/// The same word pair already exists in the list.
final class DuplicateException extends AppException {
  const DuplicateException([super.message = 'Word already in this list']);
}

/// Why a file import was refused; each reason has its own translated message.
enum ImportFailureReason {
  /// Over the size limit.
  tooLarge,

  /// The file picker could not open.
  pickerUnavailable,

  /// Empty, damaged or unreadable file (not valid JSON).
  unreadable,

  /// Valid JSON, but not a PonderIn list export (another app's file).
  notAnExport,

  /// The list could not be saved; nothing was written.
  saveFailed,
}

final class ImportException extends AppException {
  const ImportException(this.reason) : super('Import failed');

  final ImportFailureReason reason;
}
