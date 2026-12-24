import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../config/api_config.dart';
import '../config/connectivity_service.dart';
import '../config/http_client.dart' as http;
import 'app_update_info.dart';

/// La versión de Android instalada, leída desde Kotlin (reutiliza el mismo
/// enfoque de MethodChannel que `NavigationLiveUpdate`) para no agregar un
/// paquete de solo-lectura de versión.
class VersionInstalada {
  final String versionName;
  final int versionCode;

  const VersionInstalada({required this.versionName, required this.versionCode});
}

/// Error con mensaje mostrable al usuario (a diferencia de una excepción
/// genérica), que el diálogo de actualización usa tal cual.
class AppUpdateException implements Exception {
  final String message;

  const AppUpdateException(this.message);

  @override
  String toString() => message;
}

/// Servicio independiente de actualizaciones: consulta el backend, descarga
/// el APK y delega la instalación al instalador nativo de Android.
///
/// Reutiliza lo que ya existe en la app: el endpoint se consulta con el
/// cliente HTTP compartido ([http_client.dart]) y el estado de conectividad
/// con [ConnectivityService] (no se descarga si no hay red). Solo la descarga
/// usa Dio, por su soporte de progreso. No toca `NotificationBellButton`,
/// `NotificacionesScreen`, `SincronizadorOffline` ni `ColaOffline`.
class AppUpdateService {
  AppUpdateService._();

  static const _channel = MethodChannel('fn_concretos/app_update');
  static const _timeout = Duration(seconds: 20);

  static final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(minutes: 5),
    ),
  );

  /// Lee `versionName`/`versionCode` de la app instalada desde Kotlin.
  static Future<VersionInstalada> versionInstalada() async {
    final res = await _channel.invokeMapMethod<String, dynamic>('getInstalledVersion');
    return VersionInstalada(
      versionName: (res?['versionName'] as String?) ?? '',
      versionCode: (res?['versionCode'] as num?)?.toInt() ?? 0,
    );
  }

  /// Consulta `GET /api/app-updates/android/latest` (público, sin token).
  ///
  /// Devuelve la actualización disponible o `null` cuando no hay ninguna (o la
  /// respuesta no es utilizable). Nunca lanza: el chequeo es best-effort y no
  /// debe romper el arranque de la app.
  static Future<AppUpdateInfo?> consultarUltima() async {
    final VersionInstalada instalada;
    try {
      instalada = await versionInstalada();
    } catch (_) {
      return null;
    }

    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('${ApiConfig.appUpdates}/android/latest'))
          .timeout(_timeout);
    } catch (_) {
      return null;
    }
    if (response.statusCode != 200) return null;

    final dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      return null;
    }
    if (data is! Map) return null;

    // El backend envuelve la respuesta en `{ success, data: {...} }`; se
    // acepta también el objeto plano por si el contrato cambia.
    final Map<String, dynamic> raiz = Map<String, dynamic>.from(data);
    final contenido = raiz['data'];
    final json = contenido is Map ? Map<String, dynamic>.from(contenido) : raiz;

    final info = AppUpdateInfo.fromJson(
      json,
      versionInstalada: '${instalada.versionName} (${instalada.versionCode})',
      buildInstalado: instalada.versionCode,
    );
    if (info.downloadUrl.isEmpty) return null;
    // Solo hay actualización si el buildNumber publicado supera al instalado.
    if (info.buildNumber <= instalada.versionCode) return null;
    return info;
  }

  /// Si el sistema permite instalar APKs de origen desconocido para esta app
  /// (Android 8+). En versiones anteriores siempre es `true`.
  static Future<bool> puedeInstalarPaquetes() async =>
      await _channel.invokeMethod<bool>('canRequestPackageInstalls') ?? true;

  /// Abre la pantalla de Ajustes para conceder "Instalar apps desconocidas".
  static Future<void> abrirAjustesOrigenDesconocido() =>
      _channel.invokeMethod('openInstallSettings');

  /// Lanza el instalador nativo de Android para el APK en [rutaApk].
  static Future<bool> lanzarInstalador(String rutaApk) async =>
      await _channel.invokeMethod<bool>('installApk', {'path': rutaApk}) ?? false;

  /// Descarga el APK a almacenamiento temporal con progreso y verifica su
  /// SHA-256 (si el backend lo publicó). Devuelve la ruta del archivo listo
  /// para instalar, o lanza [AppUpdateException] con un mensaje mostrable.
  ///
  /// La descarga nunca arranca sin conexión, y el archivo descargado se
  /// descarta si su hash no coincide, de modo que el instalador solo recibe
  /// un APK íntegro.
  static Future<String> descargarYVerificar(
    AppUpdateInfo info, {
    void Function(double? progreso)? onProgreso,
  }) async {
    if (!ConnectivityService.hasInternet) {
      throw const AppUpdateException('Sin conexión a internet');
    }

    final dir = await getTemporaryDirectory();
    final archivo = File('${dir.path}/fn_concretos_${info.buildNumber}.apk');
    if (await archivo.exists()) {
      try {
        await archivo.delete();
      } catch (_) {}
    }

    try {
      await _dio.download(
        info.downloadUrl,
        archivo.path,
        deleteOnError: true,
        onReceiveProgress: (recibido, total) {
          if (total > 0) {
            onProgreso?.call((recibido / total).clamp(0.0, 1.0));
          } else {
            onProgreso?.call(null);
          }
        },
      );
    } on DioException catch (e) {
      final sinRed = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      throw AppUpdateException(
        sinRed ? 'Sin conexión a internet' : 'No se pudo descargar la actualización',
      );
    }

    final esperado = info.sha256?.trim().toLowerCase();
    if (esperado != null && esperado.isNotEmpty) {
      final real = await _sha256DeArchivo(archivo);
      if (real != esperado) {
        try {
          await archivo.delete();
        } catch (_) {}
        throw const AppUpdateException('El archivo descargado está dañado (SHA-256 no coincide)');
      }
    }
    return archivo.path;
  }

  /// SHA-256 calculado en streaming para no cargar el APK (decenas de MB) en
  /// memoria de una sola vez.
  static Future<String> _sha256DeArchivo(File archivo) async {
    final sink = _DigestSink();
    final input = sha256.startChunkedConversion(sink);
    await for (final chunk in archivo.openRead()) {
      input.add(chunk);
    }
    input.close();
    return sink.value.toString();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
