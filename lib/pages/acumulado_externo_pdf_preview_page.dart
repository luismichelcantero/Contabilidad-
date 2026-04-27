import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

/// Preview PDF para un Acumulado Externo (un acumulado + un día)
class AcumuladoExternoPdfPreviewPage extends StatelessWidget {
  final String acumuladoNombre;
  final DateTime fecha;
  final String currencyCode;
  final List<MovimientoAcumulado> movimientos;
  final double apertura;
  final double subtotal;
  final double cierre;

  const AcumuladoExternoPdfPreviewPage({
    super.key,
    required this.acumuladoNombre,
    required this.fecha,
    required this.currencyCode,
    required this.movimientos,
    required this.apertura,
    required this.subtotal,
    required this.cierre,
  });

  @override
  Widget build(BuildContext context) {
    final dateStamp = DateFormat('yyyyMMdd').format(fecha);
    final safeName = acumuladoNombre.replaceAll(RegExp(r'[^a-zA-Z0-9 _-]'), '').trim().replaceAll(' ', '_');
    final filename = 'EstadoCuenta_${safeName}_$dateStamp.pdf';

    return Scaffold(
      appBar: AppBar(
        title: Text('Preview PDF - $acumuladoNombre'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: (format) async {
          final pdf = PdfGenerator.generarEstadoCuentaAcumuladoExterno(
            acumuladoNombre: acumuladoNombre,
            fecha: fecha,
            currencyCode: currencyCode,
            movimientos: movimientos,
            apertura: apertura,
            subtotal: subtotal,
            cierre: cierre,
          );
          return pdf.save();
        },
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: filename,
        allowPrinting: true,
        allowSharing: true,
        maxPageWidth: 700,
      ),
    );
  }
}
