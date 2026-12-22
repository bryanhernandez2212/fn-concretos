import 'package:flutter/material.dart';
import '../../auth/auth_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';
import '../../widgets/field_group.dart';
import '../produccion_service.dart';
import 'campo_pesaje_cargas.dart';
import 'informe_pesadora_receta.dart';

/// Screen where the Produccion operator reads the botonera values and
/// captures the weighing report (informe pesadora) for a remisión.
///
/// **Entry modes per material** (see [CampoPesajeCargas]):
/// - Direct: type the total in one shot.
/// - Cargas: tap "+" to add individual load inputs; the field sums them
///   automatically and becomes read-only while loads exist.
///
/// The form always sends a single summed total per material to the backend
/// (`POST /remisiones/{id}/informe-pesadora`).  `ajustadoManualmente` is
/// always `true`.  Theoretical values from `GET /receta-ajuste-humedad`
/// are shown as reference labels — never preloaded into the fields.
class InformePesadoraScreen extends StatefulWidget {
  final int remisionId;
  final String remisionFolio;

  const InformePesadoraScreen({
    super.key,
    required this.remisionId,
    required this.remisionFolio,
  });

  @override
  State<InformePesadoraScreen> createState() => _InformePesadoraScreenState();
}

class _InformePesadoraScreenState extends State<InformePesadoraScreen> {
  // --- Loading state ---
  bool _loadingReceta = true;
  InformePesadoraReceta? _receta;

  // --- Submission state ---
  bool _submitting = false;

  // --- Fraguado & TMA ---
  String _fraguado = 'normal';
  final _tmaCtrl = TextEditingController();

  // --- Material controllers (required) ---
  final _cCemento = CampoPesajeCargasController();
  final _cArena = CampoPesajeCargasController();
  final _cGrava = CampoPesajeCargasController();
  final _cAgua = CampoPesajeCargasController();
  final _cAcelerante = CampoPesajeCargasController();

  // --- Optional material controllers ---
  final _cGravilla = CampoPesajeCargasController();
  final _cPolvo = CampoPesajeCargasController();
  final _cRetardante = CampoPesajeCargasController();
  final _cFibra = CampoPesajeCargasController();
  final _cAditivoLegacy = CampoPesajeCargasController();

  // Named aditivos from receta (populated after load).
  final Map<int, CampoPesajeCargasController> _cAditivos = {};

  // Live values — updated by each field's onChanged callback.
  final Map<String, double> _vals = {};

  @override
  void initState() {
    super.initState();
    _loadReceta();
  }

  @override
  void dispose() {
    _tmaCtrl.dispose();
    super.dispose();
  }

  // -----------------------------------------------------------------------
  // Load theoretical recipe
  // -----------------------------------------------------------------------

  Future<void> _loadReceta() async {
    setState(() => _loadingReceta = true);
    try {
      final receta =
          await ProduccionService.recetaAjusteHumedad(widget.remisionId);
      if (!mounted) return;
      // Build named-aditivo controllers.
      if (receta != null) {
        for (final a in receta.aditivos) {
          _cAditivos[a.disenoMezclaAditivoId] = CampoPesajeCargasController();
        }
      }
      setState(() {
        _receta = receta;
        _loadingReceta = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Best-effort: form still works without the recipe.
      setState(() => _loadingReceta = false);
    }
  }

  // -----------------------------------------------------------------------
  // Submit
  // -----------------------------------------------------------------------

  Future<void> _submit() async {
    // Basic validation — required fields must be > 0.
    final reqs = {
      'Cemento': _cCemento.value,
      'Arena': _cArena.value,
      'Grava': _cGrava.value,
      'Agua': _cAgua.value,
      'Acelerante': _cAcelerante.value,
    };
    final missing = reqs.entries
        .where((e) => e.value <= 0)
        .map((e) => e.key)
        .toList();
    if (missing.isNotEmpty) {
      AppSnack.error(
        context,
        'Captura: ${missing.join(', ')}',
      );
      return;
    }
    if (_tmaCtrl.text.trim().isEmpty) {
      AppSnack.error(context, 'Captura el TMA');
      return;
    }

    setState(() => _submitting = true);
    try {
      // Build named-aditivos list (only when the recipe has them).
      List<Map<String, dynamic>>? aditivos;
      if (_receta != null && _receta!.aditivos.isNotEmpty) {
        aditivos = _receta!.aditivos.map((a) {
          return {
            'disenoMezclaAditivoId': a.disenoMezclaAditivoId,
            'valorRealLt':
                _cAditivos[a.disenoMezclaAditivoId]?.value ?? 0,
          };
        }).toList();
      }

      final enviado = await ProduccionService.registrarInformePesadora(
        widget.remisionId,
        disenoMezclaId: _receta?.disenoMezclaId,
        cementoKg: _cCemento.value,
        arenaKg: _cArena.value,
        gravaKg: _cGrava.value,
        gravillaKg: _cGravilla.value > 0 ? _cGravilla.value : null,
        polvoKg: _cPolvo.value > 0 ? _cPolvo.value : null,
        aguaLt: _cAgua.value,
        aditivoLt: (aditivos == null || aditivos.isEmpty) &&
                _cAditivoLegacy.value > 0
            ? _cAditivoLegacy.value
            : null,
        aditivos: aditivos,
        aceleranteLt: _cAcelerante.value,
        retardanteLt: _cRetardante.value > 0 ? _cRetardante.value : null,
        fibraKg: _cFibra.value > 0 ? _cFibra.value : null,
        fraguado: _fraguado,
        tma: _tmaCtrl.text.trim(),
      );

      if (!mounted) return;
      if (!enviado) {
        AppSnack.info(
          context,
          'Sin conexión · se guardó y se sincronizará automáticamente',
        );
        Navigator.of(context).pop(true);
        return;
      }
      AppSnack.success(context, 'Informe de pesadora registrado');
      Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      if (!mounted) return;
      AppSnack.error(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // -----------------------------------------------------------------------
  // Build
  // -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text('Pesaje · ${widget.remisionFolio}'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: AppColors.text(context),
        elevation: 0,
      ),
      body: _loadingReceta
          ? const Center(child: CircularProgressIndicator())
          : _buildForm(context, isDark),
    );
  }

  Widget _buildForm(BuildContext context, bool isDark) {
    final receta = _receta;
    final hasNamedAditivos = receta != null && receta.aditivos.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
      children: [
        // --- description ---
        Text(
          'Lee los valores de la botonera y captura cada material. '
          'Usa "+" para registrar múltiples cargas por material; '
          'la suma se envía al backend.',
          style: TextStyle(
            fontSize: 13,
            color: AppColors.mutedText(context),
          ),
        ),
        const SizedBox(height: 20),

        // ================================================================
        // SECTION: Materiales
        // ================================================================
        _sectionLabel(context, 'Materiales'),
        const SizedBox(height: 12),

        FieldGroup(
          expand: true,
          child: Column(
            children: [
              CampoPesajeCargas(
                label: 'Cemento',
                unidad: 'kg',
                controller: _cCemento,
                teorico: receta?.cementoKg,
                onChanged: (v) => setState(() => _vals['cemento'] = v),
              ),
              const SizedBox(height: 18),
              CampoPesajeCargas(
                label: 'Arena',
                unidad: 'kg',
                controller: _cArena,
                teorico: receta?.arenaKg,
                onChanged: (v) => setState(() => _vals['arena'] = v),
              ),
              const SizedBox(height: 18),
              CampoPesajeCargas(
                label: 'Grava',
                unidad: 'kg',
                controller: _cGrava,
                teorico: receta?.gravaKg,
                onChanged: (v) => setState(() => _vals['grava'] = v),
              ),
              if (receta?.gravillaKg != null) ...[
                const SizedBox(height: 18),
                CampoPesajeCargas(
                  label: 'Gravilla',
                  unidad: 'kg',
                  controller: _cGravilla,
                  teorico: receta?.gravillaKg,
                  requerido: false,
                  onChanged: (v) => setState(() => _vals['gravilla'] = v),
                ),
              ],
              if (receta?.polvoKg != null) ...[
                const SizedBox(height: 18),
                CampoPesajeCargas(
                  label: 'Polvo',
                  unidad: 'kg',
                  controller: _cPolvo,
                  teorico: receta?.polvoKg,
                  requerido: false,
                  onChanged: (v) => setState(() => _vals['polvo'] = v),
                ),
              ],
              const SizedBox(height: 18),
              CampoPesajeCargas(
                label: 'Agua',
                unidad: 'L',
                controller: _cAgua,
                teorico: receta?.aguaLt,
                onChanged: (v) => setState(() => _vals['agua'] = v),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        // ================================================================
        // SECTION: Aditivos
        // ================================================================
        _sectionLabel(context, 'Aditivos'),
        const SizedBox(height: 12),

        FieldGroup(
          expand: true,
          child: Column(
            children: [
              // Named aditivos from the recipe.
              if (hasNamedAditivos)
                ...receta!.aditivos.map((a) {
                  final ctrl = _cAditivos[a.disenoMezclaAditivoId]!;
                  return Padding(
                    padding:
                        EdgeInsets.only(bottom: a == receta.aditivos.last ? 0 : 18),
                    child: CampoPesajeCargas(
                      label: a.nombre,
                      unidad: 'L',
                      controller: ctrl,
                      teorico: a.teoricaLt,
                      onChanged: (v) =>
                          setState(() => _vals['aditivo_${a.disenoMezclaAditivoId}'] = v),
                    ),
                  );
                }),

              // Legacy single-aditivo field (shown when no named aditivos).
              if (!hasNamedAditivos) ...[
                CampoPesajeCargas(
                  label: 'Aditivo',
                  unidad: 'L',
                  controller: _cAditivoLegacy,
                  teorico: receta?.aditivoLt,
                  requerido: false,
                  onChanged: (v) => setState(() => _vals['aditivo'] = v),
                ),
                const SizedBox(height: 18),
              ],

              // Acelerante always shown (required).
              if (hasNamedAditivos) const SizedBox(height: 18),
              CampoPesajeCargas(
                label: 'Acelerante',
                unidad: 'L',
                controller: _cAcelerante,
                teorico: receta?.aceleranteLt,
                onChanged: (v) => setState(() => _vals['acelerante'] = v),
              ),

              if (receta?.retardanteLt != null) ...[
                const SizedBox(height: 18),
                CampoPesajeCargas(
                  label: 'Retardante',
                  unidad: 'L',
                  controller: _cRetardante,
                  teorico: receta?.retardanteLt,
                  requerido: false,
                  onChanged: (v) => setState(() => _vals['retardante'] = v),
                ),
              ],

              if (receta?.fibraKg != null) ...[
                const SizedBox(height: 18),
                CampoPesajeCargas(
                  label: 'Fibra',
                  unidad: 'kg',
                  controller: _cFibra,
                  teorico: receta?.fibraKg,
                  requerido: false,
                  onChanged: (v) => setState(() => _vals['fibra'] = v),
                ),
              ],
            ],
          ),
        ),

        const SizedBox(height: 20),

        // ================================================================
        // SECTION: Especificaciones
        // ================================================================
        _sectionLabel(context, 'Especificaciones'),
        const SizedBox(height: 12),

        FieldGroup(
          expand: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Fraguado
              Text(
                'Fraguado',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedText(context),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _fraguadoChip(context, 'normal', 'Normal'),
                  const SizedBox(width: 8),
                  _fraguadoChip(context, 'rapido', 'Rápido'),
                ],
              ),
              const SizedBox(height: 18),

              // TMA
              _tmaField(context),
            ],
          ),
        ),

        const SizedBox(height: 32),

        // ================================================================
        // Submit button
        // ================================================================
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.black,
              disabledBackgroundColor:
                  AppColors.accent.withValues(alpha: 0.5),
              padding: const EdgeInsets.symmetric(vertical: 16),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Text(
                    'Registrar pesaje',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _sectionLabel(BuildContext context, String text) {
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: AppColors.mutedText(context),
      ),
    );
  }

  Widget _fraguadoChip(BuildContext context, String value, String label) {
    final selected = _fraguado == value;
    return GestureDetector(
      onTap: () => setState(() => _fraguado = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.accent
              : AppColors.border(context).withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? AppColors.accent
                : AppColors.border(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 14,
            color: selected ? Colors.black : AppColors.text(context),
          ),
        ),
      ),
    );
  }

  Widget _tmaField(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fillColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.045);

    return TextField(
      controller: _tmaCtrl,
      style: TextStyle(color: textColor),
      decoration: InputDecoration(
        labelText: 'TMA (tamaño máx. agregado)',
        hintText: 'ej. 5/20',
        hintStyle: TextStyle(color: mutedColor),
        filled: true,
        fillColor: fillColor,
        contentPadding:
            const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              BorderSide(color: AppColors.accentFg(context), width: 1.5),
        ),
      ),
    );
  }
}
