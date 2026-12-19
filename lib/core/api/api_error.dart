import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

import '../config/kora_environment.dart';
import 'api_config.dart';
import 'api_constants.dart';

/// Error with a user-facing message that keeps the HTTP status of its cause.
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.cause});
  factory ApiException.from(Object error) => error is ApiException
      ? error
      : ApiException(apiError(error), statusCode: statusOf(error), cause: error);
  final String message;
  final int? statusCode;
  final Object? cause;
  @override
  String toString() => message;
}

int? statusOf(Object error) => switch (error) {
  ApiException(:final statusCode) => statusCode,
  DioException(:final response) => response?.statusCode,
  _ => null,
};

/// True when the request reached the server and it answered that the JWT is
/// missing, expired or invalid. Network failures are never treated as such.
bool isUnauthorized(Object error) => statusOf(error) == 401;

/// The backend reports a plan that already exists as a domain rule violation
/// (422). Older builds answered 409; both mean "reconcile with current".
bool isPlanConflict(Object error) {
  final status = statusOf(error);
  return status == 409 || status == 422;
}

/// Human message for any error, following the backend `ApiErrorResource`
/// contract: `{timestamp, status, error, message, details: [String]}`.
String apiError(Object error) {
  if (error is DioException &&
      error.type == DioExceptionType.receiveTimeout &&
      error.requestOptions.path == ApiConstants.generatePlan) {
    return 'La rutina no llegó en cinco minutos. Tu perfil está guardado; puedes reintentar.';
  }
  if (error is ApiException) return error.message;
  if (error is! DioException) {
    return error.toString().replaceFirst('Exception: ', '');
  }
  final status = error.response?.statusCode;
  if (status == 401) return 'Tu sesión no es válida. Vuelve a iniciar sesión.';
  if (status == 403) return 'No tienes acceso a este recurso.';
  final data = error.response?.data;
  if (data is Map) {
    final message = data['message'] ?? data['detail'];
    final details = data['details'] ?? data['errors'];
    final lines = <String>[
      if (details is List)
        for (final item in details)
          // Machine codes (`DEMASIADAS_SOLICITUDES`) are for the app, not for people.
          if ('$item'.trim().isNotEmpty && !_machineCode.hasMatch('$item'.trim())) '$item',
      if (details is Map)
        for (final entry in details.entries) '${entry.key}: ${entry.value}',
    ];
    final wait = status == 429 ? retryAfterText(error) : null;
    if (lines.isNotEmpty) {
      return [
        if (message is String && message.isNotEmpty) message,
        ...lines,
        ?wait,
      ].join('\n');
    }
    if (message is String && message.isNotEmpty) return wait == null ? message : '$message $wait';
  }
  if (status == 429) {
    return ['Demasiadas solicitudes. Espera un momento antes de volver a intentarlo.', ?retryAfterText(error)].join(' ');
  }
  switch (error.type) {
    case DioExceptionType.connectionError:
    case DioExceptionType.connectionTimeout:
      return connectionErrorMessage();
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.sendTimeout:
      return 'El servidor tardó demasiado en responder. Inténtalo nuevamente.';
    default:
      break;
  }
  if (status == 404) return 'No se encontró el recurso solicitado.';
  if (status != null && status >= 500) {
    return 'El servidor tuvo un problema ($status). Inténtalo más tarde.';
  }
  return 'No se pudo completar la operación (${status ?? 'sin conexión'}). Inténtalo nuevamente.';
}

final _machineCode = RegExp(r'^[A-Z][A-Z0-9]*(_[A-Z0-9]+)+$');

/// The stable code the backend puts in `details[0]` (e.g. `VERSION_NO_VIGENTE`,
/// `PARTICIPACION_NO_VIGENTE`), or null. The app reacts to the code; the text
/// is only shown.
String? apiErrorCode(Object? error) {
  final cause = error is ApiException ? error.cause : error;
  if (cause is! DioException) return null;
  final data = cause.response?.data;
  final details = data is Map ? data['details'] : null;
  if (details is! List) return null;
  for (final item in details) {
    if (_machineCode.hasMatch('$item'.trim())) return '$item'.trim();
  }
  return null;
}

/// The reason the backend may add in `details[1]` after the code of
/// `details[0]` (D6: `PARTICIPACION_NO_VIGENTE` + `RECONSENTIMIENTO_PENDIENTE`),
/// or null. Older backends never send one.
String? apiErrorReason(Object? error) {
  final cause = error is ApiException ? error.cause : error;
  if (cause is! DioException) return null;
  final data = cause.response?.data;
  final details = data is Map ? data['details'] : null;
  if (details is! List || details.length < 2) return null;
  final reason = '${details[1]}'.trim();
  return _machineCode.hasMatch(reason) ? reason : null;
}

/// Seconds the backend asks to wait after a 429 (`Retry-After`), or null.
int? retryAfterSeconds(Object error) {
  if (error is! DioException) return null;
  final value = error.response?.headers.value('retry-after');
  return value == null ? null : int.tryParse(value.trim());
}

/// "Podrás intentarlo de nuevo en N minutos." from `Retry-After`, or null.
String? retryAfterText(Object error) {
  final seconds = retryAfterSeconds(error);
  if (seconds == null || seconds <= 0) return null;
  if (seconds < 60) return 'Podrás intentarlo de nuevo en unos segundos.';
  final minutes = (seconds / 60).ceil();
  return 'Podrás intentarlo de nuevo en $minutes ${minutes == 1 ? 'minuto' : 'minutos'}.';
}

/// No answer at all from the server (no connection, DNS, TLS, refused).
///
/// The port hint only helps a developer running the local backend
/// (`generation` in a debug build); a staging or production build, debug or
/// not, never talks about a local port: there the person checks their
/// connection.
String connectionErrorMessage({bool debug = kDebugMode, KoraEnvironment? environment}) =>
    debug && (environment ?? ApiConfig.current.environment) == KoraEnvironment.generation
        ? 'No se pudo conectar al backend. Comprueba que esté encendido y accesible en el puerto 8080.'
        : 'No pudimos conectarnos. Revisa tu conexión e inténtalo nuevamente.';
