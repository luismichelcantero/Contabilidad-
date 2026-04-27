import 'dart:io';

import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

/// Preview de imagen generado a partir del PDF del Acumulado Externo.
class AcumuladoExternoImagePreviewPage extends StatefulWidget {
  final String acumuladoNombre;
  final DateTime fecha;
  final String currencyCode;
  final List<MovimientoAcumulado> movimientos;
  final double apertura;
  final double subtotal;
  final double cierre;
  final bool useLongImage;

  const AcumuladoExternoImagePreviewPage({
    super.key,
    required this.acumuladoNombre,
    required this.fecha,
    required this.currencyCode,
    required this.movimientos,
    required this.apertura,
    required this.subtotal,
    required this.cierre,
    required this.useLongImage,
  });

  @override
  State<AcumuladoExternoImagePreviewPage> createState() => _AcumuladoExternoImagePreviewPageState();
}

class _AcumuladoExternoImagePreviewPageState extends State<AcumuladoExternoImagePreviewPage> {
  Uint8List? _imagenGenerada;
  bool _isGenerating = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _generarImagen();
  }

  Future<void> _generarImagen() async {
    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });

    try {
      final pdf = PdfGenerator.generarEstadoCuentaAcumuladoExterno(
        acumuladoNombre: widget.acumuladoNombre,
        fecha: widget.fecha,
        currencyCode: widget.currencyCode,
        movimientos: widget.movimientos,
        apertura: widget.apertura,
        subtotal: widget.subtotal,
        cierre: widget.cierre,
      );
      final pdfBytes = await pdf.save();

      final pageImages = <Uint8List>[];
      await for (final page in Printing.raster(pdfBytes, dpi: 300)) {
        pageImages.add(await page.toPng());
      }
      if (pageImages.isEmpty) throw Exception('No se pudo generar la imagen del PDF');

      Uint8List finalImage;
      if (pageImages.length == 1) {
        finalImage = pageImages[0];
      } else if (widget.useLongImage) {
        finalImage = await _combinarImagenes(pageImages);
      } else {
        finalImage = pageImages[0];
      }

      if (!mounted) return;
      setState(() {
        _imagenGenerada = finalImage;
        _isGenerating = false;
      });
    } catch (e) {
      debugPrint('❌ Error generando imagen (acumulado externo): $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Error al generar la imagen: $e';
        _isGenerating = false;
      });
    }
  }

  Future<Uint8List> _combinarImagenes(List<Uint8List> imagenes) async {
    final decodedImages = imagenes.map(img.decodeImage).whereType<img.Image>().toList();
    if (decodedImages.isEmpty) throw Exception('No se pudieron decodificar las imágenes');

    final width = decodedImages.first.width;
    final totalHeight = decodedImages.fold<int>(0, (sum, i) => sum + i.height);
    final combined = img.Image(width: width, height: totalHeight);
    img.fill(combined, color: img.ColorRgb8(255, 255, 255));

    int y = 0;
    for (final image in decodedImages) {
      img.compositeImage(combined, image, dstY: y);
      y += image.height;
    }
    return Uint8List.fromList(img.encodePng(combined));
  }

  Future<void> _compartir() async {
    final bytes = _imagenGenerada;
    if (bytes == null) return;

    try {
      final tempDir = await getTemporaryDirectory();
      final dateStamp = DateFormat('yyyyMMdd').format(widget.fecha);
      final safeName = widget.acumuladoNombre.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
      final filename = 'EstadoCuenta_${safeName}_$dateStamp.png';
      final file = File('${tempDir.path}/$filename');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: 'Estado de cuenta - ${widget.acumuladoNombre}');
    } catch (e) {
      debugPrint('❌ Error compartiendo imagen (acumulado externo): $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al compartir: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Preview Imagen - ${widget.acumuladoNombre}'),
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        actions: [
          if (_imagenGenerada != null)
            IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'Compartir Imagen',
              onPressed: _compartir,
            ),
        ],
      ),
      body: _isGenerating
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(child: Text(_errorMessage!))
              : InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4,
                  child: Center(child: Image.memory(_imagenGenerada!)),
                ),
      bottomNavigationBar: _imagenGenerada == null
          ? null
          : Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.1), blurRadius: 4, offset: const Offset(0, -2)),
                ],
              ),
              child: FilledButton.icon(
                onPressed: _compartir,
                icon: const Icon(Icons.share),
                label: const Text('Compartir Imagen'),
                style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              ),
            ),
    );
  }
}
