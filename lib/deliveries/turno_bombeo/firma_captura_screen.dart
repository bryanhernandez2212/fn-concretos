import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../auth/auth_service.dart';
import '../../operaciones/operaciones_service.dart';
import '../../theme/app_colors.dart';

/// Generic on-screen signature capture that uploads the drawn PNG to R2 via
/// the presigned-URL flow and pops the resulting `publicUrl` (String).
///
/// Same mechanism as `deliveries/evidencias/signature_screen.dart`, but
/// decoupled from any one resource: the caller decides what to do with the
/// URL (here, the three firmas captured when closing a turno de bombeo).
class FirmaCapturaScreen extends StatefulWidget {
  /// Label shown in the app bar, e.g. "Firma del operador".
  final String titulo;

  /// Carpeta used for the presigned upload (e.g. 'turno-bombeo-firmas').
  final String carpeta;

  const FirmaCapturaScreen({
    super.key,
    required this.titulo,
    this.carpeta = 'turno-bombeo-firmas',
  });

  @override
  State<FirmaCapturaScreen> createState() => _FirmaCapturaScreenState();
}

class _FirmaCapturaScreenState extends State<FirmaCapturaScreen> {
  final List<List<Offset>> _strokes = [];
  final _signatureKey = GlobalKey();
  bool _submitting = false;
  String? _errorText;

  void _onPanStart(DragStartDetails details) {
    setState(() => _strokes.add([details.localPosition]));
  }

  void _onPanUpdate(DragUpdateDetails details) {
    setState(() => _strokes.last.add(details.localPosition));
  }

  void _clear() => setState(() => _strokes.clear());

  Future<void> _accept() async {
    if (_strokes.isEmpty) {
      setState(() => _errorText = 'Falta capturar la firma');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final boundary =
          _signatureKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = byteData!.buffer.asUint8List();

      final nombreArchivo =
          'firma_${DateTime.now().millisecondsSinceEpoch}.png';
      final presigned = await OperacionesService.presignedUploadUrl(
        carpeta: widget.carpeta,
        nombreArchivo: nombreArchivo,
        contentType: 'image/png',
      );
      await OperacionesService.subirArchivoPresignado(
        presigned.uploadUrl,
        pngBytes,
        'image/png',
      );

      if (!mounted) return;
      Navigator.of(context).pop(presigned.publicUrl);
    } on AuthException catch (e) {
      setState(() => _errorText = e.message);
    } catch (_) {
      setState(() => _errorText = 'No se pudo subir la firma');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : Colors.black87;
    final mutedColor = (isDark ? Colors.white : Colors.black).withValues(
      alpha: 0.55,
    );
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.12);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo),
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        foregroundColor: isDark ? Colors.white : Colors.black,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            children: [
              Text(
                'Firma en el recuadro para capturarla',
                style: TextStyle(fontSize: 13.5, color: mutedColor),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(20),
                    child: RepaintBoundary(
                      key: _signatureKey,
                      child: Stack(
                        children: [
                          Container(color: Colors.white),
                          if (_strokes.isEmpty)
                            const Center(
                              child: Text(
                                'Firme aquí',
                                style: TextStyle(
                                  color: Colors.black26,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          GestureDetector(
                            onPanStart: _onPanStart,
                            onPanUpdate: _onPanUpdate,
                            child: CustomPaint(
                              painter: _FirmaPainter(_strokes),
                              size: Size.infinite,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 12),
                Text(
                  _errorText!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _submitting ? null : _clear,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Limpiar'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: textColor,
                      side: BorderSide(color: borderColor),
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 20,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _submitting ? null : _accept,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        foregroundColor: AppColors.onAccent,
                        disabledBackgroundColor: AppColors.accent.withValues(
                          alpha: 0.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.black,
                              ),
                            )
                          : const Text(
                              'Guardar firma',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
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

class _FirmaPainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _FirmaPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FirmaPainter oldDelegate) => true;
}
