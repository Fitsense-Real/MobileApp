// Password recovery in Kora Staging (KORA_ENV=develop): the request goes to the Render API through the app's one
// HTTP client, every answer gets its own message (never a local port, an address or a trace), nothing reveals
// whether an address has an account, and nothing is sent twice.
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:fitsense_mobile/core/api/api_config.dart';
import 'package:fitsense_mobile/core/api/api_error.dart';
import 'package:fitsense_mobile/core/api/dio_client.dart';
import 'package:fitsense_mobile/core/config/kora_environment.dart';
import 'package:fitsense_mobile/features/authentication/data/datasource/auth_remote_datasource.dart';

/// The staging backend as `PasswordResetController` answers, or a transport failure.
class StagingRecovery implements HttpClientAdapter {
  StagingRecovery({this.status = 202, this.failure});
  int status;
  DioExceptionType? failure;
  final requests = <Uri>[];
  final bodies = <Object?>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? stream, Future<void>? cancel) async {
    requests.add(o.uri);
    bodies.add(o.data);
    if (failure != null) throw DioException(requestOptions: o, type: failure!);
    final body = switch (status) {
      202 => {'message': 'Si el correo corresponde a una cuenta, recibiras un codigo para restablecer tu contrasena.'},
      204 => null,
      400 => {'status': 400, 'message': 'La solicitud tiene campos invalidos.', 'details': ['email: must be a well-formed email address']},
      _ => {'status': status, 'error': 'Error', 'message': 'java.lang.IllegalStateException at main.web.services…', 'details': []},
    };
    return ResponseBody.fromString(body == null ? '' : jsonEncode(body), status,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]});
  }

  @override
  void close({bool force = false}) {}
}

final staging = ApiConfig.forEnvironment(environment: 'develop', defined: '', release: true, web: false, platform: TargetPlatform.android);

AuthRemoteDataSource client(StagingRecovery backend) =>
    AuthRemoteDataSource(Dio(BaseOptions(baseUrl: staging.baseUrl, contentType: Headers.jsonContentType))..httpClientAdapter = backend);

Future<String> failure(Future<void> Function() call) async {
  try {
    await call();
    return 'aceptado';
  } catch (e) {
    return apiError(e);
  }
}

void main() {
  test('the request goes to Render: one POST to /api/v1/auth/password-reset/request, never local nor production', () async {
    final backend = StagingRecovery();
    await client(backend).forgotPassword('persona@ejemplo.org');
    expect(backend.requests.single.toString(), 'https://kora-backend-staging.onrender.com/api/v1/auth/password-reset/request');
    expect(backend.bodies.single, {'email': 'persona@ejemplo.org'});
    for (final forbidden in ['localhost', '10.0.2.2', '127.0.0.1', 'api.koralabs.fit', 'http://', '/api/v1/api/v1']) {
      expect(backend.requests.single.toString(), isNot(contains(forbidden)), reason: forbidden);
    }
  });

  test('confirming uses /confirm with the backend contract {token, newPassword}', () async {
    final backend = StagingRecovery(status: 204);
    await client(backend).resetPassword(code: 'abc123', password: 'NuevaClave-2026');
    expect(backend.requests.single.toString(), 'https://kora-backend-staging.onrender.com/api/v1/auth/password-reset/confirm');
    expect(backend.bodies.single, {'token': 'abc123', 'newPassword': 'NuevaClave-2026'});
  });

  group('every answer has its own message, without ports, addresses or traces', () {
    for (final (status, expected) in [
      (400, 'Revisa el correo: no tiene un formato válido.'),
      (401, 'El servicio rechazó la solicitud. Inténtalo más tarde o escribe al equipo del estudio.'),
      (403, 'El servicio rechazó la solicitud. Inténtalo más tarde o escribe al equipo del estudio.'),
      (500, 'El servicio no está disponible temporalmente. Inténtalo más tarde.'),
      (503, 'El servicio no está disponible temporalmente. Inténtalo más tarde.'),
    ]) {
      test('$status on «Enviar código»', () async {
        final backend = StagingRecovery(status: status);
        final message = await failure(() => client(backend).forgotPassword('persona@ejemplo.org'));
        expect(message, expected);
        expect(message, isNot(contains('8080')));
        expect(message, isNot(contains('java')), reason: 'no trace from the backend');
        expect(message.toLowerCase(), isNot(contains('sesión')), reason: 'a public endpoint is not about the session');
        expect(backend.requests, hasLength(1), reason: 'never retried automatically');
      });
    }

    test('a 5xx while confirming the code: the same temporary message', () async {
      final message = await failure(() => client(StagingRecovery(status: 503)).resetPassword(code: 'abc123', password: 'NuevaClave-2026'));
      expect(message, 'El servicio no está disponible temporalmente. Inténtalo más tarde.');
    });

    test('an answer that comes too late: one request, and the person is told a code may already be on its way', () async {
      final backend = StagingRecovery(failure: DioExceptionType.receiveTimeout);
      final message = await failure(() => client(backend).forgotPassword('persona@ejemplo.org'));
      expect(message, contains('es posible que el código ya esté en camino'));
      expect(message, isNot(contains('persona@ejemplo.org')), reason: 'the address is never repeated');
      expect(backend.requests, hasLength(1), reason: 'no automatic retry that could send a second email');
    });

    test('no connection: the connection message of the build, one request', () async {
      final backend = StagingRecovery(failure: DioExceptionType.connectionError);
      expect(await failure(() => client(backend).forgotPassword('persona@ejemplo.org')), connectionErrorMessage());
      expect(backend.requests, hasLength(1));
    });
  });

  group('the connection message depends on the environment', () {
    test('staging and production never mention a local port, in debug or release', () {
      for (final env in [KoraEnvironment.develop, KoraEnvironment.production]) {
        for (final debug in [true, false]) {
          final message = connectionErrorMessage(debug: debug, environment: env);
          expect(message, 'No pudimos conectarnos. Revisa tu conexión e inténtalo nuevamente.', reason: '${env.name} debug=$debug');
        }
      }
    });

    test('only a debug build of generation keeps the local backend hint', () {
      expect(connectionErrorMessage(debug: true, environment: KoraEnvironment.generation), contains('8080'));
      expect(connectionErrorMessage(debug: false, environment: KoraEnvironment.generation), isNot(contains('8080')));
    });
  });

  test('staging waits for Render to wake up (75 s); the other environments keep 20 s', () {
    expect(DioClient.answerTimeout(KoraEnvironment.develop), const Duration(seconds: 75));
    expect(DioClient.answerTimeout(KoraEnvironment.production), const Duration(seconds: 20));
    expect(DioClient.answerTimeout(KoraEnvironment.generation), const Duration(seconds: 20));
  });

  test('the debug failure log says where a request went, without body, query or address', () {
    final options = RequestOptions(path: '/auth/password-reset/request', baseUrl: staging.baseUrl, method: 'POST',
        data: {'email': 'persona@ejemplo.org'}, queryParameters: {'token': 'secreto'}, headers: {'Authorization': 'Bearer jwt'});
    final line = DioClient.failureLine(DioException(requestOptions: options, type: DioExceptionType.connectionError));
    expect(line, 'Kora API POST https://kora-backend-staging.onrender.com/api/v1/auth/password-reset/request → connectionError');
    for (final secret in ['persona@ejemplo.org', 'secreto', 'jwt', 'Bearer']) {
      expect(line, isNot(contains(secret)), reason: secret);
    }
    final local = DioClient.failureLine(DioException(requestOptions: RequestOptions(path: '/auth/password-reset/request', baseUrl: 'http://10.0.2.2:8080/api/v1', method: 'POST'), type: DioExceptionType.connectionError));
    expect(local, contains('10.0.2.2:8080'), reason: 'a request sent to the local backend is visible as such');
  });
}
