class ApiConfig {
  static const _host = 'https://fnconcretos.app/sandbox';

  static const auth = '$_host/auth';
  static const comercial = '$_host/comercial';
  static const operaciones = '$_host/operaciones';
  static const administracion = '$_host/administracion';
  static const catalogo = '$_host/catalogo';
  static const finanzas = '$_host/finanzas';

  /// Módulo de actualizaciones del backend, montado dentro del auth-service
  /// (no en un `/api` propio): `GET $appUpdates/android/latest`. Es público
  /// (sin token). Ver lib/updates/.
  static const appUpdates = '$_host/auth/app-updates';
}
