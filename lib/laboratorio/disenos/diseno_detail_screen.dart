import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../catalogo/planta.dart';
import '../../catalogo/producto.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../diseno_mezcla.dart';
import '../laboratorio_service.dart';
import 'diseno_form_screen.dart';

/// Detail view of one mix design (`GET /disenos-mezcla/{id}`), with
/// Edit (`PUT /disenos-mezcla/{id}`), Validate (`PATCH .../validar`) and
/// change history (`GET .../historial`).
class DisenoDetailScreen extends StatefulWidget {
  final DisenoMezcla diseno;
  final String productoNombre;
  final String plantaNombre;
  final List<Planta> plantas;
  final List<Producto> productos;

  const DisenoDetailScreen({
    super.key,
    required this.diseno,
    required this.productoNombre,
    required this.plantaNombre,
    required this.plantas,
    required this.productos,
  });

  @override
  State<DisenoDetailScreen> createState() => _DisenoDetailScreenState();
}

class _DisenoDetailScreenState extends State<DisenoDetailScreen> {
  late DisenoMezcla _diseno;
  late Future<List<DisenoMezclaHistorial>> _historialFuture;
  bool _validando = false;
  bool _huboCambios = false;

  bool get _puedeEditar => AuthService.rol != 'Jefe de Planta';

  @override
  void initState() {
    super.initState();
    _diseno = widget.diseno;
    _historialFuture = LaboratorioService.historialDiseno(_diseno.id);
    _refrescarDetalle();
  }

  Future<void> _refrescarDetalle() async {
    try {
      final fresh = await LaboratorioService.disenoMezcla(_diseno.id);
      if (mounted) {
        setState(() {
          _diseno = fresh;
          _historialFuture = LaboratorioService.historialDiseno(_diseno.id);
        });
      }
    } catch (_) {}
  }

  Future<void> _editar() async {
    final actualizado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DisenoFormScreen(
          diseno: _diseno,
          plantas: widget.plantas,
          productos: widget.productos,
          productoNombreFijo: widget.productoNombre,
          plantaNombreFija: widget.plantaNombre,
        ),
      ),
    );
    if (actualizado == true && mounted) {
      _huboCambios = true;
      await _refrescarDetalle();
    }
  }

  Future<void> _validar() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceAlt(ctx),
        title: const Text('Validar diseño de mezcla'),
        content: const Text(
          'Solo después de validarlo podrá usarse este diseño en una carga real. ¿Validar ahora?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Validar'),
          ),
        ],
      ),
    );
    if (confirmar != true || !mounted) return;

    setState(() => _validando = true);
    try {
      final validado = await LaboratorioService.validarDiseno(_diseno.id);
      if (!mounted) return;
      if (validado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        return;
      }
      _huboCambios = true;
      setState(() {
        _diseno = validado;
        _historialFuture = LaboratorioService.historialDiseno(_diseno.id);
      });
      AppSnack.success(context, 'Diseño de mezcla validado');
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo validar el diseño');
    } finally {
      if (mounted) setState(() => _validando = false);
    }
  }

  String _fmtMedida(double? v, String unit) {
    if (v == null) return '—';
    final s = v % 1 == 0 ? v.toInt().toString() : v.toStringAsFixed(2);
    return '$s $unit';
  }

  String _fmtFecha(DateTime? dt) {
    if (dt == null) return '—';
    final l = dt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(l.day)}/${two(l.month)}/${l.year} ${two(l.hour)}:${two(l.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final d = _diseno;
    final esValidado = d.esValidado;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_huboCambios);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text('Receta #${d.id} · v${d.version}'),
          backgroundColor: AppColors.surfaceAlt(context),
          foregroundColor: textColor,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(_huboCambios),
          ),
          actions: [
            if (_puedeEditar)
              IconButton(
                icon: const Icon(Icons.edit_outlined),
                tooltip: 'Editar receta',
                onPressed: _editar,
              ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refrescarDetalle,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            children: [
              FieldGroup(
                expand: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.productoNombre,
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                            ),
                          ),
                        ),
                        EstatusPill(
                          label: esValidado ? 'Validado' : 'Borrador',
                          color: esValidado
                              ? AppColors.success
                              : AppColors.warning,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.plantaNombre,
                      style: TextStyle(fontSize: 13.5, color: mutedColor),
                    ),
                    const Divider(height: 22),
                    DatoRow(label: 'Versión', value: 'v${d.version}'),
                    if (d.fechaValidacion != null)
                      DatoRow(
                        label: 'Validado el',
                        value: _fmtFecha(d.fechaValidacion),
                      ),
                    if (d.createdAt != null)
                      DatoRow(
                        label: 'Creado el',
                        value: _fmtFecha(d.createdAt),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Dosificación base por m³',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 10),
              FieldGroup(
                expand: true,
                child: Column(
                  children: [
                    DatoRow(
                      label: 'Cemento',
                      value: _fmtMedida(d.cementoKgM3, 'kg/m³'),
                    ),
                    DatoRow(
                      label: 'Arena',
                      value: _fmtMedida(d.arenaKgM3, 'kg/m³'),
                    ),
                    DatoRow(
                      label: 'Grava',
                      value: _fmtMedida(d.gravaKgM3, 'kg/m³'),
                    ),
                    if (d.gravillaKgM3 != null)
                      DatoRow(
                        label: 'Gravilla',
                        value: _fmtMedida(d.gravillaKgM3, 'kg/m³'),
                      ),
                    if (d.polvoKgM3 != null)
                      DatoRow(
                        label: 'Polvo',
                        value: _fmtMedida(d.polvoKgM3, 'kg/m³'),
                      ),
                    DatoRow(
                      label: 'Agua',
                      value: _fmtMedida(d.aguaLtM3, 'L/m³'),
                    ),
                    if (d.fibraKgM3 != null)
                      DatoRow(
                        label: 'Fibra',
                        value: _fmtMedida(d.fibraKgM3, 'kg/m³'),
                      ),
                    if (d.impermeabilizanteLtM3 != null)
                      DatoRow(
                        label: 'Impermeabilizante',
                        value: _fmtMedida(d.impermeabilizanteLtM3, 'L/m³'),
                      ),
                    if (d.aceleranteLtM3 != null)
                      DatoRow(
                        label: 'Acelerante',
                        value: _fmtMedida(d.aceleranteLtM3, 'L/m³'),
                      ),
                    if (d.retardanteLtM3 != null)
                      DatoRow(
                        label: 'Retardante',
                        value: _fmtMedida(d.retardanteLtM3, 'L/m³'),
                      ),
                  ],
                ),
              ),
              if (d.aditivos.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Aditivos',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 10),
                FieldGroup(
                  expand: true,
                  child: Column(
                    children: [
                      for (final a in d.aditivos)
                        DatoRow(
                          label: a.descripcion.isEmpty
                              ? 'Aditivo'
                              : a.descripcion,
                          value: _fmtMedida(a.valorLtM3, 'L/m³'),
                        ),
                    ],
                  ),
                ),
              ],
              if (_puedeEditar && !esValidado) ...[
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _validando ? null : _validar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _validando
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.verified_outlined),
                    label: Text(
                      _validando ? 'Validando...' : 'Validar diseño',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              Text(
                'Historial de cambios',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 10),
              FutureBuilder<List<DisenoMezclaHistorial>>(
                future: _historialFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const JefePlantaCargando();
                  }
                  if (snapshot.hasError) {
                    return const JefePlantaMensaje(
                      icon: Icons.history,
                      mensaje: 'No se pudo cargar el historial',
                    );
                  }
                  final items = snapshot.data!;
                  if (items.isEmpty) {
                    return const JefePlantaMensaje(
                      icon: Icons.history,
                      mensaje: 'Sin movimientos registrados',
                    );
                  }
                  return FieldGroup(
                    expand: true,
                    child: Column(
                      children: [
                        for (var i = 0; i < items.length; i++) ...[
                          if (i > 0) const Divider(height: 20),
                          _HistorialRow(
                            item: items[i],
                            fecha: _fmtFecha(items[i].creadoEn),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistorialRow extends StatelessWidget {
  final DisenoMezclaHistorial item;
  final String fecha;

  const _HistorialRow({required this.item, required this.fecha});

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.accion,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                  color: textColor,
                ),
              ),
            ),
            Text(fecha, style: TextStyle(fontSize: 11.5, color: mutedColor)),
          ],
        ),
        if (item.usuario != null && item.usuario!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            'Por: ${item.usuario}',
            style: TextStyle(fontSize: 12, color: mutedColor),
          ),
        ],
        if (item.detalle != null && item.detalle!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            item.detalle!,
            style: TextStyle(fontSize: 12.5, color: textColor),
          ),
        ],
      ],
    );
  }
}
