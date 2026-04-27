import 'dart:io';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:contabilidad/pages/pdf_preview_page.dart';
import 'package:contabilidad/pages/image_preview_page.dart';
import 'package:contabilidad/pages/acumulado_externo_pdf_preview_page.dart';
import 'package:contabilidad/pages/acumulado_externo_image_preview_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/widgets.dart' as pw;

/// Servicio centralizado para exportación de estados de cuenta
/// Maneja tanto exportación PDF como Imagen
class ExportService {
  /// Construye el PDF del estado de cuenta
  static pw.Document buildEstadoCuentaPdf({
    required String sucursalNombre,
    required DateTime fecha,
    required List<Transaccion> transacciones,
    required List<PagoSucursal> pagos,
    required double saldoApertura,
    required double saldoCierre,
    bool esUSD = false,
    List<MetodoEnvio>? metodos,
    bool estaVinculadaAMensajero = false,
    double? saldoRealSucursal,
    List<EntregaMensajero> pagosMensajeroAClientes = const [],
    double? totalPagosMensajeroAClientesEnCalculo,
  }) {
    // Construir mapa de currencyCode por metodoId
    final metodosCurrency = metodos != null
        ? Map<String, String>.fromEntries(
            metodos.map((m) => MapEntry(m.id, m.currencyCode)),
          )
        : null;
    
    return PdfGenerator.generarEstadoCuenta(
      sucursalNombre: sucursalNombre,
      fecha: fecha,
      transacciones: transacciones,
      pagos: pagos,
      pagosMensajeroAClientes: pagosMensajeroAClientes,
      totalPagosMensajeroAClientesEnCalculo: totalPagosMensajeroAClientesEnCalculo,
      saldoApertura: saldoApertura,
      saldoCierre: saldoCierre,
      esUSD: esUSD,
      metodosCurrency: metodosCurrency,
      estaVinculadaAMensajero: estaVinculadaAMensajero,
      saldoRealSucursal: saldoRealSucursal,
    );
  }

  /// Muestra el preview del PDF y permite compartirlo
  static Future<void> showEstadoCuentaPdfPreview(
    BuildContext context, {
    required String sucursalNombre,
    required DateTime fecha,
    required List<Transaccion> transacciones,
    required List<PagoSucursal> pagos,
    required double saldoApertura,
    required double saldoCierre,
    bool esUSD = false,
    List<MetodoEnvio>? metodos,
    bool estaVinculadaAMensajero = false,
    double? saldoRealSucursal,
    List<EntregaMensajero> pagosMensajeroAClientes = const [],
    double? totalPagosMensajeroAClientesEnCalculo,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => PdfPreviewPage(
          sucursalNombre: sucursalNombre,
          fecha: fecha,
          transacciones: transacciones,
          pagos: pagos,
          saldoApertura: saldoApertura,
          saldoCierre: saldoCierre,
          esUSD: esUSD,
          metodos: metodos,
          estaVinculadaAMensajero: estaVinculadaAMensajero,
          saldoRealSucursal: saldoRealSucursal,
          pagosMensajeroAClientes: pagosMensajeroAClientes,
          totalPagosMensajeroAClientesEnCalculo: totalPagosMensajeroAClientesEnCalculo,
        ),
      ),
    );
  }

  /// Muestra el preview de la imagen y permite compartirla
  /// Si el PDF tiene múltiples páginas, pregunta si quiere verlas separadas o como imagen larga
  static Future<void> showEstadoCuentaImagePreview(
    BuildContext context, {
    required String sucursalNombre,
    required DateTime fecha,
    required List<Transaccion> transacciones,
    required List<PagoSucursal> pagos,
    required double saldoApertura,
    required double saldoCierre,
    bool esUSD = false,
    List<MetodoEnvio>? metodos,
    bool estaVinculadaAMensajero = false,
    double? saldoRealSucursal,
    List<EntregaMensajero> pagosMensajeroAClientes = const [],
    double? totalPagosMensajeroAClientesEnCalculo,
  }) async {
    // Primero, generar el PDF para contar las páginas
    final pdf = buildEstadoCuentaPdf(
      sucursalNombre: sucursalNombre,
      fecha: fecha,
      transacciones: transacciones,
      pagos: pagos,
      saldoApertura: saldoApertura,
      saldoCierre: saldoCierre,
      esUSD: esUSD,
      metodos: metodos,
      estaVinculadaAMensajero: estaVinculadaAMensajero,
      saldoRealSucursal: saldoRealSucursal,
      pagosMensajeroAClientes: pagosMensajeroAClientes,
      totalPagosMensajeroAClientesEnCalculo: totalPagosMensajeroAClientesEnCalculo,
    );

    final pdfBytes = await pdf.save();
    
    // Convertir a imágenes para contar páginas
    final pageImages = <Uint8List>[];
    await for (var page in Printing.raster(pdfBytes, dpi: 300)) {
      final image = await page.toPng();
      pageImages.add(image);
    }

    if (pageImages.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error: No se pudo generar la imagen')),
        );
      }
      return;
    }

    // Si solo hay una página, ir directo al preview
    if (pageImages.length == 1) {
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ImagePreviewPage(
              sucursalNombre: sucursalNombre,
              fecha: fecha,
              transacciones: transacciones,
              pagos: pagos,
              saldoApertura: saldoApertura,
              saldoCierre: saldoCierre,
              useLongImage: false, // Solo hay una página
              esUSD: esUSD,
              metodos: metodos,
              estaVinculadaAMensajero: estaVinculadaAMensajero,
              saldoRealSucursal: saldoRealSucursal,
              pagosMensajeroAClientes: pagosMensajeroAClientes,
              totalPagosMensajeroAClientesEnCalculo: totalPagosMensajeroAClientesEnCalculo,
            ),
          ),
        );
      }
      return;
    }

    // Si hay múltiples páginas, preguntar al usuario
    if (context.mounted) {
      final useLongImage = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Exportar como imagen'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'El documento tiene ${pageImages.length} páginas.',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: 16),
              const Text('¿Cómo deseas exportarlo?'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Páginas separadas'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Imagen larga'),
            ),
          ],
        ),
      );

      if (useLongImage != null && context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ImagePreviewPage(
              sucursalNombre: sucursalNombre,
              fecha: fecha,
              transacciones: transacciones,
              pagos: pagos,
              saldoApertura: saldoApertura,
              saldoCierre: saldoCierre,
              useLongImage: useLongImage,
              esUSD: esUSD,
              metodos: metodos,
              estaVinculadaAMensajero: estaVinculadaAMensajero,
              saldoRealSucursal: saldoRealSucursal,
              pagosMensajeroAClientes: pagosMensajeroAClientes,
              totalPagosMensajeroAClientesEnCalculo: totalPagosMensajeroAClientesEnCalculo,
            ),
          ),
        );
      }
    }
  }

  /// Exporta el PDF a páginas PNG individuales
  static Future<List<Uint8List>> exportPdfToPngPages(Uint8List pdfBytes) async {
    final pageImages = <Uint8List>[];
    await for (var page in Printing.raster(pdfBytes, dpi: 300)) {
      final image = await page.toPng();
      pageImages.add(image);
    }
    return pageImages;
  }

  /// Une múltiples imágenes PNG en una sola imagen vertical larga
  static Future<Uint8List> joinPagesToLongImage(List<Uint8List> pageImages) async {
    if (pageImages.length == 1) return pageImages[0];

    // Decodificar todas las imágenes
    final decodedImages = pageImages
        .map((bytes) => img.decodeImage(bytes))
        .whereType<img.Image>()
        .toList();

    if (decodedImages.isEmpty) {
      throw Exception('No se pudieron decodificar las imágenes');
    }

    // Calcular dimensiones de la imagen combinada
    final width = decodedImages.first.width;
    final totalHeight = decodedImages.fold<int>(0, (sum, image) => sum + image.height);

    // Crear imagen vacía con fondo blanco
    final combined = img.Image(width: width, height: totalHeight);
    img.fill(combined, color: img.ColorRgb8(255, 255, 255));

    // Copiar cada imagen en su posición
    int currentY = 0;
    for (final image in decodedImages) {
      img.compositeImage(combined, image, dstY: currentY);
      currentY += image.height;
    }

    // Codificar a PNG
    return Uint8List.fromList(img.encodePng(combined));
  }

  /// Comparte un PDF
  static Future<void> sharePdf({
    required Uint8List pdfBytes,
    required String filename,
  }) async {
    await Printing.sharePdf(bytes: pdfBytes, filename: filename);
  }

  /// Comparte una imagen
  static Future<void> shareImage({
    required Uint8List imageBytes,
    required String filename,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final file = File('${tempDir.path}/$filename');
    await file.writeAsBytes(imageBytes);
    await Share.shareXFiles([XFile(file.path)]);
  }

  // =============================================================
  // ACUMULADOS EXTERNOS (Estado de cuenta por acumulado + día)
  // =============================================================
  static pw.Document buildEstadoCuentaAcumuladoExternoPdf({
    required String acumuladoNombre,
    required DateTime fecha,
    required String currencyCode,
    required List<MovimientoAcumulado> movimientos,
    required double apertura,
    required double subtotal,
    required double cierre,
  }) {
    return PdfGenerator.generarEstadoCuentaAcumuladoExterno(
      acumuladoNombre: acumuladoNombre,
      fecha: fecha,
      currencyCode: currencyCode,
      movimientos: movimientos,
      apertura: apertura,
      subtotal: subtotal,
      cierre: cierre,
    );
  }

  static Future<void> showEstadoCuentaAcumuladoExternoPdfPreview(
    BuildContext context, {
    required String acumuladoNombre,
    required DateTime fecha,
    required String currencyCode,
    required List<MovimientoAcumulado> movimientos,
    required double apertura,
    required double subtotal,
    required double cierre,
  }) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AcumuladoExternoPdfPreviewPage(
          acumuladoNombre: acumuladoNombre,
          fecha: fecha,
          currencyCode: currencyCode,
          movimientos: movimientos,
          apertura: apertura,
          subtotal: subtotal,
          cierre: cierre,
        ),
      ),
    );
  }

  static Future<void> showEstadoCuentaAcumuladoExternoImagePreview(
    BuildContext context, {
    required String acumuladoNombre,
    required DateTime fecha,
    required String currencyCode,
    required List<MovimientoAcumulado> movimientos,
    required double apertura,
    required double subtotal,
    required double cierre,
  }) async {
    // Primero, generar el PDF para contar las páginas
    final pdf = buildEstadoCuentaAcumuladoExternoPdf(
      acumuladoNombre: acumuladoNombre,
      fecha: fecha,
      currencyCode: currencyCode,
      movimientos: movimientos,
      apertura: apertura,
      subtotal: subtotal,
      cierre: cierre,
    );
    final pdfBytes = await pdf.save();

    final pageImages = <Uint8List>[];
    await for (final page in Printing.raster(pdfBytes, dpi: 300)) {
      pageImages.add(await page.toPng());
    }
    if (pageImages.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: No se pudo generar la imagen')));
      }
      return;
    }

    if (pageImages.length == 1) {
      if (context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AcumuladoExternoImagePreviewPage(
              acumuladoNombre: acumuladoNombre,
              fecha: fecha,
              currencyCode: currencyCode,
              movimientos: movimientos,
              apertura: apertura,
              subtotal: subtotal,
              cierre: cierre,
              useLongImage: false,
            ),
          ),
        );
      }
      return;
    }

    if (context.mounted) {
      final useLongImage = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Exportar como imagen'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('El documento tiene ${pageImages.length} páginas.', style: const TextStyle(fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              const Text('¿Cómo deseas exportarlo?'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Páginas separadas')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Imagen larga')),
          ],
        ),
      );

      if (useLongImage != null && context.mounted) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AcumuladoExternoImagePreviewPage(
              acumuladoNombre: acumuladoNombre,
              fecha: fecha,
              currencyCode: currencyCode,
              movimientos: movimientos,
              apertura: apertura,
              subtotal: subtotal,
              cierre: cierre,
              useLongImage: useLongImage,
            ),
          ),
        );
      }
    }
  }
}
