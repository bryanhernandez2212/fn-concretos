import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_feedback.dart';

/// Reusable local signature capture screen matching the canvas pattern in
/// `deliveries/evidencias/signature_screen.dart`. Returns the raw PNG bytes to
/// the caller, which uploads them through a presigned URL and keeps the
/// resulting public URL.
class FirmaPadScreen extends StatefulWidget {
  final String titulo;
  final String subtitulo;

  const FirmaPadScreen({
    super.key,
    this.titulo = 'Firma del responsable',
    this.subtitulo = 'Firma en el recuadro para validar la hoja semanal',
  });

  @override
  State<FirmaPadScreen> createState() => _FirmaPadScreenState();
}

class _FirmaPadScreenState extends State<FirmaPadScreen> {
  final List<List<Offset>> _strokes = [];
  final _signatureKey = GlobalKey();
  bool _exporting = false;

  void _onPanStart(DragStartDetails details) {
    setState(() => _strokes.add([details.localPosition]));
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.last.add(details.localPosition));
  }

  void _clear() => setState(() => _strokes.clear());

  Future<void> _accept() async {
    if (_strokes.isEmpty) {
      AppSnack.error(context, 'Falta capturar la firma');
      return;
    }
    setState(() => _exporting = true);
    try {
      final boundary =
          _signatureKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final pngBytes = Uint8List.view(byteData!.buffer);
      if (!mounted) return;
      Navigator.of(context).pop(pngBytes);
    } catch (_) {
      if (mounted) AppSnack.error(context, 'No se pudo procesar la firma');
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final borderColor = AppColors.border(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            children: [
              Text(
                widget.subtitulo,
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
                              painter: _MntSignaturePainter(_strokes),
                              size: Size.infinite,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  SizedBox(
                    height: 52,
                    child: OutlinedButton.icon(
                      onPressed: _exporting ? null : _clear,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Limpiar'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: textColor,
                        side: BorderSide(color: borderColor),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _exporting ? null : _accept,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accent,
                          foregroundColor: AppColors.onAccent,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _exporting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.4,
                                  color: Colors.black,
                                ),
                              )
                            : const Text(
                                'Aceptar firma',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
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

class _MntSignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _MntSignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black87
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      for (var i = 0; i < stroke.length - 1; i++) {
        canvas.drawLine(stroke[i], stroke[i + 1], paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MntSignaturePainter oldDelegate) => true;
}
