import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';

/// Pantalla de preview SOLO para exportación PDF del Cuadre General
/// Muestra el documento PDF generado usando PdfPreview
/// Permite compartir y guardar el PDF
class CuadreGeneralPdfPreviewPage extends StatelessWidget {
  final String tipo; // 'cup', 'usd', 'externos'
  final DateTime fecha;
  final List<CierreDiaSucursal> cierres;
  final Map<String, double>? acumulados;
  final List<ResumenAcumulado>? resumenes;
  final Map<String, String>? currencyCodesByAcumulado;
  final Map<String, dynamic>? datosRecogido;

  const CuadreGeneralPdfPreviewPage({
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
  Widget build(BuildContext context) {
    String titulo;
    Color color;
    
    switch (tipo) {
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
        title: Text('Preview PDF - $titulo'),
        backgroundColor: color,
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: (format) async {
          final pdf = _buildPdf();
          return pdf.save();
        },
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: 'CuadreGeneral_${tipo.toUpperCase()}_${DateFormat('yyyyMMdd').format(fecha)}.pdf',
        allowPrinting: true,
        allowSharing: true,
        maxPageWidth: 700,
        actions: [
          // Botón personalizado para compartir
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Compartir PDF',
            onPressed: () async {
              final pdf = _buildPdf();
              
              await Printing.sharePdf(
                bytes: await pdf.save(),
                filename: 'CuadreGeneral_${tipo.toUpperCase()}_${DateFormat('yyyyMMdd').format(fecha)}.pdf',
              );
            },
          ),
        ],
      ),
    );
  }

  /// Construye el PDF según el tipo de cuadre
  dynamic _buildPdf() {
    switch (tipo) {
      case 'cup':
        return PDFGenerator.generarCuadreCUP(
          fecha: fecha,
          cierres: cierres,
          datosRecogido: datosRecogido,
        );
      case 'usd':
        return PDFGenerator.generarCuadreUSD(
          fecha: fecha,
          cierres: cierres,
          datosRecogido: datosRecogido,
        );
      case 'externos':
        return PDFGenerator.generarCuadreExternos(
          fecha: fecha,
          acumulados: acumulados ?? {},
          resumenes: resumenes ?? [],
          currencyCodesByAcumulado: currencyCodesByAcumulado ?? const {},
        );
      default:
        return PDFGenerator.generarCuadreCUP(
          fecha: fecha,
          cierres: cierres,
          datosRecogido: datosRecogido,
        );
    }
  }
}
