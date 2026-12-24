/// Una versión publicada, tal como la devuelve el módulo de actualizaciones
/// del backend (`GET /api/app-updates/android/latest`).
///
/// El backend no ha congelado aún los nombres de los campos, así que el
/// parseo es tolerante: se aceptan varias claves conocidas por campo (p. ej.
/// `version`/`versionName`, `buildNumber`/`versionCode`) en lugar de asumir
/// una sola forma. Ver [AppUpdateInfo.fromJson].
class AppUpdateInfo {
  /// Nombre de versión "humano" (p. ej. `1.2.0`).
  final String version;

  /// Número de compilación (versionCode de Android). Es lo que se compara
  /// contra el instalado para decidir si hay actualización.
  final int buildNumber;

  final String downloadUrl;
  final String? sha256;
  final int? sizeBytes;

  /// Si es `true`, el diálogo bloquea la app hasta actualizar.
  final bool mandatory;

  /// Lista de novedades a mostrar.
  final List<String> changelog;

  /// Texto de la versión instalada ("1.0.0 (1)"), solo para mostrar.
  final String versionInstalada;

  const AppUpdateInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
    required this.sha256,
    required this.sizeBytes,
    required this.mandatory,
    required this.changelog,
    required this.versionInstalada,
  });

  /// [buildInstalado] es el `versionCode` de la app en el dispositivo: si el
  /// backend publica `minimumBuildNumber` y el instalado queda por debajo, la
  /// actualización se trata como obligatoria aunque `mandatory` venga en
  /// `false`.
  factory AppUpdateInfo.fromJson(
    Map<String, dynamic> json, {
    required String versionInstalada,
    int? buildInstalado,
  }) {
    final minimoBuild = _opcionalInt(json, const ['minimumBuildNumber', 'buildMinimo', 'buildMinimoRequerido']);
    final obligatoriaDeclarada =
        _primerBool(json, const ['mandatory', 'obligatoria', 'obligatorio', 'force', 'forced', 'required']);
    return AppUpdateInfo(
      version: _primerString(json, const ['version', 'versionName', 'nombreVersion']),
      buildNumber: _primerInt(json, const ['buildNumber', 'versionCode', 'build', 'numeroVersion']),
      downloadUrl: _resolverUrlApk(
        _primerString(json, const ['downloadUrl', 'apkUrl', 'urlDescarga', 'url', 'download_url']),
      ),
      sha256: _opcionalString(json, const ['sha256', 'hash', 'checksum', 'sha256Checksum']),
      sizeBytes: _opcionalInt(json, const ['sizeBytes', 'size', 'tamanoBytes', 'tamanioBytes', 'fileSize', 'bytes']),
      mandatory: obligatoriaDeclarada ||
          (minimoBuild != null && buildInstalado != null && buildInstalado < minimoBuild),
      changelog: _listaString(json, const ['changelog', 'novedades', 'notas', 'notasVersion', 'changes', 'descripcion']),
      versionInstalada: versionInstalada,
    );
  }

  /// "1.2.0 (42)" — versión con el build entre paréntesis.
  String get versionConBuild => '$version ($buildNumber)';

  /// Tamaño legible del APK ("133.2 MB"), o "Desconocido" si no vino.
  String get tamanoLegible => formatearTamano(sizeBytes);
}

/// Formatea bytes a KB/MB legibles.
String formatearTamano(int? bytes) {
  if (bytes == null || bytes <= 0) return 'Desconocido';
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  if (bytes >= kb) return '${(bytes / kb).toStringAsFixed(0)} KB';
  return '$bytes B';
}

// --------------------------------------------------------------------------
// Parseo tolerante
// --------------------------------------------------------------------------

/// Host del CDN donde el módulo de actualizaciones guarda los APK. El backend
/// a veces devuelve `downloadUrl` como ruta relativa (`/app-updates/xxx.apk`)
/// en lugar de una URL absoluta; se resuelve contra este host para que la
/// descarga siempre tenga una URL utilizable.
const _hostApk = 'https://docs.fnconcretos.app';

String _resolverUrlApk(String url) {
  if (url.isEmpty) return url;
  final uri = Uri.tryParse(url);
  if (uri != null && (uri.hasScheme || uri.host.isNotEmpty)) return url;
  if (url.startsWith('//')) return 'https:$url';
  if (url.startsWith('/')) return '$_hostApk$url';
  return '$_hostApk/$url';
}

String _primerString(Map<String, dynamic> json, List<String> claves) {
  for (final clave in claves) {
    final valor = json[clave];
    if (valor is String && valor.trim().isNotEmpty) return valor.trim();
    if (valor is num) return '$valor';
  }
  return '';
}

String? _opcionalString(Map<String, dynamic> json, List<String> claves) {
  final valor = _primerString(json, claves);
  return valor.isEmpty ? null : valor;
}

int _primerInt(Map<String, dynamic> json, List<String> claves) =>
    _opcionalInt(json, claves) ?? 0;

int? _opcionalInt(Map<String, dynamic> json, List<String> claves) {
  for (final clave in claves) {
    final valor = json[clave];
    if (valor is int) return valor;
    if (valor is num) return valor.toInt();
    if (valor is String) {
      final parseado = int.tryParse(valor.trim());
      if (parseado != null) return parseado;
    }
  }
  return null;
}

bool _primerBool(Map<String, dynamic> json, List<String> claves) {
  for (final clave in claves) {
    final valor = json[clave];
    if (valor is bool) return valor;
    if (valor is String) {
      final s = valor.trim().toLowerCase();
      if (s == 'true' || s == 'si' || s == 'sí' || s == '1') return true;
      if (s == 'false' || s == 'no' || s == '0') return false;
    }
  }
  return false;
}

List<String> _listaString(Map<String, dynamic> json, List<String> claves) {
  for (final clave in claves) {
    final valor = json[clave];
    if (valor is List) {
      final items = valor
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (items.isNotEmpty) return items;
    }
    if (valor is String && valor.trim().isNotEmpty) {
      // Un changelog de texto plano: cada línea / viñeta es un punto.
      return valor
          .split(RegExp(r'\r?\n'))
          .map((linea) => linea.replaceFirst(RegExp(r'^\s*[\-\*\u2022]\s*'), '').trim())
          .where((linea) => linea.isNotEmpty)
          .toList();
    }
  }
  return const [];
}
