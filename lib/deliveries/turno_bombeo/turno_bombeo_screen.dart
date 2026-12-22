import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../operaciones/operaciones_service.dart';
import '../../operaciones/orden_trabajo_bombeo.dart';
import '../../operaciones/remision_tracking.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../../widgets/field_group.dart';
import '../../widgets/notification_bell_button.dart';
import '../detalle/delivery_detail_screen.dart';
import '../entregas_service.dart';
import 'abrir_turno_screen.dart';
import 'cerrar_turno_screen.dart';
import 'qr_scanner_screen.dart';
import 'turno_bombeo_service.dart';
import 'turno_bombeo_widgets.dart';

/// "Turno de bombeo" — Operador de Bomba-only tab, the digital version of
/// the paper orden de trabajo: open the day's turno (horómetro inicio), see
/// the remisiones dispatch linked to it, and close it (horómetro fin,
/// precio, recibo, encargado de obra).
class TurnoBombeoScreen extends StatefulWidget {
  const TurnoBombeoScreen({super.key});

  @override
  State<TurnoBombeoScreen> createState() => _TurnoBombeoScreenState();
}

class _TurnoBombeoScreenState extends State<TurnoBombeoScreen> {
  late Future<TurnoBombeoActual> _future;
  int? _abriendoRemisionId;
  int? _avanzandoManualId;
  bool _vinculando = false;

  @override
  void initState() {
    super.initState();
    _future = TurnoBombeoService.cargar();
  }

  Future<void> _refrescar() async {
    final future = TurnoBombeoService.cargar();
    setState(() => _future = future);
    try {
      await future;
    } catch (_) {
      // The FutureBuilder shows the error state.
    }
  }

  Future<void> _abrirTurno() async {
    final abierto = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (context) => const AbrirTurnoScreen()),
    );
    if (abierto == true) _refrescar();
  }

  Future<void> _cerrarTurno(TurnoBombeoActual actual) async {
    final cerrado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => CerrarTurnoScreen(
          turno: actual.turno!,
          remisiones: actual.remisiones,
        ),
      ),
    );
    if (cerrado == true) _refrescar();
  }

  Future<void> _abrirRemision(RemisionResumen r) async {
    setState(() => _abriendoRemisionId = r.id);
    try {
      final remision = await EntregasService.remisionPorId(r.id);
      if (!mounted) return;
      if (remision == null) {
        AppSnack.error(context, 'No se pudo cargar la remisión');
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => DeliveryDetailScreen(remision: remision),
        ),
      );
      // The m³ bombeados may have been captured in the detail.
      if (mounted) _refrescar();
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo cargar la remisión');
    } finally {
      if (mounted) setState(() => _abriendoRemisionId = null);
    }
  }

  /// Adds a manual trip to a "renta" turno — a folio + m³ the operator
  /// captures by hand (no real remisión exists). Created as "pendiente".
  Future<void> _agregarViaje(OrdenTrabajoBombeo turno) async {
    String folio = '';
    String metros = '';
    String observaciones = '';
    String? error;

    final resultado = await showDialog<(String, double, String?)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppColors.surfaceAlt(context),
          title: const Text('Agregar viaje'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  decoration: campoTurno(context, 'Folio del viaje'),
                  onChanged: (v) => folio = v,
                ),
                const SizedBox(height: 12),
                TextField(
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: campoTurno(context, 'Metros (m³)'),
                  onChanged: (v) => metros = v,
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: campoTurno(context, 'Observaciones (opcional)'),
                  onChanged: (v) => observaciones = v,
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    error!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                final f = folio.trim();
                final m = double.tryParse(metros.replaceAll(',', '.').trim());
                if (f.isEmpty) {
                  setDialogState(() => error = 'Captura el folio del viaje');
                  return;
                }
                if (m == null || m <= 0) {
                  setDialogState(() => error = 'Captura los m³ del viaje');
                  return;
                }
                final obs = observaciones.trim();
                Navigator.of(context).pop((f, m, obs.isEmpty ? null : obs));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.onAccent,
                elevation: 0,
              ),
              child: const Text(
                'Agregar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    if (resultado == null) return;

    try {
      final manual = await OperacionesService.crearRemisionManual(
        turno.id,
        folioManual: resultado.$1,
        metrosM3: resultado.$2,
        observaciones: resultado.$3,
      );
      if (!mounted) return;
      if (manual == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(context, 'Viaje agregado');
      _refrescar();
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo agregar el viaje');
    }
  }

  /// Advances a manual trip to its next hito (en_obra → descargando →
  /// completado; one at a time, in order).
  Future<void> _avanzarHitoManual(
    OrdenTrabajoBombeo turno,
    RemisionManual m,
  ) async {
    final siguiente = m.siguienteHito;
    if (siguiente == null) return;
    setState(() => _avanzandoManualId = m.id);
    try {
      final actualizado = await OperacionesService.avanzarHitoRemisionManual(
        turno.id,
        m.id,
        siguiente.evento,
      );
      if (!mounted) return;
      if (actualizado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(context, 'Viaje: ${siguiente.label}');
      _refrescar();
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo avanzar el viaje');
    } finally {
      if (mounted) setState(() => _avanzandoManualId = null);
    }
  }

  /// Links a remisión read in the field to an open turno, per the
  /// `vincular-remision` endpoint. The folio is obtained either by scanning
  /// its QR or typed by hand; it's then resolved via the exact-folio lookup,
  /// and when the remisión's pedido has more than one open turno the
  /// operator picks which one it goes to.
  Future<void> _vincularRemision(OrdenTrabajoBombeo turno) async {
    final folio = await _elegirFolio();
    if (folio == null || folio.isEmpty) return;

    setState(() => _vinculando = true);
    try {
      final remision = await OperacionesService.remisionPorFolio(folio);
      if (!mounted) return;
      if (remision == null) {
        AppSnack.error(context, 'No existe una remisión con el folio $folio');
        return;
      }

      var turnoDestino = turno.id;
      final pedidoId = remision.pedidoId;
      if (pedidoId != null) {
        final candidatos = await OperacionesService
            .turnosBombeoAbiertosPorPedido(pedidoId);
        if (!mounted) return;
        if (candidatos.length > 1) {
          final elegido = await _elegirTurno(candidatos);
          if (!mounted || elegido == null) return;
          turnoDestino = elegido;
        }
      }

      final vinculada = await OperacionesService.vincularRemision(
        turnoDestino,
        folioRemision: folio,
      );
      if (!mounted) return;
      if (vinculada == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      AppSnack.success(context, 'Remisión ${vinculada.folioRemision} vinculada');
      _refrescar();
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo vincular la remisión');
    } finally {
      if (mounted) setState(() => _vinculando = false);
    }
  }

  /// Asks how to read the remisión folio: scan its QR with the camera, or
  /// type it by hand. Returns the folio (or null if the operator cancels).
  Future<String?> _elegirFolio() async {
    final metodo = await showModalBottomSheet<_MetodoFolio>(
      context: context,
      backgroundColor: AppColors.surfaceAlt(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: const Text('Escanear código QR'),
              subtitle: const Text('Lee el folio con la cámara'),
              onTap: () =>
                  Navigator.of(context).pop(_MetodoFolio.qr),
            ),
            ListTile(
              leading: const Icon(Icons.keyboard_alt_outlined),
              title: const Text('Capturar folio manual'),
              subtitle: const Text('Escribe el folio a mano'),
              onTap: () => Navigator.of(context).pop(_MetodoFolio.manual),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

    if (metodo == null) return null;
    if (metodo == _MetodoFolio.manual) return _pedirFolio();

    if (!mounted) return null;
    return Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (context) => const QrScannerScreen()),
    );
  }

  /// Asks for the remisión folio typed by hand.
  Future<String?> _pedirFolio() {
    String folio = '';
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt(context),
        title: const Text('Vincular remisión'),
        content: TextField(
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: campoTurno(context, 'Folio de la remisión'),
          onChanged: (v) => folio = v,
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(folio.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              elevation: 0,
            ),
            child: const Text(
              'Buscar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// Lets the operator choose which open turno of the pedido a remisión is
  /// linked to (a pedido can have more than one open turno).
  Future<int?> _elegirTurno(List<OrdenTrabajoBombeo> turnos) {
    return showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: AppColors.surfaceAlt(context),
        title: const Text('¿A qué turno va esta remisión?'),
        children: [
          for (final t in turnos)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(t.id),
              child: Text(
                '${t.folio.isEmpty ? 'Turno #${t.id}' : t.folio}'
                '${t.vehiculoBombaNumeroUnidad == null ? '' : ' · ${t.vehiculoBombaNumeroUnidad}'}',
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return RefreshIndicator(
      onRefresh: _refrescar,
      color: AppColors.accent,
      child: FutureBuilder<TurnoBombeoActual>(
        future: _future,
        builder: (context, snapshot) {
          final loading = snapshot.connectionState != ConnectionState.done;
          final actual = snapshot.data;
          final turno = actual?.turno;

          String subtitulo;
          if (loading) {
            subtitulo = 'Cargando...';
          } else if (snapshot.hasError) {
            subtitulo = 'No se pudo cargar tu turno';
          } else if (turno == null) {
            subtitulo = 'Sin turno abierto';
          } else {
            subtitulo = 'Turno abierto · ${turno.folio}';
          }

          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              BottomNavBar.clearance(context) + 16,
            ),
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.accent.withValues(alpha: 0.18),
                    ),
                    child: const Icon(
                      Icons.timer_outlined,
                      color: AppColors.accent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Turno de bombeo',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: textColor,
                          ),
                        ),
                        Text(
                          subtitulo,
                          style: TextStyle(fontSize: 13, color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                  const NotificationBellButton(),
                ],
              ),
              const SizedBox(height: 20),
              if (loading)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snapshot.hasError)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Column(
                    children: [
                      Text(
                        snapshot.error is AuthException
                            ? (snapshot.error as AuthException).message
                            : 'No se pudo cargar tu turno',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: mutedColor),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _refrescar,
                        child: const Text('Reintentar'),
                      ),
                    ],
                  ),
                )
              else if (turno == null)
                SinTurnoCard(onAbrir: _abrirTurno)
              else ...[
                TurnoActivoCard(
                  turno: turno,
                  remisionesLigadas:
                      actual!.remisiones.length +
                      actual.remisionesManuales.length,
                ),
                const SizedBox(height: 24),
                if (turno.esRenta) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Viajes (renta)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _agregarViaje(turno),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Agregar viaje'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (actual.remisionesManuales.isEmpty)
                    Text(
                      'Aún no hay viajes. Captura cada viaje a mano: el volumen por cobrar se suma al cerrar el turno.',
                      style: TextStyle(fontSize: 13.5, color: mutedColor),
                    )
                  else
                    FieldGroup(
                      expand: true,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (index, m)
                              in actual.remisionesManuales.indexed) ...[
                            if (index > 0)
                              Divider(
                                height: 1,
                                color: AppColors.border(context),
                              ),
                            TurnoRemisionManualTile(
                              remision: m,
                              avanzando: _avanzandoManualId == m.id,
                              onAvanzar: () => _avanzarHitoManual(turno, m),
                            ),
                          ],
                        ],
                      ),
                    ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Remisiones del turno',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _vinculando
                            ? null
                            : () => _vincularRemision(turno),
                        icon: const Icon(Icons.qr_code_scanner, size: 18),
                        label: const Text('Vincular remisión'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (actual.remisiones.isEmpty)
                    Text(
                      'Aún no hay remisiones ligadas a este turno. Víncula el folio leído en campo o pide en planta que las ligue al crearlas.',
                      style: TextStyle(fontSize: 13.5, color: mutedColor),
                    )
                  else
                    FieldGroup(
                      expand: true,
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final (index, r)
                              in actual.remisiones.indexed) ...[
                            if (index > 0)
                              Divider(
                                height: 1,
                                color: AppColors.border(context),
                              ),
                            TurnoRemisionTile(
                              remision: r,
                              abriendo: _abriendoRemisionId == r.id,
                              onTap: () => _abrirRemision(r),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _cerrarTurno(actual),
                    icon: const Icon(Icons.stop_circle_outlined),
                    label: const Text(
                      'Cerrar turno',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(
                        color: AppColors.border(context, alpha: 0.3),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

/// How the operator chose to read a remisión folio when linking it.
enum _MetodoFolio { qr, manual }
