import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../config/http_client.dart' as http;
import '../data/mantenimiento_models.dart';
import '../data/mantenimiento_repository.dart';

class MantenimientoPdf {
  MantenimientoPdf._();

  static const _yellow = PdfColor.fromInt(0xFFFFCC00);
  static const _black = PdfColor.fromInt(0xFF111111);
  static const _greyLight = PdfColor.fromInt(0xFFF5F5F5);
  static const _borderGrey = PdfColor.fromInt(0xFF333333);
  static const _green = PdfColor.fromInt(0xFF1B7F3A);
  static const _red = PdfColor.fromInt(0xFFC62828);

  static const _meses = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  static Future<pw.MemoryImage?> _cargarLogo() async {
    for (final path in const [
      'assets/images/logo2.png',
      'assets/images/logo.png',
    ]) {
      try {
        final data = await rootBundle.load(path);
        return pw.MemoryImage(data.buffer.asUint8List());
      } catch (_) {}
    }
    return null;
  }

  /// Opens the native print / preview dialog for the weekly checklist.
  static Future<void> imprimirChecklist(
    Checklist checklist,
    ChecklistPlantilla plantilla,
  ) async {
    final bytes = await generarChecklistPdf(checklist, plantilla);
    await Printing.layoutPdf(
      name: 'Checklist_${checklist.unidad}_${checklist.folio}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  /// Opens the native share sheet for the weekly checklist PDF.
  static Future<void> compartirChecklist(
    Checklist checklist,
    ChecklistPlantilla plantilla,
  ) async {
    final bytes = await generarChecklistPdf(checklist, plantilla);
    await Printing.sharePdf(
      bytes: bytes,
      filename: 'Checklist_${checklist.unidad}_${checklist.folio}.pdf',
    );
  }

  /// Generates a single US-Letter portrait PDF replicating FN Concretos'
  /// paper format in yellow & black.
  static Future<Uint8List> generarChecklistPdf(
    Checklist checklist,
    ChecklistPlantilla plantilla,
  ) async {
    final logo = await _cargarLogo();
    final firmaBytes = await _descargarFirma(checklist.firmaUrl);

    final doc = pw.Document();
    final diasFechas = [
      for (var i = 0; i < 7; i++)
        fechaIsoMnt(checklist.semanaInicio.add(Duration(days: i))),
    ];

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _encabezado(logo: logo, folio: checklist.folio),
              pw.SizedBox(height: 6),
              pw.Container(
                color: _black,
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 5,
                  horizontal: 8,
                ),
                child: pw.Center(
                  child: pw.Text(
                    plantilla.titulo,
                    style: pw.TextStyle(
                      color: _yellow,
                      fontSize: 10.5,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 0.6,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 5),
              _bloqueMetadatos(checklist),
              pw.SizedBox(height: 6),
              _tablaDiaria(checklist, plantilla.diarias, diasFechas),
              pw.SizedBox(height: 6),
              _tablaSemanal(checklist, plantilla.semanales),
              pw.SizedBox(height: 5),
              _bloqueObservaciones(checklist.fallasObservaciones),
              pw.Spacer(),
              _pieYFirma(firmaBytes),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _encabezado({pw.MemoryImage? logo, required String folio}) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        if (logo != null)
          pw.Container(
            width: 56,
            height: 44,
            alignment: pw.Alignment.centerLeft,
            child: pw.Image(logo, fit: pw.BoxFit.contain),
          )
        else
          pw.Container(
            width: 52,
            height: 40,
            decoration: pw.BoxDecoration(
              color: _yellow,
              border: pw.Border.all(color: _black, width: 1.2),
            ),
            alignment: pw.Alignment.center,
            child: pw.Text(
              'FN',
              style: pw.TextStyle(
                color: _black,
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
        pw.SizedBox(width: 8),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Pedregal Adquisiciones S.A. de C.V.',
                style: pw.TextStyle(
                  fontSize: 10.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _black,
                ),
              ),
              pw.Text(
                '4a Sur entre 7a y 8a Sur #820 A, Tuxtla Gutiérrez, Chiapas',
                style: const pw.TextStyle(fontSize: 7.5, color: _black),
              ),
              pw.Text(
                'Tel. 961 329 4941   |   R.F.C. PAD2312063P9',
                style: const pw.TextStyle(fontSize: 7.5, color: _black),
              ),
            ],
          ),
        ),
        pw.Container(
          width: 96,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _black, width: 1.2),
          ),
          child: pw.Column(
            children: [
              pw.Container(
                width: double.infinity,
                color: _yellow,
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  'FOLIO',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Text(
                  folio,
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _bloqueMetadatos(Checklist c) {
    final ini = c.semanaInicio;
    final fin = c.semanaFin;
    final mes = _meses[fin.month - 1];
    final semanaTexto =
        'Semana del ${ini.day} al ${fin.day} de $mes del ${fin.year}';

    pw.Widget celda(String label, String value, {int flex = 1}) {
      return pw.Expanded(
        flex: flex,
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3.5),
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _borderGrey, width: 0.6),
          ),
          child: pw.RichText(
            text: pw.TextSpan(
              children: [
                pw.TextSpan(
                  text: '$label: ',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
                pw.TextSpan(
                  text: value,
                  style: const pw.TextStyle(fontSize: 7.5, color: _black),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return pw.Column(
      children: [
        pw.Row(
          children: [
            celda('Planta', c.planta, flex: 2),
            celda('No. económico', c.unidad, flex: 2),
            celda('Realizó', c.realizo, flex: 2),
          ],
        ),
        pw.Row(
          children: [
            celda('Periodo', semanaTexto),
          ],
        ),
      ],
    );
  }

  static pw.Widget _tablaDiaria(
    Checklist c,
    List<ChecklistItem> items,
    List<String> diasFechas,
  ) {
    const letras = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];

    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.6),
      columnWidths: {
        0: const pw.FixedColumnWidth(18),
        1: const pw.FlexColumnWidth(1),
        for (var i = 2; i < 9; i++) i: const pw.FixedColumnWidth(20),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _yellow),
          children: [
            _th('#', align: pw.TextAlign.center),
            _th('REVISIÓN DIARIA'),
            for (final fechaIso in diasFechas)
              _th(
                letras[DateTime.parse(fechaIso).weekday - 1],
                align: pw.TextAlign.center,
              ),
          ],
        ),
        for (var idx = 0; idx < items.length; idx++)
          pw.TableRow(
            decoration: idx.isOdd
                ? const pw.BoxDecoration(color: _greyLight)
                : null,
            children: [
              _td('${items[idx].orden}', align: pw.TextAlign.center, bold: true),
              _td(items[idx].texto),
              for (final fechaIso in diasFechas)
                _celdaMarca(c.respuestaPara(items[idx].id, fechaIso)?.cumple),
            ],
          ),
      ],
    );
  }

  static pw.Widget _celdaMarca(bool? cumple) {
    if (cumple == null) {
      return pw.SizedBox(height: 13);
    }
    return pw.Container(
      height: 13,
      alignment: pw.Alignment.center,
      child: pw.CustomPaint(
        size: const PdfPoint(9, 9),
        painter: (canvas, size) {
          if (cumple) {
            canvas
              ..setStrokeColor(_green)
              ..setLineWidth(1.3)
              ..moveTo(1.2, size.y * 0.45)
              ..lineTo(size.x * 0.4, 1.5)
              ..lineTo(size.x - 1.0, size.y - 1.2)
              ..strokePath();
          } else {
            canvas
              ..setStrokeColor(_red)
              ..setLineWidth(1.3)
              ..moveTo(1.5, 1.5)
              ..lineTo(size.x - 1.5, size.y - 1.5)
              ..moveTo(size.x - 1.5, 1.5)
              ..lineTo(1.5, size.y - 1.5)
              ..strokePath();
          }
        },
      ),
    );
  }

  static pw.Widget _tablaSemanal(Checklist c, List<ChecklistItem> items) {
    return pw.Table(
      border: pw.TableBorder.all(color: _borderGrey, width: 0.6),
      columnWidths: const {
        0: pw.FixedColumnWidth(18),
        1: pw.FlexColumnWidth(2.4),
        2: pw.FixedColumnWidth(62),
        3: pw.FlexColumnWidth(2.1),
      },
      children: [
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _yellow),
          children: [
            _th('#', align: pw.TextAlign.center),
            _th('REVISIÓN SEMANAL'),
            _th('FECHA', align: pw.TextAlign.center),
            _th('COMENTARIOS'),
          ],
        ),
        for (var idx = 0; idx < items.length; idx++)
          () {
            final item = items[idx];
            final r = c.respuestaSemanalPara(item.id);
            final lectura = (r?.lectura ?? '').trim();
            final com = (r?.comentario ?? '').trim();
            final textoComentarios = [
              if (lectura.isNotEmpty) 'Lectura: $lectura',
              if (com.isNotEmpty) com,
            ].join(' · ');

            return pw.TableRow(
              decoration: idx.isOdd
                  ? const pw.BoxDecoration(color: _greyLight)
                  : null,
              children: [
                _td('${item.orden}', align: pw.TextAlign.center, bold: true),
                _td(item.texto),
                _td(r?.fecha ?? '', align: pw.TextAlign.center),
                _td(textoComentarios),
              ],
            );
          }(),
      ],
    );
  }

  static pw.Widget _bloqueObservaciones(String texto) {
    return pw.Container(
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _borderGrey, width: 0.6),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Container(
            color: _yellow,
            padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
            child: pw.Text(
              'FALLAS Y OBSERVACIONES',
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: _black,
              ),
            ),
          ),
          pw.Container(
            constraints: const pw.BoxConstraints(minHeight: 34),
            padding: const pw.EdgeInsets.all(5),
            child: pw.Text(
              texto.trim().isEmpty ? 'Sin observaciones registradas.' : texto.trim(),
              style: const pw.TextStyle(fontSize: 7.5, color: _black),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pieYFirma(Uint8List? firmaBytes) {
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          flex: 3,
          child: pw.Padding(
            padding: const pw.EdgeInsets.only(right: 14, bottom: 4),
            child: pw.Text(
              'Cada semana enviamos una copia de esta verificación al Responsable de Mantenimiento y el original de cada unidad se conserva en la Planta durante un mes.',
              style: pw.TextStyle(
                fontSize: 7,
                fontStyle: pw.FontStyle.italic,
                color: _black,
              ),
            ),
          ),
        ),
        pw.Container(
          width: 190,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _borderGrey, width: 0.6),
          ),
          child: pw.Column(
            children: [
              pw.Container(
                height: 44,
                width: double.infinity,
                alignment: pw.Alignment.center,
                padding: const pw.EdgeInsets.all(3),
                child: firmaBytes != null
                    ? pw.Image(
                        pw.MemoryImage(firmaBytes),
                        fit: pw.BoxFit.contain,
                      )
                    : pw.SizedBox(),
              ),
              pw.Container(
                width: double.infinity,
                color: _yellow,
                padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
                alignment: pw.Alignment.center,
                child: pw.Text(
                  'FIRMA RESPONSABLE DE LA PLANTA',
                  style: pw.TextStyle(
                    fontSize: 6.8,
                    fontWeight: pw.FontWeight.bold,
                    color: _black,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Solicitudes (Siniestro / Servicio / Llantas / Falla) PDF
  // ---------------------------------------------------------------------------

  static Future<void> imprimirSolicitud(SolicitudMantenimiento s) async {
    final bytes = await generarSolicitudPdf(s);
    await Printing.layoutPdf(
      name: '${s.folio}_${s.unidad}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<void> compartirSolicitud(SolicitudMantenimiento s) async {
    final bytes = await generarSolicitudPdf(s);
    await Printing.sharePdf(
      bytes: bytes,
      filename: '${s.folio}_${s.unidad}.pdf',
    );
  }

  static Future<Uint8List> generarSolicitudPdf(SolicitudMantenimiento s) async {
    final logo = await _cargarLogo();
    final doc = pw.Document();
    final creado = s.createdAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final fechaTexto =
        '${two(creado.day)}/${two(creado.month)}/${creado.year} ${two(creado.hour)}:${two(creado.minute)}';

    final filasDatos = <(String, String)>[
      ('Unidad / No. económico', s.unidad),
      ('Planta', s.planta),
      ('Solicitante', s.solicitante),
      ('Estado', s.estado.label),
      ('Fecha de registro', fechaTexto),
      for (final entry in s.datos.entries)
        (_etiquetaCampo(entry.key), _formatearValor(entry.value)),
      ('Evidencias fotográficas', '${s.fotosUrls.length} foto(s) adjunta(s)'),
    ];

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.letter,
        margin: const pw.EdgeInsets.all(28),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _encabezado(logo: logo, folio: s.folio),
              pw.SizedBox(height: 10),
              pw.Container(
                color: _black,
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 6,
                  horizontal: 10,
                ),
                child: pw.Center(
                  child: pw.Text(
                    'REPORTE DE MANTENIMIENTO · ${s.tipo.label.toUpperCase()}',
                    style: pw.TextStyle(
                      color: _yellow,
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 14),
              pw.Table(
                border: pw.TableBorder.all(color: _borderGrey, width: 0.6),
                columnWidths: const {
                  0: pw.FlexColumnWidth(1.5),
                  1: pw.FlexColumnWidth(2.8),
                },
                children: [
                  for (var i = 0; i < filasDatos.length; i++)
                    pw.TableRow(
                      decoration: i.isOdd
                          ? const pw.BoxDecoration(color: _greyLight)
                          : null,
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(7),
                          child: pw.Text(
                            filasDatos[i].$1,
                            style: pw.TextStyle(
                              fontSize: 9,
                              fontWeight: pw.FontWeight.bold,
                              color: _black,
                            ),
                          ),
                        ),
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(7),
                          child: pw.Text(
                            filasDatos[i].$2,
                            style: const pw.TextStyle(
                              fontSize: 9,
                              color: _black,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              pw.Spacer(),
              pw.Text(
                'Documento generado desde la app móvil de Mantenimiento FN Concretos.',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontStyle: pw.FontStyle.italic,
                  color: _black,
                ),
                textAlign: pw.TextAlign.center,
              ),
            ],
          );
        },
      ),
    );
    return doc.save();
  }

  static String _etiquetaCampo(String key) => switch (key) {
    'fechaHora' => 'Fecha y hora',
    'lugar' => 'Lugar',
    'tipoSiniestro' => 'Tipo de siniestro',
    'descripcion' => 'Descripción',
    'danos' => 'Daños',
    'lesionados' => '¿Hubo lesionados?',
    'terceros' => '¿Terceros involucrados?',
    'tipoServicio' => 'Tipo de servicio',
    'urgencia' => 'Urgencia',
    'posiciones' => 'Posición(es) de llanta',
    'motivo' => 'Motivo',
    'estadoLlanta' => 'Estado actual',
    'comentario' => 'Comentario',
    'observaciones' => 'Observaciones',
    _ => key,
  };

  static String _formatearValor(dynamic val) {
    if (val is bool) return val ? 'Sí' : 'No';
    if (val is List) return val.join(', ');
    final s = val?.toString().trim() ?? '';
    return s.isEmpty ? '—' : s;
  }

  static pw.Widget _th(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 7.2,
          fontWeight: pw.FontWeight.bold,
          color: _black,
        ),
      ),
    );
  }

  static pw.Widget _td(
    String text, {
    pw.TextAlign align = pw.TextAlign.left,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 6.9,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: _black,
        ),
      ),
    );
  }

  /// The signature is stored as a public PNG URL (uploaded through a
  /// presigned URL), so the PDF downloads it at render time. Best-effort:
  /// a failed download simply renders a blank signature cell.
  static Future<Uint8List?> _descargarFirma(String? url) async {
    if (url == null || url.isEmpty) return null;
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      return res.bodyBytes;
    } catch (_) {
      return null;
    }
  }
}
