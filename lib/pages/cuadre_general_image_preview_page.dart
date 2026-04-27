import 'dart:io';
import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;

/// Pantalla de preview SOLO para exportación de Imagen del Cuadre General
/// Genera el PDF primero, luego lo convierte a imagen PNG
/// Muestra la imagen y permite compartirla
class CuadreGeneralImagePreviewPage extends StatefulWidget {
  final String tipo; // 'cup', 'usd', 'externos'
  final DateTime fecha;
  final List<CierreDiaSucursal> cierres;
  final Map<String, double>? acumulados;
  final List<ResumenAcumulado>? resumenes;
  final Map<String, String>? currencyCodesByAcumulado;
  final Map<String, dynamic>? datosRecogido;

  const CuadreGeneralImagePreviewPage({
    super.key,
    required this.tipo,
    required this.fecha,
    required this.cierres,
    this.acumulados,
    this.resumenes,
    this.currencyCodesByAcumulado,
    this.datosRecogido,
  });

  @override
  State<CuadreGeneralImagePreviewPage> createState() => _CuadreGeneralImagePreviewPageState();
}

class _CuadreGeneralImagePreviewPageState extends State<CuadreGeneralImagePreviewPage> {
  Uint8List? _imagenGenerada;
  bool _isGenerating = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _generarImagenDesdePDF();
  }

  Future<void> _generarImagenDesdePDF() async {
    setState(() {
      _isGenerating = true;
      _errorMessage = null;
    });

    try {
      // 1. Generar PDF
      final pdf = _buildPdf();
      final pdfBytes = await pdf.save();

      // 2. Convertir PDF a imagen con alta resolución
      final pageImages = <Uint8List>[];
      await for (var page in Printing.raster(pdfBytes, dpi: 300)) {
        final image = await page.toPng();
        pageImages.add(image);
      }

      if (pageImages.isEmpty) {
        throw Exception('No se pudo generar la imagen');
      }

      // 3. Si hay múltiples páginas, combinarlas verticalmente
      Uint8List finalImage;
      if (pageImages.length == 1) {
        finalImage = pageImages.first;
      } else {
        // Combinar múltiples páginas en una sola imagen larga
        finalImage = await _combinarImagenes(pageImages);
      }

      setState(() {
        _imagenGenerada = finalImage;
        _isGenerating = false;
      });
    } catch (e) {
      debugPrint('Error generando imagen: $e');
      setState(() {
        _errorMessage = 'Error al generar imagen: $e';
        _isGenerating = false;
      });
    }
  }

  Future<Uint8List> _combinarImagenes(List<Uint8List> imagenes) async {
    // Decodificar todas las imágenes
    final decodedImages = <img.Image>[];
    for (var imgBytes in imagenes) {
      final decoded = img.decodeImage(imgBytes);
      if (decoded != null) {
        decodedImages.add(decoded);
      }
    }

    if (decodedImages.isEmpty) {
      throw Exception('No se pudieron decodificar las imágenes');
    }

    // Calcular dimensiones de la imagen combinada
    final maxWidth = decodedImages.map((i) => i.width).reduce((a, b) => a > b ? a : b);
    final totalHeight = decodedImages.fold(0, (sum, i) => sum + i.height);

    // Crear imagen combinada
    final combined = img.Image(width: maxWidth, height: totalHeight);

    // Rellenar con blanco
    img.fill(combined, color: img.ColorRgb8(255, 255, 255));

    // Pegar cada página
    var yOffset = 0;
    for (var image in decodedImages) {
      img.compositeImage(combined, image, dstY: yOffset);
      yOffset += image.height;
    }

    // Codificar a PNG
    return Uint8List.fromList(img.encodePng(combined));
  }

  /// Construye el PDF según el tipo de cuadre
  dynamic _buildPdf() {
    switch (widget.tipo) {
      case 'cup':
        return PDFGenerator.generarCuadreCUP(
          fecha: widget.fecha,
          cierres: widget.cierres,
          datosRecogido: widget.datosRecogido,
        );
      case 'usd':
        return PDFGenerator.generarCuadreUSD(
          fecha: widget.fecha,
          cierres: widget.cierres,
          datosRecogido: widget.datosRecogido,
        );
      case 'externos':
        return PDFGenerator.generarCuadreExternos(
          fecha: widget.fecha,
          acumulados: widget.acumulados ?? {},
          resumenes: widget.resumenes ?? [],
          currencyCodesByAcumulado: widget.currencyCodesByAcumulado ?? const {},
        );
      default:
        return PDFGenerator.generarCuadreCUP(
          fecha: widget.fecha,
          cierres: widget.cierres,
          datosRecogido: widget.datosRecogido,
        );
    }
  }

  Future<void> _compartirImagen() async {
    if (_imagenGenerada == null) return;

    try {
      final directory = await getTemporaryDirectory();
      final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final filePath = '${directory.path}/CuadreGeneral_${widget.tipo.toUpperCase()}_$timestamp.png';
      final file = File(filePath);
      await file.writeAsBytes(_imagenGenerada!);

      await Share.shareXFiles(
        [XFile(filePath)],
        text: 'Cuadre General - ${DateFormat('dd/MM/yyyy').format(widget.fecha)}',
      );
    } catch (e) {
      debugPrint('Error compartiendo imagen: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al compartir imagen: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    String titulo;
    Color color;
    
    switch (widget.tipo) {
      case 'cup':
        titulo = 'Cuadre General - CUP/MN';
        color = Colors.blue.shade700;
        break;
      case 'usd':
        titulo = 'Cuadre General - USD';
        color = Colors.green.shade700;
        break;
      case 'externos':
        titulo = 'Acumulados Externos';
        color = Colors.orange.shade700;
        break;
      default:
        titulo = 'Cuadre General';
        color = Colors.blue.shade700;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Preview Imagen - $titulo'),
        backgroundColor: color,
        foregroundColor: Colors.white,
        actions: [
          if (_imagenGenerada != null)
            IconButton(
              icon: const Icon(Icons.share),
              tooltip: 'Compartir Imagen',
              onPressed: _compartirImagen,
            ),
        ],
      ),
      body: _isGenerating
          ? const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Generando imagen...'),
                ],
              ),
            )
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.error, size: 64, color: Colors.red.shade700),
                      const SizedBox(height: 16),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.red.shade700),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text('Reintentar'),
                        onPressed: _generarImagenDesdePDF,
                      ),
                    ],
                  ),
                )
              : _imagenGenerada != null
                  ? InteractiveViewer(
                      minScale: 0.5,
                      maxScale: 4.0,
                      child: Center(
                        child: Image.memory(_imagenGenerada!),
                      ),
                    )
                  : const Center(child: Text('No se pudo generar la imagen')),
    );
  }
}
