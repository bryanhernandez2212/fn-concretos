import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../catalogo/catalogo_service.dart';
import '../../catalogo/planta.dart';
import '../../catalogo/producto.dart';
import '../../jefe_planta/jefe_planta_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../../widgets/header_icon_button.dart';
import '../diseno_mezcla.dart';
import '../laboratorio_service.dart';
import 'diseno_detail_screen.dart';
import 'diseno_form_screen.dart';

const _filtrosEstatus = <String?>[null, 'borrador', 'validado'];

String _etiquetaEstatusDiseno(String estatus) => switch (estatus.toLowerCase()) {
  'validado' => 'Validado',
  'borrador' => 'Borrador',
  _ => estatus,
};

Color _colorEstatusDiseno(String estatus) => switch (estatus.toLowerCase()) {
  'validado' => AppColors.success,
  'borrador' => AppColors.warning,
  _ => AppColors.neutral,
};

/// "Recetas" tab: lists `GET /disenos-mezcla` with search, planta & estatus
/// filters, plus `+` to create a new recipe (hidden for Jefe de Planta).
class DisenosMezclaScreen extends StatefulWidget {
  const DisenosMezclaScreen({super.key});

  @override
  State<DisenosMezclaScreen> createState() => _DisenosMezclaScreenState();
}

class _DisenosMezclaScreenState extends State<DisenosMezclaScreen> {
  late Future<List<DisenoMezcla>> _future;
  String? _estatus;
  int? _plantaId;
  bool _plantaInicializada = false;
  final _busquedaCtrl = TextEditingController();

  List<Planta> _plantas = const [];
  List<Producto> _productos = const [];
  Map<int, Planta> _plantasById = const {};
  Map<int, Producto> _productosById = const {};

  bool get _puedeEditar => AuthService.rol != 'Jefe de Planta';

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
    _future = _cargar();
  }

  @override
  void dispose() {
    _busquedaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    final contexto = await JefePlantaService.contexto();
    List<Producto> productos = const [];
    try {
      productos = await CatalogoService.productos();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _plantas = contexto.plantas;
      _productos = productos;
      _plantasById = {for (final p in contexto.plantas) p.id: p};
      _productosById = {for (final p in productos) p.id: p};
      if (!_plantaInicializada && contexto.miPlantaId != null) {
        _plantaInicializada = true;
        _plantaId = contexto.miPlantaId;
        _future = _cargar();
      } else {
        _plantaInicializada = true;
      }
    });
  }

  Future<List<DisenoMezcla>> _cargar() {
    return LaboratorioService.disenosMezcla(
      plantaId: _plantaId,
      estatus: _estatus,
    );
  }

  void _recargar() => setState(() => _future = _cargar());

  Future<void> _refresh() async {
    _recargar();
    await _future;
  }

  String _nombreProducto(int id) =>
      _productosById[id]?.nombre ?? 'Producto #$id';

  String _nombrePlanta(int id) => _plantasById[id]?.nombre ?? 'Planta #$id';

  Future<void> _crear() async {
    final creado = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DisenoFormScreen(
          plantas: _plantas,
          productos: _productos,
          plantaInicialId: _plantaId,
        ),
      ),
    );
    if (creado == true && mounted) _recargar();
  }

  Future<void> _abrirDetalle(DisenoMezcla d) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DisenoDetailScreen(
          diseno: d,
          productoNombre: _nombreProducto(d.productoId),
          plantaNombre: _nombrePlanta(d.plantaId),
          plantas: _plantas,
          productos: _productos,
        ),
      ),
    );
    if (cambio == true && mounted) _recargar();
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
            icon: Icons.science_outlined,
            title: 'Recetas y diseños',
            subtitle: 'Diseños de mezcla por producto y planta',
            action: _puedeEditar
                ? HeaderIconButton(
                    icon: Icons.add_circle_outline,
                    tooltip: 'Nuevo diseño',
                    onPressed: _crear,
                  )
                : null,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _busquedaCtrl,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: textColor),
            decoration: InputDecoration(
              hintText: 'Buscar por producto o planta',
              hintStyle: TextStyle(color: mutedColor),
              prefixIcon: Icon(Icons.search, color: mutedColor),
              suffixIcon: _busquedaCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close, color: mutedColor),
                      onPressed: () => setState(_busquedaCtrl.clear),
                    ),
              filled: true,
              fillColor: AppColors.border(context, alpha: 0.06),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FiltroChips<String>(
            valores: _filtrosEstatus,
            seleccionado: _estatus,
            etiqueta: (v) => v == null ? 'Todas' : _etiquetaEstatusDiseno(v),
            onSelected: (v) {
              _estatus = v;
              _recargar();
            },
          ),
          if (_plantas.isNotEmpty) ...[
            const SizedBox(height: 10),
            FiltroChips<int>(
              valores: [null, for (final p in _plantas) p.id],
              seleccionado: _plantaId,
              etiqueta: (id) =>
                  id == null ? 'Todas las plantas' : _nombrePlanta(id),
              onSelected: (id) {
                _plantaId = id;
                _recargar();
              },
            ),
          ],
          const SizedBox(height: 16),
          FutureBuilder<List<DisenoMezcla>>(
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
                      : 'No se pudieron cargar los diseños de mezcla',
                  onRetry: _recargar,
                );
              }
              final q = _busquedaCtrl.text.trim().toLowerCase();
              final lista = snapshot.data!.where((d) {
                if (q.isEmpty) return true;
                return _nombreProducto(d.productoId).toLowerCase().contains(q) ||
                    _nombrePlanta(d.plantaId).toLowerCase().contains(q) ||
                    '${d.productoId}'.contains(q);
              }).toList();

              if (lista.isEmpty) {
                return const JefePlantaMensaje(
                  icon: Icons.science_outlined,
                  mensaje: 'No hay diseños de mezcla con estos filtros',
                );
              }

              return Column(
                children: [
                  for (final d in lista) ...[
                    _DisenoCard(
                      diseno: d,
                      productoNombre: _nombreProducto(d.productoId),
                      plantaNombre: _nombrePlanta(d.plantaId),
                      onTap: () => _abrirDetalle(d),
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DisenoCard extends StatelessWidget {
  final DisenoMezcla diseno;
  final String productoNombre;
  final String plantaNombre;
  final VoidCallback onTap;

  const _DisenoCard({
    required this.diseno,
    required this.productoNombre,
    required this.plantaNombre,
    required this.onTap,
  });

  String _fmt(double? v) =>
      v == null ? '—' : (v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1));

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final color = _colorEstatusDiseno(diseno.estatus);

    return Material(
      color: AppColors.card(context),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      productoNombre,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  EstatusPill(
                    label: _etiquetaEstatusDiseno(diseno.estatus),
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '$plantaNombre · v${diseno.version}',
                style: TextStyle(fontSize: 12.5, color: mutedColor),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Cemento: ${_fmt(diseno.cementoKgM3)} kg',
                    style: TextStyle(fontSize: 12.5, color: mutedColor),
                  ),
                  Text(
                    'Arena: ${_fmt(diseno.arenaKgM3)} kg',
                    style: TextStyle(fontSize: 12.5, color: mutedColor),
                  ),
                  Text(
                    'Grava: ${_fmt(diseno.gravaKgM3)} kg',
                    style: TextStyle(fontSize: 12.5, color: mutedColor),
                  ),
                  Text(
                    'Agua: ${_fmt(diseno.aguaLtM3)} L',
                    style: TextStyle(fontSize: 12.5, color: mutedColor),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
