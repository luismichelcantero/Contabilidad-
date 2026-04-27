import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/services/tasa_sucursal_service.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class SucursalesPage extends StatefulWidget {
  const SucursalesPage({super.key});

  @override
  State<SucursalesPage> createState() => _SucursalesPageState();
}

// Clase auxiliar para guardar el resumen diario de cada sucursal
class _ResumenDiario {
  final double saldoApertura;
  final double transaccionesDelDia;
  final double saldoCierre;

  _ResumenDiario({
    required this.saldoApertura,
    required this.transaccionesDelDia,
    required this.saldoCierre,
  });
}

class _SucursalesPageState extends State<SucursalesPage> {
  final _sucursalService = SucursalService();
  final _transaccionService = TransaccionService();
  final _pagoService = PagoSucursalService();
  final _metodoEnvioService = MetodoEnvioService();
  final _tasaSucursalService = TasaSucursalService();
  final _mensajeroService = MensajeroService();
  
  List<Sucursal> _sucursales = [];
  Map<String, _ResumenDiario> _resumenesDiarios = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final sucursales = await _sucursalService.getAll();
      
      // Precargar mensajeros vinculados para evitar múltiples llamadas en el loop
      final mensajerosVinculados = <String, Mensajero>{};
      for (final sucursal in sucursales) {
        if (sucursal.estaVinculadaAMensajero && sucursal.mensajeroVinculadoId != null) {
          final mensajero = await _mensajeroService.getById(sucursal.mensajeroVinculadoId!);
          if (mensajero != null) {
            mensajerosVinculados[sucursal.mensajeroVinculadoId!] = mensajero;
          }
        }
      }
      
      // Calcular resumen diario para cada sucursal
      final resumenes = <String, _ResumenDiario>{};
      final hoy = DateTime.now();
      final inicioDia = DateTime(hoy.year, hoy.month, hoy.day);
      final finDia = inicioDia.add(const Duration(days: 1));
      
      for (final sucursal in sucursales) {
        final todasTransacciones = await _transaccionService.getBySucursal(sucursal.id);
        final todosPagos = await _pagoService.getBySucursal(sucursal.id);
        
        // Calcular transacciones del día (SIEMPRE - para vinculadas y no vinculadas)
        final transaccionesDelDia = todasTransacciones.where((t) => 
          !t.fecha.isBefore(inicioDia) && t.fecha.isBefore(finDia) &&
          t.estado == EstadoTransaccion.CONFIRMADO
        ).toList();
        final totalTransaccionesDelDia = transaccionesDelDia.fold(0.0, (sum, t) => sum + t.montoConvertido);
        
        // Si está vinculada, usar helper centralizado para mostrar 0 (neutralizado)
        if (sucursal.estaVinculadaAMensajero && sucursal.mensajeroVinculadoId != null) {
          // Obtener mensajero vinculado del cache
          final mensajero = mensajerosVinculados[sucursal.mensajeroVinculadoId];
          
          // Si no existe el mensajero (datos corruptos/borrado), usar lógica normal
          if (mensajero == null) {
            debugPrint('⚠️ Mensajero vinculado no encontrado para sucursal ${sucursal.nombre}. Usando lógica normal.');
            // Continuar con lógica normal más abajo
          } else {
            // Calcular saldo real primero
            final totalPagos = todosPagos.fold(0.0, (sum, p) => sum + p.monto);
            final totalConfirmadas = todasTransacciones
                .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
                .fold(0.0, (sum, t) => sum + t.montoConvertido);
            final saldoReal = sucursal.fondoInicial + totalPagos - totalConfirmadas;
            
            // Usar helper centralizado con fondo REAL del mensajero
            final estado = CalculosHelper.calcularEstadoVinculado(
              baseMensajero: mensajero.fondo,
              saldoRealSucursal: saldoReal,
            );
            
            resumenes[sucursal.id] = _ResumenDiario(
              saldoApertura: estado.saldoAjustadoSucursal,
              transaccionesDelDia: totalTransaccionesDelDia,
              saldoCierre: estado.saldoAjustadoSucursal,
            );
            continue;
          }
        }
        
        // Si NO está vinculada, calcular saldo real normalmente
        // Calcular saldo de apertura (todo hasta antes del día de hoy)
        final transaccionesHastaAyer = todasTransacciones.where((t) => 
          t.fecha.isBefore(inicioDia) &&
          t.estado == EstadoTransaccion.CONFIRMADO
        ).toList();
        final pagosHastaAyer = todosPagos.where((p) => 
          p.fecha.isBefore(inicioDia)
        ).toList();
        
        final totalPagosHastaAyer = pagosHastaAyer.fold(0.0, (sum, p) => sum + p.monto);
        final totalTransaccionesHastaAyer = transaccionesHastaAyer.fold(0.0, (sum, t) => sum + t.montoConvertido);
        final saldoApertura = sucursal.fondoInicial + totalPagosHastaAyer - totalTransaccionesHastaAyer;
        
        // Calcular pagos del día
        final pagosDelDia = todosPagos.where((p) => 
          !p.fecha.isBefore(inicioDia) && p.fecha.isBefore(finDia)
        ).toList();
        
        final totalPagosDelDia = pagosDelDia.fold(0.0, (sum, p) => sum + p.monto);
        final saldoCierre = saldoApertura + totalPagosDelDia - totalTransaccionesDelDia;
        
        resumenes[sucursal.id] = _ResumenDiario(
          saldoApertura: saldoApertura,
          transaccionesDelDia: totalTransaccionesDelDia,
          saldoCierre: saldoCierre,
        );
      }
      
      // Ordenar sucursales: primero CUP alfabéticamente, luego USD alfabéticamente
      sucursales.sort((a, b) {
        if (a.monedaBase != b.monedaBase) {
          // CUP antes que USD
          return a.monedaBase == MonedaBase.CUP ? -1 : 1;
        }
        // Mismo tipo de moneda: ordenar alfabéticamente por nombre
        return a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());
      });
      
      setState(() {
        _sucursales = sucursales;
        _resumenesDiarios = resumenes;
      });
    } catch (e) {
      debugPrint('Error loading sucursales: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Sucursales', style: context.textStyles.titleLarge?.bold),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _sucursales.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadData,
              child: _buildGroupedList(),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva Sucursal'),
      ),
    );
  }

  Widget _buildGroupedList() {
    // Separar sucursales en dos grupos
    final sucursalesCUP = _sucursales.where((s) => s.monedaBase == MonedaBase.CUP).toList();
    final sucursalesUSD = _sucursales.where((s) => s.monedaBase == MonedaBase.USD).toList();
    
    // Calcular total acumulado para cada grupo (suma de cierres)
    final totalCUP = sucursalesCUP.fold(0.0, (sum, s) {
      final resumen = _resumenesDiarios[s.id];
      return sum + (resumen?.saldoCierre ?? 0.0);
    });
    
    final totalUSD = sucursalesUSD.fold(0.0, (sum, s) {
      final resumen = _resumenesDiarios[s.id];
      return sum + (resumen?.saldoCierre ?? 0.0);
    });
    
    return ListView(
      padding: AppSpacing.paddingMd,
      children: [
        // Grupo CUP
        if (sucursalesCUP.isNotEmpty) ...[
          _buildGroupHeader(
            title: 'CUP',
            subtitle: 'MN',
            backgroundColor: Colors.green.withValues(alpha: 0.1),
            textColor: Colors.green.shade800,
            icon: Icons.attach_money,
            totalGrupo: totalCUP,
            monedaSymbol: '\$',
          ),
          const SizedBox(height: AppSpacing.md),
          ...sucursalesCUP.map((s) => _buildSucursalCard(s)),
        ],
        
        // Espaciado entre grupos
        if (sucursalesCUP.isNotEmpty && sucursalesUSD.isNotEmpty)
          const SizedBox(height: AppSpacing.lg),
        
        // Grupo USD
        if (sucursalesUSD.isNotEmpty) ...[
          _buildGroupHeader(
            title: 'USD',
            subtitle: 'ZELLE',
            backgroundColor: Colors.blue.withValues(alpha: 0.1),
            textColor: Colors.blue.shade800,
            icon: Icons.payments_outlined,
            totalGrupo: totalUSD,
            monedaSymbol: 'USD ',
          ),
          const SizedBox(height: AppSpacing.md),
          ...sucursalesUSD.map((s) => _buildSucursalCard(s)),
        ],
      ],
    );
  }

  Widget _buildGroupHeader({
    required String title,
    required String subtitle,
    required Color backgroundColor,
    required Color textColor,
    required IconData icon,
    required double totalGrupo,
    required String monedaSymbol,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: textColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: textColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 13,
                    color: textColor.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Total grupo',
                style: TextStyle(
                  fontSize: 11,
                  color: textColor.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                NumberFormat.currency(symbol: monedaSymbol, decimalDigits: 2).format(totalGrupo.abs()),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: totalGrupo < 0 ? Colors.red.shade700 : textColor,
                ),
              ),
            ],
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
          Icon(Icons.store_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: AppSpacing.md),
          Text('No hay sucursales', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
          const SizedBox(height: AppSpacing.sm),
          Text('Crea tu primera sucursal', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildSucursalCard(Sucursal sucursal) {
    final resumen = _resumenesDiarios[sucursal.id];
    
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: InkWell(
        onTap: () => context.push('/sucursales/${sucursal.id}'),
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.fondoLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.store, color: AppColors.fondo),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sucursal.nombre, style: context.textStyles.titleMedium?.semiBold),
                        Text(
                          'Moneda Base: ${sucursal.monedaSymbol}',
                          style: context.textStyles.bodySmall?.withColor(Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert),
                    onSelected: (value) {
                      if (value == 'edit') {
                        _showEditDialog(sucursal);
                      } else if (value == 'delete') {
                        _deleteSucursal(sucursal);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit), SizedBox(width: 8), Text('Editar')])),
                      const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text('Eliminar', style: TextStyle(color: Colors.red))])),
                    ],
                  ),
                  Icon(Icons.chevron_right, color: Colors.grey[400]),
                ],
              ),
              const Divider(height: AppSpacing.lg),
              if (resumen != null) Row(
                children: [
                  Expanded(
                    child: _buildMontoItem(
                      'Apertura',
                      resumen.saldoApertura,
                      sucursal.monedaSymbol,
                      AppColors.acumulado,
                    ),
                  ),
                  Expanded(
                    child: _buildMontoItem(
                      'Transacciones',
                      resumen.transaccionesDelDia,
                      sucursal.monedaSymbol,
                      AppColors.deuda,
                    ),
                  ),
                  Expanded(
                    child: _buildMontoItem(
                      'Cierre',
                      resumen.saldoCierre < 0 ? -resumen.saldoCierre : resumen.saldoCierre,
                      sucursal.monedaSymbol,
                      resumen.saldoCierre < 0 ? AppColors.deuda : AppColors.fondo,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMontoItem(String label, double monto, String moneda, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: context.textStyles.labelSmall?.withColor(Colors.grey)),
        const SizedBox(height: 4),
        Text(
          NumberFormat.currency(symbol: moneda == 'CUP' ? '\$' : 'USD ', decimalDigits: 2).format(monto),
          style: context.textStyles.bodyMedium?.semiBold.withColor(color),
        ),
      ],
    );
  }

  void _showCreateDialog() {
    final nameController = TextEditingController();
    MonedaBase selectedMoneda = MonedaBase.CUP;
    final fondoController = TextEditingController(text: '0');
    String tipoSaldoInicial = 'Fondo'; // Puede ser 'Fondo' o 'Deuda'

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nueva Sucursal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<MonedaBase>(
                value: selectedMoneda,
                decoration: const InputDecoration(
                  labelText: 'Moneda Base',
                  border: OutlineInputBorder(),
                ),
                items: MonedaBase.values.map((m) => DropdownMenuItem(
                  value: m,
                  child: Text(m == MonedaBase.CUP ? 'CUP / MN' : 'USD ZELLE'),
                )).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedMoneda = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: fondoController,
                decoration: const InputDecoration(
                  labelText: 'Monto Inicial',
                  border: OutlineInputBorder(),
                  prefixText: '\$',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                value: tipoSaldoInicial,
                decoration: const InputDecoration(
                  labelText: 'Tipo de Saldo Inicial',
                  border: OutlineInputBorder(),
                  helperText: 'Define si el monto es fondo disponible o deuda',
                ),
                items: const [
                  DropdownMenuItem(value: 'Fondo', child: Text('Fondo (positivo)')),
                  DropdownMenuItem(value: 'Deuda', child: Text('Deuda (negativo)')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => tipoSaldoInicial = value);
                  }
                },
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
                if (nameController.text.isEmpty) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('El nombre es obligatorio')),
                    );
                  }
                  return;
                }
                
                try {
                  final montoInicial = double.tryParse(fondoController.text) ?? 0.0;
                  // Si es Deuda, guardamos el monto como negativo
                  final fondoInicial = tipoSaldoInicial == 'Deuda' ? -montoInicial.abs() : montoInicial.abs();
                  
                  final now = DateTime.now();
                  final sucursal = Sucursal(
                    id: now.millisecondsSinceEpoch.toString(),
                    nombre: nameController.text,
                    monedaBase: selectedMoneda,
                    fondoInicial: fondoInicial,
                    fondoActual: fondoInicial,
                    deuda: 0.0,
                    createdAt: now,
                    updatedAt: now,
                    syncStatus: SyncStatus.PENDING_SYNC,
                  );
                  
                  debugPrint('🔵 Intentando guardar sucursal: ${sucursal.nombre}');
                  await _sucursalService.save(sucursal);
                  debugPrint('✅ Sucursal guardada exitosamente');
                  
                  // No inicializar tasas automáticamente - el usuario debe configurarlas manualmente
                  // Esto evita que aparezca "1.00" como tasa por defecto cuando no está realmente configurada
                  
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Sucursal "${sucursal.nombre}" creada exitosamente')),
                    );
                    await _loadData();
                  }
                } catch (e, stackTrace) {
                  debugPrint('❌ Error al crear sucursal: $e');
                  debugPrint('Stack trace: $stackTrace');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Error al crear sucursal: $e'),
                        backgroundColor: Colors.red,
                        duration: const Duration(seconds: 5),
                      ),
                    );
                  }
                }
              },
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(Sucursal sucursal) {
    final nameController = TextEditingController(text: sucursal.nombre);
    MonedaBase selectedMoneda = sucursal.monedaBase;
    final montoInicial = sucursal.fondoInicial.abs();
    final fondoController = TextEditingController(text: montoInicial.toString());
    String tipoSaldoInicial = sucursal.fondoInicial >= 0 ? 'Fondo' : 'Deuda';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar Sucursal'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<MonedaBase>(
                value: selectedMoneda,
                decoration: const InputDecoration(
                  labelText: 'Moneda Base',
                  border: OutlineInputBorder(),
                ),
                items: MonedaBase.values.map((m) => DropdownMenuItem(
                  value: m,
                  child: Text(m == MonedaBase.CUP ? 'CUP / MN' : 'USD ZELLE'),
                )).toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => selectedMoneda = value);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: fondoController,
                decoration: const InputDecoration(
                  labelText: 'Monto Inicial',
                  border: OutlineInputBorder(),
                  prefixText: '\$',
                  helperText: 'Cambiar con precaución',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String>(
                value: tipoSaldoInicial,
                decoration: const InputDecoration(
                  labelText: 'Tipo de Saldo Inicial',
                  border: OutlineInputBorder(),
                  helperText: 'Define si el monto es fondo o deuda',
                ),
                items: const [
                  DropdownMenuItem(value: 'Fondo', child: Text('Fondo (positivo)')),
                  DropdownMenuItem(value: 'Deuda', child: Text('Deuda (negativo)')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => tipoSaldoInicial = value);
                  }
                },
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
                if (nameController.text.isEmpty) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('El nombre es obligatorio')),
                    );
                  }
                  return;
                }
                
                try {
                  final montoInicial = double.tryParse(fondoController.text) ?? 0.0;
                  final fondoInicial = tipoSaldoInicial == 'Deuda' ? -montoInicial.abs() : montoInicial.abs();
                  
                  final sucursalActualizada = sucursal.copyWith(
                    nombre: nameController.text,
                    monedaBase: selectedMoneda,
                    fondoInicial: fondoInicial,
                    updatedAt: DateTime.now(),
                  );
                  
                  await _sucursalService.save(sucursalActualizada);
                  await _sucursalService.recalcularEstadoSucursal(sucursal.id);
                  
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Sucursal actualizada')),
                    );
                    await _loadData();
                  }
                } catch (e) {
                  debugPrint('❌ Error al editar sucursal: $e');
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Error al editar sucursal: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteSucursal(Sucursal sucursal) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar sucursal'),
        content: Text(
          '¿Seguro que deseas eliminar la sucursal "${sucursal.nombre}"? Esta acción no se puede deshacer.',
        ),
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
      debugPrint('🔵 Intentando eliminar sucursal con ID: ${sucursal.id}');
      await _sucursalService.delete(sucursal.id);
      debugPrint('✅ Sucursal eliminada exitosamente');
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Sucursal "${sucursal.nombre}" eliminada exitosamente'),
            backgroundColor: Colors.green,
          ),
        );
        await _loadData();
      }
    } catch (e, stackTrace) {
      debugPrint('❌ Error al eliminar sucursal: $e');
      debugPrint('Stack trace: $stackTrace');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al eliminar sucursal: $e'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }
}
