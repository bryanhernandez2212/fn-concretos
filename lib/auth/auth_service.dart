import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/http_client.dart' as http;
import '../config/api_config.dart';
import '../notifications/onesignal_service.dart';

class AuthException implements Exception {
  final String message;

  /// HTTP status the server answered with, when the failure came from a
  /// response. Null for transport failures — lets offline-aware callers tell
  /// a transient rejection (retry later) apart from a permanent one (drop).
  final int? statusCode;

  AuthException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// A request that never reached the server: no connectivity, DNS/TCP failure,
/// or timeout. A subclass of [AuthException] so existing `catch
/// (AuthException)` sites keep working, while offline-aware code (see
/// `offline/sincronizador_offline.dart`) can tell "retry later" apart from a
/// business rejection.
class SinConexionException extends AuthException {
  SinConexionException() : super('No se pudo conectar con el servidor');
}

/// Thrown by [AuthService.login] when the account has MFA enabled: no
/// tokens were issued yet, and the caller must collect a 6-digit TOTP code
/// and pass [challengeToken] + that code to [AuthService.verifyMfa].
class MfaRequiredException implements Exception {
  final String challengeToken;

  MfaRequiredException(this.challengeToken);
}

/// Secret + QR-less enrollment data returned by [AuthService.enableMfa].
class MfaEnrollment {
  final String secret;
  final String otpAuthUrl;

  const MfaEnrollment({required this.secret, required this.otpAuthUrl});
}

/// Talks to the real fnconcretos auth sandbox (`auth-service`, see its
/// `/v3/api-docs`). Session state is held in static fields — this app has
/// no state-management package and no persistence yet, so this mirrors the
/// existing `themeNotifier` pattern (see main.dart) rather than
/// introducing one.
class AuthService {
  static const _baseUrl = ApiConfig.auth;
  static const _storage = FlutterSecureStorage();
  static const _refreshTokenKey = 'fn_concretos_refresh_token';
  static const _biometricEnabledKey = 'fn_concretos_biometric_enabled';

  static String? accessToken;
  static String? refreshToken;
  static DateTime? _accessTokenExpiresAt;
  static String? username;
  static String? rol;
  static String? correo;
  static List<String> permisos = const [];

  /// Whether the account has TOTP MFA enabled, per `/auth/me`'s
  /// `mfaHabilitado`. The API docs mark MFA enrollment as mandatory for
  /// Dirección/Pagos, but the backend doesn't block login over it, so the
  /// app surfaces this instead (see `ProfileScreen`'s MFA tile and
  /// `DireccionHomeScreen`'s enrollment nudge) rather than assuming an
  /// unenrolled account can't happen.
  static bool mfaHabilitado = false;

  /// The employee id backing this session. Used to cross-reference records
  /// in other microservices that identify a person by employee id rather
  /// than username — e.g. `operaciones`'s `AsignacionResponse.conductorId`
  /// (see `deliveries/entregas_service.dart`), on the assumption that both
  /// services share the same employee id space.
  static int? idEmpleado;

  /// The auth-service *account* id (`/auth/me`'s `id`) — distinct from
  /// [idEmpleado] (the employee record). This is what `notificacion-controller`'s
  /// `NotificacionCreateRequest.usuarioId` refers to, so it's what gets
  /// passed to `OneSignal.login()` in `OneSignalService.syncSession` —
  /// passing [idEmpleado] there instead would register the wrong external
  /// id and backend notifications would never find this device.
  static int? usuarioId;

  /// Whether Face ID/Touch ID quick login (see `auth/biometria/biometric_service.dart`
  /// and `auth/biometria/biometric_lock_screen.dart`) is turned on for this device.
  /// Only meaningful alongside a persisted refresh token — [restoreSession]
  /// is what loads this from storage, and only after successfully resuming
  /// a session, since there'd be nothing for it to gate otherwise.
  static bool biometricHabilitado = false;

  /// Bumped whenever the session is dropped ([logout]/[_clearSession]). An
  /// in-flight `/auth/refresh` captures it before awaiting and compares after:
  /// without this, a refresh that lands right after "Cerrar sesión" would write
  /// fresh tokens back into secure storage and the app would silently log back
  /// in on the next launch.
  static int _generacionSesion = 0;

  static bool get isLoggedIn => accessToken != null;

  /// Bearer header for calling other microservices (e.g. `comercial`) that
  /// trust this same auth-service token. Refreshes first if the access
  /// token is stale, so callers never have to think about expiry.
  static Future<Map<String, String>> authHeaders() async {
    await _ensureFreshToken();
    return {'Authorization': 'Bearer $accessToken'};
  }

  /// Logs in and, on success, populates [username]/[rol]/[permisos] from
  /// `/auth/me`. Throws [MfaRequiredException] if the account needs a TOTP
  /// code — call [verifyMfa] with it to finish. The refresh token is always
  /// persisted, so [restoreSession] can resume the session on the next launch
  /// without asking the user to log in again; [logout] is the only way to end it.
  static Future<void> login(String user, String password) async {
    final data = await _post('/auth/login', {'user': user, 'password': password});

    if (data['mfaRequired'] == true) {
      final challengeToken = data['mfaChallengeToken'] as String?;
      if (challengeToken == null) {
        throw AuthException('El servidor pidió MFA sin enviar el token de reto');
      }
      throw MfaRequiredException(challengeToken);
    }

    await _setTokens(data);
    await _fetchMe(requestPushPermission: true);
  }

  /// Completes a login that was paused by [MfaRequiredException].
  static Future<void> verifyMfa(String challengeToken, String code) async {
    final data = await _post('/auth/mfa/verify', {
      'challengeToken': challengeToken,
      'code': code,
    });
    await _setTokens(data);
    await _fetchMe(requestPushPermission: true);
  }

  /// Tries to resume a previous session from the refresh token persisted in
  /// secure storage (Keychain/Keystore), so the app doesn't force a
  /// re-login every time it's reopened. Returns false — leaving the session
  /// clean — if there's no stored token or the backend no longer accepts it
  /// (expired/revoked).
  static Future<bool> restoreSession() async {
    final storedRefreshToken = await _storage.read(key: _refreshTokenKey);
    if (storedRefreshToken == null) return false;

    try {
      final data = await _post('/auth/refresh', {'refreshToken': storedRefreshToken});
      await _setTokens(data);
      await _fetchMe();
      biometricHabilitado = await _storage.read(key: _biometricEnabledKey) == 'true';
      return true;
    } catch (_) {
      _clearSession();
      await _storage.delete(key: _refreshTokenKey);
      await _storage.delete(key: _biometricEnabledKey);
      return false;
    }
  }

  /// Turns on Face ID/Touch ID quick login. Requires an active session with
  /// a refresh token.
  static Future<void> habilitarBiometria() async {
    final token = refreshToken;
    if (token == null) throw AuthException('No hay una sesión activa para vincular');
    await _storage.write(key: _refreshTokenKey, value: token);
    await _storage.write(key: _biometricEnabledKey, value: 'true');
    biometricHabilitado = true;
  }

  static Future<void> deshabilitarBiometria() async {
    await _storage.write(key: _biometricEnabledKey, value: 'false');
    biometricHabilitado = false;
  }

  /// Generates a TOTP secret for the current session; the user scans
  /// [MfaEnrollment.otpAuthUrl] (or enters the secret manually) in an
  /// authenticator app, then confirms with [confirmMfaEnable].
  static Future<MfaEnrollment> enableMfa() async {
    final data = await _post('/auth/mfa/enable', const {}, auth: true);
    return MfaEnrollment(
      secret: data['secret'] as String? ?? '',
      otpAuthUrl: data['otpAuthUrl'] as String? ?? '',
    );
  }

  /// Confirms MFA activation with the code produced from the secret
  /// [enableMfa] just issued. Same endpoint as [verifyMfa], but with no
  /// challenge token — the current session's bearer header identifies the
  /// account instead.
  static Future<void> confirmMfaEnable(String code) async {
    await _post('/auth/mfa/verify', {'challengeToken': '', 'code': code}, auth: true);
    mfaHabilitado = true;
  }

  static Future<String> forgotPassword(String correo) async {
    final data = await _post('/auth/forgot-password', {'correo': correo});
    return data['message'] as String? ?? 'Si el correo existe, se envió un enlace de recuperación';
  }

  static Future<String> resetPassword(String token, String newPassword) async {
    final data = await _post('/auth/reset-password', {'token': token, 'newPassword': newPassword});
    return data['message'] as String? ?? 'Contraseña restablecida';
  }

  static Future<String> changePassword(String currentPassword, String newPassword) async {
    final data = await _post('/auth/change-password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    }, auth: true);
    return data['message'] as String? ?? 'Contraseña actualizada';
  }

  static Future<void> logout() async {
    final token = accessToken;
    final refresh = refreshToken;
    _clearSession();
    try {
      await _storage.delete(key: _refreshTokenKey);
      await _storage.delete(key: _biometricEnabledKey);
    } catch (_) {
      // Best-effort: the in-memory session is already cleared above.
    }
    try {
      await OneSignalService.clearSession();
    } catch (_) {
      // Best-effort — see above.
    }

    if (token == null || refresh == null) return;
    try {
      // Con timeout: con el servidor inalcanzable el cliente compartido no
      // corta solo, y el cierre se quedaría colgado en pantalla aunque la
      // sesión local ya esté borrada.
      await http
          .post(
            Uri.parse('$_baseUrl/auth/logout'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'refreshToken': refresh}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Best-effort: the local session is already cleared above.
    }
  }

  static void _clearSession() {
    // Cualquier refresh que esté en vuelo queda invalidado con esto — ver
    // [_generacionSesion].
    _generacionSesion++;
    accessToken = null;
    refreshToken = null;
    _accessTokenExpiresAt = null;
    username = null;
    rol = null;
    correo = null;
    permisos = const [];
    idEmpleado = null;
    usuarioId = null;
    mfaHabilitado = false;
    biometricHabilitado = false;
  }

  static Future<void> _setTokens(Map<String, dynamic> data) async {
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    if (accessToken == null) {
      throw AuthException('Respuesta de login sin token de acceso');
    }
    // Without an expiry, _ensureFreshToken would refresh before every single
    // request, so fall back to the JWT's own `exp` claim.
    final expiresIn = data['expiresIn'] as int?;
    _accessTokenExpiresAt = expiresIn == null
        ? _jwtExpiry(accessToken!)
        : DateTime.now().add(Duration(seconds: expiresIn));

    // The refresh token rotates on every use (including background renewals
    // from _ensureFreshToken), so re-persist it here rather than only at
    // login — the session stays alive across launches until [logout] erases
    // it. Best-effort: a secure-storage hiccup shouldn't break the actual auth
    // flow, just mean the session isn't resumed next launch.
    try {
      if (refreshToken == null) {
        await _storage.delete(key: _refreshTokenKey);
      } else {
        await _storage.write(key: _refreshTokenKey, value: refreshToken!);
      }
    } catch (_) {}
  }

  /// Renews the access token (rotating the refresh token) if it's expired
  /// or about to expire, so a long-lived session doesn't just die mid-use —
  /// called before every authenticated request instead of forcing a
  /// re-login as soon as the access token goes stale.
  static Future<void> _ensureFreshToken() async {
    if (accessToken == null || refreshToken == null) return;
    final expiresAt = _accessTokenExpiresAt;
    if (expiresAt != null && DateTime.now().isBefore(expiresAt.subtract(const Duration(seconds: 30)))) {
      return;
    }
    // Parallel requests (e.g. `EntregasService.entregasDelDia`) can all find
    // the token stale at once. The refresh token rotates on every use, so
    // they must share one in-flight refresh instead of each sending the
    // same (soon invalid) refresh token.
    final inFlight = _refreshInFlight ??= () async {
      try {
        // Si en medio del refresh el usuario cierra sesión, descartamos la
        // respuesta: sin esto volvería a escribir tokens ya invalidados.
        final generacion = _generacionSesion;
        final data = await _post('/auth/refresh', {'refreshToken': refreshToken});
        if (generacion != _generacionSesion) return;
        await _setTokens(data);
      } finally {
        _refreshInFlight = null;
      }
    }();
    await inFlight;
  }

  static Future<void>? _refreshInFlight;

  /// Reads the `exp` claim (seconds since epoch) off a JWT's payload, or null
  /// if the token isn't a JWT or has no `exp`.
  static DateTime? _jwtExpiry(String token) {
    try {
      final partes = token.split('.');
      if (partes.length != 3) return null;
      final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
      final exp = (payload as Map<String, dynamic>)['exp'];
      if (exp is! num) return null;
      return DateTime.fromMillisecondsSinceEpoch(exp.toInt() * 1000);
    } catch (_) {
      return null;
    }
  }

  /// `/auth/me` is the documented source of truth for who's logged in —
  /// more reliable than guessing at undocumented JWT claim names.
  ///
  /// [requestPushPermission] should only be true from an explicit user
  /// action (`login`/`verifyMfa`) — never from `restoreSession`, which runs
  /// silently off the splash screen on every app launch and would otherwise
  /// prompt for push permission before the user has seen anything.
  static Future<void> _fetchMe({bool requestPushPermission = false}) async {
    final data = await _get('/auth/me', auth: true);
    username = data['user'] as String?;
    rol = data['rolNombre'] as String?;
    correo = data['correo'] as String?;
    permisos = (data['permisos'] as List<dynamic>?)?.cast<String>() ?? const [];
    idEmpleado = data['idEmpleado'] as int?;
    usuarioId = data['id'] as int?;
    mfaHabilitado = data['mfaHabilitado'] as bool? ?? false;

    // Best-effort: a OneSignal hiccup shouldn't block login/session-restore.
    try {
      await OneSignalService.syncSession(usuarioId: usuarioId, rol: rol, permisos: permisos);
      if (requestPushPermission) await OneSignalService.requestPushPermission();
    } catch (e) {
      debugPrint('OneSignal sync failed: $e');
    }
  }

  static Future<Map<String, dynamic>> _get(String path, {bool auth = false}) async {
    if (auth) await _ensureFreshToken();
    final http.Response response;
    try {
      response = await http.get(
        Uri.parse('$_baseUrl$path'),
        headers: auth ? {'Authorization': 'Bearer $accessToken'} : const {},
      );
    } catch (_) {
      throw AuthException('No se pudo conectar con el servidor');
    }
    return _handleResponse(response);
  }

  static Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body, {bool auth = false}) async {
    if (auth) await _ensureFreshToken();
    final http.Response response;
    try {
      response = await http.post(
        Uri.parse('$_baseUrl$path'),
        headers: {
          'Content-Type': 'application/json',
          if (auth && accessToken != null) 'Authorization': 'Bearer $accessToken',
        },
        body: jsonEncode(body),
      );
    } catch (_) {
      throw AuthException('No se pudo conectar con el servidor');
    }
    return _handleResponse(response);
  }

  static Map<String, dynamic> _handleResponse(http.Response response) {
    final data = _decodeBody(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(data['message'] as String? ?? 'Ocurrió un error inesperado');
    }
    return data;
  }

  static Map<String, dynamic> _decodeBody(http.Response response) {
    if (response.body.isEmpty) return {};
    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw AuthException('Respuesta inesperada del servidor');
    }
  }
}
