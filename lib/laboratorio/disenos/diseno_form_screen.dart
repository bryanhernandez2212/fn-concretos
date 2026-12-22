import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../catalogo/catalogo_service.dart';
import '../../catalogo/planta.dart';
import '../../catalogo/producto.dart';
import '../../jefe_planta/jefe_planta_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../diseno_mezcla.dart';
import '../laboratorio_service.dart';

class _AditivoControllers {
  final TextEditingController descripcion;
  final TextEditingController valor;

  _AditivoControllers({String desc = '', double? val})
    : descripcion = TextEditingController(text: desc),
      valor = TextEditingController(
        text: val == null
            ? ''
            : (val % 1 == 0 ? val.toInt().toString() : val.toString()),
      );

  void dispose() {
    descripcion.dispose();
    valor.dispose();
  }
}

/// Create (`POST /disenos-mezcla`) or edit (`PUT /disenos-mezcla/{id}`) form.
class DisenoFormScreen extends StatefulWidget {
  final DisenoMezcla? diseno;
  final List<Planta> plantas;
  final List<Producto> productos;
  final int? plantaInicialId;
  final String? productoNombreFijo;
  final String? plantaNombreFija;

  const DisenoFormScreen({
    super.key,
    this.diseno,
    this.plantas = const [],
    this.productos = const [],
    this.plantaInicialId,
    this.productoNombreFijo,
    this.plantaNombreFija,
  });

  bool get esEdicion => diseno != null;

  @override
  State<DisenoFormScreen> createState() => _DisenoFormScreenState();
}

class _DisenoFormScreenState extends State<DisenoFormScreen> {
  late List<Planta> _plantas = widget.plantas;
  late List<Producto> _productos = widget.productos;
  int? _plantaId;
  int? _productoId;

  late final _cementoCtrl = _numCtrl(widget.diseno?.cementoKgM3);
  late final _arenaCtrl = _numCtrl(widget.diseno?.arenaKgM3);
  late final _gravaCtrl = _numCtrl(widget.diseno?.gravaKgM3);
  late final _gravillaCtrl = _numCtrl(widget.diseno?.gravillaKgM3);
  late final _polvoCtrl = _numCtrl(widget.diseno?.polvoKgM3);
  late final _aguaCtrl = _numCtrl(widget.diseno?.aguaLtM3);
  late final _fibraCtrl = _numCtrl(widget.diseno?.fibraKgM3);
  late final _impermCtrl = _numCtrl(widget.diseno?.impermeabilizanteLtM3);
  late final List<_AditivoControllers> _aditivos = [
    for (final a in widget.diseno?.aditivos ?? const <AditivoDiseno>[])
      _AditivoControllers(desc: a.descripcion, val: a.valorLtM3),
  ];

  bool _cargandoCatalogos = false;
  bool _enviando = false;

  TextEditingController _numCtrl(double? v) => TextEditingController(
    text: v == null ? '' : (v % 1 == 0 ? v.toInt().toString() : v.toString()),
  );

  @override
  void initState() {
    super.initState();
    _plantaId = widget.diseno?.plantaId ?? widget.plantaInicialId;
    _productoId = widget.diseno?.productoId;
    if (!widget.esEdicion && (_plantas.isEmpty || _productos.isEmpty)) {
      _cargarCatalogos();
    }
  }

  Future<void> _cargarCatalogos() async {
    setState(() => _cargandoCatalogos = true);
    try {
      final res = await Future.wait([
        JefePlantaService.contexto(),
        CatalogoService.productos(),
      ]);
      if (!mounted) return;
      final ctx = res[0] as ContextoPlanta;
      final prods = res[1] as List<Producto>;
      setState(() {
        _plantas = ctx.plantas;
        _productos = prods;
        _plantaId ??= ctx.miPlantaId ?? (_plantas.isNotEmpty ? _plantas.first.id : null);
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _cargandoCatalogos = false);
    }
  }

  @override
  void dispose() {
    _cementoCtrl.dispose();
    _arenaCtrl.dispose();
    _gravaCtrl.dispose();
    _gravillaCtrl.dispose();
    _polvoCtrl.dispose();
    _aguaCtrl.dispose();
    _fibraCtrl.dispose();
    _impermCtrl.dispose();
    for (final a in _aditivos) {
      a.dispose();
    }
    super.dispose();
  }

  double? _parseNum(TextEditingController c) {
    final t = c.text.replaceAll(',', '.').trim();
    if (t.isEmpty) return null;
    return double.tryParse(t);
  }

  Future<void> _guardar() async {
    if (_plantaId == null || _productoId == null) {
      AppSnack.error(context, 'Selecciona planta y producto');
      return;
    }

    final aditivos = <AditivoDiseno>[];
    for (var i = 0; i < _aditivos.length; i++) {
      final a = _aditivos[i];
      final val = _parseNum(a.valor);
      if (val == null) {
        AppSnack.error(context, 'Captura los L/m³ del aditivo ${i + 1}');
        return;
      }
      aditivos.add(
        AditivoDiseno(descripcion: a.descripcion.text.trim(), valorLtM3: val),
      );
    }

    setState(() => _enviando = true);
    try {
      DisenoMezcla? guardado;
      if (widget.esEdicion) {
        guardado = await LaboratorioService.actualizarDiseno(
          widget.diseno!.id,
          productoId: _productoId!,
          plantaId: _plantaId!,
          cementoKgM3: _parseNum(_cementoCtrl),
          arenaKgM3: _parseNum(_arenaCtrl),
          gravaKgM3: _parseNum(_gravaCtrl),
          gravillaKgM3: _parseNum(_gravillaCtrl),
          polvoKgM3: _parseNum(_polvoCtrl),
          aguaLtM3: _parseNum(_aguaCtrl),
          fibraKgM3: _parseNum(_fibraCtrl),
          impermeabilizanteLtM3: _parseNum(_impermCtrl),
          aditivos: aditivos,
        );
      } else {
        guardado = await LaboratorioService.crearDiseno(
          productoId: _productoId!,
          plantaId: _plantaId!,
          cementoKgM3: _parseNum(_cementoCtrl),
          arenaKgM3: _parseNum(_arenaCtrl),
          gravaKgM3: _parseNum(_gravaCtrl),
          gravillaKgM3: _parseNum(_gravillaCtrl),
          polvoKgM3: _parseNum(_polvoCtrl),
          aguaLtM3: _parseNum(_aguaCtrl),
          fibraKgM3: _parseNum(_fibraCtrl),
          impermeabilizanteLtM3: _parseNum(_impermCtrl),
          aditivos: aditivos,
        );
      }
      if (!mounted) return;
      if (guardado == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        Navigator.of(context).pop(true);
        return;
      }
      AppSnack.success(
        context,
        widget.esEdicion
            ? 'Receta actualizada'
            : 'Receta creada en borrador',
      );
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo guardar la receta');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _campoNum(
    TextEditingController ctrl,
    String label,
    String unit,
  ) {
    return TextField(
      controller: ctrl,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: TextStyle(color: AppColors.text(context)),
      decoration: campoJp(context, '$label ($unit)'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.esEdicion ? 'Editar receta' : 'Nueva receta'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
      ),
      body: _cargandoCatalogos
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
              children: [
                FieldGroup(
                  expand: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.esEdicion) ...[
                        DatoRow(
                          label: 'Producto',
                          value: widget.productoNombreFijo ??
                              'Producto #$_productoId',
                        ),
                        DatoRow(
                          label: 'Planta',
                          value: widget.plantaNombreFija ?? 'Planta #$_plantaId',
                        ),
                      ] else ...[
                        DropdownButtonFormField<int>(
                          initialValue: _plantas.any((p) => p.id == _plantaId)
                              ? _plantaId
                              : null,
                          isExpanded: true,
                          decoration: campoJp(context, 'Planta'),
                          items: [
                            for (final p in _plantas)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(p.nombre),
                              ),
                          ],
                          onChanged: (v) => setState(() => _plantaId = v),
                        ),
                        const SizedBox(height: 14),
                        DropdownButtonFormField<int>(
                          initialValue:
                              _productos.any((p) => p.id == _productoId)
                              ? _productoId
                              : null,
                          isExpanded: true,
                          decoration: campoJp(context, 'Producto'),
                          items: [
                            for (final p in _productos)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  p.nombre,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => _productoId = v),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Cantidades por m³',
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
                      _campoNum(_cementoCtrl, 'Cemento', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_arenaCtrl, 'Arena', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_gravaCtrl, 'Grava', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_gravillaCtrl, 'Gravilla', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_polvoCtrl, 'Polvo', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_aguaCtrl, 'Agua', 'L/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_fibraCtrl, 'Fibra', 'kg/m³'),
                      const SizedBox(height: 12),
                      _campoNum(_impermCtrl, 'Impermeabilizante', 'L/m³'),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Text(
                      'Aditivos',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _aditivos.add(_AditivoControllers())),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar aditivo'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_aditivos.isEmpty)
                  Text(
                    'Sin aditivos capturados.',
                    style: TextStyle(fontSize: 13, color: mutedColor),
                  )
                else
                  FieldGroup(
                    expand: true,
                    child: Column(
                      children: [
                        for (var i = 0; i < _aditivos.length; i++) ...[
                          if (i > 0) const Divider(height: 20),
                          Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: TextField(
                                  controller: _aditivos[i].descripcion,
                                  style: TextStyle(color: textColor),
                                  decoration: campoJp(context, 'Descripción'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: TextField(
                                  controller: _aditivos[i].valor,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  style: TextStyle(color: textColor),
                                  decoration: campoJp(context, 'L/m³'),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.error,
                                ),
                                onPressed: () {
                                  final removed = _aditivos.removeAt(i);
                                  removed.dispose();
                                  setState(() {});
                                },
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _enviando ? null : _guardar,
                    style: botonPrimarioJp(),
                    child: _enviando
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.black,
                            ),
                          )
                        : Text(
                            widget.esEdicion
                                ? 'Guardar cambios'
                                : 'Crear receta',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ),
              ],
            ),
    );
  }
}
