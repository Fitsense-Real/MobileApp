import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../network/auth_interceptor.dart';
import '../config/kora_environment.dart';
import 'api_config.dart';
import 'api_constants.dart';

class DioClient {
  DioClient._();
  /// How long an answer may take. The staging backend runs on Render's free
  /// plan, which sleeps when idle and needs up to about a minute to wake up:
  /// the first request after a pause waits for it instead of failing at 20 s
  /// (and possibly being sent twice by an impatient retry). Nothing is retried
  /// automatically.
  static Duration answerTimeout(KoraEnvironment? environment) =>
      Duration(seconds: environment == KoraEnvironment.develop ? 75 : 20);

  // No credential, JWT, or health-data logging.
  static final Dio instance = Dio(BaseOptions(
    baseUrl: ApiConstants.baseUrl,
    connectTimeout: const Duration(seconds: 20),
    receiveTimeout: answerTimeout(ApiConfig.current.environment),
    sendTimeout: answerTimeout(ApiConfig.current.environment),
    contentType: Headers.jsonContentType,
    responseType: ResponseType.json,
    headers: {'Accept': 'application/json'},
  ))
    ..interceptors.add(AuthInterceptor())
    ..interceptors.add(failureLog);

  /// Debug builds only: which server a failed request reached and how it
  /// ended, so a «no connection» can be told apart from a wrong address.
  /// Method, host and path only: never the body, headers, query, tokens,
  /// passwords, codes or email addresses.
  static final failureLog = InterceptorsWrapper(onError: (e, handler) {
    if (kDebugMode) debugPrint(failureLine(e));
    handler.next(e);
  });

  static String failureLine(DioException e) {
    final uri = e.requestOptions.uri;
    return 'Kora API ${e.requestOptions.method} ${uri.scheme}://${uri.host}${uri.hasPort && uri.port != 443 && uri.port != 80 ? ':${uri.port}' : ''}${uri.path}'
        ' → ${e.response?.statusCode ?? e.type.name}';
  }
}
