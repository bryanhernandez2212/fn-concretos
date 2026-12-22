import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'operacion_pendiente.dart';

/// On-device FIFO of writes that couldn't be sent. Persisted as JSON in
/// `shared_preferences` (the entries are tiny) so it survives app restarts.
/// [pendientes] is a listenable count so screens can show a "por sincronizar"
/// indicator and refresh once the queue drains.
class ColaOffline {
  ColaOffline._();

  static const _clavePrefs = 'offline_queue_v1';

  static final List<OperacionPendiente> _operaciones = [];
  static bool _cargada = false;

  /// Number of operations still waiting to be sent.
  static final ValueNotifier<int> pendientes = ValueNotifier<int>(0);

  static Future<void> init() async {
    if (_cargada) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_clavePrefs);
      if (raw != null && raw.isNotEmpty) {
        final lista = jsonDecode(raw) as List<dynamic>;
        _operaciones
          ..clear()
          ..addAll(
            lista.map(
              (e) => OperacionPendiente.fromJson(
                Map<String, dynamic>.from(e as Map),
              ),
            ),
          );
      }
    } catch (_) {
      _operaciones.clear();
    }
    _cargada = true;
    _notificar();
  }

  static List<OperacionPendiente> get todas => List.unmodifiable(_operaciones);

  /// Queued hitos for [remisionId], in enqueue order.
  static List<OperacionPendiente> hitosDe(int remisionId) => _operaciones
      .where(
        (o) => o.tipo == TipoOperacion.hito && o.remisionId == remisionId,
      )
      .toList();

  /// Every queued operation (hito, evidencia or firma) for [remisionId] —
  /// the count drives the "por sincronizar" badge on the delivery detail.
  static List<OperacionPendiente> deRemision(int remisionId) =>
      _operaciones.where((o) => o.remisionId == remisionId).toList();

  /// Adds [op] unless an equivalent one is already queued.
  static Future<void> encolar(OperacionPendiente op) async {
    if (_operaciones.any((o) => o.clave == op.clave)) return;
    _operaciones.add(op);
    await _persistir();
  }

  static Future<void> quitar(String id) async {
    _operaciones.removeWhere((o) => o.id == id);
    await _persistir();
  }

  static Future<void> _persistir() async {
    _notificar();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _clavePrefs,
        jsonEncode(_operaciones.map((o) => o.toJson()).toList()),
      );
    } catch (_) {
      // A failed write just means the queue lives in memory for this session;
      // the operations are still attempted on the next drain.
    }
  }

  static void _notificar() => pendientes.value = _operaciones.length;
}
