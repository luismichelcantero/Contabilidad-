import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/transaccion.dart' show METODO_USD_DIRECTO_ID, METODO_USD_DIRECTO_NOMBRE;
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/services/tasa_sucursal_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/export_service.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/nav.dart';
import 'package:contabilidad/theme.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';

class SucursalDetallePage extends StatefulWidget {
  final String sucursalId;
  
  const SucursalDetallePage({super.key, required this.sucursalId});

  @override
  State<SucursalDetallePage> createState() => _SucursalDetallePageState();
}

class _SucursalDetallePageState extends State<SucursalDetallePage> {
  final _sucursalService = SucursalService();
  final _transaccionService = TransaccionService();
  final _pagoService = PagoSucursalService();
  final _metodoEnvioService = MetodoEnvioService();
  final _tasaSucursalService = TasaSucursalService();
  final _entregaMensajeroService = EntregaMensajeroService();
  final _mensajeroService = MensajeroService();
  final _exportKey = GlobalKey();
  final _scrollController = ScrollController();
  
  Sucursal? _sucursal;
  List<Transaccion> _todasTransacciones = [];
  List<PagoSucursal> _todosPagos = [];
  List<EntregaMensajero> _todosPagosMensajeria = [];
  List<Transaccion> _transaccionesDelDia = [];
  List<PagoSucursal> _pagosDelDia = [];
  List<MetodoEnvio> _metodosEnvio = [];
  List<EntregaMensajero> _pagosMensajeriaDelDia = [];
  double _totalPagosMensajeroAClientesDelDia = 0.0; // Solo aplica para sucursales CUP habilitadas
  Map<String, double> _tasasSucursal = {}; // metodoId -> tasa
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();
  String _contadoraActual = 'Ana';
  
  double _saldoApertura = 0.0;
  double _saldoCierre = 0.0;

  bool get _aplicaPagosMensajeroAClientes {
    final s = _sucursal;
    if (s == null || s.monedaBase != MonedaBase.CUP) return false;

    // Compatibilidad hacia atrás:
    // - Si el flag está activo, aplica.
    // - Si existen entregas históricas tipo CLIENTE_SUCURSAL, también aplica,
    //   aunque el flag esté apagado, para no ocultar dinero ya registrado.
    final hayHistorico = _todosPagosMensajeria.any((e) => e.tipo == TipoDestino.CLIENTE_SUCURSAL);
    return s.mensajeroPagaAClientes || hayHistorico;
  }

  bool get _esCUP => _sucursal?.monedaBase == MonedaBase.CUP;

  String _formatMonto(double monto) {
    if (_esCUP) {
      final n = NumberFormat.currency(symbol: '', decimalDigits: 2).format(monto);
      return '$n CUP';
    }
    return NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(monto);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final sucursal = await _sucursalService.getById(widget.sucursalId);
      final todasTransacciones = await _transaccionService.getBySucursal(widget.sucursalId);
      final todosPagos = await _pagoService.getBySucursal(widget.sucursalId);
      // Pagos del mensajero a clientes de la sucursal (CUP + flag). Cargamos igual para mantener
      // histórico consistente y evitar inconsistencias si existen documentos antiguos sin sucursalId.
      final todosPagosMensajeria = (sucursal != null)
          ? await _entregaMensajeroService.getPagosClientesSucursal(
              sucursalId: widget.sucursalId,
              sucursalNombre: sucursal.nombre,
            )
          : await _entregaMensajeroService.getBySucursal(widget.sucursalId);
      final metodosEnvio = await _metodoEnvioService.getAll(soloActivos: true);
      final tasasSucursal = await _tasaSucursalService.getTasasBySucursal(widget.sucursalId);
      
      // Normalizar el día seleccionado a las 00:00:00 para evitar problemas con hora/minuto/segundo
      final inicioDia = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      final finDia = inicioDia.add(const Duration(days: 1));
      
      // Filtrar transacciones del día seleccionado usando rango exacto [inicioDia, finDia)
      final transaccionesDelDia = todasTransacciones.where((t) => 
        !t.fecha.isBefore(inicioDia) && t.fecha.isBefore(finDia)
      ).toList();
      
      // ✅ Ordenamiento: 
      // 1. Por método (alfabético)
      // 2. Dentro de cada método, por sortOrder (si existe), sino por createdAt
      transaccionesDelDia.sort((a, b) {
        final metodoCompare = a.metodoNombre.compareTo(b.metodoNombre);
        if (metodoCompare != 0) return metodoCompare;
        
        // Si ambos tienen sortOrder, ordenar por sortOrder
        if (a.sortOrder != null && b.sortOrder != null) {
          return a.sortOrder!.compareTo(b.sortOrder!);
        }
        // Si solo uno tiene sortOrder, ese va primero
        if (a.sortOrder != null) return -1;
        if (b.sortOrder != null) return 1;
        
        // Si ninguno tiene sortOrder, ordenar por createdAt
        return a.createdAt.compareTo(b.createdAt);
      });
      
      // Filtrar pagos del día seleccionado usando rango exacto [inicioDia, finDia)
      final pagosDelDia = todosPagos.where((p) => 
        !p.fecha.isBefore(inicioDia) && p.fecha.isBefore(finDia)
      ).toList();
      
      // Filtrar pagos de mensajería del día seleccionado
      // IMPORTANTE: Para la sucursal, solo contamos las entregas cuyo destino es CLIENTE_SUCURSAL.
      // (No incluir otros tipos aunque tengan sucursalId.)
      final pagosMensajeriaDelDia = todosPagosMensajeria
          .where((p) => p.tipo == TipoDestino.CLIENTE_SUCURSAL)
          .where((p) => !p.fecha.isBefore(inicioDia) && p.fecha.isBefore(finDia))
          .toList();

      // Opción 1: desde ahora estos pagos se persisten también como PagoSucursal (origen=MENSAJERO)
      // para que aparezcan en "Pagos del día" y queden históricos.
      // Para evitar DOBLE CONTEO durante la transición:
      // - Si ya existen PagosSucursal MENSAJERO para el día, se asume que ya están incluidos.
      // - Solo sumamos el "faltante" (si hubiera entregas antiguas sin espejo).
      final totalMensajeriaDelDia = pagosMensajeriaDelDia.fold<double>(0.0, (sum, p) => sum + p.monto);
      final totalMensajeroEnPagosDelDia = pagosDelDia
          .where((p) => p.origen == OrigenPago.MENSAJERO)
          .fold<double>(0.0, (sum, p) => sum + p.monto);
      final totalPagosMensajeroAClientesDelDia = (sucursal != null && sucursal.monedaBase == MonedaBase.CUP)
          ? (totalMensajeriaDelDia - totalMensajeroEnPagosDelDia).clamp(0.0, double.infinity)
          : 0.0;
      
      // Calcular saldos usando helper si está vinculada, o lógica normal si no
      double saldoApertura = 0.0;
      double saldoCierre = 0.0;
      bool usarLogicaNormal = true;
      
      if (sucursal!.estaVinculadaAMensajero && sucursal!.mensajeroVinculadoId != null) {
        // Obtener mensajero vinculado
        final mensajero = await _mensajeroService.getById(sucursal!.mensajeroVinculadoId!);
        
        if (mensajero == null) {
          // Si no existe el mensajero (datos corruptos/borrado), usar lógica normal
          debugPrint('⚠️ Mensajero vinculado no encontrado para sucursal ${sucursal!.nombre}. Usando lógica normal.');
        } else {
          // Calcular saldo real primero
          // Para sucursales CUP habilitadas, incluir los pagos del mensajero a clientes como ingreso adicional.
          final totalMensajeriaAllTime = (sucursal!.monedaBase == MonedaBase.CUP)
              ? todosPagosMensajeria.where((p) => p.tipo == TipoDestino.CLIENTE_SUCURSAL).fold<double>(0.0, (sum, p) => sum + p.monto)
              : 0.0;
          final totalPagosMensajeroEnPagosAllTime = todosPagos
              .where((p) => p.origen == OrigenPago.MENSAJERO)
              .fold<double>(0.0, (sum, p) => sum + p.monto);
          final totalPagosMensajeroAClientesAllTime = (totalMensajeriaAllTime - totalPagosMensajeroEnPagosAllTime).clamp(0.0, double.infinity);

          final totalPagos = todosPagos.fold(0.0, (sum, p) => sum + p.monto) + totalPagosMensajeroAClientesAllTime;
          final totalConfirmadas = todasTransacciones
              .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
              .fold(0.0, (sum, t) => sum + t.montoConvertido);
          final saldoReal = sucursal!.fondoInicial + totalPagos - totalConfirmadas;
          
          // Usar helper centralizado con fondo REAL del mensajero
          final estado = CalculosHelper.calcularEstadoVinculado(
            baseMensajero: mensajero.fondo,
            saldoRealSucursal: saldoReal,
          );
          
          saldoApertura = estado.saldoAjustadoSucursal;
          saldoCierre = estado.saldoAjustadoSucursal;
          usarLogicaNormal = false;
        }
      }
      
      // Lógica normal (usado cuando NO está vinculada o cuando mensajero es null)
      if (usarLogicaNormal) {
        // Calcular saldo de apertura (todo hasta ANTES del inicioDia, es decir, estrictamente anterior al día seleccionado)
        final transaccionesHastaAyer = todasTransacciones.where((t) => 
          t.fecha.isBefore(inicioDia) &&
          t.estado == EstadoTransaccion.CONFIRMADO
        ).toList();
        final pagosHastaAyer = todosPagos.where((p) => 
          p.fecha.isBefore(inicioDia)
        ).toList();

        final pagosMensajeriaHastaAyer = (sucursal!.monedaBase == MonedaBase.CUP)
            ? todosPagosMensajeria
                .where((p) => p.tipo == TipoDestino.CLIENTE_SUCURSAL)
                .where((p) => p.fecha.isBefore(inicioDia))
                .toList()
            : <EntregaMensajero>[];

        final totalMensajeriaHastaAyer = pagosMensajeriaHastaAyer.fold<double>(0.0, (sum, p) => sum + p.monto);
        final totalMensajeroEnPagosHastaAyer = pagosHastaAyer
            .where((p) => p.origen == OrigenPago.MENSAJERO)
            .fold<double>(0.0, (sum, p) => sum + p.monto);
        final totalMensajeriaHastaAyerNoReflejada = (totalMensajeriaHastaAyer - totalMensajeroEnPagosHastaAyer).clamp(0.0, double.infinity);
        
        final totalPagosHastaAyer = pagosHastaAyer.fold(0.0, (sum, p) => sum + p.monto) + totalMensajeriaHastaAyerNoReflejada;
        final totalTransaccionesHastaAyer = transaccionesHastaAyer.fold(0.0, (sum, t) => sum + t.montoConvertido);
        saldoApertura = sucursal!.fondoInicial + totalPagosHastaAyer - totalTransaccionesHastaAyer;
        
        // Calcular saldo de cierre del día
        final totalPagosDelDia = pagosDelDia.fold(0.0, (sum, p) => sum + p.monto) + totalPagosMensajeroAClientesDelDia;
        final totalTransaccionesConfirmadasDelDia = transaccionesDelDia
          .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
          .fold(0.0, (sum, t) => sum + t.montoConvertido);
        saldoCierre = saldoApertura + totalPagosDelDia - totalTransaccionesConfirmadasDelDia;
      }
      
      setState(() {
        _sucursal = sucursal;
        _todasTransacciones = todasTransacciones;
        _todosPagos = todosPagos;
        _todosPagosMensajeria = todosPagosMensajeria;
        _transaccionesDelDia = transaccionesDelDia;
        _pagosDelDia = pagosDelDia;
        _pagosMensajeriaDelDia = pagosMensajeriaDelDia;
        _totalPagosMensajeroAClientesDelDia = totalPagosMensajeroAClientesDelDia;
        _saldoApertura = saldoApertura;
        _saldoCierre = saldoCierre;
        _metodosEnvio = metodosEnvio;
        _tasasSucursal = tasasSucursal;
      });
    } catch (e) {
      debugPrint('Error loading sucursal: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _reorderTransacciones(String metodoNombre, int oldIndex, int newIndex) async {
    try {
      // Obtener transacciones del método específico
      final transaccionesMetodo = _transaccionesDelDia
          .where((t) => t.metodoNombre == metodoNombre)
          .toList();
      
      // Ajustar newIndex si es necesario (cuando se arrastra hacia abajo)
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      
      // Reordenar en la lista local
      final item = transaccionesMetodo.removeAt(oldIndex);
      transaccionesMetodo.insert(newIndex, item);
      
      // Asignar nuevos sortOrder basados en la posición
      final transaccionesActualizadas = <Transaccion>[];
      for (int i = 0; i < transaccionesMetodo.length; i++) {
        final transaccionActualizada = transaccionesMetodo[i].copyWith(
          sortOrder: i,
          updatedAt: DateTime.now(),
        );
        transaccionesActualizadas.add(transaccionActualizada);
      }
      
      // Guardar todas las transacciones actualizadas
      for (final t in transaccionesActualizadas) {
        await _transaccionService.save(t);
      }
      
      // Recargar datos para reflejar el nuevo orden
      await _loadData();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Orden actualizado'), duration: Duration(seconds: 1)),
        );
      }
    } catch (e) {
      debugPrint('❌ Error reordenando transacciones: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading || _sucursal == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final hayContenido =
        _transaccionesDelDia.isNotEmpty || _pagosDelDia.isNotEmpty || (_aplicaPagosMensajeroAClientes && _pagosMensajeriaDelDia.isNotEmpty);

    return Scaffold(
      appBar: AppBar(
        title: Text(_sucursal!.nombre, style: context.textStyles.titleLarge?.bold),
        actions: [
          // Botón para exportar como PDF
          IconButton(
            icon: const Icon(Icons.picture_as_pdf),
            tooltip: 'Exportar PDF',
            onPressed: () {
              // Calcular saldo real para sucursales vinculadas
              double? saldoReal;
              if (_sucursal!.estaVinculadaAMensajero) {
                final totalMensajeriaAllTime = _aplicaPagosMensajeroAClientes
                    ? _todosPagosMensajeria.where((p) => p.tipo == TipoDestino.CLIENTE_SUCURSAL).fold<double>(0.0, (sum, p) => sum + p.monto)
                    : 0.0;
                final totalMensajeroEnPagosAllTime = _todosPagos
                    .where((p) => p.origen == OrigenPago.MENSAJERO)
                    .fold<double>(0.0, (sum, p) => sum + p.monto);
                final totalMensajeriaNoReflejadaAllTime = (totalMensajeriaAllTime - totalMensajeroEnPagosAllTime).clamp(0.0, double.infinity);
                final totalPagos = _todosPagos.fold(0.0, (sum, p) => sum + p.monto) + totalMensajeriaNoReflejadaAllTime;
                final totalConfirmadas = _todasTransacciones
                    .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
                    .fold(0.0, (sum, t) => sum + t.montoConvertido);
                saldoReal = _sucursal!.fondoInicial + totalPagos - totalConfirmadas;
              }
              
              ExportService.showEstadoCuentaPdfPreview(
                context,
                sucursalNombre: _sucursal!.nombre,
                fecha: _selectedDate,
                transacciones: _transaccionesDelDia,
                pagos: _pagosDelDia,
                saldoApertura: _saldoApertura,
                saldoCierre: _saldoCierre,
                esUSD: _sucursal!.monedaBase == MonedaBase.USD,
                metodos: _metodosEnvio,
                estaVinculadaAMensajero: _sucursal!.estaVinculadaAMensajero,
                saldoRealSucursal: saldoReal,
                pagosMensajeroAClientes: _aplicaPagosMensajeroAClientes ? _pagosMensajeriaDelDia : const [],
                totalPagosMensajeroAClientesEnCalculo: _aplicaPagosMensajeroAClientes ? _totalPagosMensajeroAClientesDelDia : null,
              );
            },
          ),
          // Botón para exportar como Imagen
          IconButton(
            icon: const Icon(Icons.image),
            tooltip: 'Exportar Imagen',
            onPressed: () {
              // Calcular saldo real para sucursales vinculadas
              double? saldoReal;
              if (_sucursal!.estaVinculadaAMensajero) {
                final totalMensajeriaAllTime = _aplicaPagosMensajeroAClientes
                    ? _todosPagosMensajeria.where((p) => p.tipo == TipoDestino.CLIENTE_SUCURSAL).fold<double>(0.0, (sum, p) => sum + p.monto)
                    : 0.0;
                final totalMensajeroEnPagosAllTime = _todosPagos
                    .where((p) => p.origen == OrigenPago.MENSAJERO)
                    .fold<double>(0.0, (sum, p) => sum + p.monto);
                final totalMensajeriaNoReflejadaAllTime = (totalMensajeriaAllTime - totalMensajeroEnPagosAllTime).clamp(0.0, double.infinity);
                final totalPagos = _todosPagos.fold(0.0, (sum, p) => sum + p.monto) + totalMensajeriaNoReflejadaAllTime;
                final totalConfirmadas = _todasTransacciones
                    .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
                    .fold(0.0, (sum, t) => sum + t.montoConvertido);
                saldoReal = _sucursal!.fondoInicial + totalPagos - totalConfirmadas;
              }
              
              ExportService.showEstadoCuentaImagePreview(
                context,
                sucursalNombre: _sucursal!.nombre,
                fecha: _selectedDate,
                transacciones: _transaccionesDelDia,
                pagos: _pagosDelDia,
                saldoApertura: _saldoApertura,
                saldoCierre: _saldoCierre,
                esUSD: _sucursal!.monedaBase == MonedaBase.USD,
                metodos: _metodosEnvio,
                estaVinculadaAMensajero: _sucursal!.estaVinculadaAMensajero,
                saldoRealSucursal: saldoReal,
                pagosMensajeroAClientes: _aplicaPagosMensajeroAClientes ? _pagosMensajeriaDelDia : const [],
                totalPagosMensajeroAClientesEnCalculo: _aplicaPagosMensajeroAClientes ? _totalPagosMensajeroAClientesDelDia : null,
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          _buildDateSelector(),
          if (_sucursal!.monedaBase == MonedaBase.CUP) _buildTasaBanner(),
          Expanded(
            child: RepaintBoundary(
              key: _exportKey,
              child: Container(
                color: Colors.white,
                child: Column(
                  children: [
                    _buildHeader(),
                    Expanded(
                      child: !hayContenido
                          ? _buildEmptyState()
                          : ListView(
                              controller: _scrollController,
                              padding: AppSpacing.paddingMd,
                              children: [
                                if (_transaccionesDelDia.isNotEmpty) ..._buildTransaccionesPorTipo(),
                                if (_pagosDelDia.isNotEmpty) ...[
                                  if (_transaccionesDelDia.isNotEmpty) const SizedBox(height: AppSpacing.lg),
                                  _buildPagosDirectosSection(),
                                ],
                                if (_aplicaPagosMensajeroAClientes && _pagosMensajeriaDelDia.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.lg),
                                  _buildPagosMensajeriaSection(),
                                ],
                                const SizedBox(height: AppSpacing.lg),
                                _buildSubtotales(),
                              ],
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'transaccion',
        onPressed: () => _showAddTransaccionDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva Transacción'),
      ),
    );
  }

  Widget _buildHeader() {
    final totalPagosDelDia = _pagosDelDia.fold(0.0, (sum, p) => sum + p.monto) +
        (_aplicaPagosMensajeroAClientes ? _totalPagosMensajeroAClientesDelDia : 0.0);
    final totalTransaccionesConfirmadasDelDia = _transaccionesDelDia
      .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
      .fold(0.0, (sum, t) => sum + t.montoConvertido);
    
    final esDeuda = _saldoCierre < 0;
    
    return Container(
      padding: AppSpacing.paddingMd,
      color: esDeuda ? AppColors.deudaLight : AppColors.fondoLight,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _buildHeaderItem('Saldo Apertura', _saldoApertura, AppColors.acumulado),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildHeaderItem('Pagos del Día', totalPagosDelDia, AppColors.fondo),
              ),
              Expanded(
                child: _buildHeaderItem('Transacciones del Día', totalTransaccionesConfirmadasDelDia, AppColors.deuda),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(thickness: 2),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _buildHeaderItem(
                  esDeuda ? 'DEUDA (Saldo Cierre)' : 'Saldo Cierre',
                  _saldoCierre.abs(),
                  esDeuda ? AppColors.deuda : AppColors.fondo,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderItem(String label, double monto, Color color) {
    return Column(
      children: [
        Text(label, style: context.textStyles.labelMedium?.withColor(Colors.grey)),
        const SizedBox(height: 4),
        Text(
          _formatMonto(monto),
          style: context.textStyles.titleMedium?.semiBold.withColor(color),
        ),
      ],
    );
  }

  Widget _buildDateSelector() {
    return Container(
      padding: AppSpacing.paddingMd,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.2))),
      ),
      child: Column(
        children: [
          Row(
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
        ],
      ),
    );
  }

  Widget _buildTasaBanner() {
    // Buscar tasa de ZELLE usando ID estable (después de migración todos los datos están normalizados)
    final tasaZelle = _tasasSucursal['zelle'];
    
    final tasaTexto = tasaZelle != null ? tasaZelle.toStringAsFixed(2) : 'Tasa no definida';
    final esNumero = tasaZelle != null;
    
    return Container(
      margin: AppSpacing.paddingMd,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFE3F2FD),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          const Icon(Icons.speed, color: Color(0xFF2196F3), size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tasa Activa',
                  style: context.textStyles.labelMedium?.withColor(Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(
                  tasaTexto,
                  style: esNumero
                    ? context.textStyles.headlineMedium?.bold.withColor(const Color(0xFF2196F3))
                    : context.textStyles.titleMedium?.semiBold.withColor(Colors.grey),
                ),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: () => _showGestionarMetodosDialog(),
            icon: const Icon(Icons.edit, size: 20),
            label: const Text('Cambiar'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2196F3),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(30),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey[400]),
          Text('No hay movimientos en el día', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
          const SizedBox(height: AppSpacing.sm),
          Text('Puedes registrar una transacción o un pago.', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  List<Widget> _buildTransaccionesPorTipo() {
    final widgets = <Widget>[];
    final porMetodo = <String, List<Transaccion>>{};

    for (var t in _transaccionesDelDia) {
      porMetodo.putIfAbsent(t.metodoNombre, () => []).add(t);
    }

    final metodosOrdenados = porMetodo.keys.toList()..sort();

    for (var metodoNombre in metodosOrdenados) {
      final transacciones = porMetodo[metodoNombre]!;
      widgets.add(_buildMetodoSection(metodoNombre, transacciones));
      widgets.add(const SizedBox(height: AppSpacing.md));
    }

    return widgets;
  }

  Widget _buildMetodoSection(String metodoNombre, List<Transaccion> transacciones) {
    final confirmadas = transacciones.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();
    final pendientes = transacciones.where((t) => t.estado == EstadoTransaccion.PENDIENTE).toList();
    
    final totalConfirmado = confirmadas.fold<double>(0, (sum, t) => sum + t.montoConvertido);
    final totalPendiente = pendientes.fold<double>(0, (sum, t) => sum + t.montoConvertido);
    
    // Calcular subtotales por tasa
    final subtotalesTasaConfirmados = CalculosHelper.calcularSubtotalesPorTasaMetodo(confirmadas, metodoNombre, soloConfirmados: true);
    final subtotalesTasaPendientes = CalculosHelper.calcularSubtotalesPorTasaMetodo(pendientes, metodoNombre, soloConfirmados: false);
    
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: AppSpacing.paddingMd,
            decoration: BoxDecoration(
              color: AppColors.acumuladoLight,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppRadius.md),
                topRight: Radius.circular(AppRadius.md),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  metodoNombre,
                  style: context.textStyles.titleSmall?.semiBold,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Confirmado:', style: context.textStyles.bodySmall),
                    Text(
                      _formatMonto(totalConfirmado),
                      style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                    ),
                  ],
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Pendiente:', style: context.textStyles.bodySmall),
                    Text(
                      _formatMonto(totalPendiente),
                      style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.pendiente),
                    ),
                  ],
                ),
              ],
            ),
          ),
          
          // Subtotales por tasa - Confirmados
          if (subtotalesTasaConfirmados.isNotEmpty) ...[
            Container(
              padding: AppSpacing.paddingSm,
              color: AppColors.fondoLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bloques por Tasa (Confirmados)', 
                    style: context.textStyles.labelSmall?.semiBold),
                  const SizedBox(height: 4),
                  ...subtotalesTasaConfirmados.map((st) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Tasa ${st.tasa.toStringAsFixed(2)} (${st.cantidad})', 
                          style: context.textStyles.bodySmall),
                        Text(
                          _formatMonto(st.total),
                          style: context.textStyles.bodySmall?.semiBold,
                        ),
                      ],
                    ),
                  )),
                ],
              ),
            ),
          ],
          
          // Subtotales por tasa - Pendientes
          if (subtotalesTasaPendientes.isNotEmpty) ...[
            Container(
              padding: AppSpacing.paddingSm,
              color: AppColors.pendienteLight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Bloques por Tasa (Pendientes)', 
                    style: context.textStyles.labelSmall?.semiBold),
                  const SizedBox(height: 4),
                  ...subtotalesTasaPendientes.map((st) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Tasa ${st.tasa.toStringAsFixed(2)} (${st.cantidad})', 
                          style: context.textStyles.bodySmall),
                        Text(
                          _formatMonto(st.total),
                          style: context.textStyles.bodySmall?.semiBold,
                        ),
                      ],
                    ),
                  )),
                ],
              ),
            ),
          ],
          
          // Listado de transacciones con drag & drop
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: transacciones.length,
            onReorder: (oldIndex, newIndex) => _reorderTransacciones(metodoNombre, oldIndex, newIndex),
            itemBuilder: (context, index) {
              final t = transacciones[index];
              return _buildTransaccionItem(t, key: ValueKey(t.id));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTransaccionItem(Transaccion t, {required Key key}) {
    return ListTile(
      key: key,
      title: Text(t.nombre),
      subtitle: (_sucursal!.monedaBase == MonedaBase.CUP && t.tasa != null)
          ? Text('${t.monto} × ${t.tasa} = ${t.montoConvertido.toStringAsFixed(2)}')
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: t.estado == EstadoTransaccion.PENDIENTE 
                ? AppColors.pendienteLight 
                : AppColors.fondoLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              t.estado == EstadoTransaccion.PENDIENTE ? 'PEND' : 'CONF',
              style: context.textStyles.labelSmall?.semiBold.withColor(
                t.estado == EstadoTransaccion.PENDIENTE ? AppColors.pendiente : AppColors.fondo
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            _formatMonto(t.montoConvertido),
            style: context.textStyles.bodyMedium?.semiBold,
          ),
          IconButton(
            icon: const Icon(Icons.more_vert, size: 20),
            onPressed: () => _showTransaccionOptions(t),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  Widget _buildSubtotales() {
    // Solo mostrar si hay transacciones
    if (_transaccionesDelDia.isEmpty) return const SizedBox.shrink();
    
    final confirmados = _transaccionesDelDia.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();
    final pendientes = _transaccionesDelDia.where((t) => t.estado == EstadoTransaccion.PENDIENTE).toList();
    
    // Detectar moneda base de la sucursal
    final esCUP = _sucursal!.monedaBase == MonedaBase.CUP;
    
    // Total confirmado
    final totalConfirmado = confirmados.fold<double>(0, (sum, t) => sum + t.montoConvertido);
    
    // Total confirmado en moneda ORIGINAL (para sucursales USD)
    final totalConfirmadoOriginal = confirmados.fold<double>(0, (sum, t) => sum + t.monto);

    // Agrupar por método (metodoId -> transacciones)
    final Map<String, List<Transaccion>> confirmadosPorMetodoId = {};
    final Map<String, List<Transaccion>> pendientesPorMetodoId = {};
    
    for (var t in confirmados) {
      confirmadosPorMetodoId.putIfAbsent(t.metodoId, () => []).add(t);
    }
    
    for (var t in pendientes) {
      pendientesPorMetodoId.putIfAbsent(t.metodoId, () => []).add(t);
    }
    
    // Crear mapa de metodoId -> MetodoEnvio para acceso rápido
    final Map<String, MetodoEnvio> metodosMap = {};
    for (var m in _metodosEnvio) {
      metodosMap[m.id] = m;
    }
    
    // Subtotales de confirmadas por método EN MONEDA ORIGINAL
    final confirmadosPorMetodo = <Widget>[];
    
    if (esCUP) {
      // CASO CUP: Mostrar todos los métodos con moneda original
      for (var entry in confirmadosPorMetodoId.entries) {
        final metodoId = entry.key;
        final transacciones = entry.value;
        
        // Sumar monto original (NO montoConvertido)
        final totalOriginal = transacciones.fold<double>(0, (sum, t) => sum + t.monto);
        
        // Obtener código de moneda del método
        final metodo = metodosMap[metodoId];
        final currencyCode = metodo?.currencyCode ?? 'CUP';
        final metodoNombre = transacciones.first.metodoNombre;
        
        confirmadosPorMetodo.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('$metodoNombre:', style: context.textStyles.bodyMedium?.semiBold),
                Text(
                  '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(totalOriginal)} $currencyCode',
                  style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                ),
              ],
            ),
          ),
        );
      }
    } else {
      // CASO USD: Mostrar solo ZELLE en USD
      // Buscar método ZELLE (id = 'zelle')
      final zelleTransacciones = confirmadosPorMetodoId['zelle'] ?? [];
      if (zelleTransacciones.isNotEmpty) {
        final totalOriginal = zelleTransacciones.fold<double>(0, (sum, t) => sum + t.monto);
        
        confirmadosPorMetodo.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('ZELLE:', style: context.textStyles.bodyMedium?.semiBold),
                Text(
                  '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(totalOriginal)} USD',
                  style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.fondo),
                ),
              ],
            ),
          ),
        );
      }
    }
    
    // Subtotales de pendientes por método EN MONEDA ORIGINAL (solo si existen)
    final pendientesPorMetodo = <Widget>[];
    bool hayPendientes = pendientesPorMetodoId.isNotEmpty;
    for (var entry in pendientesPorMetodoId.entries) {
      final metodoId = entry.key;
      final transacciones = entry.value;
      
      // Sumar monto original (NO montoConvertido)
      final totalOriginal = transacciones.fold<double>(0, (sum, t) => sum + t.monto);
      
      // Obtener código de moneda del método
      final metodo = metodosMap[metodoId];
      final currencyCode = metodo?.currencyCode ?? 'CUP';
      final metodoNombre = transacciones.first.metodoNombre;
      
      pendientesPorMetodo.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('$metodoNombre:', style: context.textStyles.bodyMedium?.semiBold),
              Text(
                '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(totalOriginal)} $currencyCode',
                style: context.textStyles.bodyMedium?.semiBold.withColor(AppColors.pendiente),
              ),
            ],
          ),
        ),
      );
    }

    final subtotalesContadora = CalculosHelper.calcularSubtotalesPorContadora(_transaccionesDelDia);

    return Column(
      children: [
        Card(
          color: AppColors.acumuladoLight,
          child: Padding(
            padding: AppSpacing.paddingMd,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Resumen del Día', style: context.textStyles.titleMedium?.bold),
                const SizedBox(height: AppSpacing.sm),
                
                // SUBTOTALES POR MÉTODO (CONFIRMADAS)
                if (confirmadosPorMetodo.isNotEmpty) ...[
                  Container(
                    padding: AppSpacing.paddingSm,
                    decoration: BoxDecoration(
                      color: AppColors.fondoLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.check_circle, size: 16, color: AppColors.fondo),
                            const SizedBox(width: 4),
                            Text(
                              esCUP ? 'Confirmadas por Envío' : 'Confirmadas', 
                              style: context.textStyles.labelMedium?.semiBold
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ...confirmadosPorMetodo,
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                
                // SUBTOTALES PENDIENTES (SOLO SI EXISTEN - solo para CUP)
                if (esCUP && hayPendientes) ...[
                  Container(
                    padding: AppSpacing.paddingSm,
                    decoration: BoxDecoration(
                      color: AppColors.pendienteLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.schedule, size: 16, color: AppColors.pendiente),
                            const SizedBox(width: 4),
                            Text('Pendientes por Método', style: context.textStyles.labelMedium?.semiBold),
                          ],
                        ),
                        const SizedBox(height: 4),
                        ...pendientesPorMetodo,
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
                
                const Divider(thickness: 2),
                const SizedBox(height: AppSpacing.sm),
                
                // TOTAL CONSUMIDO (en CUP para CUP, en USD para USD)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('TOTAL CONSUMIDO', style: context.textStyles.titleSmall?.semiBold),
                    Text(
                      esCUP 
                        ? '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(totalConfirmado)} CUP'
                        : '${NumberFormat.currency(symbol: '', decimalDigits: 2).format(totalConfirmadoOriginal)} USD',
                      style: context.textStyles.titleMedium?.bold.withColor(AppColors.acumulado),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (subtotalesContadora.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Card(
            child: Padding(
              padding: AppSpacing.paddingMd,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Subtotales por Contadora', style: context.textStyles.titleMedium?.bold),
                  const SizedBox(height: AppSpacing.sm),
                  ...subtotalesContadora.map((s) => _buildSubtotalRow(
                    '${s.nombre} (${s.cantidad})',
                    s.total,
                    AppColors.acumulado,
                  )),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPagosMensajeriaSection() {
    final totalPagosMensajeria = _pagosMensajeriaDelDia.fold(0.0, (sum, p) => sum + p.monto);
    final cupNumber = NumberFormat.currency(symbol: '', decimalDigits: 2);
    String formatCup(double v) => '${cupNumber.format(v)} CUP';
    
    return Card(
      elevation: 2,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.delivery_dining, color: Colors.purple, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'PAGOS DE MENSAJERÍA',
                    style: context.textStyles.titleMedium?.bold.withColor(Colors.purple),
                  ),
                ),
                Text(
                  formatCup(totalPagosMensajeria),
                  style: context.textStyles.titleMedium?.bold.withColor(Colors.purple),
                ),
              ],
            ),
            const Divider(),
            const SizedBox(height: 8),
            ..._pagosMensajeriaDelDia.map((pago) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      pago.nombreCliente ?? 'Cliente',
                      style: context.textStyles.bodyMedium,
                    ),
                  ),
                  Expanded(
                    flex: 1,
                    child: Text(
                      DateFormat('HH:mm').format(pago.fecha),
                      style: context.textStyles.bodySmall?.withColor(Colors.grey),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  SizedBox(
                    width: 80,
                    child: Text(
                      formatCup(pago.monto),
                      style: context.textStyles.bodyMedium?.semiBold,
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            )),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TOTAL MENSAJERÍA',
                  style: context.textStyles.titleSmall?.bold.withColor(Colors.purple),
                ),
                Text(
                  formatCup(totalPagosMensajeria),
                  style: context.textStyles.titleMedium?.bold.withColor(Colors.purple),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagosDirectosSection() {
    final totalPagos = _pagosDelDia.fold<double>(0.0, (sum, p) => sum + p.monto);
    final pagosOrdenados = _pagosDelDia.toList()..sort((a, b) => b.fecha.compareTo(a.fecha));

    return Card(
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.payments_outlined, color: AppColors.fondo, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('PAGOS DIRECTOS', style: context.textStyles.titleMedium?.bold.withColor(AppColors.fondo))),
                Text(_formatMonto(totalPagos), style: context.textStyles.titleMedium?.bold.withColor(AppColors.fondo)),
              ],
            ),
            const Divider(),
            ...pagosOrdenados.map((pago) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(flex: 2, child: Text(pago.origenString, style: context.textStyles.bodyMedium)),
                      Expanded(
                        flex: 1,
                        child: Text(
                          DateFormat('HH:mm').format(pago.fecha),
                          style: context.textStyles.bodySmall?.withColor(Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      SizedBox(
                        width: 100,
                        child: Text(
                          _formatMonto(pago.monto),
                          style: context.textStyles.bodyMedium?.semiBold,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
                )),
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('TOTAL PAGOS', style: context.textStyles.titleSmall?.bold.withColor(AppColors.fondo)),
                Text(_formatMonto(totalPagos), style: context.textStyles.titleMedium?.bold.withColor(AppColors.fondo)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubtotalRow(String label, double monto, Color color) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: context.textStyles.titleSmall?.semiBold),
        Text(
          _formatMonto(monto),
          style: context.textStyles.titleMedium?.bold.withColor(color),
        ),
      ],
    );
  }

  void _showAddTransaccionDialog() {
    // Solo para sucursales MN/CUP: validar métodos y tasas
    if (_sucursal!.monedaBase == MonedaBase.CUP) {
      if (_metodosEnvio.isEmpty) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Sin métodos de envío'),
            content: const Text('Esta sucursal no tiene métodos de envío configurados.\n\n¿Deseas crear métodos ahora?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  context.push(AppRoutes.metodosEnvio);
                },
                child: const Text('Ir a Métodos'),
              ),
            ],
          ),
        );
        return;
      }
      
      if (_tasasSucursal.isEmpty) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Sin tasas configuradas'),
            content: const Text('Esta sucursal MN/CUP debe tener tasas configuradas antes de registrar transacciones.\n\n¿Deseas configurar las tasas ahora?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  _showGestionarMetodosDialog();
                },
                child: const Text('Configurar Tasas'),
              ),
            ],
          ),
        );
        return;
      }
    }

    final nombreController = TextEditingController();
    final montoController = TextEditingController();
    
    // Solo para CUP: usar métodos reales con tasa configurada
    MetodoEnvio? selectedMetodo;
    if (_sucursal!.monedaBase == MonedaBase.CUP) {
      final metodosConTasa = _metodosEnvio.where((m) => _tasasSucursal.containsKey(m.id)).toList();
      selectedMetodo = metodosConTasa.isNotEmpty ? metodosConTasa.first : null;
    }
    
    EstadoTransaccion selectedEstado = EstadoTransaccion.CONFIRMADO;
    bool esAcumulado = false;
    String contadoraSeleccionada = _contadoraActual;

    final contadoras = ['Ana', 'Maria', 'Laura', 'Juana', 'Rosa'];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Nueva Transacción'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) Container(
                    padding: AppSpacing.paddingSm,
                    decoration: BoxDecoration(
                      color: AppColors.acumuladoLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: AppColors.acumulado),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tasa ${selectedMetodo!.nombre}: ${_tasasSucursal[selectedMetodo!.id]?.toStringAsFixed(2) ?? 'No definida'}', 
                            style: context.textStyles.bodySmall?.semiBold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: nombreController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: montoController,
                  decoration: const InputDecoration(
                    labelText: 'Monto',
                    border: OutlineInputBorder(),
                    prefixText: '\$',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.md),
                if (_sucursal!.monedaBase == MonedaBase.CUP) DropdownButtonFormField<MetodoEnvio>(
                  value: selectedMetodo,
                  decoration: const InputDecoration(
                    labelText: 'Método de Envío',
                    border: OutlineInputBorder(),
                  ),
                  items: _metodosEnvio
                    .where((m) => _tasasSucursal.containsKey(m.id))
                    .map((m) => DropdownMenuItem(
                      value: m,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(m.nombre),
                          Text(
                            '(${_tasasSucursal[m.id]?.toStringAsFixed(2) ?? 'No definida'})',
                            style: context.textStyles.bodySmall?.withColor(AppColors.acumulado),
                          ),
                        ],
                      ),
                    )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedMetodo = value);
                    }
                  },
                ),
                if (_sucursal!.monedaBase == MonedaBase.CUP) const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<EstadoTransaccion>(
                  value: selectedEstado,
                  decoration: const InputDecoration(
                    labelText: 'Estado',
                    border: OutlineInputBorder(),
                  ),
                  items: EstadoTransaccion.values.map((e) => DropdownMenuItem(
                    value: e,
                    child: Text(e == EstadoTransaccion.CONFIRMADO ? 'Confirmado' : 'Pendiente'),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedEstado = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  value: contadoraSeleccionada,
                  decoration: const InputDecoration(
                    labelText: 'Contadora',
                    border: OutlineInputBorder(),
                  ),
                  items: contadoras.map((c) => DropdownMenuItem(
                    value: c,
                    child: Text(c),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => contadoraSeleccionada = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                CheckboxListTile(
                  title: const Text('Es acumulado externo'),
                  subtitle: const Text('Mexico, Canada, IBAN'),
                  value: esAcumulado,
                  onChanged: (value) {
                    setDialogState(() => esAcumulado = value ?? false);
                  },
                  dense: true,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (nombreController.text.isEmpty || montoController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ Completa todos los campos')),
                    );
                    return;
                  }
                  
                  final monto = double.tryParse(montoController.text);
                  if (monto == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ Monto inválido')),
                    );
                    return;
                  }

                  // Determinar método y tasa según tipo de sucursal
                  final String metodoId;
                  final String metodoNombre;
                  final double? tasa;
                  final bool requiereConciliacion;
                  
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) {
                    // CUP: usar método real con tasa
                    metodoId = selectedMetodo!.id;
                    metodoNombre = selectedMetodo!.nombre;
                    tasa = _tasasSucursal[selectedMetodo!.id];
                    if (tasa == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('❌ Error: Tasa no configurada para este método')),
                      );
                      return;
                    }
                    requiereConciliacion = selectedMetodo!.requiereConciliacionExterna;
                  } else {
                    // USD: usar valores neutrales sin método real
                    metodoId = METODO_USD_DIRECTO_ID;
                    metodoNombre = METODO_USD_DIRECTO_NOMBRE;
                    tasa = null;
                    requiereConciliacion = false;
                  }
                  
                  final transaccion = Transaccion(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    sucursalId: widget.sucursalId,
                    nombre: nombreController.text,
                    monto: monto,
                    metodoId: metodoId,
                    metodoNombre: metodoNombre,
                    estado: selectedEstado,
                    tasa: tasa,
                    contadora: contadoraSeleccionada,
                    createdBy: contadoraSeleccionada,
                    fecha: _selectedDate,
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                    esAcumulado: esAcumulado,
                    requiereConciliacionExterna: requiereConciliacion,
                  );
                  
                  await _transaccionService.save(transaccion);
                  
                  // Recalcular estado de sucursal
                  await _sucursalService.recalcularEstadoSucursal(widget.sucursalId);
                  
                  setState(() => _contadoraActual = contadoraSeleccionada);
                  
                  if (context.mounted) {
                    Navigator.pop(context);
                    await _loadData();
                    
                    // ✅ Scroll automático al final después de agregar transacción
                    Future.delayed(const Duration(milliseconds: 300), () {
                      if (_scrollController.hasClients) {
                        _scrollController.animateTo(
                          _scrollController.position.maxScrollExtent,
                          duration: const Duration(milliseconds: 500),
                          curve: Curves.easeOut,
                        );
                      }
                    });
                    
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('✅ Transacción creada')),
                    );
                  }
                } catch (e) {
                  debugPrint('❌ Error creando transacción: $e');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('❌ Error: $e')),
                    );
                    }
                  }
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showGestionarMetodosDialog() async {
    // Cargar todos los métodos globales
    final todosMetodos = await _metodoEnvioService.getAll(soloActivos: false);
    
    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final controllers = <String, TextEditingController>{};
          for (final metodo in todosMetodos) {
            final tasaActual = _tasasSucursal[metodo.id];
            controllers[metodo.id] = TextEditingController(
              text: tasaActual?.toStringAsFixed(2) ?? '',
            );
          }

          return AlertDialog(
            title: Text('Configurar Tasas - ${_sucursal!.nombre}'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: AppSpacing.paddingSm,
                    decoration: BoxDecoration(
                      color: AppColors.acumuladoLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: AppColors.acumulado),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Configura la tasa de cada método global para esta sucursal',
                            style: context.textStyles.bodySmall?.semiBold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        children: todosMetodos.map((metodo) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.md),
                            child: TextField(
                              controller: controllers[metodo.id],
                              decoration: InputDecoration(
                                labelText: metodo.nombre,
                                border: const OutlineInputBorder(),
                                prefixIcon: const Icon(Icons.attach_money, size: 20),
                                hintText: 'Ej: 507.00',
                              ),
                              keyboardType: TextInputType.number,
                              enabled: metodo.activo,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    // Actualizar tasas de todos los métodos
                    for (final metodo in todosMetodos) {
                      if (!metodo.activo) continue;
                      
                      final textoTasa = controllers[metodo.id]?.text.trim() ?? '';
                      if (textoTasa.isEmpty) continue;
                      
                      final tasa = double.tryParse(textoTasa);
                      if (tasa == null || tasa <= 0) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('❌ Tasa inválida para ${metodo.nombre}')),
                          );
                        }
                        return;
                      }

                      await _tasaSucursalService.saveTasa(
                        sucursalId: widget.sucursalId,
                        metodoId: metodo.id,
                        tasa: tasa,
                      );
                    }

                    if (context.mounted) {
                      Navigator.pop(context);
                      _loadData();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('✅ Tasas actualizadas')),
                      );
                    }
                  } catch (e) {
                    debugPrint('❌ Error actualizando métodos: $e');
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('❌ Error: $e')),
                      );
                    }
                  }
                },
                child: const Text('Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showTransaccionOptions(Transaccion t) {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit, color: Colors.blue),
              title: const Text('Editar'),
              onTap: () {
                Navigator.pop(context);
                _showEditTransaccionDialog(t);
              },
            ),
            if (t.estado == EstadoTransaccion.PENDIENTE)
              ListTile(
                leading: const Icon(Icons.check_circle, color: Colors.green),
                title: const Text('Confirmar'),
                onTap: () async {
                  try {
                    await _transaccionService.confirmarPendiente(t.id);
                    // Recalcular estado de sucursal
                    await _sucursalService.recalcularEstadoSucursal(widget.sucursalId);
                    if (context.mounted) {
                      Navigator.pop(context);
                      _loadData();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('✅ Transacción confirmada')),
                      );
                    }
                  } catch (e) {
                    debugPrint('❌ Error confirmando transacción: $e');
                    if (context.mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('❌ Error: $e')),
                      );
                    }
                  }
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('Eliminar'),
              onTap: () {
                Navigator.pop(context);
                _showDeleteConfirmDialog(t);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showDeleteConfirmDialog(Transaccion t) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar transacción'),
        content: Text('¿Seguro que deseas eliminar esta transacción?\n\n${t.nombre}\n\$${t.montoConvertido.toStringAsFixed(2)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await _transaccionService.delete(t.id);
                
                // Recalcular estado de sucursal
                await _sucursalService.recalcularEstadoSucursal(widget.sucursalId);
                
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('✅ Transacción eliminada')),
                  );
                }
              } catch (e) {
                debugPrint('❌ Error eliminando transacción: $e');
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('❌ Error: $e')),
                  );
                }
              }
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  void _showEditTransaccionDialog(Transaccion transaccion) {
    final nombreController = TextEditingController(text: transaccion.nombre);
    final montoController = TextEditingController(text: transaccion.monto.toString());
    
    // Solo para CUP: encontrar el método correspondiente con tasa configurada
    MetodoEnvio? selectedMetodo;
    if (_sucursal!.monedaBase == MonedaBase.CUP) {
      final metodosConTasa = _metodosEnvio.where((m) => _tasasSucursal.containsKey(m.id)).toList();
      if (metodosConTasa.isNotEmpty) {
        selectedMetodo = metodosConTasa.firstWhere(
          (m) => m.id == transaccion.metodoId,
          orElse: () => metodosConTasa.first,
        );
      }
    }
    
    EstadoTransaccion selectedEstado = transaccion.estado;
    bool esAcumulado = transaccion.esAcumulado;
    String contadoraSeleccionada = transaccion.contadora ?? _contadoraActual;

    final contadoras = ['Ana', 'Maria', 'Laura', 'Juana', 'Rosa'];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('Editar Transacción'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) Container(
                    padding: AppSpacing.paddingSm,
                    decoration: BoxDecoration(
                      color: AppColors.acumuladoLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, size: 16, color: AppColors.acumulado),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tasa ${selectedMetodo!.nombre}: ${_tasasSucursal[selectedMetodo!.id]?.toStringAsFixed(2) ?? 'No definida'}', 
                            style: context.textStyles.bodySmall?.semiBold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: nombreController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    border: OutlineInputBorder(),
                  ),
                  autofocus: true,
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: montoController,
                  decoration: const InputDecoration(
                    labelText: 'Monto',
                    border: OutlineInputBorder(),
                    prefixText: '\$',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: AppSpacing.md),
                if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) DropdownButtonFormField<MetodoEnvio>(
                  value: selectedMetodo,
                  decoration: const InputDecoration(
                    labelText: 'Método de Envío',
                    border: OutlineInputBorder(),
                  ),
                  items: _metodosEnvio
                    .where((m) => _tasasSucursal.containsKey(m.id))
                    .map((m) => DropdownMenuItem(
                      value: m,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(m.nombre),
                          Text(
                            '(${_tasasSucursal[m.id]?.toStringAsFixed(2) ?? 'No definida'})',
                            style: context.textStyles.bodySmall?.withColor(AppColors.acumulado),
                          ),
                        ],
                      ),
                    )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedMetodo = value);
                    }
                  },
                ),
                if (_sucursal!.monedaBase == MonedaBase.CUP) const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<EstadoTransaccion>(
                  value: selectedEstado,
                  decoration: const InputDecoration(
                    labelText: 'Estado',
                    border: OutlineInputBorder(),
                  ),
                  items: EstadoTransaccion.values.map((e) => DropdownMenuItem(
                    value: e,
                    child: Text(e == EstadoTransaccion.CONFIRMADO ? 'Confirmado' : 'Pendiente'),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedEstado = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  value: contadoraSeleccionada,
                  decoration: const InputDecoration(
                    labelText: 'Contadora',
                    border: OutlineInputBorder(),
                  ),
                  items: contadoras.map((c) => DropdownMenuItem(
                    value: c,
                    child: Text(c),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => contadoraSeleccionada = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                CheckboxListTile(
                  title: const Text('Es acumulado externo'),
                  subtitle: const Text('Mexico, Canada, IBAN'),
                  value: esAcumulado,
                  onChanged: (value) {
                    setDialogState(() => esAcumulado = value ?? false);
                  },
                  dense: true,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (nombreController.text.isEmpty || montoController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ Completa todos los campos')),
                    );
                    return;
                  }
                  
                  final nuevoMonto = double.tryParse(montoController.text);
                  if (nuevoMonto == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('❌ Monto inválido')),
                    );
                    return;
                  }

                  // Determinar método y tasa según tipo de sucursal
                  final String metodoId;
                  final String metodoNombre;
                  final double? tasa;
                  final bool requiereConciliacion;
                  
                  if (_sucursal!.monedaBase == MonedaBase.CUP && selectedMetodo != null) {
                    // CUP: usar método real con tasa
                    metodoId = selectedMetodo!.id;
                    metodoNombre = selectedMetodo!.nombre;
                    tasa = _tasasSucursal[selectedMetodo!.id];
                    if (tasa == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('❌ Error: Tasa no configurada para este método')),
                      );
                      return;
                    }
                    requiereConciliacion = selectedMetodo!.requiereConciliacionExterna;
                  } else {
                    // USD: usar valores neutrales sin método real
                    metodoId = METODO_USD_DIRECTO_ID;
                    metodoNombre = METODO_USD_DIRECTO_NOMBRE;
                    tasa = null;
                    requiereConciliacion = false;
                  }
                  
                  final transaccionActualizada = transaccion.copyWith(
                    nombre: nombreController.text,
                    monto: nuevoMonto,
                    metodoId: metodoId,
                    metodoNombre: metodoNombre,
                    estado: selectedEstado,
                    tasa: tasa,
                    contadora: contadoraSeleccionada,
                    esAcumulado: esAcumulado,
                    requiereConciliacionExterna: requiereConciliacion,
                    updatedAt: DateTime.now(),
                  );
                  
                  await _transaccionService.save(transaccionActualizada);
                  
                  // Recalcular estado de sucursal
                  await _sucursalService.recalcularEstadoSucursal(widget.sucursalId);
                  
                  setState(() => _contadoraActual = contadoraSeleccionada);
                  
                  if (context.mounted) {
                    Navigator.pop(context);
                    _loadData();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('✅ Transacción actualizada')),
                    );
                  }
                } catch (e) {
                  debugPrint('❌ Error actualizando transacción: $e');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('❌ Error: $e')),
                    );
                  }
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        );
      },
      ),
    );
  }
}
