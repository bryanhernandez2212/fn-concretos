import 'dart:async';

import 'package:flutter/material.dart';
import '../../administracion/administracion_service.dart';
import '../../auth/roles.dart';
import '../../auth/auth_service.dart';
import '../../comercial/comercial_service.dart';
import '../../offline/cola_offline.dart';
import '../../offline/sincronizador_offline.dart';
import '../../operaciones/evidencia.dart';
import '../../operaciones/operaciones_service.dart';
import '../../operaciones/rastreo_gps.dart';
import '../../operaciones/remision_tracking.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/contacto_card.dart';
import '../../widgets/evidencia_viewer_screen.dart';
import '../../widgets/field_group.dart';
import 'delivery_detail_sections.dart';
import 'delivery_detail_widgets.dart';
import '../evidencias/delivery_photo_screen.dart';
import '../evidencias/evidencia_fotos_screen.dart';
import '../pruebas_campo/dosificacion_screen.dart';
import '../pruebas_campo/prueba_concreto_screen.dart';
import '../remision.dart';
import '../navegacion/route_navigation_screen.dart';
import '../evidencias/signature_screen.dart';

/// `GET /remisiones/{id}/firma` can come back with more than one record
/// despite the backend supposedly rejecting a second firma (e.g. leftover
/// seed/test data alongside a real one) — pick whichever has the latest
/// `fechaHoraFirma` rather than blindly trusting array order.
FirmaResponse? _firmaMasReciente(List<FirmaResponse>? firmas) {
  if (firmas == null || firmas.isEmpty) return null;
  return firmas.reduce((a, b) {
    final fechaA = DateTime.tryParse(a.fechaHoraFirma ?? '');
    final fechaB = DateTime.tryParse(b.fechaHoraFirma ?? '');
    if (fechaA == null) return b;
    if (fechaB == null) return a;
    return fechaB.isAfter(fechaA) ? b : a;
  });
}

/// Detail view for a single Remisión: summary, the real 7-step hito stepper
/// (fetched/advanced via `OperacionesService`, only when a Remisión already
/// exists) and entry points to firma digital / foto de evidencia (still
/// mock — see `vistas.md`) plus, for Operador de Bomba, dosificación and
/// prueba de concreto fresco.
class DeliveryDetailScreen extends StatefulWidget {
  final Remision remision;

  const DeliveryDetailScreen({super.key, required this.remision});

  @override
  State<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends State<DeliveryDetailScreen> {
  /// Null when there's no real Remisión yet (nothing to fetch/operate on).
  Future<RemisionResumen?>? _detalleFuture;
  RemisionResumen? _detalleOverride;
  bool _avanzando = false;

  /// `widget.remision`'s pedido-level totals (solicitado/entregado/pendiente)
  /// are a snapshot from whenever "Mis entregas del día" first loaded — once
  /// this remisión gets firmada, the backend recalculates them server-side
  /// (see `SummaryCard`'s "Pedido total"/"m³ entregados"/"m³ pendientes"), so
  /// this holds a refreshed copy rather than showing stale numbers until the
  /// driver backs out and re-enters the list.
  Remision? _remisionOverride;

  Remision get _remision => _remisionOverride ?? widget.remision;

  /// Whether the remisión has been firmada — `RemisionResponse` has no
  /// boolean flag for it, so this is derived from whether `GET
  /// /remisiones/{id}/firma` comes back non-empty.
  Future<List<FirmaResponse>>? _firmasFuture;

  /// How many fotos/evidencia are already attached (`GET
  /// /remisiones/{id}/archivos`) — same "no boolean flag, derive from the
  /// list" situation as firmas.
  Future<List<ArchivoResponse>>? _archivosFuture;

  /// Which medium tracks this unit — shown above "Iniciar ruta" so the
  /// driver knows whether their phone is the one reporting position.
  Future<RastreoRemision>? _rastreoFuture;

  /// Operador de bomba name lookups, memoized per idEmpleado so rebuilds
  /// don't refetch. Best-effort: null on failure, and the card shows the id.
  final _nombresEmpleado = <int, Future<String?>>{};

  Future<String?> _nombreEmpleado(int id) => _nombresEmpleado.putIfAbsent(
    id,
    () async {
      try {
        return (await AdministracionService.obtenerEmpleado(id)).nombreCompleto;
      } catch (_) {
        return null;
      }
    },
  );

  @override
  void initState() {
    super.initState();
    ColaOffline.pendientes.addListener(_alCambiarCola);
    SincronizadorOffline.cambios.addListener(_alSincronizar);

    final remisionId = widget.remision.remisionId;
    if (remisionId != null) {
      _detalleFuture = OperacionesService.remisionDetalle(remisionId);
      _firmasFuture = OperacionesService.firmasPorRemision(remisionId);
      _archivosFuture = OperacionesService.archivosPorRemision(remisionId);
      _rastreoFuture = RastreoGpsService.paraRemision(remisionId);
      _seguirDetalle(_detalleFuture!);
      // Try to flush anything a previous session left queued.
      unawaited(SincronizadorOffline.drenar());
    }
  }

  @override
  void dispose() {
    ColaOffline.pendientes.removeListener(_alCambiarCola);
    SincronizadorOffline.cambios.removeListener(_alSincronizar);
    super.dispose();
  }

  /// Mirrors [future]'s result into [_detalleOverride] on success, leaving the
  /// previous one in place on failure (so a refresh that fails while offline
  /// doesn't blank out the hito state the screen was already showing).
  void _seguirDetalle(Future<RemisionResumen?> future) {
    unawaited(
      future.then(
        (detalle) {
          if (mounted) setState(() => _detalleOverride = detalle);
        },
        onError: (Object _, StackTrace _) {},
      ),
    );
  }

  void _alCambiarCola() {
    if (mounted) setState(() {});
  }

  /// Once the queue for this remisión drains (hitos, evidencias or firma),
  /// re-fetch the server state — the optimistic detail shown while offline is
  /// replaced by the real (server-stamped) one.
  void _alSincronizar() {
    if (!mounted) return;
    final remisionId = widget.remision.remisionId;
    if (remisionId == null) return;
    if (ColaOffline.deRemision(remisionId).isNotEmpty) return;
    _refrescarDetalle();
    _refrescarFirmas();
    _refrescarArchivos();
  }

  void _refrescarFirmas() {
    final remisionId = widget.remision.remisionId;
    if (remisionId == null || !mounted) return;
    setState(() {
      _firmasFuture = OperacionesService.firmasPorRemision(remisionId);
    });
  }

  /// Pulls the pedido's just-recalculated entregado/pendiente after firmar
  /// (see `_remisionOverride`). Best-effort: if this fails the driver still
  /// sees the pre-firma numbers, which is a stale display, not a broken
  /// action — the firma itself already succeeded.
  Future<void> _refrescarPedido() async {
    try {
      final pedido = await ComercialService.obtenerPedido(_remision.pedidoId);
      if (!mounted) return;
      setState(() {
        _remisionOverride = _remision.copyWith(
          volumenPedidoEntregado: pedido.volumenEntregadoM3,
          volumenPedidoPendiente: pedido.volumenPendienteM3,
        );
      });
    } on AuthException {
      // Ignored — see doc comment above.
    }
  }

  void _refrescarArchivos() {
    final remisionId = widget.remision.remisionId;
    if (remisionId == null || !mounted) return;
    setState(() {
      _archivosFuture = OperacionesService.archivosPorRemision(remisionId);
    });
  }

  /// Re-fetches after returning from `RouteNavigationScreen` — that screen
  /// registers `salioPlanta`/`enObra` on its own (guidance start / SDK
  /// arrival geofence), so the status this screen is showing is stale by
  /// the time the driver comes back to it.
  void _refrescarDetalle() {
    final remisionId = widget.remision.remisionId;
    if (remisionId == null || !mounted) return;
    final future = OperacionesService.remisionDetalle(remisionId);
    setState(() {
      _detalleFuture = future;
    });
    _seguirDetalle(future);
  }

  /// Whether the remisión has genuinely reached [objetivo] or a later step
  /// in its `HitoEntrega.secuencia`. A blank/unrecognized `estatus` (nothing
  /// registered yet, or `con_atraso`/`con_incidencia`) never counts as
  /// having reached it — only a confirmed, recognized hito does.
  bool _hitoAlcanzado(RemisionResumen? detalle, HitoEntrega objetivo) {
    if (detalle == null) return false;
    final current = HitoEntrega.fromBackendValue(
      detalle.estatus,
      soloBomba: detalle.esSoloBomba,
    );
    if (current == null) return false;
    final secuencia = HitoEntrega.secuencia(soloBomba: detalle.esSoloBomba);
    return secuencia.indexOf(current) >= secuencia.indexOf(objetivo);
  }

  /// True only once the delivery is genuinely done: hito reached
  /// "descargando" or "entregado" *and* both firma and evidencia are
  /// already on file. Reaching "en obra" alone used to be enough to hide
  /// "Iniciar ruta"/"Regresar a la ruta", but that's wrong — the driver may
  /// still need the map for reference (or backed out of
  /// `RouteNavigationScreen` before actually finishing) anywhere between
  /// salida de planta and the truck being fully unloaded and signed for, so
  /// the button has to stay reachable through all of that, not just until
  /// arrival.
  bool _entregaCompleta(
    RemisionResumen? detalle,
    List<FirmaResponse>? firmas,
    List<ArchivoResponse>? archivos,
  ) {
    if (!_hitoAlcanzado(detalle, HitoEntrega.descargando)) return false;
    final firmada = _firmaMasReciente(firmas) != null;
    final tieneEvidencia = (archivos ?? const <ArchivoResponse>[]).any(
      (a) => a.tipoArchivo == 'foto_evidencia',
    );
    return firmada && tieneEvidencia;
  }

  /// "Iniciar ruta"/"Regresar a la ruta" only makes sense once the truck is
  /// actually being loaded — while the pedido is merely "programado" there's
  /// no `horaCarga` yet, so there's nothing to navigate to/from. Gating on
  /// `horaCarga` directly (rather than the derived hito) matches what
  /// "cargando en planta" actually means on the backend, since a blank
  /// `estatus` also resolves to `cargandoPlanta` (see
  /// `HitoEntrega.fromBackendValue`) even before `horaCarga` is set.
  ///
  /// A solo-bomba remisión never loads at planta, so it never gets a
  /// `horaCarga` — its route is available from the start, and starting it
  /// is what registers its first hito (`salio_planta`).
  bool _puedeIniciarRuta(
    RemisionResumen? detalle,
    List<FirmaResponse>? firmas,
    List<ArchivoResponse>? archivos,
  ) =>
      detalle != null &&
      (detalle.horaCarga != null || detalle.esSoloBomba) &&
      !_entregaCompleta(detalle, firmas, archivos);

  Future<void> _avanzarHito(HitoEntrega next, RemisionResumen actual) async {
    final remisionId = widget.remision.remisionId;
    if (remisionId == null || _avanzando) return;

    // On a remisión with bomba, `entregado` is also the end of bombeo, so
    // the m³ bombeados get captured right here (optional; cancel aborts).
    double? metrosBombeados;
    if (next == HitoEntrega.entregado && actual.vehiculoBombaId != null) {
      final captura = await showDialog<({double? metros})>(
        context: context,
        builder: (context) => const MetrosBombeadosDialog(),
      );
      if (captura == null || !mounted) return;
      metrosBombeados = captura.metros;
    }

    setState(() => _avanzando = true);
    try {
      final resultado = await SincronizadorOffline.avanzarHito(
        remisionId,
        next.backendValue,
        metrosBombeados: metrosBombeados,
      );
      if (!mounted) return;
      if (resultado.pendiente) {
        // No connection: show the hito locally right away; the sync engine
        // sends it as soon as the network is back.
        setState(() => _detalleOverride = actual.conEstatus(next.backendValue));
        AppSnack.info(
          context,
          'Sin conexión: el hito se enviará automáticamente',
        );
      } else {
        setState(() => _detalleOverride = resultado.remision);
      }
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _avanzando = false);
    }
  }

  void _abrirRuta() {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (context) => RouteNavigationScreen(remision: _remision),
          ),
        )
        .then((_) => _refrescarDetalle());
  }

  Future<void> _abrirFirma(FirmaResponse? firma) async {
    final remision = _remision;
    // Backend blocks re-firmar (409) since it would double-count entregado
    // volume on the pedido — once firmada, tapping views the firma instead of
    // reopening SignatureScreen.
    if (firma != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => EvidenciaViewerScreen(
            url: firma.firmaDigitalUrl,
            label: 'Firma digital',
          ),
          fullscreenDialog: true,
        ),
      );
      return;
    }
    final firmada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => SignatureScreen(
          remisionId: remision.remisionId!,
          remisionFolio: remision.folio,
        ),
      ),
    );
    if (firmada == true) {
      _refrescarFirmas();
      _refrescarPedido();
    }
  }

  Future<void> _abrirEvidencia(List<ArchivoResponse> archivos) async {
    final remision = _remision;
    // Once evidencia exists, this row is view-only — mirrors the firma
    // pattern (tapping views instead of reopening the capture screen), since
    // the backend has no concept of "replacing" a saved photo.
    if (archivos.isNotEmpty) {
      if (archivos.length == 1) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => EvidenciaViewerScreen(
              url: archivos.first.archivoUrl,
              label: 'Evidencia de entrega',
            ),
            fullscreenDialog: true,
          ),
        );
      } else {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => EvidenciaFotosScreen(
              remisionFolio: remision.folio,
              archivos: archivos,
            ),
          ),
        );
      }
      return;
    }
    final guardado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => DeliveryPhotoScreen(
          remisionId: remision.remisionId!,
          remisionFolio: remision.folio,
        ),
      ),
    );
    if (guardado == true) _refrescarArchivos();
  }

  void _abrirDosificacion() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) =>
            DosificacionScreen(remisionFolio: _remision.folio),
      ),
    );
  }

  void _abrirPruebaConcreto() {
    final remision = _remision;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => PruebaConcretoScreen(remision: remision),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final remision = _remision;
    final textColor = isDark ? Colors.white : Colors.black87;
    final mutedColor = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.55,
    );
    final cardColor = isDark ? const Color(0xFF141414) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.12);
    final puedeOperar = AuthService.permisos.contains(permisoOperarRemisiones);

    return Scaffold(
      appBar: AppBar(
        title: FutureBuilder<RemisionResumen?>(
          future: _detalleFuture,
          builder: (context, snapshot) {
            final detalle = _detalleOverride ?? snapshot.data;
            if (detalle == null || detalle.folioRemision.isEmpty) {
              return Text(
                remision.folio,
                style: const TextStyle(fontSize: 12),
                overflow: TextOverflow.ellipsis,
              );
            }
            // Pedido folio (what EntregasService built the list from) next
            // to the real folioRemision (only known once the Remisión
            // detail loads) — same "Programado" vs. real-data distinction
            // as the rest of this screen.
            return Text(
              '${remision.folio} · ${detalle.folioRemision}',
              style: const TextStyle(fontSize: 16),
              overflow: TextOverflow.ellipsis,
            );
          },
        ),
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        foregroundColor: isDark ? Colors.white : Colors.black,
        elevation: 0,
      ),
      body: SafeArea(
        child: ScrollConfiguration(
          // This screen loads its sections (detalle/firma/evidencia) from
          // three independent Futures that resolve at different times,
          // each capable of changing the list's total content height right
          // as it's loading. If that happens right as the user reverses
          // scroll direction near the end, the platform's overscroll
          // effect (elastic bounce on iOS, the stretch effect on Android)
          // fights the changing extent and produces a visible spring/
          // wobble correction. Disabling it entirely removes that.
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: false),
          child: ListView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              FutureBuilder<RemisionResumen?>(
                future: _detalleFuture,
                builder: (context, snapshot) {
                  final detalle = _detalleOverride ?? snapshot.data;
                  return SummaryCard(
                    remision: remision,
                    folioRemision: detalle?.folioRemision,
                    cardColor: cardColor,
                    borderColor: borderColor,
                    textColor: textColor,
                    mutedColor: mutedColor,
                  );
                },
              ),
              FutureBuilder<RemisionResumen?>(
                future: _detalleFuture,
                builder: (context, snapshot) {
                  final detalle = _detalleOverride ?? snapshot.data;
                  if (detalle == null || detalle.vehiculoBombaId == null) {
                    return const SizedBox.shrink();
                  }
                  final conductorBombaId = detalle.conductorBombaId;
                  return Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: FutureBuilder<String?>(
                      future: conductorBombaId == null
                          ? null
                          : _nombreEmpleado(conductorBombaId),
                      builder: (context, nombreSnap) => BombeoInfoCard(
                        unidad: detalle.vehiculoBombaNumeroUnidad,
                        vehiculoBombaId: detalle.vehiculoBombaId,
                        conductorBombaId: conductorBombaId,
                        operadorNombre: nombreSnap.data,
                        horaInicioBombeo: detalle.horaInicioBombeo,
                        metrosABombear: detalle.volumen,
                        metrosBombeados: detalle.metrosBombeados,
                        cardColor: cardColor,
                        borderColor: borderColor,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
                    ),
                  );
                },
              ),
              if (remision.contactoNombre != null &&
                  remision.contactoNombre!.isNotEmpty) ...[
                const SizedBox(height: 16),
                ContactoCard(
                  nombre: remision.contactoNombre!,
                  cargo: remision.contactoCargo,
                  telefono: remision.telefono,
                  cardColor: cardColor,
                  borderColor: borderColor,
                  textColor: textColor,
                  mutedColor: mutedColor,
                ),
              ],
              const SizedBox(height: 24),
              FutureBuilder<RemisionResumen?>(
                future: _detalleFuture,
                builder: (context, detalleSnap) {
                  final detalle = _detalleOverride ?? detalleSnap.data;
                  return FutureBuilder<List<FirmaResponse>>(
                    future: _firmasFuture,
                    builder: (context, firmaSnap) {
                      return FutureBuilder<List<ArchivoResponse>>(
                        future: _archivosFuture,
                        builder: (context, archivoSnap) {
                          if (!_puedeIniciarRuta(
                            detalle,
                            firmaSnap.data,
                            archivoSnap.data,
                          )) {
                            return const SizedBox.shrink();
                          }
                          // Once the truck has already left planta at least
                          // once (any hito past cargandoPlanta), this isn't
                          // really "starting" a route anymore — the driver
                          // is coming back to an in-progress delivery, e.g.
                          // after backing out of RouteNavigationScreen
                          // before arriving.
                          final current = HitoEntrega.fromBackendValue(
                            detalle!.estatus,
                            soloBomba: detalle.esSoloBomba,
                          );
                          final yaInicio =
                              current != null &&
                              current != HitoEntrega.cargandoPlanta;

                          return FutureBuilder<RastreoRemision>(
                            future: _rastreoFuture,
                            builder: (context, rastreoSnap) => RouteSection(
                              yaInicio: yaInicio,
                              textColor: textColor,
                              onPressed: _abrirRuta,
                              origenGps: rastreoSnap.data?.origen,
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
              if (remision.remisionId != null && puedeOperar) ...[
                const SizedBox(height: 28),
                DeliverySectionTitle(
                  title: 'Avanzar hito de entrega',
                  textColor: textColor,
                ),
                const SizedBox(height: 14),
                if (ColaOffline.deRemision(remision.remisionId!).isNotEmpty) ...[
                  SyncPendienteBanner(
                    cantidad: ColaOffline.deRemision(remision.remisionId!).length,
                    borderColor: borderColor,
                    textColor: textColor,
                  ),
                  const SizedBox(height: 14),
                ],
                FutureBuilder<RemisionResumen?>(
                  future: _detalleFuture,
                  builder: (context, snapshot) {
                    // Prefer the latest known detail (kept across an offline
                    // re-fetch) over the in-flight/errored one, so the stepper
                    // stays usable while offline.
                    final detalle = _detalleOverride ?? snapshot.data;
                    if (detalle == null) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: CircularProgressIndicator(),
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        final error = snapshot.error;
                        return Text(
                          error is AuthException
                              ? error.message
                              : 'No se pudo cargar el estatus de la remisión',
                          style: TextStyle(color: mutedColor),
                        );
                      }
                      return const SizedBox.shrink();
                    }

                    return HitoStepperSection(
                      detalle: detalle,
                      avanzando: _avanzando,
                      onAvanzar: (next) => _avanzarHito(next, detalle),
                      cardColor: cardColor,
                      borderColor: borderColor,
                      textColor: textColor,
                      mutedColor: mutedColor,
                    );
                  },
                ),
              ],
              const SizedBox(height: 28),
              DeliverySectionTitle(
                title: 'Evidencia de entrega',
                textColor: textColor,
              ),
              const SizedBox(height: 14),
              FieldGroup(
                cardColor: cardColor,
                borderColor: borderColor,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    FutureBuilder<RemisionResumen?>(
                      future: _detalleFuture,
                      builder: (context, snapshot) {
                        final detalle = _detalleOverride ?? snapshot.data;
                        // Without a Remisión or the permission to operate on
                        // it, these rows have nothing to do at all, so they
                        // stay hidden. Once that's satisfied, they stay
                        // visible but disabled until the truck has actually
                        // started unloading at the obra — showing them
                        // enabled earlier would let a driver sign off on a
                        // delivery that hasn't happened yet.
                        if (remision.remisionId == null || !puedeOperar) {
                          return const SizedBox.shrink();
                        }
                        final habilitado = _hitoAlcanzado(
                          detalle,
                          HitoEntrega.descargando,
                        );
                        return Column(
                          children: [
                            FutureBuilder<List<FirmaResponse>>(
                              future: _firmasFuture,
                              builder: (context, snapshot) {
                                final firma = _firmaMasReciente(snapshot.data);
                                return FirmaActionRow(
                                  firma: firma,
                                  habilitado: habilitado,
                                  onTap: () => _abrirFirma(firma),
                                  textColor: textColor,
                                  mutedColor: mutedColor,
                                );
                              },
                            ),
                            Divider(height: 1, color: borderColor),
                            FutureBuilder<List<ArchivoResponse>>(
                              future: _archivosFuture,
                              builder: (context, snapshot) {
                                // GET /remisiones/{id}/archivos returns every
                                // archivo attached to the remisión regardless
                                // of type — e.g. it can also include the
                                // remisión's own PDF waybill generated by
                                // planta/producción, which isn't a photo and
                                // has no real image to render. Only
                                // count/show what this screen itself uploads.
                                final archivos =
                                    (snapshot.data ?? const <ArchivoResponse>[])
                                        .where(
                                          (a) =>
                                              a.tipoArchivo == 'foto_evidencia',
                                        )
                                        .toList();
                                return EvidenciaActionRow(
                                  archivos: archivos,
                                  habilitado: habilitado,
                                  onTap: () => _abrirEvidencia(archivos),
                                  textColor: textColor,
                                  mutedColor: mutedColor,
                                );
                              },
                            ),
                            Divider(height: 1, color: borderColor),
                          ],
                        );
                      },
                    ),
                    if (esOperadorDeBomba(AuthService.rol))
                      OperadorBombaRows(
                        mostrarPrueba:
                            remision.remisionId != null && puedeOperar,
                        onDosificacion: _abrirDosificacion,
                        onPruebaConcreto: _abrirPruebaConcreto,
                        borderColor: borderColor,
                        textColor: textColor,
                        mutedColor: mutedColor,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
