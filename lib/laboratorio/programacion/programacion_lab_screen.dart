import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../jefe_planta/jefe_planta_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../jefe_planta/programacion/programacion_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../../widgets/field_group.dart';
import '../../widgets/header_icon_button.dart';

/// Read-only "Programación" tab for the Laboratorio role.
///
/// Mirrors the web's `/ventas/programacion-previa` rule: Laboratorio only
/// reads `GET /programacion-produccion` and never exposes create, edit,
/// approve, or cancel controls (which require `programacion.gestionar`).
class ProgramacionLabScreen extends StatefulWidget {
  const ProgramacionLabScreen({super.key});

  @override
  State<ProgramacionLabScreen> createState() => _ProgramacionLabScreenState();
}

class _ProgramacionLabScreenState extends State<ProgramacionLabScreen> {
  late DateTime _dia;
  late List<DateTime> _dias;
  late Future<List<ProgramacionPedido>> _future;
  ContextoPlanta? _contexto;
  bool _soloMiPlanta = false;
  List<Dosificador> _dosificadores = const [];

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final hoy = DateTime(n.year, n.month, n.day);
    _dia = hoy;
    _dias = [for (var i = -1; i < 8; i++) hoy.add(Duration(days: i))];
    _cargar();
  }

  void _cargar() {
    final contextoFuture = JefePlantaService.contexto().then((c) {
      if (mounted && _contexto == null) {
        setState(() {
          _contexto = c;
          if (c.miPlantaId != null) _soloMiPlanta = true;
        });
      }
      if (_dosificadores.isEmpty) _cargarDosificadores(c.miPlantaId);
      return c;
    });
    final dia = _dia;
    setState(() {
      _future = contextoFuture.then(
        (c) => JefePlantaService.programacion(
          dia,
          plantaId: (_soloMiPlanta && c.miPlantaId != null)
              ? c.miPlantaId
              : null,
        ),
      );
    });
  }

  Future<void> _cargarDosificadores(int? plantaId) async {
    try {
      final lista = await JefePlantaService.dosificadores(plantaId: plantaId);
      if (mounted) setState(() => _dosificadores = lista);
    } catch (_) {}
  }

  String? _nombreDosificador(int? id) {
    for (final d in _dosificadores) {
      if (d.id == id) return d.nombre;
    }
    return null;
  }

  Future<void> _refresh() async {
    _cargar();
    await _future;
  }

  void _seleccionarDia(DateTime d) {
    if (!_dias.any((x) => mismoDia(x, d))) {
      _dias = [for (var i = -1; i < 8; i++) d.add(Duration(days: i))];
    }
    _dia = d;
    _cargar();
  }

  Future<void> _elegirFecha() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime.now().subtract(const Duration(days: 60)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      locale: const Locale('es'),
    );
    if (picked != null) _seleccionarDia(picked);
  }

  void _mostrarDetalleSoloLectura(ProgramacionPedido fila) {
    final dosificador = _nombreDosificador(fila.dosificadorId);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceAlt(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SheetHeader(
                title: fila.horaArranque == null
                    ? fila.pedido.folio
                    : '${fila.pedido.folio} · ${fila.horaArranque}',
                subtitle:
                    '${fila.pedido.clienteNombre} — ${fila.pedido.obraNombre}',
              ),
              const SizedBox(height: 16),
              FieldGroup(
                expand: true,
                child: Column(
                  children: [
                    DatoRow(
                      label: 'Estatus',
                      value: etiquetaEstatusProgramacion(fila.estatus),
                    ),
                    DatoRow(
                      label: 'Planta',
                      value:
                          _contexto?.nombrePlanta(fila.plantaId) ??
                          (fila.plantaId == null
                              ? 'Sin planta'
                              : 'Planta #${fila.plantaId}'),
                    ),
                    DatoRow(
                      label: 'Fecha programada',
                      value: fechaLarga(fila.fechaProgramada),
                    ),
                    if (fila.pedido.producto != null)
                      DatoRow(
                        label: 'Producto',
                        value: fila.pedido.producto!,
                      ),
                    DatoRow(
                      label: 'Volumen',
                      value: m3(fila.pedido.volumenM3),
                    ),
                    if (fila.dosificadorId != null)
                      DatoRow(
                        label: 'Dosificador',
                        value:
                            dosificador ?? 'Dosificador #${fila.dosificadorId}',
                      ),
                    if (fila.personalRequerido != null)
                      DatoRow(
                        label: 'Personal',
                        value: '${fila.personalRequerido} personas',
                      ),
                    if (fila.claveArticulo != null)
                      DatoRow(
                        label: 'Clave de artículo',
                        value: fila.claveArticulo!,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Vista de solo lectura para Laboratorio.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.mutedText(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          BottomNavBar.clearance(context) + 16,
        ),
        children: [
          JefePlantaTabHeader(
            icon: Icons.event_note_outlined,
            title: 'Programación',
            subtitle: 'Consulta previa y confirmada (solo lectura)',
            action: HeaderIconButton(
              icon: Icons.calendar_month_outlined,
              tooltip: 'Elegir fecha',
              onPressed: _elegirFecha,
            ),
          ),
          const SizedBox(height: 16),
          if (_contexto?.miPlantaId != null) ...[
            FiltroChips<bool>(
              valores: const [true, false],
              seleccionado: _soloMiPlanta,
              etiqueta: (v) => v == true
                  ? (_contexto?.miPlanta?.nombre ?? 'Mi planta')
                  : 'Todas las plantas',
              onSelected: (v) {
                _soloMiPlanta = v ?? true;
                _cargar();
              },
            ),
            const SizedBox(height: 16),
          ],
          SelectorDias(
            dias: _dias,
            seleccionado: _dia,
            onSelected: _seleccionarDia,
          ),
          const SizedBox(height: 20),
          Text(
            fechaLarga(_dia),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<ProgramacionPedido>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const JefePlantaCargando();
              }
              if (snapshot.hasError) {
                return JefePlantaMensaje(
                  icon: Icons.error_outline,
                  mensaje: snapshot.error is AuthException
                      ? (snapshot.error as AuthException).message
                      : 'No se pudo cargar la programación',
                  onRetry: _cargar,
                );
              }
              final filas = snapshot.data!;
              if (filas.isEmpty) {
                return const JefePlantaMensaje(
                  icon: Icons.event_busy_outlined,
                  mensaje: 'No hay pedidos programados este día',
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ResumenDia(filas: filas),
                  const SizedBox(height: 16),
                  for (var i = 0; i < filas.length; i++)
                    ProgramacionTimelineItem(
                      fila: filas[i],
                      dosificadorNombre: _nombreDosificador(
                        filas[i].dosificadorId,
                      ),
                      ultimo: i == filas.length - 1,
                      onTap: () => _mostrarDetalleSoloLectura(filas[i]),
                    ),
                  Text(
                    'Toca un pedido para ver su detalle (solo lectura).',
                    style: TextStyle(fontSize: 12, color: mutedColor),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
