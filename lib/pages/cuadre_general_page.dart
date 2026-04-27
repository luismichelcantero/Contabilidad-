import 'package:flutter/foundation.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/acumulado_externo_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/utils/pdf_generator.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:contabilidad/pages/cuadre_general_pdf_preview_page.dart';
import 'package:contabilidad/pages/cuadre_general_image_preview_page.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

class CuadreGeneralPage extends StatefulWidget {
  const CuadreGeneralPage({super.key});

  @override
  State<CuadreGeneralPage> createState() => _CuadreGeneralPageState();
}

class _CuadreGeneralPageState extends State<CuadreGeneralPage> {
  final _sucursalService = SucursalService();
  final _transaccionService = TransaccionService();
  final _mensajeroService = MensajeroService();
  final _pagoService = PagoSucursalService();
  final _entregaService = EntregaMensajeroService();
  final _acumuladoExternoService = AcumuladoExternoService();
  final _metodoEnvioService = MetodoEnvioService();
  final _exportKey = GlobalKey();

  List<Sucursal> _sucursales = [];
  List<CierreDiaSucursal> _cierresCUP = [];
  List<CierreDiaSucursal> _cierresUSD = [];
  List<Transaccion> _transaccionesDelDia = [];
  List<Transaccion> _pendientesDelDia = [];
  List<Mensajero> _mensajeros = [];
  List<MetodoEnvio> _metodosEnvio = [];
  Map<String, List<EntregaMensajero>> _entregasPorMensajeroDelDia = {};
  Map<String, double> _acumuladosExternos = {};
  Map<String, String> _acumuladosExternosCurrencyCodes = {};
  List<ResumenAcumulado> _resumenesAcumulados = [];
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final sucursales = await _sucursalService.getAll();
      final metodosEnvio = await _metodoEnvioService.getAll();
      
      // Normalizar el día seleccionado a las 00:00:00
      final inicioDia = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      final finDia = inicioDia.add(const Duration(days: 1));
      
      // 🎯 OPCIÓN A: Cargar TODAS las transacciones y filtrar en memoria
      debugPrint('🔄 Cargando TODAS las transacciones...');
      final todasTransacciones = await _transaccionService.getAll();
      debugPrint('✅ Transacciones cargadas: ${todasTransacciones.length}');
      
      // Filtrar en memoria las transacciones del día seleccionado
      final transacciones = todasTransacciones.where((t) => 
        !t.fecha.isBefore(inicioDia) && t.fecha.isBefore(finDia)
      ).toList();
      
      final pendientesDelDia = transacciones.where((t) => 
        t.estado == EstadoTransaccion.PENDIENTE
      ).toList();
      
      debugPrint('📊 Transacciones del día ${DateFormat('yyyy-MM-dd').format(_selectedDate)}: ${transacciones.length}');
      debugPrint('   - Confirmadas: ${transacciones.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).length}');
      debugPrint('   - Pendientes: ${pendientesDelDia.length}');

      // Preparar estructura EXACTA de Cuadre General para "Recogido en el Día"
      final transaccionesConfirmadasDelDia = transacciones.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();
      final metodosMap = <String, MetodoEnvio>{};
      for (final m in metodosEnvio) {
        metodosMap[m.id] = m;
      }

      final recogidoResultado = CalculosHelper.calcularRecogidoEnElDia(
        transaccionesDelDia: [...transaccionesConfirmadasDelDia, ...pendientesDelDia],
        sucursales: sucursales,
        metodosMap: metodosMap,
      );
      
      final mensajeros = await _mensajeroService.getAll();
      
      // Cargar todas las entregas y filtrar por día
      final todasEntregas = await _entregaService.getAll();
      final entregasDelDia = todasEntregas.where((e) => 
        !e.fecha.isBefore(inicioDia) && e.fecha.isBefore(finDia)
      ).toList();
      
      // Agrupar entregas del día por mensajero
      final entregasPorMensajeroDelDia = <String, List<EntregaMensajero>>{};
      for (var e in entregasDelDia) {
        entregasPorMensajeroDelDia.putIfAbsent(e.mensajeroId, () => []).add(e);
      }
      
      // Cargar acumulados externos del día
      final acumuladosExternos = await _acumuladoExternoService.getTotalesManualesByFecha(_selectedDate);

      // Moneda por acumulado (viene del método de envío vinculado al acumulado externo)
      final acumuladosActivos = await _acumuladoExternoService.getActivos();
      final currencyCodesByNombre = <String, String>{};
      for (final a in acumuladosActivos) {
        if (!acumuladosExternos.containsKey(a.nombre)) continue;
        final code = a.metodoEnvioId != null ? metodosMap[a.metodoEnvioId]?.currencyCode : null;
        currencyCodesByNombre[a.nombre] = (code ?? 'N/A').trim().toUpperCase();
      }
      
      // Calcular resúmenes de comparación de acumulados
      final resumenesAcumulados = await _calcularResumenesAcumulados(
        recogidoResultado: recogidoResultado,
        metodosMap: metodosMap,
      );
      
      // Calcular cierres del día por sucursal (SIN RECALCULAR)
      final cierresCUP = <CierreDiaSucursal>[];
      final cierresUSD = <CierreDiaSucursal>[];
      
      for (var s in sucursales) {
        final todosPagos = await _pagoService.getBySucursal(s.id);
        final todasTransacciones = await _transaccionService.getBySucursal(s.id);
        
        final cierre = CalculosHelper.calcularCierreDiaSucursal(
          fondoInicial: s.fondoInicial,
          todosPagos: todosPagos,
          todasTransacciones: todasTransacciones,
          fecha: _selectedDate,
        );
        
        final cierreSucursal = CierreDiaSucursal(
          sucursalId: s.id,
          sucursalNombre: s.nombre,
          cierre: cierre,
        );
        
        if (s.monedaBase == MonedaBase.CUP) {
          cierresCUP.add(cierreSucursal);
        } else {
          cierresUSD.add(cierreSucursal);
        }
      }
      
      setState(() {
        _sucursales = sucursales;
        _metodosEnvio = metodosEnvio;
        _cierresCUP = cierresCUP;
        _cierresUSD = cierresUSD;
        _transaccionesDelDia = transaccionesConfirmadasDelDia;
        _pendientesDelDia = pendientesDelDia;
        _mensajeros = mensajeros;
        _entregasPorMensajeroDelDia = entregasPorMensajeroDelDia;
        _acumuladosExternos = acumuladosExternos;
        _acumuladosExternosCurrencyCodes = currencyCodesByNombre;
        _resumenesAcumulados = resumenesAcumulados;
      });
    } catch (e) {
      debugPrint('Error loading cuadre: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<List<ResumenAcumulado>> _calcularResumenesAcumulados({
    required Map<String, dynamic> recogidoResultado,
    required Map<String, MetodoEnvio> metodosMap,
  }) async {
    final resumenes = <ResumenAcumulado>[];
    final acumulados = await _acumuladoExternoService.getActivos();

    final metodosTotalesMap = (recogidoResultado['metodos'] as Map<String, Map<String, double>>);
    
    for (var acumulado in acumulados) {
      // Total manual
      final totalManual = await _acumuladoExternoService.calcularTotalManual(
        acumulado.id,
        _selectedDate,
      );
      
      // Total del sistema (si hay vínculo)
      double totalSistema = 0;
      if (acumulado.metodoEnvioId != null) {
        final metodo = metodosMap[acumulado.metodoEnvioId];
        if (metodo != null) {
          final subtotalesPorMoneda = metodosTotalesMap[metodo.nombre];
          if (subtotalesPorMoneda != null) {
            totalSistema = subtotalesPorMoneda.values.fold(0.0, (sum, v) => sum + v);
          }
        }
      }
      
      resumenes.add(ResumenAcumulado(
        acumuladoNombre: acumulado.nombre,
        totalManual: totalManual,
        totalSistema: totalSistema,
      ));
    }
    
    return resumenes;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Cuadre General', style: context.textStyles.titleLarge?.bold),
        actions: [
          // Menú de exportación PDF
          PopupMenuButton<String>(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Exportar PDF',
            onSelected: _exportarPDFConPreview,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'cup', child: Text('PDF CUP/MN')),
              const PopupMenuItem(value: 'usd', child: Text('PDF USD')),
              const PopupMenuItem(value: 'externos', child: Text('PDF Acumulados Externos')),
            ],
          ),
          // Menú de exportación Imagen
          PopupMenuButton<String>(
            icon: const Icon(Icons.image),
            tooltip: 'Exportar Imagen',
            onSelected: _exportarImagenConPreview,
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'cup', child: Text('Imagen CUP/MN')),
              const PopupMenuItem(value: 'usd', child: Text('Imagen USD')),
              const PopupMenuItem(value: 'externos', child: Text('Imagen Acumulados Externos')),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Gestionar Acumulados Externos',
            onPressed: () => context.push('/acumulados-externos'),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        children: [
          _buildDateSelector(),
          Expanded(
            child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: RepaintBoundary(
                    key: _exportKey,
                    child: Container(
                      color: Colors.white,
                      child: ListView(
                        padding: AppSpacing.paddingMd,
                        children: [
                          _buildResumenMonedas(),
                          const SizedBox(height: AppSpacing.md),
                          _buildAcumuladosExternos(),
                          const SizedBox(height: AppSpacing.md),
                          _buildConciliaciones(),
                          if (_resumenesAcumulados.isNotEmpty)
                            const SizedBox(height: AppSpacing.md),
                          _buildPendientes(),
                          const SizedBox(height: AppSpacing.md),
                          _buildMensajeria(),
                          const SizedBox(height: AppSpacing.md),
                          _buildResumenPorMetodoDelDia(),
                          const SizedBox(height: AppSpacing.md),
                          _buildSubtotalesContadoras(),
                        ],
                      ),
                    ),
                  ),
                ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelector() {
    return Container(
      padding: AppSpacing.paddingMd,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              setState(() {
                _selectedDate = _selectedDate.subtract(const Duration(days: 1));
              });
              _loadData();
            },
          ),
          Expanded(
            child: InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (date != null) {
                  setState(() => _selectedDate = date);
                  _loadData();
                }
              },
              child: Center(
                child: Text(
                  DateFormat('EEEE, dd MMMM yyyy', 'es').format(_selectedDate),
                  style: context.textStyles.titleSmall?.semiBold,
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              setState(() {
                _selectedDate = _selectedDate.add(const Duration(days: 1));
              });
              _loadData();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildResumenMonedas() {
    // Usar SOLO cierres del día (NO recalcular)
    double fondoCUP = 0, deudaCUP = 0;
    double fondoUSD = 0, deudaUSD = 0;

    for (var cierre in _cierresCUP) {
      fondoCUP += cierre.fondo;
      deudaCUP += cierre.deuda;
    }

    for (var cierre in _cierresUSD) {
      fondoUSD += cierre.fondo;
      deudaUSD += cierre.deuda;
    }

    return Card(
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Resumen por Moneda', style: context.textStyles.titleMedium?.bold),
            const SizedBox(height: AppSpacing.md),
            _buildMonedaSection('CUP', _cierresCUP),
            const Divider(height: AppSpacing.lg),
            _buildMonedaSection('USD', _cierresUSD),
          ],
        ),
      ),
    );
  }

  Widget _buildMonedaSection(String moneda, List<CierreDiaSucursal> cierres) {
    // Separar en fondos y deudas
    final sucursalesFondo = cierres.where((c) => c.cierre >= 0).toList();
    final sucursalesDeuda = cierres.where((c) => c.cierre < 0).toList();
    
    // Ordenar según la moneda
    if (moneda == 'CUP') {
      // CUP: DEUDA descendente (mayor a menor), FONDO ascendente (menor a mayor)
      sucursalesDeuda.sort((a, b) => b.deuda.compareTo(a.deuda));
      sucursalesFondo.sort((a, b) => a.fondo.compareTo(b.fondo));
    } else {
      // USD: ambas ascendente (menor a mayor)
      sucursalesDeuda.sort((a, b) => a.deuda.compareTo(b.deuda));
      sucursalesFondo.sort((a, b) => a.fondo.compareTo(b.fondo));
    }
    
    final totalFondo = sucursalesFondo.fold(0.0, (sum, c) => sum + c.fondo);
    final totalDeuda = sucursalesDeuda.fold(0.0, (sum, c) => sum + c.deuda);
    final balance = totalFondo - totalDeuda;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(moneda, style: context.textStyles.titleSmall?.bold.withColor(AppColors.acumulado)),
        const SizedBox(height: AppSpacing.md),
        
        // Para CUP: DEUDA primero, FONDO después
        // Para USD: mantener el mismo orden visual pero con ordenamiento ascendente
        if (moneda == 'CUP') ...[
          // DEUDA primero (con fondo rojo suave)
          if (sucursalesDeuda.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DEUDA', style: context.textStyles.bodyMedium?.bold.withColor(Colors.red.shade900)),
                  const SizedBox(height: 8),
                  ...sucursalesDeuda.map((c) => Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: _buildMontoRow(c.sucursalNombre, c.deuda.abs(), AppColors.deuda),
                  )),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Colors.red.withValues(alpha: 0.3))),
                    ),
                    padding: const EdgeInsets.only(top: 8, left: 8),
                    child: _buildMontoRow('TOTAL DEUDA', totalDeuda, AppColors.deuda),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          
          // FONDO después (con fondo verde suave)
          if (sucursalesFondo.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FONDO', style: context.textStyles.bodyMedium?.bold.withColor(Colors.green.shade900)),
                  const SizedBox(height: 8),
                  ...sucursalesFondo.map((c) => Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: _buildMontoRow(c.sucursalNombre, c.fondo, AppColors.fondo),
                  )),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Colors.green.withValues(alpha: 0.3))),
                    ),
                    padding: const EdgeInsets.only(top: 8, left: 8),
                    child: _buildMontoRow('TOTAL FONDO', totalFondo, AppColors.fondo),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ] else ...[
          // USD: FONDO primero (con fondo verde suave, ordenado ascendente)
          if (sucursalesFondo.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('FONDO', style: context.textStyles.bodyMedium?.bold.withColor(Colors.green.shade900)),
                  const SizedBox(height: 8),
                  ...sucursalesFondo.map((c) => Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: _buildMontoRow(c.sucursalNombre, c.fondo, AppColors.fondo),
                  )),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Colors.green.withValues(alpha: 0.3))),
                    ),
                    padding: const EdgeInsets.only(top: 8, left: 8),
                    child: _buildMontoRow('TOTAL FONDO', totalFondo, AppColors.fondo),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          
          // DEUDA después (con fondo rojo suave, ordenado ascendente)
          if (sucursalesDeuda.isNotEmpty) ...[
            Container(
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DEUDA', style: context.textStyles.bodyMedium?.bold.withColor(Colors.red.shade900)),
                  const SizedBox(height: 8),
                  ...sucursalesDeuda.map((c) => Padding(
                    padding: const EdgeInsets.only(left: 8, top: 2),
                    child: _buildMontoRow(c.sucursalNombre, c.deuda.abs(), AppColors.deuda),
                  )),
                  const SizedBox(height: 8),
                  Container(
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: Colors.red.withValues(alpha: 0.3))),
                    ),
                    padding: const EdgeInsets.only(top: 8, left: 8),
                    child: _buildMontoRow('TOTAL DEUDA', totalDeuda, AppColors.deuda),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
        
        const Divider(height: AppSpacing.sm),
        _buildMontoRow('BALANCE NETO', balance, balance >= 0 ? AppColors.fondo : AppColors.deuda),
      ],
    );
  }

  Widget _buildAcumuladosExternos() {
    if (_acumuladosExternos.isEmpty) {
      return Card(
        color: AppColors.acumuladoLight,
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Row(
            children: [
              Icon(Icons.savings, color: AppColors.acumulado),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text('Sin acumulados externos', style: context.textStyles.bodyMedium),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Crear'),
                onPressed: () => context.push('/acumulados-externos'),
              ),
            ],
          ),
        ),
      );
    }

    final total = _acumuladosExternos.values.fold(0.0, (sum, v) => sum + v);

    return Card(
      color: AppColors.acumuladoLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.savings, color: AppColors.acumulado),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text('Acumulados Externos', style: context.textStyles.titleMedium?.bold),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.edit, size: 16),
                  label: const Text('Gestionar'),
                  onPressed: () => context.push('/acumulados-externos'),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ..._acumuladosExternos.entries.map((e) => 
              _buildMontoRow(e.key, e.value, AppColors.acumulado)
            ),
            const Divider(height: AppSpacing.sm),
            _buildMontoRow('Total Acumulado', total, AppColors.acumulado),
          ],
        ),
      ),
    );
  }

  Widget _buildConciliaciones() {
    final alertas = _resumenesAcumulados.where((r) => !r.cuadra).toList();
    
    if (_resumenesAcumulados.isEmpty) {
      return const SizedBox.shrink();
    }
    
    if (alertas.isEmpty) {
      return Card(
        color: Colors.green.withValues(alpha: 0.1),
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green.shade700),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'Todos los acumulados externos cuadran',
                style: context.textStyles.bodyMedium?.semiBold.withColor(Colors.green.shade700),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      color: AppColors.alertaLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning, color: AppColors.alerta),
                const SizedBox(width: AppSpacing.sm),
                Text('Alertas de Conciliación', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...alertas.map((r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${r.acumuladoNombre} no cuadra', 
                    style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.alerta)),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Manual:', style: context.textStyles.bodySmall),
                      Text(NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(r.totalManual),
                        style: context.textStyles.bodySmall),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Sistema:', style: context.textStyles.bodySmall),
                      Text(NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(r.totalSistema),
                        style: context.textStyles.bodySmall),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Diferencia:', style: context.textStyles.bodySmall?.semiBold),
                      Text(NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(r.diferencia),
                        style: context.textStyles.bodySmall?.semiBold.withColor(AppColors.alerta)),
                    ],
                  ),
                  const Divider(),
                ],
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildPendientes() {
    final total = _pendientesDelDia.fold<double>(0, (s, t) => s + t.montoConvertido);
    final porMetodo = <String, double>{};
    
    for (var t in _pendientesDelDia) {
      porMetodo[t.metodoNombre] = (porMetodo[t.metodoNombre] ?? 0) + t.montoConvertido;
    }

    return Card(
      color: AppColors.pendienteLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.pending_actions, color: AppColors.pendiente),
                const SizedBox(width: AppSpacing.sm),
                Text('Pendientes', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...porMetodo.entries.map((e) => _buildMontoRow(
              e.key,
              e.value,
              AppColors.pendiente,
            )),
            if (porMetodo.isNotEmpty) const Divider(height: AppSpacing.sm),
            _buildMontoRow('Total Pendientes', total, AppColors.pendiente),
            Text(
              '${_pendientesDelDia.length} transacciones',
              style: context.textStyles.bodySmall?.withColor(Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMensajeria() {
    // Usar la función centralizada única para calcular el resumen global del día
    final resumen = CalculosHelper.calcularResumenMensajeriaGlobal(
      mensajeros: _mensajeros,
      entregasPorMensajero: _entregasPorMensajeroDelDia,
    );

    return Card(
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.delivery_dining, color: AppColors.alerta),
                const SizedBox(width: AppSpacing.sm),
                Text('Mensajería', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _buildMontoRow('Fondo Total Recibido', resumen.totalFondoRecibido, AppColors.fondo),
            _buildMontoRow('Entregas Realizadas', resumen.totalEntregas, Colors.grey),
            _buildMontoRow('Comisión Total', resumen.totalComision, AppColors.acumulado),
            const Divider(height: AppSpacing.sm),
            _buildMontoRow('Deudas de Mensajeros', resumen.totalDeudas, AppColors.deuda),
            _buildMontoRow('Fondos Positivos', resumen.totalFondosPositivos, AppColors.fondo),
            const Divider(height: AppSpacing.sm),
            _buildMontoRow(
              'Balance Mensajería', 
              resumen.balanceReal, 
              resumen.balanceReal >= 0 ? AppColors.fondo : AppColors.deuda,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResumenPorMetodoDelDia() {
    debugPrint('\n🏗️ Construyendo Recogido en el Día...');
    debugPrint('   - Transacciones confirmadas: ${_transaccionesDelDia.length}');
    debugPrint('   - Transacciones pendientes: ${_pendientesDelDia.length}');
    
    // Crear mapa de métodos por ID para el helper
    final metodosMap = <String, MetodoEnvio>{};
    for (var metodo in _metodosEnvio) {
      metodosMap[metodo.id] = metodo;
    }
    
    debugPrint('📋 Métodos disponibles: ${metodosMap.length}');
    for (var metodo in metodosMap.values) {
      debugPrint('   - ${metodo.nombre} (ID: ${metodo.id})');
    }
    
    debugPrint('🏢 Sucursales disponibles: ${_sucursales.length}');
    for (var sucursal in _sucursales) {
      debugPrint('   - ${sucursal.nombre} (${sucursal.monedaBase == MonedaBase.CUP ? 'CUP' : 'USD'})');
    }
    
    debugPrint('🎯 ANTES DE LLAMAR A calcularRecogidoEnElDia()...');
    
    // Usar el helper para calcular los totales correctamente
    final resultado = CalculosHelper.calcularRecogidoEnElDia(
      transaccionesDelDia: [..._transaccionesDelDia, ..._pendientesDelDia], // Incluir todas las transacciones del día
      sucursales: _sucursales,
      metodosMap: metodosMap,
    );
    
    debugPrint('✅ DESPUÉS DE LLAMAR A calcularRecogidoEnElDia()');
    
    // Extraer datos del resultado
    final metodosTotalesMap = resultado['metodos'] as Map<String, Map<String, double>>;
    final double zelleCUP = resultado['zelleCUP'] as double;
    final double zelleUSD = resultado['zelleUSD'] as double;
    final double totalConsumido = resultado['totalConsumido'] as double;
    
    debugPrint('📊 VALORES EXTRAÍDOS:');
    debugPrint('   - ZELLE CUP: $zelleCUP USD');
    debugPrint('   - ZELLE USD: $zelleUSD USD');
    debugPrint('   - ZELLE Total: ${zelleCUP + zelleUSD} USD');
    debugPrint('   - TOTAL CONSUMIDO: $totalConsumido CUP');
    debugPrint('   - Otros métodos: ${metodosTotalesMap.keys.join(', ')}');
    
    // Aplanar el mapa de métodos para mostrar líneas simples
    final metodosTotales = <String, Map<String, double>>{};
    for (var entry in metodosTotalesMap.entries) {
      metodosTotales[entry.key] = entry.value;
    }
    
    final zelleTotal = zelleCUP + zelleUSD;
    final tieneTransacciones = metodosTotales.isNotEmpty || zelleTotal > 0;

    return Card(
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.today, color: AppColors.fondo),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text('Recogido en el Día', style: context.textStyles.titleMedium?.bold),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            
            // Si no hay datos, mostrar mensaje
            if (!tieneTransacciones) ...[
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Sin transacciones para el día seleccionado',
                    style: context.textStyles.bodyMedium?.withColor(Colors.grey),
                  ),
                ),
              ),
            ] else ...[
              Container(
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Confirmadas', style: context.textStyles.bodyMedium?.bold.withColor(Colors.green.shade900)),
                    const SizedBox(height: 8),
                    
                    // 1. Otros métodos (ordenados alfabéticamente)
                    ...(metodosTotales.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
                        .expand((e) {
                          // e.value es un Map<String, double> con {moneda: subtotal}
                          final subtotalesPorMoneda = e.value as Map<String, double>;
                          return subtotalesPorMoneda.entries.map((monedaEntry) =>
                            Padding(
                              padding: const EdgeInsets.only(left: 8, top: 2),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(e.key, style: context.textStyles.bodyMedium),
                                  Text(
                                    '${NumberFormat('#,##0.00').format(monedaEntry.value)} ${monedaEntry.key}',
                                    style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    
                    // 2. ZELLE CUP
                    if (zelleCUP > 0) 
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('ZELLE CUP', style: context.textStyles.bodyMedium),
                            Text(
                              '${NumberFormat('#,##0.00').format(zelleCUP)} USD',
                              style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                            ),
                          ],
                        ),
                      ),
                    
                    // 3. ZELLE USD
                    if (zelleUSD > 0) 
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('ZELLE USD', style: context.textStyles.bodyMedium),
                            Text(
                              '${NumberFormat('#,##0.00').format(zelleUSD)} USD',
                              style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                            ),
                          ],
                        ),
                      ),
                    
                    // 4. ZELLE (Total)
                    if (zelleTotal > 0) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'ZELLE (Total)',
                              style: context.textStyles.bodyMedium?.bold.withColor(AppColors.fondo),
                            ),
                            Text(
                              '${NumberFormat('#,##0.00').format(zelleTotal)} USD',
                              style: context.textStyles.bodyMedium?.bold.withColor(AppColors.fondo),
                            ),
                          ],
                        ),
                      ),
                    ],
                    
                    // 5. TOTAL CONSUMIDO
                    if (totalConsumido > 0) ...[
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOTAL CONSUMIDO',
                              style: context.textStyles.bodyMedium?.bold.withColor(Colors.red.shade700),
                            ),
                            Text(
                              '${NumberFormat('#,##0.00').format(totalConsumido)} CUP',
                              style: context.textStyles.bodyMedium?.bold.withColor(Colors.red.shade700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              
              // Pie visual
              const SizedBox(height: AppSpacing.sm),
              const Divider(height: AppSpacing.sm),
              Center(
                child: Text(
                  'Subtotales agrupados por método',
                  style: context.textStyles.bodySmall?.withColor(Colors.grey),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
  
  Widget _buildMetodoRow(String label, double monto, String currencyCode, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: context.textStyles.bodyMedium),
          Text(
            '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(monto)} $currencyCode',
            style: context.textStyles.bodyMedium?.semiBold.withColor(color),
          ),
        ],
      ),
    );
  }
  
  String _getMetodoCurrency(String metodoNombre) {
    final metodo = _metodosEnvio.firstWhere(
      (m) => m.nombre == metodoNombre,
      orElse: () => _metodosEnvio.first,
    );
    return metodo.currencyCode;
  }

  Widget _buildSubtotalesContadoras() {
    final subtotales = CalculosHelper.calcularSubtotalesPorContadora(_transaccionesDelDia);
    
    if (subtotales.isEmpty) return const SizedBox.shrink();
    
    return Card(
      color: AppColors.acumuladoLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.person, color: AppColors.acumulado),
                const SizedBox(width: AppSpacing.sm),
                Text('Subtotales por Contadora', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...subtotales.map((s) => _buildMontoRow(
              '${s.nombre} (${s.cantidad})',
              s.total,
              AppColors.acumulado,
            )),
            const Divider(height: AppSpacing.sm),
            _buildMontoRow(
              'TOTAL',
              subtotales.fold(0.0, (sum, s) => sum + s.total),
              AppColors.acumulado,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMontoRow(String label, double monto, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: context.textStyles.bodyMedium),
          Text(
            NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(monto),
            style: context.textStyles.bodyMedium?.semiBold.withColor(color),
          ),
        ],
      ),
    );
  }

  /// Construye el contenido completo para exportación de imagen larga
  Widget _buildExportContent() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Encabezado
          Text(
            'CUADRE GENERAL',
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          Text(
            DateFormat('EEEE, d MMMM yyyy', 'es').format(_selectedDate),
            style: const TextStyle(
              fontSize: 14,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(thickness: 2),
          const SizedBox(height: 16),
          
          // Contenido
          _buildResumenMonedas(),
          const SizedBox(height: 16),
          _buildAcumuladosExternos(),
          const SizedBox(height: 16),
          _buildConciliaciones(),
          if (_resumenesAcumulados.isNotEmpty)
            const SizedBox(height: 16),
          _buildPendientes(),
          const SizedBox(height: 16),
          _buildMensajeria(),
          const SizedBox(height: 16),
          _buildResumenPorMetodoDelDia(),
          const SizedBox(height: 16),
          _buildSubtotalesContadoras(),
          
          // Pie de página
          const SizedBox(height: 24),
          const Divider(thickness: 2),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Generado el ${DateFormat('dd/MM/yyyy HH:mm', 'es').format(DateTime.now())}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.grey,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Calcula totales por método de envío del día
  /// Incluye separación de ZELLE por tipo de sucursal y TOTAL CONSUMIDO
  Map<String, dynamic> _calcularDatosRecogidoDelDia(String tipo) {
    // Crear mapa de métodos por ID para el helper
    final metodosMap = <String, MetodoEnvio>{};
    for (var metodo in _metodosEnvio) {
      metodosMap[metodo.id] = metodo;
    }
    
    // Usar el helper para calcular los totales correctamente
    final resultado = CalculosHelper.calcularRecogidoEnElDia(
      transaccionesDelDia: [..._transaccionesDelDia, ..._pendientesDelDia], // Incluir todas las transacciones del día
      sucursales: _sucursales,
      metodosMap: metodosMap,
    );
    
    return resultado;
  }

  /// Exporta PDF con preview obligatorio
  void _exportarPDFConPreview(String tipo) {
    final datosRecogido = tipo != 'externos' ? _calcularDatosRecogidoDelDia(tipo) : null;
    
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CuadreGeneralPdfPreviewPage(
          tipo: tipo,
          fecha: _selectedDate,
          cierres: tipo == 'cup' ? _cierresCUP : tipo == 'usd' ? _cierresUSD : [],
          acumulados: tipo == 'externos' ? _acumuladosExternos : null,
          resumenes: tipo == 'externos' ? _resumenesAcumulados : null,
            currencyCodesByAcumulado: tipo == 'externos' ? _acumuladosExternosCurrencyCodes : null,
          datosRecogido: datosRecogido,
        ),
      ),
    );
  }

  /// Exporta imagen con preview obligatorio
  void _exportarImagenConPreview(String tipo) {
    final datosRecogido = tipo != 'externos' ? _calcularDatosRecogidoDelDia(tipo) : null;
    
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => CuadreGeneralImagePreviewPage(
          tipo: tipo,
          fecha: _selectedDate,
          cierres: tipo == 'cup' ? _cierresCUP : tipo == 'usd' ? _cierresUSD : [],
          acumulados: tipo == 'externos' ? _acumuladosExternos : null,
          resumenes: tipo == 'externos' ? _resumenesAcumulados : null,
            currencyCodesByAcumulado: tipo == 'externos' ? _acumuladosExternosCurrencyCodes : null,
          datosRecogido: datosRecogido,
        ),
      ),
    );
  }
}
