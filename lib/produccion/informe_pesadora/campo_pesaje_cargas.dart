import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_colors.dart';

/// A material-capture field that supports two entry modes:
///
/// **Direct entry** — the operator types the total value straight into the
/// main field (useful when the whole load was weighed in one shot).
///
/// **Cargas mode** — tapping "+" adds individual load inputs ("Carga 1",
/// "Carga 2", …). While at least one carga exists, the main field shows
/// the running sum as read-only. Removing all cargas restores direct entry.
///
/// Both modes yield a single `double` value via [onChanged].  The reference
/// theoretical value ([teorico]) is shown below the field; a live deviation
/// percentage is coloured green / amber / red following the web rule:
///   |dev| ≤ 2% → green, ≤ 5% → amber, > 5% → red.
///   No colour while value is 0.
class CampoPesajeCargas extends StatefulWidget {
  final String label;
  final String unidad;

  /// Theoretical (humidity-adjusted) reference value. Null = not available.
  final double? teorico;

  /// Whether this field is mandatory (shown in the submit validation).
  final bool requerido;

  /// Called whenever the effective value changes.
  final ValueChanged<double> onChanged;

  /// External controller — allows the parent screen to read the final value
  /// and to reset all fields (e.g. after a successful submit).
  final CampoPesajeCargasController controller;

  const CampoPesajeCargas({
    super.key,
    required this.label,
    required this.unidad,
    required this.controller,
    required this.onChanged,
    this.teorico,
    this.requerido = true,
  });

  @override
  State<CampoPesajeCargas> createState() => _CampoPesajeCargasState();
}

/// Holds the mutable state for a [CampoPesajeCargas] instance and exposes
/// [value] / [reset] to the parent screen.
class CampoPesajeCargasController {
  _CampoPesajeCargasState? _state;

  /// Current effective value (sum of cargas, or direct-entry value).
  double get value => _state?._effectiveValue ?? 0;

  /// Resets the field to 0 with no cargas.
  void reset() => _state?._reset();

  void _attach(_CampoPesajeCargasState state) => _state = state;
  void _detach(_CampoPesajeCargasState state) {
    if (_state == state) _state = null;
  }
}

class _CampoPesajeCargasState extends State<CampoPesajeCargas> {
  // --- direct-entry controller ---
  final _directCtrl = TextEditingController();

  // --- cargas list ---
  final List<TextEditingController> _cargaCtrl = [];

  // -----------------------------------------------------------------------
  // Lifecycle
  // -----------------------------------------------------------------------

  @override
  void initState() {
    super.initState();
    widget.controller._attach(this);
    _directCtrl.addListener(_onDirectChanged);
  }

  @override
  void didUpdateWidget(CampoPesajeCargas old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller._detach(this);
      widget.controller._attach(this);
    }
  }

  @override
  void dispose() {
    widget.controller._detach(this);
    _directCtrl.dispose();
    for (final c in _cargaCtrl) {
      c.dispose();
    }
    super.dispose();
  }

  // -----------------------------------------------------------------------
  // Value logic
  // -----------------------------------------------------------------------

  bool get _hasCargasMode => _cargaCtrl.isNotEmpty;

  double get _effectiveValue {
    if (_hasCargasMode) {
      return _cargaCtrl.fold(0.0, (sum, c) {
        return sum + (double.tryParse(c.text.trim()) ?? 0);
      });
    }
    return double.tryParse(_directCtrl.text.trim()) ?? 0;
  }

  void _notify() => widget.onChanged(_effectiveValue);

  void _onDirectChanged() {
    if (!_hasCargasMode) {
      setState(() {});
      _notify();
    }
  }

  void _onCargaChanged() {
    setState(() {});
    _notify();
  }

  // -----------------------------------------------------------------------
  // Cargas management
  // -----------------------------------------------------------------------

  void _addCarga() {
    final ctrl = TextEditingController();
    ctrl.addListener(_onCargaChanged);
    setState(() => _cargaCtrl.add(ctrl));
    _notify();
  }

  void _removeCarga(int index) {
    final ctrl = _cargaCtrl.removeAt(index);
    ctrl.removeListener(_onCargaChanged);
    ctrl.dispose();
    setState(() {});
    _notify();
  }

  // -----------------------------------------------------------------------
  // Reset (called by controller)
  // -----------------------------------------------------------------------

  void _reset() {
    _directCtrl.clear();
    for (final c in _cargaCtrl) {
      c.dispose();
    }
    _cargaCtrl.clear();
    setState(() {});
    _notify();
  }

  // -----------------------------------------------------------------------
  // Deviation helpers
  // -----------------------------------------------------------------------

  Color? _desvColor(double val, double teo) {
    if (val == 0 || teo == 0) return null;
    final dev = ((val - teo) / teo * 100).abs();
    if (dev <= 2) return AppColors.success;
    if (dev <= 5) return AppColors.warning;
    return AppColors.error;
  }

  String _desvText(double val, double teo) {
    if (val == 0 || teo == 0) return '';
    final dev = (val - teo) / teo * 100;
    final sign = dev >= 0 ? '+' : '';
    return ' ($sign${dev.toStringAsFixed(1)}%)';
  }

  // -----------------------------------------------------------------------
  // Build helpers
  // -----------------------------------------------------------------------

  Widget _buildDirectField(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final fillColor = isDark
        ? Colors.white.withValues(alpha: 0.06)
        : Colors.black.withValues(alpha: 0.045);

    return TextField(
      controller: _directCtrl,
      readOnly: _hasCargasMode,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
      ],
      style: TextStyle(
        color: textColor,
        fontWeight: _hasCargasMode ? FontWeight.w700 : FontWeight.normal,
      ),
      decoration: InputDecoration(
        labelText: widget.requerido ? widget.label : '${widget.label} (opcional)',
        suffixText: widget.unidad,
        suffixStyle: TextStyle(color: mutedColor),
        filled: true,
        fillColor: fillColor,
        contentPadding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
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
          borderSide: BorderSide(color: AppColors.accentFg(context), width: 1.5),
        ),
      ),
    );
  }

  Widget _buildCargaRow(BuildContext context, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final fillColor = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : Colors.black.withValues(alpha: 0.035);

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _cargaCtrl[index],
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
              ],
              style: TextStyle(color: textColor, fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Carga ${index + 1}',
                suffixText: widget.unidad,
                suffixStyle: TextStyle(color: mutedColor, fontSize: 13),
                filled: true,
                fillColor: fillColor,
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide:
                      BorderSide(color: AppColors.accentFg(context), width: 1.2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _removeCarga(index),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.remove,
                color: AppColors.error,
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final val = _effectiveValue;
    final teo = widget.teorico;
    final mutedColor = AppColors.mutedText(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // --- main field row + "+" button ---
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(child: _buildDirectField(context)),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _addCarga,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.add,
                  color: AppColors.accent,
                  size: 20,
                ),
              ),
            ),
          ],
        ),

        // --- theoretical reference + deviation ---
        if (teo != null) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                'Teórico: ${_fmtNum(teo)} ${widget.unidad}',
                style: TextStyle(fontSize: 11.5, color: mutedColor),
              ),
              if (val > 0)
                Text(
                  _desvText(val, teo),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _desvColor(val, teo),
                  ),
                ),
            ],
          ),
        ],

        // --- individual load rows ---
        if (_hasCargasMode) ...[
          const SizedBox(height: 2),
          ...List.generate(
            _cargaCtrl.length,
            (i) => _buildCargaRow(context, i),
          ),
        ],
      ],
    );
  }

  String _fmtNum(double v) {
    if (v == v.truncateToDouble()) {
      // Integer — format with thousands separator, no decimals.
      final parts = v.toInt().toString().split('').reversed.toList();
      final buf = <String>[];
      for (var i = 0; i < parts.length; i++) {
        if (i > 0 && i % 3 == 0) buf.add(',');
        buf.add(parts[i]);
      }
      return buf.reversed.join();
    }
    return v.toStringAsFixed(1);
  }
}
