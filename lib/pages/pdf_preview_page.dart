import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:intl/intl.dart';

/// Pantalla de preview SOLO para exportación PDF
/// Muestra el documento PDF generado usando PdfPreview
/// Permite compartir y guardar el PDF
class PdfPreviewPage extends StatelessWidget {
  final String sucursalNombre;
  final DateTime fecha;
  final List<Transaccion> transacciones;
  final List<PagoSucursal> pagos;
  final double saldoApertura;
  final double saldoCierre;
  final bool esUSD;
  final List<MetodoEnvio>? metodos;
  final bool estaVinculadaAMensajero;
  final double? saldoRealSucursal;
  final List<EntregaMensajero> pagosMensajeroAClientes;
  final double? totalPagosMensajeroAClientesEnCalculo;
  
  const PdfPreviewPage({
    super.key,
    required this.sucursalNombre,
    required this.fecha,
    required this.transacciones,
    required this.pagos,
    required this.saldoApertura,
    required this.saldoCierre,
    this.esUSD = false,
    this.metodos,
    this.estaVinculadaAMensajero = false,
    this.saldoRealSucursal,
    this.pagosMensajeroAClientes = const [],
    this.totalPagosMensajeroAClientesEnCalculo,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Preview PDF - Estado de Cuenta'),
        backgroundColor: Colors.blue.shade700,
        foregroundColor: Colors.white,
      ),
      body: PdfPreview(
        build: (format) async {
          final metodosCurrency = metodos != null
              ? Map<String, String>.fromEntries(
                  metodos!.map((m) => MapEntry(m.id, m.currencyCode)),
                )
              : null;
          
          final pdf = PdfGenerator.generarEstadoCuenta(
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
          return pdf.save();
        },
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        pdfFileName: 'EstadoCuenta_${sucursalNombre}_${DateFormat('yyyyMMdd').format(fecha)}.pdf',
        allowPrinting: true,
        allowSharing: true,
        maxPageWidth: 700,
        actions: [
          // Botón personalizado para compartir
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'Compartir PDF',
            onPressed: () async {
              final metodosCurrency = metodos != null
                  ? Map<String, String>.fromEntries(
                      metodos!.map((m) => MapEntry(m.id, m.currencyCode)),
                    )
                  : null;
              
              final pdf = PdfGenerator.generarEstadoCuenta(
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
              
              await Printing.sharePdf(
                bytes: await pdf.save(),
                filename: 'EstadoCuenta_${sucursalNombre}_${DateFormat('yyyyMMdd').format(fecha)}.pdf',
              );
            },
          ),
        ],
      ),
    );
  }
}
