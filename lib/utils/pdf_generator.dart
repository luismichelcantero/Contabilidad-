import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:printing/printing.dart';


// Helper para formatear números con separador de miles
String _formatCurrency(double value) {
  return NumberFormat('#,##0.00', 'en_US').format(value);
}

/// Generador profesional de documentos PDF para estados de cuenta
/// Diseño basado en documento empresarial de referencia
class PdfGenerator {
  // Colores pastel suaves para el bloque de cálculo
  static const _colorAzulPastel = PdfColor.fromInt(0xFFBBDEFB);
  static const _colorVerdePastel = PdfColor.fromInt(0xFFC8E6C9);
  static const _colorRosadoPastel = PdfColor.fromInt(0xFFFFCDD2);
  
  // Colores para encabezados de tabla
  static const _colorAzulHeader = PdfColor.fromInt(0xFF64B5F6);
  static const _colorVerdeHeader = PdfColor.fromInt(0xFF81C784);
  
  // Colores para texto
  static const _colorTextoOscuro = PdfColor.fromInt(0xFF263238);
  static const _colorTextoMedio = PdfColor.fromInt(0xFF546E7A);

  static String _formatMontoSinSignoConMoneda(double value, String currencyCode) {
    final code = currencyCode.trim().isEmpty ? 'N/A' : currencyCode.trim().toUpperCase();
    return '${_formatCurrency(value.abs())} $code';
  }

  /// Genera un Estado de cuenta para un Acumulado Externo (un acumulado específico + un día específico)
  ///
  /// Reglas confirmadas:
  /// - Título: "Estado de cuenta - <nombre>"
  /// - Tabla 1: Transferencias (movimientos del día)
  /// - Tabla 2: Acumulado (Apertura, Subtotal, Cierre)
  /// - Montos: sin signo; en movimientos mostrar con código de moneda.
  static pw.Document generarEstadoCuentaAcumuladoExterno({
    required String acumuladoNombre,
    required DateTime fecha,
    required String currencyCode,
    required List<MovimientoAcumulado> movimientos,
    required double apertura,
    required double subtotal,
    required double cierre,
  }) {
    final pdf = pw.Document();

    final movimientosOrdenados = [...movimientos]..sort((a, b) => a.fecha.compareTo(b.fecha));
    final code = currencyCode.trim().isEmpty ? 'N/A' : currencyCode.trim().toUpperCase();

    pw.Widget header() => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          'Estado de Cuenta - $acumuladoNombre',
          style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF1976D2)),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Detalles de Transacciones - $acumuladoNombre | ${DateFormat('dd/MM/yyyy').format(fecha)}',
          style: pw.TextStyle(fontSize: 11, color: _colorTextoMedio, fontWeight: pw.FontWeight.normal),
        ),
      ],
    );

    pw.Widget movimientoNombreCell(MovimientoAcumulado m) {
      final obs = (m.observacion ?? '').trim();
      return pw.Container(
        padding: const pw.EdgeInsets.all(6),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(m.descripcion.trim().isEmpty ? '-' : m.descripcion.trim(), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro)),
            if (obs.isNotEmpty) ...[
              pw.SizedBox(height: 2),
              pw.Text(obs, style: const pw.TextStyle(fontSize: 8, color: _colorTextoMedio)),
            ],
          ],
        ),
      );
    }

    pw.Widget buildTransferenciasSection() {
      if (movimientosOrdenados.isEmpty) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: const pw.BoxDecoration(color: _colorAzulHeader, borderRadius: pw.BorderRadius.all(pw.Radius.circular(4))),
              child: pw.Text('Transferencias', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
            ),
            pw.SizedBox(height: 8),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 1), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))),
              child: pw.Text('Sin movimientos en el día.', style: pw.TextStyle(fontSize: 10, color: _colorTextoMedio)),
            ),
          ],
        );
      }

      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: const pw.BoxDecoration(color: _colorAzulHeader, borderRadius: pw.BorderRadius.all(pw.Radius.circular(4))),
            child: pw.Text('Transferencias', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 1), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))),
            child: pw.Table(
              border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300), verticalInside: pw.BorderSide(color: PdfColors.grey300)),
              columnWidths: {0: const pw.FlexColumnWidth(3.8), 1: const pw.FixedColumnWidth(96)},
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: _colorAzulHeader),
                  children: [
                    _buildTableHeaderCell('Nombre'),
                    _buildTableHeaderCell('Monto $code'),
                  ],
                ),
                ...movimientosOrdenados.map(
                  (m) => pw.TableRow(
                    children: [
                      movimientoNombreCell(m),
                      pw.Container(
                        padding: const pw.EdgeInsets.all(6),
                        child: pw.Text(
                          _formatMontoSinSignoConMoneda(m.monto, code),
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    pw.Widget buildAcumuladoSection() {
      pw.TableRow row(String label, double value, {bool bold = false, PdfColor? rowColor}) => pw.TableRow(
        decoration: rowColor != null ? pw.BoxDecoration(color: rowColor) : null,
        children: [
          _buildTableCell(label, isBold: bold),
          pw.Container(
            padding: const pw.EdgeInsets.all(6),
            child: pw.Text(
              _formatMontoSinSignoConMoneda(value, code),
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(fontSize: 8, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: _colorTextoOscuro),
            ),
          ),
        ],
      );

      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: const pw.BoxDecoration(color: _colorVerdeHeader, borderRadius: pw.BorderRadius.all(pw.Radius.circular(4))),
            child: pw.Text('Acumulado', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.white)),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey400, width: 1), borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4))),
            child: pw.Table(
              border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: PdfColors.grey300), verticalInside: pw.BorderSide(color: PdfColors.grey300)),
              columnWidths: {0: const pw.FlexColumnWidth(2.2), 1: const pw.FlexColumnWidth(2.2)},
              children: [
                pw.TableRow(decoration: const pw.BoxDecoration(color: _colorVerdeHeader), children: [_buildTableHeaderCell('Concepto'), _buildTableHeaderCell('Monto')]),
                row('Apertura', apertura, bold: true),
                row('Subtotal', subtotal),
                row('Cierre', cierre, bold: true, rowColor: PdfColors.grey200),
              ],
            ),
          ),
        ],
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          buildBackground: (context) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: PdfColors.white)),
        ),
        build: (context) {
          final totalTransferencias = subtotal.abs();
          final totalFondo = apertura.abs();
          final saldoFinal = cierre;

          return [
            header(),
            pw.SizedBox(height: 24),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(flex: 3, child: buildTransferenciasSection()),
                pw.SizedBox(width: 16),
                pw.Expanded(flex: 2, child: buildAcumuladoSection()),
              ],
            ),
            pw.SizedBox(height: 24),
            _buildTotalConsumido(totalTransferencias, code, label: 'TOTAL ENVIADO'),
            pw.SizedBox(height: 32),
            _buildCalculoSaldo(totalFondo, totalTransferencias, saldoFinal, code),
            pw.SizedBox(height: 16),
            _buildBarraEstado(saldoFinal, positiveLabel: 'ACUMULADO'),
            pw.SizedBox(height: 16),
            _buildFranjaFinal(saldoFinal, code),
          ];
        },
        footer: (pw.Context context) => _buildFooter(context),
      ),
    );

    return pdf;
  }

  /// Genera un documento PDF completo del estado de cuenta de una sucursal
  static pw.Document generarEstadoCuenta({
    required String sucursalNombre,
    required DateTime fecha,
    required List<Transaccion> transacciones,
    required List<PagoSucursal> pagos,
    List<EntregaMensajero> pagosMensajeroAClientes = const [],
    /// Si se provee, este valor se usa en el cálculo del Fondo en vez de sumar
    /// directamente `pagosMensajeroAClientes`.
    ///
    /// Útil cuando los pagos del mensajero ya fueron persistidos como
    /// `PagoSucursal (origen=MENSAJERO)` para evitar doble conteo.
    double? totalPagosMensajeroAClientesEnCalculo,
    required double saldoApertura,
    required double saldoCierre,
    bool esUSD = false, // Si es true, no mostrar tasas
    Map<String, String>? metodosCurrency, // Map de metodoId -> currencyCode
    bool estaVinculadaAMensajero = false, // Si está vinculada, mostrar sección especial de transferencia
    double? saldoRealSucursal, // Saldo real sin ajuste (solo para vinculadas)
  }) {
    final pdf = pw.Document();
    
    // Determinar etiqueta de moneda según tipo de sucursal
    final monedaLabel = esUSD ? 'USD' : 'CUP';
    
    // Calcular totales
    final totalTransferencias = transacciones
        .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
        .fold<double>(0, (sum, t) => sum + t.montoConvertido);
    
    // TOTAL FONDO = Saldo Apertura + Fondos entregados del día
    final fondosMensajero = totalPagosMensajeroAClientesEnCalculo ??
        pagosMensajeroAClientes.fold<double>(0, (sum, p) => sum + p.monto);
    final fondosDelDia = pagos.fold<double>(0, (sum, p) => sum + p.monto) + fondosMensajero;
    final totalFondo = saldoApertura + fondosDelDia;
    
    // CÁLCULO: Total Fondo - Total Transferencias = Saldo Final
    final saldoFinal = totalFondo - totalTransferencias;

    // Agrupar transacciones por tipo_envio + tasa
    // Key: metodoNombre-tasa-currencyCode (ej: "ZELLE-505-USD")
    final agrupadas = <String, List<Transaccion>>{};
    final confirmadas = transacciones
        .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
        .toList();
    
    for (var t in confirmadas) {
      final tasaStr = t.tasa != null ? t.tasa!.toStringAsFixed(0) : '0';
      final currency = metodosCurrency?[t.metodoId] ?? 'USD';
      final key = '${t.metodoNombre}-$tasaStr-$currency';
      agrupadas.putIfAbsent(key, () => []).add(t);
    }

    // DECISIÓN AUTOMÁTICA: Usar dos columnas o layout vertical según cantidad de transacciones
    final totalTransacciones = confirmadas.length;
    final umbralTransacciones = 20; // Si hay más de 20, usar layout vertical
    
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          buildBackground: (context) => pw.FullPage(
            ignoreMargins: true,
            child: pw.Container(color: PdfColors.white),
          ),
        ),
        build: (pw.Context context) {
          // Si hay POCAS transacciones, usar layout de DOS COLUMNAS (original)
          if (totalTransacciones < umbralTransacciones) {
            return [
              // ENCABEZADO
              _buildHeader(sucursalNombre, fecha),
              pw.SizedBox(height: 24),
              
              // DISEÑO DE DOS COLUMNAS: Transferencias (izquierda) y Fondo (derecha)
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  // COLUMNA IZQUIERDA: TRANSFERENCIAS (sin TOTAL CONSUMIDO)
                  pw.Expanded(
                    flex: 3,
                    child: _buildPagosSectionSinTotal(
                      agrupadas,
                      confirmadas,
                      totalTransferencias,
                      fecha,
                      sucursalNombre,
                      esUSD,
                      monedaLabel,
                      metodosCurrency,
                    ),
                  ),
                  
                  pw.SizedBox(width: 16),
                  
                  // COLUMNA DERECHA: FONDO (+ subtotal de pagos del mensajero debajo)
                  pw.Expanded(
                    flex: 2,
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        if (pagosMensajeroAClientes.isNotEmpty) ...[
                          _buildPagosMensajeroAClientesSection(pagosMensajeroAClientes, fecha, monedaLabel),
                          pw.SizedBox(height: 12),
                        ],
                        _buildAbonosSection(
                          pagos,
                          totalFondo,
                          fecha,
                          saldoApertura,
                          monedaLabel,
                          estaVinculadaAMensajero,
                          saldoRealSucursal: saldoRealSucursal,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              pw.SizedBox(height: 24),
              
              // TOTAL CONSUMIDO (debajo de las dos columnas)
              _buildTotalConsumido(totalTransferencias, monedaLabel),
              
              pw.SizedBox(height: 32),
              
              // CÁLCULO DEL SALDO (pasamos totalFondo)
              _buildCalculoSaldo(totalFondo, totalTransferencias, saldoFinal, monedaLabel),
              
              pw.SizedBox(height: 16),
              
              // BARRA GRIS
              _buildBarraEstado(saldoFinal),
              
              pw.SizedBox(height: 16),
              
              // FRANJA FINAL GRANDE CON MONTO
              _buildFranjaFinal(saldoFinal, monedaLabel),
            ];
          }
          
          // Si hay MUCHAS transacciones, usar LAYOUT VERTICAL (para evitar errores de overflow)
          return [
            // ENCABEZADO
            _buildHeader(sucursalNombre, fecha),
            pw.SizedBox(height: 24),
            
            // TRANSFERENCIAS (arriba, ancho completo)
            ..._buildPagosSectionVertical(
              agrupadas,
              confirmadas,
              totalTransferencias,
              fecha,
              sucursalNombre,
              esUSD,
              monedaLabel,
              metodosCurrency,
            ),
            
            pw.SizedBox(height: 24),
            
            // FONDO (abajo, ancho completo)
            if (pagosMensajeroAClientes.isNotEmpty) ...[
              _buildPagosMensajeroAClientesSection(pagosMensajeroAClientes, fecha, monedaLabel),
              pw.SizedBox(height: 16),
            ],

            _buildAbonosSection(
              pagos, 
              totalFondo, 
              fecha, 
              saldoApertura, 
              monedaLabel, 
              estaVinculadaAMensajero,
              saldoRealSucursal: saldoRealSucursal,
            ),
            
            pw.SizedBox(height: 24),
            
            // CÁLCULO DEL SALDO
            _buildCalculoSaldo(totalFondo, totalTransferencias, saldoFinal, monedaLabel),
            
            pw.SizedBox(height: 16),
            
            // BARRA GRIS
            _buildBarraEstado(saldoFinal),
            
            pw.SizedBox(height: 16),
            
            // FRANJA FINAL GRANDE CON MONTO
            _buildFranjaFinal(saldoFinal, monedaLabel),
          ];
        },
        footer: (pw.Context context) => _buildFooter(context),
      ),
    );

    return pdf;
  }

  /// Genera un documento PDF tipo "Estado de Cuenta" para un mensajero.
  /// Reutiliza el mismo look & feel del PDF de sucursales (colores, bordes, resumen final).
  ///
  /// Importante (regla confirmada):
  /// - La fecha solo va en el encabezado.
  /// - La tabla principal NO incluye columnas de Hora/Fecha.
  static pw.Document generarEstadoCuentaMensajero({
    required String mensajeroNombre,
    required DateTime fecha,
    required List<EntregaMensajero> entregasDelDia,
    required double balanceApertura,
    required double totalEntregadoCUP,
    required double totalComisionCUP,
    required double totalEntregadoUSD,
  }) {
    final pdf = pw.Document();
    final balanceCierre = balanceApertura - totalEntregadoCUP - totalComisionCUP;

    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          buildBackground: (context) => pw.FullPage(ignoreMargins: true, child: pw.Container(color: PdfColors.white)),
        ),
        build: (pw.Context context) {
          return [
            _buildHeaderMensajero(mensajeroNombre, fecha),
            pw.SizedBox(height: 24),
            _buildMensajeroResumenCards(
              balanceApertura: balanceApertura,
              totalEntregadoCUP: totalEntregadoCUP,
              totalComisionCUP: totalComisionCUP,
              totalEntregadoUSD: totalEntregadoUSD,
              balanceCierre: balanceCierre,
              cantidadEntregas: entregasDelDia.length,
            ),
            pw.SizedBox(height: 16),
            _buildMensajeroEntregasSection(entregasDelDia),
            pw.SizedBox(height: 24),
            _buildCalculoSaldo(balanceApertura, totalEntregadoCUP + totalComisionCUP, balanceCierre, 'CUP'),
            pw.SizedBox(height: 16),
            _buildBarraEstado(balanceCierre),
            pw.SizedBox(height: 16),
            _buildFranjaFinal(balanceCierre, 'CUP'),
          ];
        },
      ),
    );

    return pdf;
  }

  static pw.Widget _buildHeaderMensajero(String mensajeroNombre, DateTime fecha) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          'Estado de Cuenta - $mensajeroNombre',
          style: pw.TextStyle(
            fontSize: 24,
            fontWeight: pw.FontWeight.bold,
            color: const PdfColor.fromInt(0xFF1976D2),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          'Resumen de Mensajería | ${DateFormat('dd/MM/yyyy').format(fecha)}',
          style: pw.TextStyle(fontSize: 11, color: _colorTextoMedio, fontWeight: pw.FontWeight.normal),
        ),
      ],
    );
  }

  static pw.Widget _buildMensajeroResumenCards({
    required double balanceApertura,
    required double totalEntregadoCUP,
    required double totalComisionCUP,
    required double totalEntregadoUSD,
    required double balanceCierre,
    required int cantidadEntregas,
  }) {
    pw.Widget card({required String label, required String value, required PdfColor background}) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: background,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            border: pw.Border.all(color: PdfColors.grey400),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _colorTextoMedio)),
              pw.SizedBox(height: 4),
              pw.Text(value, style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro)),
            ],
          ),
        ),
      );
    }

    return pw.Column(
      children: [
        pw.Row(
          children: [
            card(label: 'Balance Apertura (CUP)', value: '${_formatCurrency(balanceApertura)} CUP', background: _colorAzulPastel),
            pw.SizedBox(width: 10),
            card(label: 'Entregado (CUP)', value: '${_formatCurrency(totalEntregadoCUP)} CUP', background: _colorRosadoPastel),
            pw.SizedBox(width: 10),
            card(label: 'Comisión (CUP)', value: '${_formatCurrency(totalComisionCUP)} CUP', background: _colorRosadoPastel),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Row(
          children: [
            card(label: 'Balance Cierre (CUP)', value: '${_formatCurrency(balanceCierre)} CUP', background: _colorVerdePastel),
            pw.SizedBox(width: 10),
            card(label: 'Entregas', value: '$cantidadEntregas', background: PdfColors.grey200),
            pw.SizedBox(width: 10),
            card(label: 'Entregado (USD)', value: '${_formatCurrency(totalEntregadoUSD)} USD', background: _colorAzulPastel),
          ],
        ),
      ],
    );
  }

  static pw.Widget _buildMensajeroEntregasSection(List<EntregaMensajero> entregasDelDia) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: _colorAzulHeader,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'Entregas',
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColors.grey300),
              verticalInside: pw.BorderSide(color: PdfColors.grey300),
            ),
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(3),
              2: const pw.FlexColumnWidth(2),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: _colorAzulHeader),
                children: [
                  _buildTableHeaderCell('Cliente'),
                  _buildTableHeaderCell('Destino'),
                  _buildTableHeaderCell('Monto'),
                ],
              ),
              ...entregasDelDia.map((e) {
                final cliente = (e.nombreCliente != null && e.nombreCliente!.trim().isNotEmpty) ? e.nombreCliente!.trim() : '-';
                final destino = e.destino.trim().isNotEmpty ? e.destino.trim() : '-';
                final monto = '${_formatCurrency(e.monto)} ${e.monedaSymbol}';
                return pw.TableRow(
                  children: [
                    _buildTableCell(cliente),
                    _buildTableCell(destino),
                    _buildTableCell(monto),
                  ],
                );
              }),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildPagosMensajeroAClientesSection(List<EntregaMensajero> pagos, DateTime fechaSeleccionada, String monedaLabel) {
    final total = pagos.fold<double>(0.0, (sum, p) => sum + p.monto);
    final fechaStr = DateFormat('dd/MM/yyyy').format(fechaSeleccionada);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFF7E57C2),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'Pagos por el mensajero',
            style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColors.grey300),
              verticalInside: pw.BorderSide(color: PdfColors.grey300),
            ),
            columnWidths: {
              0: const pw.FlexColumnWidth(2.2),
              1: const pw.FlexColumnWidth(4.2),
              2: const pw.FlexColumnWidth(2.0),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFF7E57C2)),
                children: [
                  _buildTableHeaderCell('Fecha'),
                  _buildTableHeaderCell('Cliente'),
                  _buildTableHeaderCell('Monto'),
                ],
              ),
              ...pagos.map((p) {
                final cliente = (p.nombreCliente ?? '').trim();
                return pw.TableRow(
                  children: [
                    _buildTableCell(fechaStr),
                    _buildTableCell(cliente),
                    pw.Container(
                      padding: const pw.EdgeInsets.all(6),
                      child: pw.Text('${_formatCurrency(p.monto)} $monedaLabel', style: pw.TextStyle(fontSize: 9, color: _colorTextoOscuro)),
                    ),
                  ],
                );
              }),
              pw.TableRow(
                children: [
                  _buildTableCell(''),
                  _buildTableCell('Subtotal', isBold: true),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text('${_formatCurrency(total)} $monedaLabel', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildHeader(String sucursalNombre, DateTime fecha) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        // Título principal grande en azul
        pw.Text(
          'Estado de Cuenta - $sucursalNombre',
          style: pw.TextStyle(
            fontSize: 24,
            fontWeight: pw.FontWeight.bold,
            color: const PdfColor.fromInt(0xFF1976D2), // Azul como en la referencia
          ),
        ),
        pw.SizedBox(height: 8),
        // Subtítulo centrado
        pw.Text(
          'Detalles de Transacciones - $sucursalNombre | ${DateFormat('dd/MM/yyyy').format(fecha)}',
          style: pw.TextStyle(
            fontSize: 11,
            color: _colorTextoMedio,
            fontWeight: pw.FontWeight.normal,
          ),
        ),
      ],
    );
  }

  /// Construye la sección de Transferencias en FORMATO VERTICAL (retorna lista de widgets)
  /// Usado cuando hay muchas transacciones para evitar errores de overflow
  static List<pw.Widget> _buildPagosSectionVertical(
    Map<String, List<Transaccion>> agrupadas,
    List<Transaccion> confirmadas,
    double totalTransferencias,
    DateTime fecha,
    String sucursalNombre,
    bool esUSD,
    String monedaLabel,
    Map<String, String>? metodosCurrency,
  ) {
    final widgets = <pw.Widget>[];
    
    // Título "Transferencias"
    widgets.add(
      pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: const pw.BoxDecoration(
          color: _colorAzulHeader,
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
        ),
        child: pw.Text(
          'Transferencias',
          style: pw.TextStyle(
            fontSize: 13,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
        ),
      ),
    );
    widgets.add(pw.SizedBox(height: 8));
    
    // GRUPOS Y TRANSACCIONES (cada widget independiente para paginación)
    agrupadas.forEach((grupoKey, transacciones) {
      final partes = grupoKey.split('-');
      final metodoNombre = partes.isNotEmpty ? partes[0] : '';
      final tasa = partes.length > 1 ? partes[1] : '';
      final currency = partes.length > 2 ? partes[2] : 'USD';
      final etiquetaGrupo = esUSD ? '$currency $metodoNombre' : '$metodoNombre $tasa';
      
      // Agrupar por fecha
      final porFecha = <String, List<Transaccion>>{};
      for (var t in transacciones) {
        final fechaKey = DateFormat('dd/MM/yyyy').format(t.fecha);
        porFecha.putIfAbsent(fechaKey, () => []).add(t);
      }
      
      // Header del grupo
      widgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: pw.BoxDecoration(
            color: _colorAzulPastel,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            border: pw.Border.all(color: _colorAzulHeader, width: 1),
          ),
          child: pw.Text(
            etiquetaGrupo,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _colorTextoOscuro,
            ),
          ),
        ),
      );
      widgets.add(pw.SizedBox(height: 6));
      
      // ENCABEZADO DE TABLA
      widgets.add(
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: pw.BoxDecoration(
            color: _colorAzulHeader,
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Text(
                  'Cliente',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Monto $currency',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              if (!esUSD) pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Resultado x $tasa',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      
      // FILAS DE TRANSACCIONES
      widgets.addAll(_buildTransactionRows(porFecha, grupoKey, esUSD, monedaLabel, currency));
      
      widgets.add(pw.SizedBox(height: 12));
    });
    
    // SUBTOTALES POR MÉTODO
    for (var entry in agrupadas.entries) {
      final partes = entry.key.split('-');
      final metodoNombre = partes.isNotEmpty ? partes[0] : '';
      final currency = partes.length > 2 ? partes[2] : 'USD';
      final transacciones = entry.value;
      
      final subtotalOriginal = transacciones.fold<double>(0, (sum, t) => sum + t.monto);
      final subtotalConvertido = transacciones.fold<double>(0, (sum, t) => sum + t.montoConvertido);
      
      widgets.add(
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 8),
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: pw.BoxDecoration(
            color: const PdfColor.fromInt(0xFFE3F2FD),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            border: pw.Border.all(color: const PdfColor.fromInt(0xFF64B5F6)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                metodoNombre,
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: const PdfColor.fromInt(0xFF1976D2),
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Subtotal:', style: const pw.TextStyle(fontSize: 9)),
                  pw.Text(
                    '${_formatCurrency(subtotalOriginal)} $currency',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _colorTextoOscuro,
                    ),
                  ),
                ],
              ),
              if (!esUSD) pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Convertido:', style: const pw.TextStyle(fontSize: 9, color: _colorTextoMedio)),
                  pw.Text(
                    '${_formatCurrency(subtotalConvertido)} $monedaLabel',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: const PdfColor.fromInt(0xFF1976D2),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    
    // TOTAL CONSUMIDO (al final de transferencias en modo vertical)
    widgets.add(pw.SizedBox(height: 12));
    widgets.add(_buildTotalConsumido(totalTransferencias, monedaLabel));
    
    return widgets;
  }

  /// Construye la sección de Transferencias SIN el TOTAL CONSUMIDO (para layout de dos columnas)
  static pw.Widget _buildPagosSectionSinTotal(
    Map<String, List<Transaccion>> agrupadas,
    List<Transaccion> confirmadas,
    double totalTransferencias,
    DateTime fecha,
    String sucursalNombre,
    bool esUSD,
    String monedaLabel,
    Map<String, String>? metodosCurrency,
  ) {
    // Construir widgets para cada grupo
    final gruposWidgets = <pw.Widget>[];
    
    agrupadas.forEach((grupoKey, transacciones) {
      // Extraer el nombre del método, tasa y moneda del grupoKey (ej: "ZELLE-505-USD" → metodo="ZELLE", tasa="505", currency="USD")
      final partes = grupoKey.split('-');
      final metodoNombre = partes.isNotEmpty ? partes[0] : '';
      final tasa = partes.length > 1 ? partes[1] : '';
      final currency = partes.length > 2 ? partes[2] : 'USD';
      
      // Para USD, mostrar "USD ZELLE" (etiqueta con moneda y método)
      // Para CUP/MN, mostrar "ZELLE 505" (método + tasa)
      final etiquetaGrupo = esUSD ? '$currency $metodoNombre' : '$metodoNombre $tasa';
      
      // Agrupar por fecha dentro de cada grupo tipo+tasa
      final porFecha = <String, List<Transaccion>>{};
      for (var t in transacciones) {
        final fechaKey = DateFormat('dd/MM/yyyy').format(t.fecha);
        porFecha.putIfAbsent(fechaKey, () => []).add(t);
      }
      
      // Header del grupo con nombre más prominente (ej: "ZELLE 505" o "USD ZELLE")
      gruposWidgets.add(
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: pw.BoxDecoration(
            color: _colorAzulPastel,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
            border: pw.Border.all(color: _colorAzulHeader, width: 1),
          ),
          child: pw.Text(
            etiquetaGrupo,
            style: pw.TextStyle(
              fontSize: 11,
              fontWeight: pw.FontWeight.bold,
              color: _colorTextoOscuro,
            ),
          ),
        ),
      );
      gruposWidgets.add(pw.SizedBox(height: 6));
      
      // ENCABEZADO DE TABLA CON MONEDA Y TASA ESPECÍFICAS
      gruposWidgets.add(
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: pw.BoxDecoration(
            color: _colorAzulHeader,
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Text(
                  'Cliente',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Monto $currency',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
              if (!esUSD) pw.Expanded(
                flex: 2,
                child: pw.Text(
                  'Resultado x $tasa',
                  style: pw.TextStyle(
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      
      // FILAS DE TRANSACCIONES (cada una es un widget independiente)
      gruposWidgets.addAll(_buildTransactionRows(porFecha, grupoKey, esUSD, monedaLabel, currency));
      
      gruposWidgets.add(pw.SizedBox(height: 12));
    });
    
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Título "Transferencias"
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: _colorAzulHeader,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'Transferencias',
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        
        // GRUPOS Y TRANSACCIONES (cada grupo con su tabla completa)
        ...gruposWidgets,
        
        pw.SizedBox(height: 12),
        
        // SUBTOTALES POR MÉTODO (moneda original + convertido)
        ...agrupadas.entries.map((entry) {
          final partes = entry.key.split('-');
          final metodoNombre = partes.isNotEmpty ? partes[0] : '';
          final currency = partes.length > 2 ? partes[2] : 'USD';
          final transacciones = entry.value;
          
          final subtotalOriginal = transacciones.fold<double>(0, (sum, t) => sum + t.monto);
          final subtotalConvertido = transacciones.fold<double>(0, (sum, t) => sum + t.montoConvertido);
          
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 8),
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: const PdfColor.fromInt(0xFFE3F2FD),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
              border: pw.Border.all(color: const PdfColor.fromInt(0xFF64B5F6)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  metodoNombre,
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1976D2),
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Subtotal:', style: const pw.TextStyle(fontSize: 9)),
                    pw.Text(
                      '${_formatCurrency(subtotalOriginal)} $currency',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _colorTextoOscuro,
                      ),
                    ),
                  ],
                ),
                if (!esUSD) pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Convertido:', style: const pw.TextStyle(fontSize: 9, color: _colorTextoMedio)),
                    pw.Text(
                      '${_formatCurrency(subtotalConvertido)} $monedaLabel',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: const PdfColor.fromInt(0xFF1976D2),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }
  
  /// Construye el widget de TOTAL CONSUMIDO (separado para colocar debajo de las dos columnas)
  static pw.Widget _buildTotalConsumido(double totalTransferencias, String monedaLabel, {String label = 'TOTAL CONSUMIDO'}) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFF1976D2), // Azul fuerte
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
          pw.Text(
            '${_formatCurrency(totalTransferencias)} $monedaLabel',
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ],
      ),
    );
  }

  /// Construye las filas de transacciones para un grupo específico
  static List<pw.Widget> _buildTransactionRows(
    Map<String, List<Transaccion>> porFecha,
    String grupoKey,
    bool esUSD,
    String monedaLabel,
    String currency,
  ) {
    final widgets = <pw.Widget>[];
    
    porFecha.forEach((fechaStr, transaccionesFecha) {
      final subtotalFecha = transaccionesFecha.fold<double>(0, (sum, t) => sum + t.montoConvertido);
      final subtotalOriginal = transaccionesFecha.fold<double>(0, (sum, t) => sum + t.monto);
      
      // Filas de transacciones
      for (var t in transaccionesFecha) {
        widgets.add(
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400, width: 1),
              color: PdfColors.white,
            ),
            child: pw.Row(
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Text(
                    t.nombre,
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ),
                pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    '${_formatCurrency(t.monto)} $currency',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ),
                if (!esUSD) pw.Expanded(
                  flex: 2,
                  child: pw.Text(
                    '${_formatCurrency(t.montoConvertido)} $monedaLabel',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      
      // Subtotal por fecha (si hay transacciones)
      if (transaccionesFecha.isNotEmpty) {
        // Para CUP, mostrar ambos subtotales (moneda original + CUP)
        // Para USD, solo mostrar el subtotal en USD
        if (!esUSD) {
          widgets.add(
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey200,
                border: pw.Border.all(color: PdfColors.grey400, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Subtotal - $fechaStr',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                        ),
                      ),
                      pw.Text(
                        '${_formatCurrency(subtotalOriginal)} $currency',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: _colorTextoOscuro,
                        ),
                      ),
                    ],
                  ),
                  pw.SizedBox(height: 2),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text(
                        'Convertido',
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: _colorTextoMedio,
                        ),
                      ),
                      pw.Text(
                        '${_formatCurrency(subtotalFecha)} $monedaLabel',
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: const PdfColor.fromInt(0xFF1976D2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        } else {
          widgets.add(
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey200,
                border: pw.Border.all(color: PdfColors.grey400, width: 1),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Subtotal - $fechaStr',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text(
                    '${_formatCurrency(subtotalFecha)} $monedaLabel',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: _colorTextoOscuro,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      }
    });
    
    return widgets;
  }

  static pw.Widget _buildAbonosSection(
    List<PagoSucursal> pagos, 
    double totalFondo, 
    DateTime fecha, 
    double saldoApertura, 
    String monedaLabel, 
    bool estaVinculada, {
    double? saldoRealSucursal,
  }) {
    // Si está vinculada, usar helper centralizado
    EstadoVinculado? estadoVinculado;
    if (estaVinculada && saldoRealSucursal != null) {
      estadoVinculado = CalculosHelper.calcularEstadoVinculado(
        baseMensajero: 0.0, // no importa para el cálculo de sucursal
        saldoRealSucursal: saldoRealSucursal,
      );
    }

    // En Fondo no queremos listar cada pago del mensajero (si existen),
    // sino solo una fila resumen "Mensajero" con el subtotal.
    final pagosMensajero = pagos.where((p) => p.origen == OrigenPago.MENSAJERO).toList();
    final subtotalMensajero = pagosMensajero.fold<double>(0.0, (sum, p) => sum + p.monto);
    final pagosSinMensajero = pagos.where((p) => p.origen != OrigenPago.MENSAJERO).toList();

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Título "Fondo"
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: const pw.BoxDecoration(
            color: _colorVerdeHeader,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'Fondo',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        
        // TABLA CERRADA CON BORDES
        pw.Container(
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: PdfColors.grey400, width: 1),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: PdfColors.grey300),
              verticalInside: pw.BorderSide(color: PdfColors.grey300),
            ),
            columnWidths: {
              0: const pw.FlexColumnWidth(2),
              1: const pw.FlexColumnWidth(3),
            },
            children: [
              // ENCABEZADO DE TABLA
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: _colorVerdeHeader,
                ),
                children: [
                  _buildTableHeaderCell('Fecha'),
                  _buildTableHeaderCell('Monto'),
                ],
              ),
              // PRIMERA FILA: SALDO APERTURA
              pw.TableRow(
                children: [
                  _buildTableCell('Saldo Apertura', isBold: true),
                  _buildTableCell(
                    estaVinculada && estadoVinculado != null
                      ? '${_formatCurrency(estadoVinculado.saldoRealSucursal)} $monedaLabel'
                      : '${_formatCurrency(saldoApertura)} $monedaLabel', 
                    isBold: true
                  ),
                ],
              ),
              // SI ESTÁ VINCULADA: Mostrar transferencia de saldo usando helper centralizado
              if (estaVinculada && estadoVinculado != null) ...[
                pw.TableRow(
                  children: [
                    _buildTableCell('Transferencia de Saldo', isBold: true),
                    _buildTableCell('${_formatCurrency(estadoVinculado.transferenciaDeSaldo)} $monedaLabel', isBold: true),
                  ],
                ),
              ],
              // SI NO ESTÁ VINCULADA: Mostrar fondos del día normalmente
              if (!estaVinculada) ...[
                ...pagosSinMensajero.map((p) => pw.TableRow(
                  children: [
                    _buildTableCell(DateFormat('dd/MM/yyyy').format(p.fecha)),
                    _buildTableCell('${_formatCurrency(p.monto)} $monedaLabel'),
                  ],
                )),

                if (subtotalMensajero > 0) pw.TableRow(
                  children: [
                    _buildTableCell('Mensajero'),
                    _buildTableCell('${_formatCurrency(subtotalMensajero)} $monedaLabel'),
                  ],
                ),
              ],
              // FILA TOTAL FONDO
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  pw.Container(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(
                      'TOTAL FONDO',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.all(6),
                    child: pw.Text(
                      estaVinculada && estadoVinculado != null
                        ? '${_formatCurrency(estadoVinculado.saldoAjustadoSucursal)} $monedaLabel'
                        : '${_formatCurrency(totalFondo)} $monedaLabel',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _colorTextoOscuro,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildTableHeaderCell(String text) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
      ),
    );
  }

  static pw.Widget _buildTableCell(String text, {bool isBold = false}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 8,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: _colorTextoOscuro,
        ),
      ),
    );
  }

  static pw.Widget _buildCalculoSaldo(double totalFondo, double totalTransferencias, double saldoFinal, String monedaLabel) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFE3F2FD),
        border: pw.Border.all(color: const PdfColor.fromInt(0xFF1976D2), width: 2),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        children: [
          pw.Text(
            'CÁLCULO DEL SALDO',
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: const PdfColor.fromInt(0xFF1976D2),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
            children: [
              // Total Fondo (azul pastel)
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _colorAzulPastel,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey400),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Total Fondo',
                        style: const pw.TextStyle(fontSize: 10, color: _colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(totalFondo)} $monedaLabel',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: _colorTextoOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                child: pw.Text(
                  '-',
                  style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro),
                ),
              ),
              // Total Transferencias (rojo/rosado pastel)
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: _colorRosadoPastel,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey400),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Total Transferencias',
                        style: const pw.TextStyle(fontSize: 10, color: _colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(totalTransferencias)} $monedaLabel',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: _colorTextoOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                child: pw.Text(
                  '=',
                  style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: _colorTextoOscuro),
                ),
              ),
              // Saldo Final (verde si positivo, rojo si negativo)
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: saldoFinal >= 0 ? _colorVerdePastel : const PdfColor.fromInt(0xFFFFEBEE),
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(
                      color: saldoFinal >= 0 ? PdfColors.green : PdfColors.red,
                      width: 2,
                    ),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Saldo Final',
                        style: const pw.TextStyle(fontSize: 10, color: _colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(saldoFinal)} $monedaLabel',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: saldoFinal >= 0 ? PdfColors.green800 : PdfColors.red800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildBarraEstado(double saldo, {String positiveLabel = 'FONDO DISPONIBLE', String negativeLabel = 'DEUDA'}) {
    final esPositivo = saldo >= 0;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 16),
      decoration: const pw.BoxDecoration(
        color: PdfColors.grey700,
        borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Center(
        child: pw.Text(
          esPositivo ? positiveLabel : negativeLabel,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
        ),
      ),
    );
  }

  static pw.Widget _buildFranjaFinal(double saldo, String monedaLabel) {
    final esPositivo = saldo >= 0;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: pw.BoxDecoration(
        color: esPositivo 
          ? const PdfColor.fromInt(0xFF81C784) // Verde suave si positivo
          : const PdfColor.fromInt(0xFFEF5350), // Rojo suave si negativo (DEUDA)
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
      ),
      child: pw.Center(
        child: pw.Text(
          '${_formatCurrency(saldo.abs())} $monedaLabel',
          style: pw.TextStyle(
            fontSize: 28,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
          ),
        ),
      ),
    );
  }

  static pw.Widget _buildFooter(pw.Context context) {
    return pw.Container(
      padding: const pw.EdgeInsets.only(top: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'Generado el ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
          pw.Text(
            'Página ${context.pageNumber} de ${context.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );
  }
}

/// Generador de PDFs para Cuadre General
class PDFGenerator {
  /// Genera PDF del cuadre CUP/MN con diseño mejorado tipo sucursal
  /// Retorna el documento PDF para usarlo en preview
  static pw.Document generarCuadreCUP({
    required DateTime fecha,
    required List<CierreDiaSucursal> cierres,
    Map<String, dynamic>? datosRecogido,
  }) {
    final pdf = pw.Document();
    
    final sucursalesFondo = cierres.where((c) => !c.esDeuda).toList();
    final sucursalesDeuda = cierres.where((c) => c.esDeuda).toList();
    final totalFondo = sucursalesFondo.fold(0.0, (sum, c) => sum + c.fondo);
    final totalDeuda = sucursalesDeuda.fold(0.0, (sum, c) => sum + c.deuda);
    final balance = totalFondo - totalDeuda;
    
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // ENCABEZADO
          _buildCuadreHeader('CUADRE GENERAL - CUP/MN', fecha),
          pw.SizedBox(height: 24),
          
          // SECCIÓN FONDO
          if (sucursalesFondo.isNotEmpty) ...[
            _buildCuadreSeccionFondo(sucursalesFondo, 'CUP'),
            pw.SizedBox(height: 16),
          ],
          
          // SECCIÓN DEUDA
          if (sucursalesDeuda.isNotEmpty) ...[
            _buildCuadreSeccionDeuda(sucursalesDeuda, 'CUP'),
            pw.SizedBox(height: 16),
          ],
          
          // RECOGIDO EN EL DÍA (si se proporciona)
          if (datosRecogido != null) ...[
            _buildRecogidoEnElDia(datosRecogido, 'CUP'),
            pw.SizedBox(height: 24),
          ],
          
          // CÁLCULO DEL BALANCE (visual mejorado)
          _buildCalculoBalanceCuadre(totalFondo, totalDeuda, balance, 'CUP'),
          pw.SizedBox(height: 12),
          
          // BARRA DE ESTADO
          PdfGenerator._buildBarraEstado(balance),
          pw.SizedBox(height: 8),
          
          // FRANJA FINAL CON MONTO GRANDE
          PdfGenerator._buildFranjaFinal(balance, 'CUP'),
        ],
        footer: PdfGenerator._buildFooter,
      ),
    );
    
    return pdf;
  }

  /// Genera PDF del cuadre USD con diseño mejorado tipo sucursal
  /// Retorna el documento PDF para usarlo en preview
  static pw.Document generarCuadreUSD({
    required DateTime fecha,
    required List<CierreDiaSucursal> cierres,
    Map<String, dynamic>? datosRecogido,
  }) {
    final pdf = pw.Document();
    
    final sucursalesFondo = cierres.where((c) => !c.esDeuda).toList();
    final sucursalesDeuda = cierres.where((c) => c.esDeuda).toList();
    final totalFondo = sucursalesFondo.fold(0.0, (sum, c) => sum + c.fondo);
    final totalDeuda = sucursalesDeuda.fold(0.0, (sum, c) => sum + c.deuda);
    final balance = totalFondo - totalDeuda;
    
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // ENCABEZADO
          _buildCuadreHeader('CUADRE GENERAL - USD', fecha, colorHeader: const PdfColor.fromInt(0xFF388E3C)),
          pw.SizedBox(height: 24),
          
          // SECCIÓN FONDO
          if (sucursalesFondo.isNotEmpty) ...[
            _buildCuadreSeccionFondo(sucursalesFondo, 'USD'),
            pw.SizedBox(height: 16),
          ],
          
          // SECCIÓN DEUDA
          if (sucursalesDeuda.isNotEmpty) ...[
            _buildCuadreSeccionDeuda(sucursalesDeuda, 'USD'),
            pw.SizedBox(height: 16),
          ],
          
          // RECOGIDO EN EL DÍA (si se proporciona)
          if (datosRecogido != null) ...[
            _buildRecogidoEnElDia(datosRecogido, 'USD'),
            pw.SizedBox(height: 24),
          ],
          
          // CÁLCULO DEL BALANCE (visual mejorado)
          _buildCalculoBalanceCuadre(totalFondo, totalDeuda, balance, 'USD'),
          pw.SizedBox(height: 12),
          
          // BARRA DE ESTADO
          PdfGenerator._buildBarraEstado(balance),
          pw.SizedBox(height: 8),
          
          // FRANJA FINAL CON MONTO GRANDE
          PdfGenerator._buildFranjaFinal(balance, 'USD'),
        ],
        footer: PdfGenerator._buildFooter,
      ),
    );
    
    return pdf;
  }

  /// Genera PDF de acumulados externos
  /// Retorna el documento PDF para usarlo en preview
  static pw.Document generarCuadreExternos({
    required DateTime fecha,
    required Map<String, double> acumulados,
    required List<ResumenAcumulado> resumenes,
    Map<String, String> currencyCodesByAcumulado = const {},
  }) {
    final pdf = pw.Document();

    final currencySet = <String>{};
    for (final entry in acumulados.entries) {
      final code = (currencyCodesByAcumulado[entry.key] ?? '').trim().toUpperCase();
      if (code.isNotEmpty && code != 'N/A') currencySet.add(code);
    }
    final canShowSingleCurrencyTotal = currencySet.length == 1;
    final total = acumulados.values.fold(0.0, (sum, v) => sum + v);
    final totalCurrencyCode = canShowSingleCurrencyTotal ? currencySet.first : null;
    
    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // Encabezado
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFFF6F00),
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'ACUMULADOS EXTERNOS',
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    DateFormat('EEEE, d MMMM yyyy', 'es').format(fecha),
                    style: const pw.TextStyle(fontSize: 12, color: PdfColors.white),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            
            // Acumulados
            if (acumulados.isNotEmpty) ...[
              pw.Text(
                'ACUMULADOS POR MÉTODO',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              pw.Table.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFFF8F00)),
                cellAlignment: pw.Alignment.centerLeft,
                headers: ['Acumulado', 'Monto Manual (MONEDA)'],
                data: acumulados.entries.map((e) => [
                  e.key,
                  CalculosHelper.formatAmountWithCurrency(e.value, currencyCodesByAcumulado[e.key]),
                ]).toList(),
              ),
              pw.SizedBox(height: 20),
            ],
            
            // Conciliaciones
            if (resumenes.isNotEmpty) ...[
              pw.Text(
                'ESTADO DE CONCILIACIÓN',
                style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 8),
              ...resumenes.map((r) => pw.Container(
                margin: const pw.EdgeInsets.only(bottom: 12),
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(
                  color: r.cuadra ? const PdfColor.fromInt(0xFFE8F5E9) : const PdfColor.fromInt(0xFFFFEBEE),
                  border: pw.Border.all(
                    color: r.cuadra ? PdfColors.green : PdfColors.red,
                    width: 2,
                  ),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          r.acumuladoNombre,
                          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          decoration: pw.BoxDecoration(
                            color: r.cuadra ? PdfColors.green : PdfColors.red,
                            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
                          ),
                          child: pw.Text(
                            r.cuadra ? '✓ CUADRA' : '✗ NO CUADRA',
                            style: const pw.TextStyle(fontSize: 10, color: PdfColors.white),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 8),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Manual:', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text(
                          CalculosHelper.formatAmountWithCurrency(r.totalManual, currencyCodesByAcumulado[r.acumuladoNombre]),
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('Total Sistema:', style: const pw.TextStyle(fontSize: 10)),
                        pw.Text(
                          CalculosHelper.formatAmountWithCurrency(r.totalSistema, currencyCodesByAcumulado[r.acumuladoNombre]),
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(vertical: 4),
                      decoration: const pw.BoxDecoration(
                        border: pw.Border(top: pw.BorderSide(color: PdfColors.grey400)),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'Diferencia:',
                            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                          ),
                          pw.Text(
                            CalculosHelper.formatAmountWithCurrency(r.diferencia, currencyCodesByAcumulado[r.acumuladoNombre]),
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: r.cuadra ? PdfColors.green : PdfColors.red,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
              pw.SizedBox(height: 20),
            ],
            
            pw.Spacer(),
            
            // Total
            if (canShowSingleCurrencyTotal)
              pw.Container(
                padding: const pw.EdgeInsets.all(16),
                decoration: const pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFFFF3E0),
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'TOTAL ACUMULADO',
                      style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                    ),
                    pw.Text(
                      CalculosHelper.formatAmountWithCurrency(total, totalCurrencyCode),
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: const PdfColor.fromInt(0xFFFF6F00),
                      ),
                    ),
                  ],
                ),
              ),
            
            pw.SizedBox(height: 16),
            pw.Text(
              'Generado el ${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
            ),
          ],
        ),
      ),
    );
    
    return pdf;
  }

  static pw.Widget _buildResumenRow(String label, double monto, PdfColor color, {bool bold = false}) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
        pw.Text(
          '\$${_formatCurrency(monto)}',
          style: pw.TextStyle(
            fontSize: 12,
            fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: color,
          ),
        ),
      ],
    );
  }

  // ========== MÉTODOS AUXILIARES PARA CUADRE GENERAL ==========

  /// Header para PDFs del cuadre general
  static pw.Widget _buildCuadreHeader(String titulo, DateTime fecha, {PdfColor colorHeader = const PdfColor.fromInt(0xFF1976D2)}) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: colorHeader,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            titulo,
            style: pw.TextStyle(
              fontSize: 20,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            DateFormat('EEEE, d MMMM yyyy', 'es').format(fecha),
            style: const pw.TextStyle(fontSize: 12, color: PdfColors.white),
          ),
        ],
      ),
    );
  }

  /// Sección de sucursales con FONDO
  static pw.Widget _buildCuadreSeccionFondo(List<CierreDiaSucursal> sucursalesFondo, String moneda) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Título "Fondo"
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: PdfGenerator._colorVerdeHeader,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'FONDO',
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        
        // Lista de sucursales con fondo
        ...sucursalesFondo.map((c) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(c.sucursalNombre, style: const pw.TextStyle(fontSize: 11)),
              pw.Text(
                '\$${_formatCurrency(c.fondo)} $moneda',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.green700,
                ),
              ),
            ],
          ),
        )),
        
        pw.SizedBox(height: 4),
        pw.Divider(color: PdfColors.grey400),
        
        // Total Fondo
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'TOTAL FONDO',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                '\$${_formatCurrency(sucursalesFondo.fold(0.0, (sum, c) => sum + c.fondo))} $moneda',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.green800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Sección de sucursales con DEUDA
  static pw.Widget _buildCuadreSeccionDeuda(List<CierreDiaSucursal> sucursalesDeuda, String moneda) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Título "Deuda"
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: PdfColor.fromInt(0xFFEF5350),
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'DEUDA',
            style: pw.TextStyle(
              fontSize: 13,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        
        // Lista de sucursales con deuda
        ...sucursalesDeuda.map((c) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(c.sucursalNombre, style: const pw.TextStyle(fontSize: 11)),
              pw.Text(
                '\$${_formatCurrency(c.deuda)} $moneda',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.red700,
                ),
              ),
            ],
          ),
        )),
        
        pw.SizedBox(height: 4),
        pw.Divider(color: PdfColors.grey400),
        
        // Total Deuda
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'TOTAL DEUDA',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
              ),
              pw.Text(
                '\$${_formatCurrency(sucursalesDeuda.fold(0.0, (sum, c) => sum + c.deuda))} $moneda',
                style: pw.TextStyle(
                  fontSize: 12,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.red800,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Sección de total enviado por método del día
  static pw.Widget _buildRecogidoEnElDia(Map<String, dynamic> datosRecogido, String moneda) {
    final metodosTotalesMap = datosRecogido['metodos'] as Map<String, Map<String, double>>;
    final zelleCUP = datosRecogido['zelleCUP'] as double;
    final zelleUSD = datosRecogido['zelleUSD'] as double;
    final zelleTotal = zelleCUP + zelleUSD;
    final totalConsumido = datosRecogido['totalConsumido'] as double;
    
    // Expandir el mapa anidado para el PDF
    final List<pw.Widget> metodoWidgets = [];
    final sortedMetodos = metodosTotalesMap.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    
    for (var metodo in sortedMetodos) {
      for (var monedaEntry in metodo.value.entries) {
        metodoWidgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(metodo.key, style: const pw.TextStyle(fontSize: 10)),
                pw.Text(
                  '\$${_formatCurrency(monedaEntry.value)} ${monedaEntry.key}',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1976D2),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
    
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        // Título
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const pw.BoxDecoration(
            color: PdfGenerator._colorAzulHeader,
            borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
          ),
          child: pw.Text(
            'RECOGIDO EN EL DÍA',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
        ),
        pw.SizedBox(height: 8),
        
        // 1. Otros métodos (excepto ZELLE)
        ...metodoWidgets,
        
        // 2. ZELLE CUP
        if (zelleCUP > 0) ...[
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('ZELLE CUP', style: const pw.TextStyle(fontSize: 10)),
                pw.Text(
                  '\$${_formatCurrency(zelleCUP)} USD',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1976D2),
                  ),
                ),
              ],
            ),
          ),
        ],
        
        // 3. ZELLE USD
        if (zelleUSD > 0) ...[
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('ZELLE USD', style: const pw.TextStyle(fontSize: 10)),
                pw.Text(
                  '\$${_formatCurrency(zelleUSD)} USD',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1976D2),
                  ),
                ),
              ],
            ),
          ),
        ],
        
        // 4. ZELLE (Total)
        if (zelleTotal > 0) ...[
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('ZELLE (Total)', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                pw.Text(
                  '\$${_formatCurrency(zelleTotal)} USD',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFF1976D2),
                  ),
                ),
              ],
            ),
          ),
        ],
        
        pw.SizedBox(height: 4),
        pw.Divider(color: PdfColors.grey400),
        
        // 5. TOTAL CONSUMIDO
        if (totalConsumido > 0) ...[
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 8),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'TOTAL CONSUMIDO',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFFD32F2F),
                  ),
                ),
                pw.Text(
                  '${_formatCurrency(totalConsumido)} $moneda',
                  style: pw.TextStyle(
                    fontSize: 11,
                    fontWeight: pw.FontWeight.bold,
                    color: const PdfColor.fromInt(0xFFD32F2F),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  /// Bloque visual del cálculo del balance (TOTAL FONDO - TOTAL DEUDA = BALANCE NETO)
  static pw.Widget _buildCalculoBalanceCuadre(double totalFondo, double totalDeuda, double balance, String moneda) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(16),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFE3F2FD),
        border: pw.Border.all(color: const PdfColor.fromInt(0xFF1976D2), width: 2),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        children: [
          pw.Text(
            'CÁLCULO DEL BALANCE',
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: const PdfColor.fromInt(0xFF1976D2),
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
            children: [
              // Total Fondo (verde pastel)
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfGenerator._colorVerdePastel,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey400),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Total Fondo',
                        style: const pw.TextStyle(fontSize: 10, color: PdfGenerator._colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(totalFondo)} $moneda',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfGenerator._colorTextoOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                child: pw.Text('−', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              ),
              // Total Deuda (rosado pastel)
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfGenerator._colorRosadoPastel,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(color: PdfColors.grey400),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Total Deuda',
                        style: const pw.TextStyle(fontSize: 10, color: PdfGenerator._colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(totalDeuda)} $moneda',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfGenerator._colorTextoOscuro,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                child: pw.Text('=', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
              ),
              // Balance Neto
              pw.Expanded(
                child: pw.Container(
                  padding: const pw.EdgeInsets.all(12),
                  decoration: pw.BoxDecoration(
                    color: PdfGenerator._colorAzulPastel,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                    border: pw.Border.all(
                      color: balance >= 0 ? PdfColors.green : PdfColors.red,
                      width: 2,
                    ),
                  ),
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Balance Neto',
                        style: const pw.TextStyle(fontSize: 10, color: PdfGenerator._colorTextoMedio),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${_formatCurrency(balance)} $moneda',
                        textAlign: pw.TextAlign.center,
                        style: pw.TextStyle(
                          fontSize: 12,
                          fontWeight: pw.FontWeight.bold,
                          color: balance >= 0 ? PdfColors.green800 : PdfColors.red800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
