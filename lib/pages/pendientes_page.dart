import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/services/tasa_sucursal_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class PendientesPage extends StatefulWidget {
  const PendientesPage({super.key});

  @override
  State<PendientesPage> createState() => _PendientesPageState();
}

class _PendientesPageState extends State<PendientesPage> {
  final _transaccionService = TransaccionService();
  final _sucursalService = SucursalService();
  final _metodoEnvioService = MetodoEnvioService();
  final _tasaSucursalService = TasaSucursalService();
  
  List<Transaccion> _pendientes = [];
  Map<String, Sucursal> _sucursalesMap = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final pendientes = await _transaccionService.getPendientes();
      final sucursales = await _sucursalService.getAll();
      
      final sucursalesMap = <String, Sucursal>{};
      for (var s in sucursales) {
        sucursalesMap[s.id] = s;
      }
      
      setState(() {
        _pendientes = pendientes;
        _sucursalesMap = sucursalesMap;
      });
    } catch (e) {
      debugPrint('Error loading pendientes: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Pendientes', style: context.textStyles.titleLarge?.bold),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _pendientes.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: AppSpacing.paddingMd,
                children: [
                  _buildResumen(),
                  const SizedBox(height: AppSpacing.md),
                  ..._buildPendientesPorSucursal(),
                ],
              ),
            ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.check_circle_outline, size: 64, color: Colors.grey[400]),
          const SizedBox(height: AppSpacing.md),
          Text('No hay pendientes', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
          const SizedBox(height: AppSpacing.sm),
          Text('Todas las transacciones están confirmadas', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildResumen() {
    final total = _pendientes.fold<double>(0, (s, t) => s + t.montoConvertido);
    
    return Card(
      color: AppColors.pendienteLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.pending_actions, color: AppColors.pendiente),
                const SizedBox(width: AppSpacing.sm),
                Text('Total Pendientes', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(total),
              style: context.textStyles.displaySmall?.bold.withColor(AppColors.pendiente),
            ),
            Text(
              '${_pendientes.length} transacciones',
              style: context.textStyles.bodyMedium?.withColor(Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPendientesPorSucursal() {
    final porSucursal = <String, List<Transaccion>>{};
    
    for (var p in _pendientes) {
      porSucursal.putIfAbsent(p.sucursalId, () => []).add(p);
    }

    final widgets = <Widget>[];
    
    for (var entry in porSucursal.entries) {
      final sucursal = _sucursalesMap[entry.key];
      if (sucursal != null) {
        widgets.add(_buildSucursalSection(sucursal, entry.value));
        widgets.add(const SizedBox(height: AppSpacing.md));
      }
    }

    return widgets;
  }

  Widget _buildSucursalSection(Sucursal sucursal, List<Transaccion> transacciones) {
    final total = transacciones.fold<double>(0, (s, t) => s + t.montoConvertido);
    
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: AppSpacing.paddingMd,
            decoration: BoxDecoration(
              color: AppColors.pendienteLight,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppRadius.md),
                topRight: Radius.circular(AppRadius.md),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sucursal.nombre, style: context.textStyles.titleSmall?.semiBold),
                    Text(
                      '${transacciones.length} pendientes',
                      style: context.textStyles.bodySmall?.withColor(Colors.grey),
                    ),
                  ],
                ),
                Text(
                  NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(total),
                  style: context.textStyles.titleMedium?.bold.withColor(AppColors.pendiente),
                ),
              ],
            ),
          ),
          ...transacciones.map((t) => _buildTransaccionItem(t, sucursal)),
        ],
      ),
    );
  }

  Widget _buildTransaccionItem(Transaccion t, Sucursal sucursal) {
    final diasPendiente = DateTime.now().difference(t.fecha).inDays;
    final esViejo = diasPendiente > 3;

    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: esViejo ? AppColors.alertaLight : AppColors.pendienteLight,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          Icons.pending,
          color: esViejo ? AppColors.alerta : AppColors.pendiente,
          size: 20,
        ),
      ),
      title: Text(t.nombre),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.metodoNombre),
          if (esViejo)
            Text(
              '$diasPendiente días pendiente',
              style: context.textStyles.labelSmall?.withColor(AppColors.alerta),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(t.montoConvertido),
                style: context.textStyles.bodyMedium?.semiBold,
              ),
              Text(
                DateFormat('dd/MM/yy').format(t.fecha),
                style: context.textStyles.bodySmall?.withColor(Colors.grey),
              ),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            onSelected: (value) {
              if (value == 'confirm') {
                _showConfirmDialog(t, sucursal);
              } else if (value == 'edit') {
                _showEditDialog(t, sucursal);
              } else if (value == 'delete') {
                _deleteTransaccion(t, sucursal);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'confirm', child: Row(children: [Icon(Icons.check_circle, color: Colors.green), SizedBox(width: 8), Text('Confirmar')])),
              const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit), SizedBox(width: 8), Text('Editar')])),
              const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text('Eliminar', style: TextStyle(color: Colors.red))])),
            ],
          ),
        ],
      ),
    );
  }

  void _showConfirmDialog(Transaccion t, Sucursal sucursal) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Pendiente'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿Confirmar esta transacción?', style: context.textStyles.bodyLarge),
            const SizedBox(height: AppSpacing.md),
            Text('Sucursal: ${sucursal.nombre}', style: context.textStyles.bodyMedium),
            Text('Cliente: ${t.nombre}', style: context.textStyles.bodyMedium),
            Text('Monto: ${NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(t.montoConvertido)}', 
              style: context.textStyles.bodyMedium?.semiBold),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: AppSpacing.paddingSm,
              decoration: BoxDecoration(
                color: AppColors.alertaLight,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Esto descontará del fondo de la sucursal',
                style: context.textStyles.bodySmall?.withColor(AppColors.alerta),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () async {
              await _transaccionService.confirmarPendiente(t.id);
              await _sucursalService.recalcularEstadoSucursal(t.sucursalId);
              
              if (context.mounted) {
                Navigator.pop(context);
                _loadData();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Transacción confirmada')),
                );
              }
            },
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(Transaccion transaccion, Sucursal sucursal) async {
    final nombreController = TextEditingController(text: transaccion.nombre);
    final montoController = TextEditingController(text: transaccion.monto.toString());
    
    // Cargar métodos globales y tasas de la sucursal
    final metodosDisponibles = await _metodoEnvioService.getAll(soloActivos: true);
    final tasasSucursal = await _tasaSucursalService.getTasasBySucursal(transaccion.sucursalId);
    
    if (metodosDisponibles.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('❌ No hay métodos de envío configurados')),
      );
      return;
    }
    
    // Encontrar el método correspondiente o usar el primero si no existe
    MetodoEnvio selectedMetodo = metodosDisponibles.firstWhere(
      (m) => m.id == transaccion.metodoId,
      orElse: () => metodosDisponibles.first,
    );
    
    EstadoTransaccion selectedEstado = transaccion.estado;
    bool esAcumulado = transaccion.esAcumulado;
    String contadoraSeleccionada = transaccion.contadora ?? 'Ana';

    final contadoras = ['Ana', 'Maria', 'Laura', 'Juana', 'Rosa'];

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar Transacción'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombreController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre',
                    border: OutlineInputBorder(),
                  ),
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
                DropdownButtonFormField<MetodoEnvio>(
                  value: selectedMetodo,
                  decoration: const InputDecoration(
                    labelText: 'Método de Envío',
                    border: OutlineInputBorder(),
                  ),
                  items: metodosDisponibles.map((m) => DropdownMenuItem(
                    value: m,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(m.nombre),
                        Text(
                          '(${tasasSucursal[m.id]?.toStringAsFixed(2) ?? 'No definida'})',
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
                const SizedBox(height: AppSpacing.md),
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
                if (nombreController.text.isEmpty || montoController.text.isEmpty) return;
                
                final nuevoMonto = double.tryParse(montoController.text);
                if (nuevoMonto == null) return;
                
                final tasa = tasasSucursal[selectedMetodo.id];
                if (tasa == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('❌ Error: Tasa no configurada para este método')),
                  );
                  return;
                }
                
                final transaccionActualizada = transaccion.copyWith(
                  nombre: nombreController.text,
                  monto: nuevoMonto,
                  metodoId: selectedMetodo.id,
                  metodoNombre: selectedMetodo.nombre,
                  estado: selectedEstado,
                  tasa: tasa,
                  contadora: contadoraSeleccionada,
                  esAcumulado: esAcumulado,
                  requiereConciliacionExterna: selectedMetodo.requiereConciliacionExterna,
                  updatedAt: DateTime.now(),
                );
                
                await _transaccionService.save(transaccionActualizada);
                await _sucursalService.recalcularEstadoSucursal(transaccion.sucursalId);
                
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Transacción actualizada')),
                  );
                  _loadData();
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteTransaccion(Transaccion t, Sucursal sucursal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar registro'),
        content: const Text('¿Seguro que deseas eliminar este registro?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _transaccionService.delete(t.id);
      await _sucursalService.recalcularEstadoSucursal(t.sucursalId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Transacción eliminada correctamente')),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('Error al eliminar transacción: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al eliminar transacción: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
