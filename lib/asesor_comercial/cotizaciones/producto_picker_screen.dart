import 'package:flutter/material.dart';

import '../../catalogo/producto.dart';
import '../../theme/app_colors.dart';
import '../asesor_comercial_widgets.dart';

/// Full-screen searchable picker over the catálogo productos, used by the
/// cotización form's partida rows. The catalog is too large for a dropdown, so
/// instead of one giant list this screen filters as you type (nombre, clave,
/// resistencia, categoría o revenimiento). Pops with the chosen [Producto], or
/// `null` if cancelled.
class ProductoPickerScreen extends StatefulWidget {
  /// Already-loaded catalog so the picker doesn't refetch — the form loaded it
  /// once (see `CotizacionFormScreen`).
  final List<Producto> productos;

  /// Highlighted with a check so the advisor sees the current choice.
  final int? seleccionadoId;

  const ProductoPickerScreen({
    super.key,
    required this.productos,
    this.seleccionadoId,
  });

  @override
  State<ProductoPickerScreen> createState() => _ProductoPickerScreenState();
}

class _ProductoPickerScreenState extends State<ProductoPickerScreen> {
  final _queryController = TextEditingController();

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  List<Producto> get _filtrados {
    final q = _queryController.text.trim().toLowerCase();
    if (q.isEmpty) return widget.productos;
    return widget.productos.where((p) {
      return p.nombre.toLowerCase().contains(q) ||
          (p.clave?.toLowerCase().contains(q) ?? false) ||
          (p.resistencia?.toLowerCase().contains(q) ?? false) ||
          (p.categoria?.toLowerCase().contains(q) ?? false) ||
          (p.revenimiento?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final textColor = AppColors.text(context);
    final mutedColor = AppColors.mutedText(context);
    final cardColor = AppColors.card(context);
    final borderColor = AppColors.border(context, alpha: 0.10);
    final fillColor = AppColors.border(context, alpha: 0.06);
    final resultados = _filtrados;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Elegir producto'),
        backgroundColor: AppColors.surfaceAlt(context),
        foregroundColor: textColor,
        elevation: 0,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: TextField(
              controller: _queryController,
              autofocus: true,
              style: TextStyle(color: textColor),
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Buscar por nombre, clave o resistencia',
                hintStyle: TextStyle(color: mutedColor),
                filled: true,
                fillColor: fillColor,
                contentPadding: const EdgeInsets.all(16),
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
                  borderSide: BorderSide(
                    color: AppColors.accentFg(context),
                    width: 1.5,
                  ),
                ),
                prefixIcon: Icon(Icons.search, color: mutedColor),
                suffixIcon: _queryController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: Icon(Icons.close, color: mutedColor),
                        onPressed: () => setState(_queryController.clear),
                      ),
              ),
            ),
          ),
          Expanded(
            child: resultados.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: EmptyState(
                      message: 'Sin productos que coincidan con la búsqueda',
                      icon: Icons.inventory_2_outlined,
                      cardColor: cardColor,
                      borderColor: borderColor,
                      mutedColor: mutedColor,
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    itemCount: resultados.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final producto = resultados[index];
                      final seleccionado = producto.id == widget.seleccionadoId;
                      final detalles = [
                        producto.clave,
                        producto.resistencia,
                        producto.revenimiento,
                      ].whereType<String>().where((s) => s.trim().isNotEmpty).join(' · ');
                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => Navigator.of(context).pop(producto),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: seleccionado ? AppColors.accent : borderColor,
                              width: seleccionado ? 1.5 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      producto.nombre,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: textColor,
                                      ),
                                    ),
                                    if (detalles.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        detalles,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: mutedColor,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (seleccionado)
                                Icon(
                                  Icons.check_circle,
                                  color: AppColors.accentFg(context),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
