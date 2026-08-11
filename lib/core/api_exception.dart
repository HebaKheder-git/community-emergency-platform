/// Thrown by [ApiClient] / repositories whenever a request fails.
///
/// Mirrors Laravel's default error shape:
/// ```json
/// { "message": "The email has already been taken.",
///   "errors": { "email": ["The email has already been taken."] } }
/// ```
/// [fieldErrors] is populated only when the backend returns a 422 with an
/// `errors` map (form validation). Otherwise it's empty and [message] is the
/// only thing you show the user.
///
/// CHANGED — added [errorCode]. The emergency endpoints add a machine
/// readable `error_code` field on top of the usual shape for *business*
/// rule violations (USER_HAS_ACTIVE_EMERGENCY, EMERGENCY_QUOTA_COMPLETED,
/// EMERGENCY_ALREADY_CLOSED, NO_ACTIVE_EMERGENCY,
/// EMERGENCY_RETRY_LIMIT_REACHED). It's null for plain validation errors
/// (422 without `error_code`, e.g. "already responded") and for
/// network/other failures — check it before falling back to [message].
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final Map<String, List<String>> fieldErrors;
  final String? errorCode; // NEW

  const ApiException(
    this.message, {
    this.statusCode,
    this.fieldErrors = const {},
    this.errorCode, // NEW
  });

  /// Convenience getter for the first error of a given field, e.g.
  /// `error.fieldError('email')` inside a TextFormField validator.
  String? fieldError(String field) =>
      fieldErrors[field]?.isNotEmpty == true ? fieldErrors[field]!.first : null;

  @override
  String toString() => message;
}