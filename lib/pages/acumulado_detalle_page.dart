import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/services/acumulado_externo_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/export_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class AcumuladoDetallePage extends StatefulWidget {
  final String acumuladoId;
  
  const AcumuladoDetallePage({
    super.key,
    required this.acumuladoId,
  });

  @override
  State<AcumuladoDetallePage> createState() => _AcumuladoDetallePageState();
}

class _AcumuladoDetallePageState extends State<AcumuladoDetallePage> {
  final _serviceAcumulado = AcumuladoExternoService();
  final _serviceTransaccion = TransaccionService();
  final _serviceSucursal = SucursalService();
  final _serviceMetodoEnvio = MetodoEnvioService();
  
  AcumuladoExterno? _acumulado;
  List<MovimientoAcumulado> _movimientos = [];
  double _totalManual = 0;
  double _totalSistema = 0;
  double _balanceApertura = 0;
  double _acumuladoCierre = 0;
  List<Transaccion> _transaccionesDelDia = [];
  List<Transaccion> _pendientesDelDia = [];
  List<Sucursal> _sucursales = [];
  List<MetodoEnvio> _metodosEnvio = [];
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();

  String get _currencyCodeForAcumulado {
    final id = _acumulado?.metodoEnvioId;
    if (id == null) return 'N/A';
    try {
      final metodo = _metodosEnvio.firstWhere((m) => m.id == id);
      final code = metodo.currencyCode.trim();
      return code.isEmpty ? 'N/A' : code.toUpperCase();
    } catch (_) {
      return 'N/A';
    }
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final acumulado = await _serviceAcumulado.getById(widget.acumuladoId);
      if (acumulado == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Acumulado no encontrado'),
              backgroundColor: Colors.red,
            ),
          );
          context.pop();
        }
        return;
      }
      
      final movimientos = await _serviceAcumulado.getMovimientosByAcumuladoFecha(
        widget.acumuladoId,
        _selectedDate,
      );
      
      final totalManual = await _serviceAcumulado.calcularTotalManual(widget.acumuladoId, _selectedDate);

      // Balance Apertura = fondoInicial + suma de TODOS los movimientos anteriores a inicioDia(fechaSeleccionada)
      // (estrictamente fecha < inicioDia)
      final totalManualAnterior = await _serviceAcumulado.calcularTotalManualAnterior(
        widget.acumuladoId,
        _selectedDate,
      );
      final balanceApertura = acumulado.fondoInicial + totalManualAnterior;
      final acumuladoCierre = balanceApertura + totalManual;

      // =============================================================
      // Fuente de verdad para Total Sistema: Cuadre General
      // - NO queries nuevas a Transaccion por fecha
      // - Misma fecha seleccionada
      // - Mismo inicioDia/finDia
      // - Mismas fuentes/servicios
      // - Misma combinación: transaccionesDelDia = [..._transaccionesDelDia, ..._pendientesDelDia]
      // - Misma estructura: resultado['metodos']
      // =============================================================
      final sucursales = await _serviceSucursal.getAll();
      final metodosEnvio = await _serviceMetodoEnvio.getAll();

      final inicioDia = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      final finDia = inicioDia.add(const Duration(days: 1));

      debugPrint('🔄 [AcumuladoDetalle] Cargando TODAS las transacciones para filtrar en memoria...');
      final todasTransacciones = await _serviceTransaccion.getAll();
      final transaccionesDia = todasTransacciones.where((t) => !t.fecha.isBefore(inicioDia) && t.fecha.isBefore(finDia)).toList();
      final pendientesDia = transaccionesDia.where((t) => t.estado == EstadoTransaccion.PENDIENTE).toList();
      final confirmadasDia = transaccionesDia.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();

      final metodosMap = <String, MetodoEnvio>{};
      for (final m in metodosEnvio) {
        metodosMap[m.id] = m;
      }

      final resultado = CalculosHelper.calcularRecogidoEnElDia(
        transaccionesDelDia: [...confirmadasDia, ...pendientesDia],
        sucursales: sucursales,
        metodosMap: metodosMap,
      );

      final metodosTotalesMap = (resultado['metodos'] as Map<String, Map<String, double>>);

      double totalSistema = 0;
      if (acumulado.metodoEnvioId != null) {
        final metodo = metodosMap[acumulado.metodoEnvioId];
        if (metodo != null) {
          final subtotalesPorMoneda = metodosTotalesMap[metodo.nombre];
          if (subtotalesPorMoneda != null) {
            // Normalmente habrá una sola moneda por método, pero sumamos por seguridad.
            totalSistema = subtotalesPorMoneda.values.fold(0.0, (sum, v) => sum + v);
          }
        }
      }
      
      setState(() {
        _acumulado = acumulado;
        _movimientos = movimientos;
        _totalManual = totalManual;
        _totalSistema = totalSistema;
        _balanceApertura = balanceApertura;
        _acumuladoCierre = acumuladoCierre;
        _sucursales = sucursales;
        _metodosEnvio = metodosEnvio;
        _transaccionesDelDia = confirmadasDia;
        _pendientesDelDia = pendientesDia;
      });
    } catch (e) {
      debugPrint('Error loading acumulado detalle: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _acumulado?.nombre ?? 'Cargando...',
          style: context.textStyles.titleLarge?.bold,
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
          IconButton(
            tooltip: 'Preview PDF (Estado de cuenta)',
            icon: const Icon(Icons.picture_as_pdf),
            onPressed: _acumulado == null
                ? null
                : () async {
                    await ExportService.showEstadoCuentaAcumuladoExternoPdfPreview(
                      context,
                      acumuladoNombre: _acumulado!.nombre,
                      fecha: _selectedDate,
                      currencyCode: _currencyCodeForAcumulado,
                      movimientos: _movimientos,
                      apertura: _balanceApertura,
                      subtotal: _totalManual,
                      cierre: _acumuladoCierre,
                    );
                  },
          ),
          IconButton(
            tooltip: 'Preview Imagen (Estado de cuenta)',
            icon: const Icon(Icons.image),
            onPressed: _acumulado == null
                ? null
                : () async {
                    await ExportService.showEstadoCuentaAcumuladoExternoImagePreview(
                      context,
                      acumuladoNombre: _acumulado!.nombre,
                      fecha: _selectedDate,
                      currencyCode: _currencyCodeForAcumulado,
                      movimientos: _movimientos,
                      apertura: _balanceApertura,
                      subtotal: _totalManual,
                      cierre: _acumuladoCierre,
                    );
                  },
          ),
        ],
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : Column(
            children: [
              _buildDateSelector(),
              _buildResumen(),
              const Divider(height: 1),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _loadData,
                  child: _movimientos.isEmpty
                    ? _buildEmptyState()
                    : _buildMovimientosList(),
                ),
              ),
            ],
          ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _agregarMovimiento,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Movimiento'),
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

  Widget _buildResumen() {
    final diferencia = _totalManual - _totalSistema;
    final cuadra = diferencia.abs() < 0.01;
    
    return Card(
      margin: AppSpacing.paddingMd,
      color: cuadra ? Colors.green.withValues(alpha: 0.1) : AppColors.alertaLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          children: [
            Row(
              children: [
                Icon(
                  cuadra ? Icons.check_circle : Icons.warning,
                  color: cuadra ? Colors.green.shade700 : AppColors.alerta,
                ),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  cuadra ? 'Cuadra correctamente' : 'No cuadra',
                  style: context.textStyles.titleSmall?.semiBold.withColor(
                    cuadra ? Colors.green.shade700 : AppColors.alerta,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            _buildMontoRow('Acumulado Apertura', _balanceApertura, AppColors.fondo),
            _buildMontoRow('Acumulado Cierre', _acumuladoCierre, AppColors.fondo),
            const Divider(height: AppSpacing.md),
            _buildMontoRow('Total Manual', _totalManual, AppColors.acumulado),
            if (_acumulado?.metodoEnvioId != null) ...[
              _buildMontoRow('Total Sistema', _totalSistema, AppColors.fondo),
              const Divider(height: AppSpacing.sm),
              _buildMontoRow(
                'Diferencia',
                diferencia,
                diferencia.abs() < 0.01 ? Colors.green.shade700 : AppColors.alerta,
              ),
            ] else
              Text(
                'Sin vínculo con método de envío',
                style: context.textStyles.bodySmall?.withColor(Colors.grey),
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
            CalculosHelper.formatAmountWithCurrency(monto, _currencyCodeForAcumulado),
            style: context.textStyles.bodyMedium?.semiBold.withColor(color),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      padding: AppSpacing.paddingLg,
      children: [
        const SizedBox(height: 60),
        Icon(Icons.receipt_long, size: 80, color: Colors.grey.withValues(alpha: 0.3)),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Sin movimientos para este día',
          textAlign: TextAlign.center,
          style: context.textStyles.titleMedium?.withColor(Colors.grey),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Toca el botón "+" para agregar un movimiento',
          textAlign: TextAlign.center,
          style: context.textStyles.bodySmall?.withColor(Colors.grey),
        ),
      ],
    );
  }

  Widget _buildMovimientosList() {
    return ListView.builder(
      padding: AppSpacing.paddingMd,
      itemCount: _movimientos.length,
      itemBuilder: (context, index) {
        final mov = _movimientos[index];
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: AppColors.acumulado,
              child: Icon(Icons.attach_money, color: Colors.white),
            ),
            title: Text(mov.descripcion, style: context.textStyles.bodyMedium?.semiBold),
            subtitle: mov.observacion != null && mov.observacion!.isNotEmpty
              ? Text(mov.observacion!, style: context.textStyles.bodySmall)
              : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      CalculosHelper.formatAmountWithCurrency(mov.monto, _currencyCodeForAcumulado),
                      style: context.textStyles.bodyLarge?.semiBold.withColor(AppColors.acumulado),
                    ),
                    Text(
                      DateFormat('HH:mm').format(mov.fecha),
                      style: context.textStyles.bodySmall?.withColor(Colors.grey),
                    ),
                  ],
                ),
                PopupMenuButton<String>(
                  tooltip: 'Opciones',
                  onSelected: (value) {
                    switch (value) {
                      case 'editar':
                        _editarMovimiento(mov);
                        break;
                      case 'eliminar':
                        _eliminarMovimiento(mov);
                        break;
                    }
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'editar', child: Text('✏️ Editar')),
                    PopupMenuItem(value: 'eliminar', child: Text('🗑️ Eliminar')),
                  ],
                ),
              ],
            ),
            onTap: () => _editarMovimiento(mov),
            onLongPress: () => _eliminarMovimiento(mov),
          ),
        );
      },
    );
  }

  Future<void> _agregarMovimiento() async {
    final result = await showDialog<MovimientoAcumulado>(
      context: context,
      builder: (context) => _MovimientoDialog(
        acumuladoId: widget.acumuladoId,
        fecha: _selectedDate,
        currencyCode: _currencyCodeForAcumulado,
      ),
    );
    
    if (result != null) {
      try {
        await _serviceAcumulado.createMovimiento(result);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Movimiento agregado exitosamente'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al agregar: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _editarMovimiento(MovimientoAcumulado movimiento) async {
    final result = await showDialog<MovimientoAcumulado>(
      context: context,
      builder: (context) => _MovimientoDialog(
        acumuladoId: widget.acumuladoId,
        fecha: _selectedDate,
        movimiento: movimiento,
        currencyCode: _currencyCodeForAcumulado,
      ),
    );
    
    if (result != null) {
      try {
        await _serviceAcumulado.updateMovimiento(result);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Movimiento actualizado exitosamente'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al actualizar: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _eliminarMovimiento(MovimientoAcumulado movimiento) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text('¿Eliminar movimiento "${movimiento.descripcion}"?'),
        actions: [
          TextButton(
            onPressed: () => context.pop(false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => context.pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    
    if (confirmar == true) {
      try {
        await _serviceAcumulado.deleteMovimiento(movimiento.id);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Movimiento eliminado'),
              backgroundColor: Colors.orange,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al eliminar: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }
}

class _MovimientoDialog extends StatefulWidget {
  final String acumuladoId;
  final DateTime fecha;
  final MovimientoAcumulado? movimiento;
  final String currencyCode;
  
  const _MovimientoDialog({
    required this.acumuladoId,
    required this.fecha,
    this.movimiento,
    required this.currencyCode,
  });

  @override
  State<_MovimientoDialog> createState() => _MovimientoDialogState();
}

class _MovimientoDialogState extends State<_MovimientoDialog> {
  final _descripcionController = TextEditingController();
  final _montoController = TextEditingController();
  final _observacionController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    if (widget.movimiento != null) {
      _descripcionController.text = widget.movimiento!.descripcion;
      _montoController.text = widget.movimiento!.monto.toString();
      _observacionController.text = widget.movimiento!.observacion ?? '';
    }
  }

  @override
  void dispose() {
    _descripcionController.dispose();
    _montoController.dispose();
    _observacionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.movimiento == null ? 'Nuevo Movimiento' : 'Editar Movimiento'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _descripcionController,
                decoration: const InputDecoration(
                  labelText: 'Descripción/Referencia *',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'La descripción es requerida';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _montoController,
                decoration: InputDecoration(
                  labelText: 'Monto (${widget.currencyCode.toUpperCase()}) *',
                  border: const OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                ],
                validator: (value) {
                  if (value == null || value.isEmpty) return 'Requerido';
                  final monto = double.tryParse(value);
                  if (monto == null || monto <= 0) return 'Debe ser mayor a 0';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _observacionController,
                decoration: const InputDecoration(
                  labelText: 'Observación (opcional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => context.pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardar,
          child: Text(widget.movimiento == null ? 'Agregar' : 'Guardar'),
        ),
      ],
    );
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;
    
    final movimiento = MovimientoAcumulado(
      id: widget.movimiento?.id ?? '',
      acumuladoId: widget.acumuladoId,
      fecha: widget.fecha,
      descripcion: _descripcionController.text.trim(),
      monto: double.parse(_montoController.text),
      observacion: _observacionController.text.trim().isEmpty 
        ? null 
        : _observacionController.text.trim(),
      createdAt: widget.movimiento?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
    
    context.pop(movimiento);
  }
}
