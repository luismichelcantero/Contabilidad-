import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';

class MensajeroPdfPreviewArgs {
  final String mensajeroNombre;
  final DateTime fecha;
  final List<EntregaMensajero> entregasDelDia;
  final double balanceApertura;
  final double totalEntregadoCUP;
  final double totalComisionCUP;
  final double totalEntregadoUSD;

  const MensajeroPdfPreviewArgs({
    required this.mensajeroNombre,
    required this.fecha,
    required this.entregasDelDia,
    required this.balanceApertura,
    required this.totalEntregadoCUP,
    required this.totalComisionCUP,
    required this.totalEntregadoUSD,
  });
}

class MensajeroPdfPreviewPage extends StatelessWidget {
  final MensajeroPdfPreviewArgs args;

  const MensajeroPdfPreviewPage({super.key, required this.args});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview PDF - Estado de Cuenta'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: (format) async {
          final pdf = PdfGenerator.generarEstadoCuentaMensajero(
            mensajeroNombre: args.mensajeroNombre,
            fecha: args.fecha,
            entregasDelDia: args.entregasDelDia,
            balanceApertura: args.balanceApertura,
            totalEntregadoCUP: args.totalEntregadoCUP,
            totalComisionCUP: args.totalComisionCUP,
            totalEntregadoUSD: args.totalEntregadoUSD,
          );
          return pdf.save();
        },
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: 'EstadoCuenta_Mensajero_${args.mensajeroNombre}_${DateFormat('yyyyMMdd').format(args.fecha)}.pdf',
        allowPrinting: true,
        allowSharing: true,
        maxPageWidth: 700,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Compartir PDF',
            onPressed: () async {
              final pdf = PdfGenerator.generarEstadoCuentaMensajero(
                mensajeroNombre: args.mensajeroNombre,
                fecha: args.fecha,
                entregasDelDia: args.entregasDelDia,
                balanceApertura: args.balanceApertura,
                totalEntregadoCUP: args.totalEntregadoCUP,
                totalComisionCUP: args.totalComisionCUP,
                totalEntregadoUSD: args.totalEntregadoUSD,
              );
              await Printing.sharePdf(
                bytes: await pdf.save(),
                filename: 'EstadoCuenta_Mensajero_${args.mensajeroNombre}_${DateFormat('yyyyMMdd').format(args.fecha)}.pdf',
              );
            },
          ),
        ],
      ),
    );
  }
}
