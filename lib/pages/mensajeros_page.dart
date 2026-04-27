import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class _TotalesMensajero {
  double totalEntregas = 0.0;
  int cantidadEntregas = 0;
  double totalComisiones = 0.0;
}

class MensajerosPage extends StatefulWidget {
  const MensajerosPage({super.key});

  @override
  State<MensajerosPage> createState() => _MensajerosPageState();
}

class _MensajerosPageState extends State<MensajerosPage> {
  final _mensajeroService = MensajeroService();
  final _entregaService = EntregaMensajeroService();
  final _sucursalService = SucursalService();
  List<Mensajero> _mensajeros = [];
  List<Sucursal> _sucursales = [];
  Map<String, double> _balancesAjustados = {}; // Para mensajeros vinculados
  bool _isLoading = true;

  late final Stream<List<EntregaMensajero>> _entregasStream;

  @override
  void initState() {
    super.initState();
    _entregasStream = _entregaService.getAllEntregasStream();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final mensajeros = await _mensajeroService.getAll();
      final sucursales = await _sucursalService.getAll();
      final balancesAjustados = <String, double>{};
      
      for (var m in mensajeros) {
        if (m.sucursalVinculadaId != null) {
          // Usar helper centralizado para calcular balance ajustado
          final saldoSucursal = await _mensajeroService.calcularSaldoRealSucursal(m.sucursalVinculadaId!);
          final estado = CalculosHelper.calcularEstadoVinculado(
            baseMensajero: m.fondo,
            saldoRealSucursal: saldoSucursal,
          );
          balancesAjustados[m.id] = estado.balanceAjustadoMensajero;
        }
      }
      
      setState(() {
        _mensajeros = mensajeros;
        _sucursales = sucursales;
        _balancesAjustados = balancesAjustados;
      });
    } catch (e) {
      debugPrint('Error loading mensajeros: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Mensajeros', style: context.textStyles.titleLarge?.bold),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _mensajeros.isEmpty
              ? _buildEmptyState()
              : StreamBuilder<List<EntregaMensajero>>(
                  stream: _entregasStream,
                  builder: (context, snapshot) {
                    final entregas = snapshot.data ?? const <EntregaMensajero>[];

                    final totalesPorMensajero = <String, _TotalesMensajero>{};
                    for (final e in entregas) {
                      final mid = e.mensajeroId;
                      if (mid == null || mid.trim().isEmpty) continue;
                      final t = totalesPorMensajero.putIfAbsent(mid, () => _TotalesMensajero());
                      t.totalEntregas += e.monto;
                      t.cantidadEntregas += 1;
                    }

                    for (final entry in totalesPorMensajero.entries) {
                      entry.value.totalComisiones = entry.value.cantidadEntregas * CalculosHelper.COMISION_POR_ENTREGA;
                    }

                    return RefreshIndicator(
                      onRefresh: _loadData,
                      child: ListView.builder(
                        padding: AppSpacing.paddingMd,
                        itemCount: _mensajeros.length,
                        itemBuilder: (context, index) {
                          final m = _mensajeros[index];
                          final totales = totalesPorMensajero[m.id];
                          final balance = _calcularBalanceReal(mensajero: m, totales: totales);
                          return _buildMensajeroCard(m, balanceOverride: balance);
                        },
                      ),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Mensajero'),
      ),
    );
  }

  double _calcularBalanceReal({required Mensajero mensajero, required _TotalesMensajero? totales}) {
    final base = _balancesAjustados.containsKey(mensajero.id) ? _balancesAjustados[mensajero.id]! : mensajero.fondo;
    final totalEntregas = totales?.totalEntregas ?? 0.0;
    final totalComisiones = totales?.totalComisiones ?? 0.0;
    return base - totalEntregas - totalComisiones;
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.delivery_dining_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: AppSpacing.md),
          Text('No hay mensajeros', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
          const SizedBox(height: AppSpacing.sm),
          Text('Crea tu primer mensajero', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildMensajeroCard(Mensajero mensajero, {double? balanceOverride}) {
    final balance = balanceOverride ?? (_balancesAjustados.containsKey(mensajero.id) ? _balancesAjustados[mensajero.id]! : mensajero.fondo);
    
    final enDeuda = balance < 0;
    final sucursalVinculada = mensajero.sucursalVinculadaId != null
        ? _sucursales.firstWhere((s) => s.id == mensajero.sucursalVinculadaId, orElse: () => _sucursales.first)
        : null;
    
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      color: enDeuda ? AppColors.deudaLight : null,
      child: InkWell(
        onTap: () => context.push('/mensajeros/${mensajero.id}'),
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
                      color: enDeuda ? AppColors.deudaLight : AppColors.fondoLight,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Icon(
                      Icons.delivery_dining,
                      color: enDeuda ? AppColors.deuda : AppColors.fondo,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(mensajero.nombre, style: context.textStyles.titleMedium?.semiBold),
                        if (sucursalVinculada != null) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.link, size: 14, color: Colors.blue),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  'Vinculado a ${sucursalVinculada.nombre}',
                                  style: context.textStyles.bodySmall?.withColor(Colors.blue),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  PopupMenuButton(
                    onSelected: (value) {
                      if (value == 'edit') {
                        _showEditDialog(mensajero);
                      } else if (value == 'desvincular') {
                        _desvincularMensajero(mensajero);
                      } else if (value == 'delete') {
                        _deleteMensajero(mensajero);
                      }
                    },
                    itemBuilder: (context) => [
                      const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit), SizedBox(width: 8), Text('Editar')])),
                      if (mensajero.sucursalVinculadaId != null)
                        const PopupMenuItem(
                          value: 'desvincular', 
                          child: Row(children: [
                            Icon(Icons.link_off, color: Colors.orange), 
                            SizedBox(width: 8), 
                            Text('Desvincular', style: TextStyle(color: Colors.orange))
                          ])
                        ),
                      const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text('Eliminar', style: TextStyle(color: Colors.red))])),
                    ],
                  ),
                  Icon(Icons.chevron_right, color: Colors.grey[400]),
                ],
              ),
              const Divider(height: AppSpacing.lg),
              Container(
                padding: AppSpacing.paddingSm,
                decoration: BoxDecoration(
                  color: enDeuda ? AppColors.deudaLight : AppColors.fondoLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      enDeuda ? 'DEUDA MENSAJERO' : 'Balance',
                      style: context.textStyles.labelMedium?.semiBold,
                    ),
                    Text(
                      NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(balance.abs()),
                      style: context.textStyles.titleSmall?.bold.withColor(
                        enDeuda ? AppColors.deuda : AppColors.fondo
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCreateDialog() {
    showDialog(
      context: context,
      builder: (context) => _CreateMensajeroDialog(
        sucursales: _sucursales,
        mensajeroService: _mensajeroService,
        onCreated: () => _loadData(),
      ),
    );
  }

  void _showEditDialog(Mensajero mensajero) {
    showDialog(
      context: context,
      builder: (context) => _EditMensajeroDialog(
        mensajero: mensajero,
        sucursales: _sucursales,
        mensajeroService: _mensajeroService,
        onUpdated: () => _loadData(),
      ),
    );
  }

  Future<void> _desvincularMensajero(Mensajero mensajero) async {
    final sucursalNombre = _sucursales
        .firstWhere((s) => s.id == mensajero.sucursalVinculadaId, orElse: () => _sucursales.first)
        .nombre;
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⚠️ Desvincular Mensajero'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿Seguro que deseas desvincular a "${mensajero.nombre}" de la sucursal "$sucursalNombre"?'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Después de desvincular:', style: TextStyle(fontWeight: FontWeight.bold)),
                  SizedBox(height: 8),
                  Text('• El vínculo se elimina'),
                  Text('• El mensajero vuelve a su balance real original'),
                  Text('• La sucursal vuelve a su cierre real original'),
                  Text('• NO se transfiere ningún fondo'),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Desvincular'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _mensajeroService.desvincularDeSucursal(mensajero.id);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Mensajero desvinculado correctamente'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('Error al desvincular mensajero: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al desvincular: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteMensajero(Mensajero mensajero) async {
    final estaVinculado = mensajero.sucursalVinculadaId != null;
    final sucursalNombre = estaVinculado
        ? _sucursales.firstWhere((s) => s.id == mensajero.sucursalVinculadaId, orElse: () => _sucursales.first).nombre
        : '';
    
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('⚠️ Eliminar Mensajero'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('¿Seguro que deseas eliminar a "${mensajero.nombre}"?'),
            if (estaVinculado) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('⚠️ Este mensajero está VINCULADO:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                    const SizedBox(height: 8),
                    Text('• Vinculado a: $sucursalNombre'),
                    const Text('• Se quitará el vínculo'),
                    const Text('• La sucursal volverá a su cierre original'),
                    const Text('• NO se transfieren fondos'),
                  ],
                ),
              ),
            ],
          ],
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
      await _mensajeroService.delete(mensajero.id);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Mensajero eliminado correctamente'),
            backgroundColor: Colors.green,
          ),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('Error al eliminar mensajero: $e');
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

class _CreateMensajeroDialog extends StatefulWidget {
  final List<Sucursal> sucursales;
  final MensajeroService mensajeroService;
  final VoidCallback onCreated;

  const _CreateMensajeroDialog({
    required this.sucursales,
    required this.mensajeroService,
    required this.onCreated,
  });

  @override
  State<_CreateMensajeroDialog> createState() => _CreateMensajeroDialogState();
}

class _CreateMensajeroDialogState extends State<_CreateMensajeroDialog> {
  final _nameController = TextEditingController();
  final _fondoController = TextEditingController(text: '0');
  final _comisionController = TextEditingController(text: '100');
  
  String? _sucursalVinculadaId;

  @override
  void dispose() {
    _nameController.dispose();
    _fondoController.dispose();
    _comisionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo Mensajero'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _fondoController,
              decoration: const InputDecoration(
                labelText: 'Fondo Base',
                border: OutlineInputBorder(),
                prefixText: '\$',
                helperText: 'Puede ser positivo o negativo',
              ),
              keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _comisionController,
              decoration: const InputDecoration(
                labelText: 'Comisión por Entrega',
                border: OutlineInputBorder(),
                prefixText: '\$',
                helperText: 'Por defecto: 100 CUP',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Vinculación con Sucursal (Opcional)',
              style: context.textStyles.titleSmall?.semiBold,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Si vinculas, el balance mostrado será dinámico: fondo mensajero + saldo sucursal',
              style: context.textStyles.bodySmall?.withColor(Colors.grey),
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String>(
              value: _sucursalVinculadaId,
              decoration: const InputDecoration(
                labelText: 'Sucursal (opcional)',
                border: OutlineInputBorder(),
                helperText: 'Dejar vacío para no vincular',
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Sin vincular')),
                ...widget.sucursales.map((s) => DropdownMenuItem(
                  value: s.id,
                  child: Text(s.nombre),
                )),
              ],
              onChanged: (value) => setState(() => _sucursalVinculadaId = value),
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
          onPressed: _createMensajero,
          child: const Text('Crear'),
        ),
      ],
    );
  }

  Future<void> _createMensajero() async {
    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un nombre')),
      );
      return;
    }

    // Validar relación 1 a 1
    if (_sucursalVinculadaId != null) {
      final puedeVincular = await widget.mensajeroService.puedeVincularASucursal(
        'nuevo',
        _sucursalVinculadaId!,
      );
      
      if (!puedeVincular) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('La sucursal seleccionada ya está vinculada a otro mensajero'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
    }

    final fondo = double.tryParse(_fondoController.text) ?? 0.0;
    final comision = double.tryParse(_comisionController.text) ?? 100.0;

    final mensajero = Mensajero(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      nombre: _nameController.text,
      fondo: fondo,
      comision: comision,
      sucursalVinculadaId: _sucursalVinculadaId,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    try {
      await widget.mensajeroService.save(mensajero);
      if (mounted) {
        Navigator.pop(context);
        widget.onCreated();
        
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _sucursalVinculadaId != null
                  ? '✅ Mensajero creado y vinculado'
                  : '✅ Mensajero creado correctamente'
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error al crear mensajero: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }
}

class _EditMensajeroDialog extends StatefulWidget {
  final Mensajero mensajero;
  final List<Sucursal> sucursales;
  final MensajeroService mensajeroService;
  final VoidCallback onUpdated;

  const _EditMensajeroDialog({
    required this.mensajero,
    required this.sucursales,
    required this.mensajeroService,
    required this.onUpdated,
  });

  @override
  State<_EditMensajeroDialog> createState() => _EditMensajeroDialogState();
}

class _EditMensajeroDialogState extends State<_EditMensajeroDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _fondoController;
  late final TextEditingController _comisionController;
  
  late String? _sucursalVinculadaId;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.mensajero.nombre);
    _fondoController = TextEditingController(text: widget.mensajero.fondo.toString());
    _comisionController = TextEditingController(text: widget.mensajero.comision.toString());
    _sucursalVinculadaId = widget.mensajero.sucursalVinculadaId;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _fondoController.dispose();
    _comisionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Mensajero'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _fondoController,
              decoration: const InputDecoration(
                labelText: 'Fondo Base',
                border: OutlineInputBorder(),
                prefixText: '\$',
                helperText: 'Puede ser positivo o negativo',
              ),
              keyboardType: const TextInputType.numberWithOptions(signed: true, decimal: true),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _comisionController,
              decoration: const InputDecoration(
                labelText: 'Comisión por Entrega',
                border: OutlineInputBorder(),
                prefixText: '\$',
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Vinculación con Sucursal',
              style: context.textStyles.titleSmall?.semiBold,
            ),
            const SizedBox(height: AppSpacing.sm),
            DropdownButtonFormField<String>(
              value: _sucursalVinculadaId,
              decoration: const InputDecoration(
                labelText: 'Sucursal (opcional)',
                border: OutlineInputBorder(),
                helperText: 'Selecciona "Sin vincular" para quitar el vínculo',
              ),
              items: [
                const DropdownMenuItem(value: null, child: Text('Sin vincular')),
                ...widget.sucursales.map((s) => DropdownMenuItem(
                  value: s.id,
                  child: Text(s.nombre),
                )),
              ],
              onChanged: (value) => setState(() => _sucursalVinculadaId = value),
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
          onPressed: _updateMensajero,
          child: const Text('Guardar'),
        ),
      ],
    );
  }

  Future<void> _updateMensajero() async {
    if (_nameController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ingresa un nombre')),
      );
      return;
    }

    // Validar relación 1 a 1 si se está cambiando el vínculo
    if (_sucursalVinculadaId != null && _sucursalVinculadaId != widget.mensajero.sucursalVinculadaId) {
      final puedeVincular = await widget.mensajeroService.puedeVincularASucursal(
        widget.mensajero.id,
        _sucursalVinculadaId!,
      );
      
      if (!puedeVincular) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('La sucursal seleccionada ya está vinculada a otro mensajero'),
              backgroundColor: Colors.red,
            ),
          );
        }
        return;
      }
    }

    final fondo = double.tryParse(_fondoController.text) ?? 0.0;
    final comision = double.tryParse(_comisionController.text) ?? 100.0;

    final mensajeroActualizado = widget.mensajero.copyWith(
      nombre: _nameController.text,
      fondo: fondo,
      comision: comision,
      sucursalVinculadaId: _sucursalVinculadaId,
      clearSucursalVinculada: _sucursalVinculadaId == null && widget.mensajero.sucursalVinculadaId != null,
      updatedAt: DateTime.now(),
    );

    try {
      await widget.mensajeroService.save(
        mensajeroActualizado,
        sucursalVinculadaAnterior: widget.mensajero.sucursalVinculadaId,
      );
      
      if (mounted) {
        Navigator.pop(context);
        widget.onUpdated();
        
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Mensajero actualizado'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error al actualizar mensajero: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }
}
