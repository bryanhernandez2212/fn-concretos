import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../auth/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../asesor_comercial_service.dart';
import '../asesor_comercial_widgets.dart';
import '../pedidos/pedido_asesor_detail_screen.dart';
import 'convertir_pedido_sheet.dart';
import 'cotizacion.dart';
import 'cotizacion_form_screen.dart';

/// "Nuevo" screen reached from the Cotizaciones tab's "+", mirroring the web's
/// two-apartado creation page: a **Cotización** tab (the usual stepper form,
/// see [CotizacionFormScreen]) and a **Pedido** tab that shows that very same
/// full form — plus a "Buscar cotización" button on top to load an existing
/// cotización into it and a "Crear pedido" action at the end that saves the
/// cotización and immediately turns it into a pedido.
class NuevaCotizacionScreen extends StatelessWidget {
  const NuevaCotizacionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Nuevo'),
          backgroundColor: AppColors.surfaceAlt(context),
          foregroundColor: textColor,
          elevation: 0,
          bottom: TabBar(
            indicatorColor: AppColors.accent,
            labelColor: AppColors.accentFg(context),
            unselectedLabelColor: textColor,
            tabs: const [
              Tab(text: 'Cotización'),
              Tab(text: 'Pedido'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            CotizacionFormScreen(embebido: true),
            _PedidoDesdeCotizacionTab(),
          ],
        ),
      ),
    );
  }
}

/// The **Pedido** tab: the full cotización form ([CotizacionFormScreen], the
/// same one the Cotización tab shows) with two extras — a "Buscar cotización"
/// button on top (opens [_BuscadorCotizacionSheet] and loads the picked
/// cotización into the form, all its data autofilled) and a "Crear pedido"
/// final action that saves the cotización and then converts it via the shared
/// [mostrarConvertirPedidoSheet].
class _PedidoDesdeCotizacionTab extends StatefulWidget {
  const _PedidoDesdeCotizacionTab();

  @override
  State<_PedidoDesdeCotizacionTab> createState() =>
      _PedidoDesdeCotizacionTabState();
}

class _PedidoDesdeCotizacionTabState extends State<_PedidoDesdeCotizacionTab> {
  /// The cotización currently loaded in the form (null = building one from
  /// scratch, e.g. a brand-new cotización turned straight into a pedido).
  Cotizacion? _cotizacion;

  /// Bumped whenever a new cotización is loaded so the embedded form re-runs
  /// its `initState` and repopulates every field from the new data.
  int _revision = 0;

  Future<void> _buscar() async {
    final seleccionada = await showModalBottomSheet<Cotizacion>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surfaceAlt(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => const _BuscadorCotizacionSheet(),
    );
    if (seleccionada == null || !mounted) return;
    // The list row is enough to show, but re-read the full cotización so the
    // form gets every field (asesor, contacto, planta…) — best-effort, falling
    // back to the row if the detail call fails.
    Cotizacion cargada = seleccionada;
    try {
      cargada = await AsesorComercialService.obtenerCotizacion(seleccionada.id);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _cotizacion = cargada;
      _revision++;
    });
  }

  /// Invoked by the form once the cotización is saved ("Guardar y luego
  /// convertir"): re-reads the updated cotización, makes sure it's `listo`,
  /// then opens the conversion sheet and lands on the new pedido.
  Future<void> _crearPedido(Cotizacion cotizacion) async {
    Cotizacion actual = cotizacion;
    try {
      actual = await AsesorComercialService.obtenerCotizacion(cotizacion.id);
    } catch (_) {
      // Best-effort — fall back to the cotización the form just saved.
    }
    if (!mounted) return;

    // The backend only converts a `listo` cotización (same gate as the detail
    // screen's own button); mark it ready first so "Crear pedido" always works.
    if (actual.estatus == 'negociacion') {
      try {
        await AsesorComercialService.actualizarEstatusCotizacion(
          actual.id,
          estatus: 'listo',
        );
      } catch (_) {
        // Best-effort — if this fails the conversion below surfaces the error.
      }
      if (!mounted) return;
    }

    final resultado = await mostrarConvertirPedidoSheet(context, actual);
    if (resultado == null || !mounted) return;
    final aviso = resultado.avisoAnticipo;
    if (aviso != null) {
      AppSnack.error(context, aviso);
    } else {
      AppSnack.success(context, 'Pedido ${resultado.pedido.folio} generado');
    }
    // Like the cotización detail screen: land on the new pedido, and let the
    // host list know something changed so it refreshes.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (context) => PedidoAsesorDetailScreen(pedido: resultado.pedido),
      ),
      result: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return CotizacionFormScreen(
      key: ValueKey(_revision),
      embebido: true,
      cotizacion: _cotizacion,
      onBuscarCotizacion: _buscar,
      onCrearPedido: _crearPedido,
    );
  }
}

/// Modal search over this advisor's cotizaciones (folio / cliente / obra +
/// optional fecha), mirroring the web's "Buscar cotización". Pops with the
/// picked cotización so the caller can autofill its form with it.
class _BuscadorCotizacionSheet extends StatefulWidget {
  const _BuscadorCotizacionSheet();

  @override
  State<_BuscadorCotizacionSheet> createState() =>
      _BuscadorCotizacionSheetState();
}

class _BuscadorCotizacionSheetState extends State<_BuscadorCotizacionSheet> {
  final _busquedaController = TextEditingController();
  DateTime? _fecha;
  late Future<List<Cotizacion>> _future;

  @override
  void initState() {
    super.initState();
    _future = _cargar();
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  Future<List<Cotizacion>> _cargar() async {
    final asesor = await AsesorComercialService.miAsesor();
    if (asesor == null) {
      throw AuthException(
        'No se encontró un asesor comercial vinculado a esta cuenta',
      );
    }
    final cotizaciones = await AsesorComercialService.misCotizaciones(
      asesorId: asesor.id,
    );
    cotizaciones.sort((a, b) => b.id.compareTo(a.id));
    return cotizaciones;
  }

  void _refresh() => setState(() => _future = _cargar());

  Future<void> _pickFecha() async {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _fecha ?? hoy,
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy,
      locale: const Locale('es'),
      builder: (context, child) {
        final base = Theme.of(context);
        return Theme(
          data: base.copyWith(
            colorScheme: base.colorScheme.copyWith(
              primary: AppColors.accent,
              onPrimary: Colors.black,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _fecha = DateUtils.dateOnly(picked));
  }

  DateTime? _fechaCotizacion(Cotizacion c) {
    final raw = c.createdAt ?? c.fechaSuministroEstimada;
    return raw == null ? null : DateTime.tryParse(raw);
  }

  bool _coincideBusqueda(Cotizacion c) {
    final q = _busquedaController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final coincide =
          c.folio.toLowerCase().contains(q) ||
          c.clienteNombre.toLowerCase().contains(q) ||
          (c.obraNombre?.toLowerCase().contains(q) ?? false);
      if (!coincide) return false;
    }
    final fecha = _fecha;
    if (fecha != null) {
      final fechaCot = _fechaCotizacion(c);
      if (fechaCot == null || !DateUtils.isSameDay(fechaCot, fecha)) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final cardColor = AppColors.card(context);
    final borderColor = AppColors.border(context, alpha: 0.08);
    final fillColor = AppColors.border(context, alpha: 0.06);
    final fechaLabel = _fecha == null
        ? 'Fecha'
        : DateFormat("d 'de' MMM", 'es').format(_fecha!);

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.88,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: borderColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Text(
              'Buscar cotización',
              style: TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Text(
              'Selecciona una cotización para cargar todos sus datos.',
              style: TextStyle(fontSize: 13, color: mutedColor),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: TextField(
              controller: _busquedaController,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: textColor),
              decoration: InputDecoration(
                hintText: 'Folio, cliente u obra',
                hintStyle: TextStyle(color: mutedColor),
                prefixIcon: Icon(Icons.search, color: mutedColor),
                suffixIcon: _busquedaController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.close, color: mutedColor),
                        onPressed: () => setState(_busquedaController.clear),
                      ),
                filled: true,
                fillColor: fillColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: AppColors.accentFg(context),
                    width: 1.5,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Row(
              children: [
                FilterChip(
                  avatar: Icon(
                    Icons.event_outlined,
                    size: 18,
                    color: _fecha == null
                        ? mutedColor
                        : AppColors.accentFg(context),
                  ),
                  label: Text(fechaLabel),
                  selected: _fecha != null,
                  onSelected: (_) => _pickFecha(),
                  selectedColor: AppColors.accent.withValues(alpha: 0.18),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: _fecha == null
                        ? textColor
                        : AppColors.accentFg(context),
                  ),
                  backgroundColor: fillColor,
                  side: BorderSide.none,
                ),
                if (_fecha != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    icon: Icon(Icons.close, size: 18, color: mutedColor),
                    tooltip: 'Quitar fecha',
                    onPressed: () => setState(() => _fecha = null),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: FutureBuilder<List<Cotizacion>>(
              future: _future,
              builder: (context, snapshot) {
                final cargando =
                    snapshot.connectionState != ConnectionState.done;
                final cotizaciones = snapshot.data ?? const <Cotizacion>[];
                final visibles = cotizaciones.where(_coincideBusqueda).toList();

                if (cargando) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: ErrorState(
                      message: snapshot.error is AuthException
                          ? (snapshot.error as AuthException).message
                          : 'No se pudieron cargar las cotizaciones',
                      onRetry: _refresh,
                      cardColor: cardColor,
                      borderColor: borderColor,
                      mutedColor: mutedColor,
                    ),
                  );
                }
                if (visibles.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: EmptyState(
                      message: cotizaciones.isEmpty
                          ? 'Aún no tienes cotizaciones para convertir en pedido'
                          : 'No hay cotizaciones que coincidan con la búsqueda',
                      icon: Icons.receipt_long_outlined,
                      cardColor: cardColor,
                      borderColor: borderColor,
                      mutedColor: mutedColor,
                    ),
                  );
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                  children: [
                    for (final cotizacion in visibles) ...[
                      CotizacionCard(
                        cotizacion: cotizacion,
                        cardColor: cardColor,
                        borderColor: borderColor,
                        textColor: textColor,
                        mutedColor: mutedColor,
                        onTap: () => Navigator.of(context).pop(cotizacion),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
