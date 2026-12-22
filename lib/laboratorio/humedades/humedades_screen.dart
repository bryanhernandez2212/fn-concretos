import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../catalogo/planta.dart';
import '../../jefe_planta/jefe_planta_service.dart';
import '../../jefe_planta/jefe_planta_widgets.dart';
import '../../jefe_planta/programacion/programacion_widgets.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/bottom_nav_bar.dart';
import '../../widgets/header_icon_button.dart';
import '../humedad_agregado.dart';
import '../laboratorio_service.dart';

const _materialesSugeridos = ['Arena', 'Grava', 'Gravilla', 'Polvo'];

/// "Humedades" tab (`/laboratorio/humedades` equivalent): lists
/// `GET /humedades-agregados?plantaId=&fecha=` and registers new readings via
/// `POST /humedades-agregados`.
class HumedadesScreen extends StatefulWidget {
  const HumedadesScreen({super.key});

  @override
  State<HumedadesScreen> createState() => _HumedadesScreenState();
}

class _HumedadesScreenState extends State<HumedadesScreen> {
  late DateTime _dia;
  late List<DateTime> _dias;
  List<Planta> _plantas = const [];
  int? _plantaId;
  Future<List<HumedadAgregado>>? _future;
  bool _cargandoPlantas = true;

  bool get _puedeEditar => AuthService.rol != 'Jefe de Planta';

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    final hoy = DateTime(n.year, n.month, n.day);
    _dia = hoy;
    _dias = [for (var i = -2; i <= 1; i++) hoy.add(Duration(days: i))];
    _iniciar();
  }

  Future<void> _iniciar() async {
    setState(() => _cargandoPlantas = true);
    final contexto = await JefePlantaService.contexto();
    if (!mounted) return;
    final plantas = contexto.plantas;
    final inicial =
        contexto.miPlantaId ?? (plantas.isNotEmpty ? plantas.first.id : null);
    setState(() {
      _plantas = plantas;
      _plantaId = inicial;
      _cargandoPlantas = false;
      if (inicial != null) {
        _future = LaboratorioService.humedades(plantaId: inicial, fecha: _dia);
      }
    });
  }

  void _cargar() {
    final plantaId = _plantaId;
    if (plantaId == null) return;
    setState(() {
      _future = LaboratorioService.humedades(plantaId: plantaId, fecha: _dia);
    });
  }

  Future<void> _refresh() async {
    if (_plantaId == null) {
      await _iniciar();
      return;
    }
    _cargar();
    if (_future != null) await _future;
  }

  void _seleccionarDia(DateTime d) {
    if (!_dias.any((x) => mismoDia(x, d))) {
      _dias = [for (var i = -2; i <= 1; i++) d.add(Duration(days: i))];
    }
    _dia = d;
    _cargar();
  }

  Future<void> _elegirFecha() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dia,
      firstDate: DateTime.now().subtract(const Duration(days: 90)),
      lastDate: DateTime.now().add(const Duration(days: 7)),
      locale: const Locale('es'),
    );
    if (picked != null) _seleccionarDia(picked);
  }

  Future<void> _registrar() async {
    if (_plantas.isEmpty) {
      AppSnack.error(context, 'No hay catálogo de plantas disponible');
      return;
    }
    final creado = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceAlt(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RegistrarHumedadSheet(
        plantas: _plantas,
        plantaInicialId: _plantaId ?? _plantas.first.id,
        fechaInicial: _dia,
      ),
    );
    if (creado == true && mounted) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);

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
            icon: Icons.water_drop_outlined,
            title: 'Humedades',
            subtitle: 'Lecturas de humedad en agregados',
            action: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HeaderIconButton(
                  icon: Icons.calendar_month_outlined,
                  tooltip: 'Elegir fecha',
                  onPressed: _elegirFecha,
                ),
                if (_puedeEditar) ...[
                  const SizedBox(width: 8),
                  HeaderIconButton(
                    icon: Icons.add_circle_outline,
                    tooltip: 'Registrar humedad',
                    onPressed: _registrar,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_plantas.isNotEmpty) ...[
            FiltroChips<int>(
              valores: [for (final p in _plantas) p.id],
              seleccionado: _plantaId,
              etiqueta: (id) {
                for (final p in _plantas) {
                  if (p.id == id) return p.nombre;
                }
                return 'Planta #$id';
              },
              onSelected: (id) {
                if (id == null) return;
                _plantaId = id;
                _cargar();
              },
            ),
            const SizedBox(height: 14),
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
          if (_cargandoPlantas)
            const JefePlantaCargando()
          else if (_plantaId == null)
            JefePlantaMensaje(
              icon: Icons.factory_outlined,
              mensaje: 'No se pudo obtener el catálogo de plantas',
              onRetry: _iniciar,
            )
          else
            FutureBuilder<List<HumedadAgregado>>(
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
                        : 'No se pudieron cargar las lecturas de humedad',
                    onRetry: _cargar,
                  );
                }
                final lista = snapshot.data!;
                if (lista.isEmpty) {
                  return const JefePlantaMensaje(
                    icon: Icons.water_drop_outlined,
                    mensaje: 'Sin lecturas de humedad registradas en esta fecha',
                  );
                }
                return Column(
                  children: [
                    for (final h in lista) ...[
                      _HumedadCard(humedad: h),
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

class _HumedadCard extends StatelessWidget {
  final HumedadAgregado humedad;

  const _HumedadCard({required this.humedad});

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final color = humedad.vigente ? AppColors.success : AppColors.neutral;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card(context),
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
                  humedad.material.isEmpty ? 'Material' : humedad.material,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textColor,
                  ),
                ),
              ),
              Text(
                '${humedad.porcentajeHumedad.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.accentFg(context),
                ),
              ),
              const SizedBox(width: 10),
              EstatusPill(
                label: humedad.vigente ? 'Vigente' : 'Vencida',
                color: color,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              if (humedad.hora != null && humedad.hora!.isNotEmpty)
                Text(
                  'Hora: ${humedad.hora}',
                  style: TextStyle(fontSize: 12.5, color: mutedColor),
                ),
              if (humedad.vigenciaHoras != null)
                Text(
                  'Vigencia: ${humedad.vigenciaHoras} h',
                  style: TextStyle(fontSize: 12.5, color: mutedColor),
                ),
              if (humedad.recetaAjustada)
                Text(
                  'Receta ajustada',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.warning,
                  ),
                ),
              if (humedad.dosificacionEnterada)
                Text(
                  'Dosificación enterada',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
            ],
          ),
          if (humedad.motivoAjuste != null &&
              humedad.motivoAjuste!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              humedad.motivoAjuste!,
              style: TextStyle(fontSize: 12.5, color: textColor),
            ),
          ],
        ],
      ),
    );
  }
}

class _RegistrarHumedadSheet extends StatefulWidget {
  final List<Planta> plantas;
  final int plantaInicialId;
  final DateTime fechaInicial;

  const _RegistrarHumedadSheet({
    required this.plantas,
    required this.plantaInicialId,
    required this.fechaInicial,
  });

  @override
  State<_RegistrarHumedadSheet> createState() => _RegistrarHumedadSheetState();
}

class _RegistrarHumedadSheetState extends State<_RegistrarHumedadSheet> {
  late int _plantaId = widget.plantaInicialId;
  late DateTime _fecha = widget.fechaInicial;
  late TimeOfDay _hora = TimeOfDay.now();
  final _materialCtrl = TextEditingController(text: _materialesSugeridos.first);
  final _humedadCtrl = TextEditingController();
  final _vigenciaCtrl = TextEditingController(text: '8');
  final _motivoCtrl = TextEditingController();
  bool _recetaAjustada = false;
  bool _dosificacionEnterada = false;
  bool _enviando = false;

  @override
  void dispose() {
    _materialCtrl.dispose();
    _humedadCtrl.dispose();
    _vigenciaCtrl.dispose();
    _motivoCtrl.dispose();
    super.dispose();
  }

  String _horaBackend() {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(_hora.hour)}:${two(_hora.minute)}:00';
  }

  Future<void> _submit() async {
    final material = _materialCtrl.text.trim();
    final humedad = double.tryParse(_humedadCtrl.text.replaceAll(',', '.').trim());
    final vigencia = int.tryParse(_vigenciaCtrl.text.trim());

    if (material.isEmpty) {
      AppSnack.error(context, 'Captura el material');
      return;
    }
    if (humedad == null) {
      AppSnack.error(context, 'Captura el porcentaje de humedad');
      return;
    }

    setState(() => _enviando = true);
    try {
      final creada = await LaboratorioService.registrarHumedad(
        plantaId: _plantaId,
        fecha: _fecha,
        hora: _horaBackend(),
        material: material,
        porcentajeHumedad: humedad,
        vigenciaHoras: vigencia,
        recetaAjustada: _recetaAjustada,
        motivoAjuste: _motivoCtrl.text.trim(),
        dosificacionEnterada: _dosificacionEnterada,
      );
      if (!mounted) return;
      if (creada == null) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        Navigator.of(context).pop(true);
        return;
      }
      AppSnack.success(context, 'Lectura de humedad registrada');
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (mounted) AppSnack.error(context, e.message);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo registrar la lectura');
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 12, 20, bottomInset + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SheetHeader(
                title: 'Registrar humedad',
                subtitle: 'Lectura de humedad de agregado por planta',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                initialValue: _plantaId,
                isExpanded: true,
                decoration: campoJp(context, 'Planta'),
                items: [
                  for (final p in widget.plantas)
                    DropdownMenuItem(value: p.id, child: Text(p.nombre)),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _plantaId = v);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final p = await showDatePicker(
                          context: context,
                          initialDate: _fecha,
                          firstDate: DateTime.now().subtract(
                            const Duration(days: 30),
                          ),
                          lastDate: DateTime.now().add(const Duration(days: 7)),
                          locale: const Locale('es'),
                        );
                        if (p != null) setState(() => _fecha = p);
                      },
                      icon: const Icon(Icons.calendar_today_outlined, size: 18),
                      label: Text(fechaLarga(_fecha)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: _hora,
                        );
                        if (t != null) setState(() => _hora = t);
                      },
                      icon: const Icon(Icons.schedule, size: 18),
                      label: Text(_hora.format(context)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final m in _materialesSugeridos)
                    ChoiceChip(
                      label: Text(m),
                      selected:
                          _materialCtrl.text.trim().toLowerCase() ==
                          m.toLowerCase(),
                      selectedColor: AppColors.accent,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w600,
                        color:
                            _materialCtrl.text.trim().toLowerCase() ==
                                m.toLowerCase()
                            ? AppColors.onAccent
                            : textColor,
                      ),
                      onSelected: (_) =>
                          setState(() => _materialCtrl.text = m),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _materialCtrl,
                style: TextStyle(color: textColor),
                decoration: campoJp(context, 'Material'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _humedadCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: TextStyle(color: textColor),
                      decoration: campoJp(context, 'Humedad (%)', hint: '4.5'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _vigenciaCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: textColor),
                      decoration: campoJp(context, 'Vigencia (h)', hint: '8'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _recetaAjustada,
                activeTrackColor: AppColors.accent,
                title: Text(
                  'Receta ajustada',
                  style: TextStyle(color: textColor, fontSize: 14),
                ),
                onChanged: (v) => setState(() => _recetaAjustada = v),
              ),
              if (_recetaAjustada) ...[
                TextField(
                  controller: _motivoCtrl,
                  style: TextStyle(color: textColor),
                  decoration: campoJp(context, 'Motivo del ajuste'),
                ),
                const SizedBox(height: 8),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: _dosificacionEnterada,
                activeTrackColor: AppColors.accent,
                title: Text(
                  'Dosificación enterada',
                  style: TextStyle(color: textColor, fontSize: 14),
                ),
                onChanged: (v) => setState(() => _dosificacionEnterada = v),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _enviando ? null : _submit,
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
                      : const Text(
                          'Guardar lectura',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
