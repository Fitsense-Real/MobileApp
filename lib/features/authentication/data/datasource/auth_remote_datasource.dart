import 'package:dio/dio.dart';

import '../../../../core/api/api_constants.dart';
import '../../../../core/api/api_error.dart';
import '../models/authentication_response.dart';
import '../models/login_request.dart';
import '../models/register_request.dart';
import '../models/user_response.dart';

class AuthRemoteDataSource {
  final Dio _dio;

  const AuthRemoteDataSource(this._dio);

  Future<AuthenticationResponse> login(LoginRequest request) => _call(
    () => _dio.post(ApiConstants.login, data: request.toJson()),
    (data) => AuthenticationResponse.fromJson(data),
  );

  Future<UserResponse> register(RegisterRequest request) => _call(
    () => _dio.post(ApiConstants.register, data: request.toJson()),
    UserResponse.fromJson,
  );

  Future<UserResponse> me() => _call(() => _dio.get(ApiConstants.me), UserResponse.fromJson);

  /// Voluntary withdrawal from the study. Collected data is kept.
  Future<UserResponse> withdraw() =>
      _call(() => _dio.post(ApiConstants.withdraw), UserResponse.fromJson);

  Future<void> forgotPassword(String email) => _call(
    () => _dio.post(ApiConstants.forgotPassword, data: {'email': email}),
    (_) {},
  );

  /// `PasswordResetConfirmResource`: the code sent by email is the `token`.
  Future<void> resetPassword({required String code, required String password}) => _call(
    () => _dio.post(ApiConstants.resetPassword, data: {'token': code, 'newPassword': password}),
    (_) {},
  );

  Future<T> _call<T>(
    Future<Response<dynamic>> Function() request,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final response = await request();
      final data = response.data;
      return parse(data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{});
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  ApiException _handleError(DioException e) {
    final status = e.response?.statusCode;
    final path = e.requestOptions.path;
    if (status == 401 && path == ApiConstants.login) {
      return ApiException('Correo o contraseña incorrectos.', statusCode: 401, cause: e);
    }
    // Password reset (backend 5977d28): clear messages for its known answers.
    if (status == 400 && path == ApiConstants.resetPassword) {
      return ApiException('El código no es válido, ya se usó o caducó. Solicita uno nuevo.', statusCode: 400, cause: e);
    }
    if (status == 429 && (path == ApiConstants.forgotPassword || path == ApiConstants.resetPassword)) {
      return ApiException('Demasiadas solicitudes de recuperación. Espera un rato antes de volver a intentarlo.', statusCode: 429, cause: e);
    }
    if (path == ApiConstants.forgotPassword || path == ApiConstants.resetPassword) {
      final recovery = _recoveryError(e, forgot: path == ApiConstants.forgotPassword);
      if (recovery != null) return recovery;
    }
    return ApiException.from(e);
  }

  /// Password recovery (public endpoints, `PasswordResetController`): the
  /// messages never reveal whether an address has an account, never show an
  /// address, a port or a trace, and nothing is ever retried automatically
  /// (a second request could send a second email).
  ApiException? _recoveryError(DioException e, {required bool forgot}) {
    final status = e.response?.statusCode;
    if (status == 400 && forgot) {
      return ApiException('Revisa el correo: no tiene un formato válido.', statusCode: 400, cause: e);
    }
    // Public endpoints: a 401/403 is not about the person's session.
    if (status == 401 || status == 403) {
      return ApiException('El servicio rechazó la solicitud. Inténtalo más tarde o escribe al equipo del estudio.', statusCode: status, cause: e);
    }
    if (status != null && status >= 500) {
      return ApiException('El servicio no está disponible temporalmente. Inténtalo más tarde.', statusCode: status, cause: e);
    }
    // The request may have arrived (a server waking up can answer late): an
    // email may already be on its way, so the person is not invited to resend.
    if (status == null && forgot && (e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout)) {
      return ApiException(
        'El servidor tardó demasiado en responder. Si el correo corresponde a una cuenta, es posible que el código ya esté en camino: '
        'revisa tu correo antes de pedir otro.',
        cause: e,
      );
    }
    return null;
  }
}
