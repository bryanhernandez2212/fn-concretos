import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_update_info.dart';
import 'app_update_service.dart';

enum _Estado { listo, descargando, instalando, error }

/// Diálogo moderno de actualización: versión instalada vs. nueva, changelog,
/// tamaño del APK, botón "Actualizar ahora" y "Más tarde" (solo si la
/// actualización es opcional). Cuando [AppUpdateInfo.mandatory] es `true` el
/// diálogo no se puede cerrar hasta completar la actualización, lo que bloquea
/// el acceso a las funcionalidades de la app.
class AppUpdateDialog extends StatefulWidget {
  final AppUpdateInfo info;

  const AppUpdateDialog({super.key, required this.info});

  @override
  State<AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<AppUpdateDialog> {
  _Estado _estado = _Estado.listo;
  double? _progreso;
  String? _error;

  bool get _obligatoria => widget.info.mandatory;

  Future<void> _actualizar() async {
    setState(() {
      _estado = _Estado.descargando;
      _progreso = 0;
      _error = null;
    });
    try {
      final ruta = await AppUpdateService.descargarYVerificar(
        widget.info,
        onProgreso: (p) {
          if (mounted) setState(() => _progreso = p);
        },
      );
      if (!mounted) return;

      final puedeInstalar = await AppUpdateService.puedeInstalarPaquetes();
      if (!mounted) return;
      if (!puedeInstalar) {
        // Android 8+: se abre Ajustes para conceder "instalar apps de esta
        // fuente"; al volver, "Reintentar" continúa sin re-descargar (el APK
        // ya quedó verificado en caché).
        await AppUpdateService.abrirAjustesOrigenDesconocido();
        if (!mounted) return;
        setState(() {
          _estado = _Estado.error;
          _error = 'Concede el permiso para instalar apps de esta fuente y vuelve a intentar.';
        });
        return;
      }

      await AppUpdateService.lanzarInstalador(ruta);
      if (mounted) setState(() => _estado = _Estado.instalando);
    } on AppUpdateException catch (e) {
      if (mounted) {
        setState(() {
          _estado = _Estado.error;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _estado = _Estado.error;
          _error = 'Ocurrió un error al actualizar.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final cardColor = AppColors.card(context);
    final borderColor = AppColors.border(context, alpha: 0.12);
    final info = widget.info;

    // El sistema nunca cierra el diálogo por su cuenta (ni con atrás): un
    // toque accidental fuera no debe descartarlo ni marcarlo como pospuesto.
    // En una actualización opcional, atrás equivale a "Más tarde".
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _obligatoria) return;
        Navigator.of(context).pop(true);
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: borderColor),
          ),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _encabezado(textColor, mutedColor),
              const SizedBox(height: 18),
              _versionRow(textColor, mutedColor),
              const SizedBox(height: 12),
              _chips(mutedColor),
              if (info.changelog.isNotEmpty) ...[
                const SizedBox(height: 18),
                _novedades(textColor, mutedColor),
              ],
              const SizedBox(height: 18),
              _seccionEstado(textColor, mutedColor),
              const SizedBox(height: 18),
              _botones(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _encabezado(Color textColor, Color mutedColor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.15),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.system_update_alt_rounded, color: AppColors.accent, size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _obligatoria ? 'Actualización obligatoria' : 'Nueva versión disponible',
                style: TextStyle(color: textColor, fontSize: 17.5, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              Text(
                _obligatoria
                    ? 'Necesitas actualizar para continuar usando la app'
                    : 'Hay una nueva versión de FN Concretos lista para instalar',
                style: TextStyle(color: mutedColor, fontSize: 12.5, height: 1.3),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _versionRow(Color textColor, Color mutedColor) {
    final info = widget.info;
    Widget bloque(String etiqueta, String valor, Color color) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(etiqueta, style: TextStyle(color: mutedColor, fontSize: 11.5, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(valor, style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w700)),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border(context, alpha: 0.08)),
      ),
      child: Row(
        children: [
          bloque('Versión instalada', info.versionInstalada, mutedColor),
          Icon(Icons.arrow_forward_rounded, color: mutedColor, size: 18),
          const SizedBox(width: 8),
          bloque('Nueva versión', info.versionConBuild, AppColors.accentFg(context)),
        ],
      ),
    );
  }

  Widget _chips(Color mutedColor) {
    Widget chip(IconData icono, String texto) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border(context, alpha: 0.1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icono, size: 14, color: mutedColor),
              const SizedBox(width: 6),
              Text(texto, style: TextStyle(color: mutedColor, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(Icons.download_rounded, 'Tamaño: ${widget.info.tamanoLegible}'),
        if (_obligatoria) chip(Icons.lock_outline_rounded, 'Obligatoria'),
        if (widget.info.sha256 != null) chip(Icons.verified_outlined, 'Verificado SHA-256'),
      ],
    );
  }

  Widget _novedades(Color textColor, Color mutedColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Novedades', style: TextStyle(color: textColor, fontSize: 13.5, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 170),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in widget.info.changelog)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item,
                            style: TextStyle(color: mutedColor, fontSize: 13, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _seccionEstado(Color textColor, Color mutedColor) {
    switch (_estado) {
      case _Estado.listo:
        return const SizedBox.shrink();
      case _Estado.descargando:
        final pct = _progreso == null ? null : '${(_progreso! * 100).toStringAsFixed(0)}%';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Descargando actualización…', style: TextStyle(color: mutedColor, fontSize: 12.5)),
                if (pct != null)
                  Text(pct, style: TextStyle(color: textColor, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: _progreso,
                minHeight: 7,
                backgroundColor: AppColors.border(context, alpha: 0.15),
                valueColor: const AlwaysStoppedAnimation<Color>(AppColors.accent),
              ),
            ),
          ],
        );
      case _Estado.instalando:
        return Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Abriendo el instalador… confirma la instalación en tu dispositivo.',
                style: TextStyle(color: mutedColor, fontSize: 12.5),
              ),
            ),
          ],
        );
      case _Estado.error:
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.error.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, color: AppColors.error, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _error ?? 'Ocurrió un error.',
                  style: const TextStyle(color: AppColors.error, fontSize: 12.5, height: 1.3),
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _botones() {
    final puedePosponer = !_obligatoria && _estado != _Estado.instalando;

    final secundario = TextButton(
      onPressed: puedePosponer ? () => Navigator.of(context).pop(true) : null,
      child: Text('Más tarde', style: TextStyle(color: AppColors.mutedText(context), fontWeight: FontWeight.w600)),
    );

    final Widget principal;
    if (_estado == _Estado.descargando) {
      principal = const ElevatedButton(
        onPressed: null,
        style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Color(0xFF3A3A3A))),
        child: Text('Descargando…'),
      );
    } else if (_estado == _Estado.instalando) {
      principal = const ElevatedButton(onPressed: null, child: Text('Instalando…'));
    } else {
      principal = ElevatedButton.icon(
        onPressed: _actualizar,
        icon: Icon(_estado == _Estado.error ? Icons.refresh_rounded : Icons.download_rounded, size: 18),
        label: Text(_estado == _Estado.error ? 'Reintentar' : 'Actualizar ahora'),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          textStyle: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (puedePosponer) ...[secundario, const SizedBox(width: 8)],
        principal,
      ],
    );
  }
}
