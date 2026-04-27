import 'dart:io';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;

/// Pantalla de preview SOLO para exportación de Imagen
/// Genera el PDF primero, luego lo convierte a imagen PNG
/// Muestra la imagen y permite compartirla
class ImagePreviewPage extends StatefulWidget {
  final String sucursalNombre;
  final DateTime fecha;
  final List<Transaccion> transacciones;
  final List<PagoSucursal> pagos;
  final double saldoApertura;
  final double saldoCierre;
  final bool useLongImage;
  final bool esUSD;
  final List<MetodoEnvio>? metodos;
  final bool estaVinculadaAMensajero;
  final double? saldoRealSucursal;
  final List<EntregaMensajero> pagosMensajeroAClientes;
  final double? totalPagosMensajeroAClientesEnCalculo;

  const ImagePreviewPage({
    super.key,
    required this.sucursalNombre,
    required this.fecha,
    required this.transacciones,
    required this.pagos,
    required this.saldoApertura,
    required this.saldoCierre,
    required this.useLongImage,
    this.esUSD = false,
    this.metodos,
    this.estaVinculadaAMensajero = false,
    this.saldoRealSucursal,
    this.pagosMensajeroAClientes = const [],
    this.totalPagosMensajeroAClientesEnCalculo,
  });

  @override
  State<ImagePreviewPage> createState() => _ImagePreviewPageState();
}

class _ImagePreviewPageState extends State<ImagePreviewPage> {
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
      final metodosCurrency = widget.metodos != null
          ? Map<String, String>.fromEntries(
              widget.metodos!.map((m) => MapEntry(m.id, m.currencyCode)),
            )
          : null;
      
      final pdf = PdfGenerator.generarEstadoCuenta(
        sucursalNombre: widget.sucursalNombre,
        fecha: widget.fecha,
        transacciones: widget.transacciones,
        pagos: widget.pagos,
        pagosMensajeroAClientes: widget.pagosMensajeroAClientes,
        totalPagosMensajeroAClientesEnCalculo: widget.totalPagosMensajeroAClientesEnCalculo,
        saldoApertura: widget.saldoApertura,
        saldoCierre: widget.saldoCierre,
        esUSD: widget.esUSD,
        metodosCurrency: metodosCurrency,
        estaVinculadaAMensajero: widget.estaVinculadaAMensajero,
        saldoRealSucursal: widget.saldoRealSucursal,
      );

      final pdfBytes = await pdf.save();

      // 2. Convertir PDF a imagen con alta resolución
      // Usar rasterize del paquete printing con DPI alto
      final pageImages = <Uint8List>[];
      await for (var page in Printing.raster(pdfBytes, dpi: 300)) {
        final image = await page.toPng();
        pageImages.add(image);
      }

      if (pageImages.isEmpty) {
        throw Exception('No se pudo generar la imagen del PDF');
      }

      // 3. Si hay múltiples páginas, combinarlas en una sola imagen vertical si se solicitó
      Uint8List imagenFinal;
      if (pageImages.length == 1) {
        imagenFinal = pageImages[0];
      } else if (widget.useLongImage) {
        // Combinar todas las páginas en una imagen larga
        imagenFinal = await _combinarImagenes(pageImages);
      } else {
        // Usar solo la primera página
        imagenFinal = pageImages[0];
      }

      setState(() {
        _imagenGenerada = imagenFinal;
        _isGenerating = false;
      });
    } catch (e) {
      debugPrint('❌ Error generando imagen desde PDF: $e');
      setState(() {
        _errorMessage = 'Error al generar la imagen: $e';
        _isGenerating = false;
      });
    }
  }

  /// Combina múltiples imágenes PNG en una sola imagen vertical
  Future<Uint8List> _combinarImagenes(List<Uint8List> imagenes) async {
    if (imagenes.length == 1) return imagenes[0];

    // Decodificar todas las imágenes
    final decodedImages = imagenes.map((bytes) => img.decodeImage(bytes)).whereType<img.Image>().toList();

    if (decodedImages.isEmpty) {
      throw Exception('No se pudieron decodificar las imágenes');
    }

    // Calcular dimensiones de la imagen combinada
    final width = decodedImages.first.width;
    final totalHeight = decodedImages.fold<int>(0, (sum, image) => sum + image.height);

    // Crear imagen vacía
    final combined = img.Image(width: width, height: totalHeight);

    // Copiar cada imagen en su posición
    int currentY = 0;
    for (final image in decodedImages) {
      img.compositeImage(combined, image, dstY: currentY);
      currentY += image.height;
    }

    // Codificar a PNG
    return Uint8List.fromList(img.encodePng(combined));
  }

  Future<void> _compartirImagen() async {
    if (_imagenGenerada == null) return;

    try {
      final tempDir = await getTemporaryDirectory();
      final filename = 'EstadoCuenta_${widget.sucursalNombre}_${DateFormat('yyyyMMdd').format(widget.fecha)}.png';
      final file = File('${tempDir.path}/$filename');
      await file.writeAsBytes(_imagenGenerada!);

      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'Estado de Cuenta - ${widget.sucursalNombre}',
      );
    } catch (e) {
      debugPrint('❌ Error compartiendo imagen: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al compartir: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview Imagen - Estado de Cuenta'),
        backgroundColor: Colors.green.shade700,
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
      body: _buildBody(),
      bottomNavigationBar: _imagenGenerada != null
          ? Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 4,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: FilledButton.icon(
                onPressed: _compartirImagen,
                icon: const Icon(Icons.share),
                label: const Text('Compartir Imagen'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green.shade700,
                  minimumSize: const Size(double.infinity, 48),
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildBody() {
    if (_isGenerating) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Generando imagen desde PDF...'),
            SizedBox(height: 8),
            Text(
              'Esto puede tomar unos segundos',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(_errorMessage!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _generarImagenDesdePDF,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    if (_imagenGenerada == null) {
      return const Center(child: Text('No se pudo generar la imagen'));
    }

    return InteractiveViewer(
      minScale: 0.5,
      maxScale: 4.0,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 800),
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.2),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Image.memory(
            _imagenGenerada!,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
