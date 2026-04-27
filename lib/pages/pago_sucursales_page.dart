import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:contabilidad/widgets/duplicate_resolution_dialog.dart';
import 'package:contabilidad/widgets/link_candidate_tile.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class PagoSucursalesPage extends StatefulWidget {
  const PagoSucursalesPage({super.key});

  @override
  State<PagoSucursalesPage> createState() => _PagoSucursalesPageState();
}

class _PagoSucursalesPageState extends State<PagoSucursalesPage> {
  final _pagoService = PagoSucursalService();
  final _sucursalService = SucursalService();
  final _entregaService = EntregaMensajeroService();
  final _mensajeroService = MensajeroService();
  
  List<PagoSucursal> _pagosDelDia = [];
  Map<String, Sucursal> _sucursalesMap = {};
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
      final todosPagos = await _pagoService.getAll();
      final sucursales = await _sucursalService.getAll();
      
      final sucursalesMap = <String, Sucursal>{};
      for (var s in sucursales) {
        sucursalesMap[s.id] = s;
      }
      
      // Normalizar el día seleccionado a las 00:00:00
      final inicioDia = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      final finDia = inicioDia.add(const Duration(days: 1));
      
      // Filtrar pagos del día seleccionado usando rango exacto [inicioDia, finDia)
      final pagosDelDia = todosPagos.where((p) => 
        !p.fecha.isBefore(inicioDia) && p.fecha.isBefore(finDia)
      ).toList();
      
      // Ordenar por fecha (más reciente primero)
      pagosDelDia.sort((a, b) => b.fecha.compareTo(a.fecha));
      
      setState(() {
        _pagosDelDia = pagosDelDia;
        _sucursalesMap = sucursalesMap;
      });
    } catch (e) {
      debugPrint('Error loading pagos: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Pago de Sucursales', style: context.textStyles.titleLarge?.bold),
      ),
      body: Column(
        children: [
          _buildDateSelector(),
          Expanded(
            child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _pagosDelDia.isEmpty
                ? _buildEmptyState()
                : RefreshIndicator(
                    onRefresh: _loadData,
                    child: ListView.builder(
                      padding: AppSpacing.paddingMd,
                      itemCount: _pagosDelDia.length,
                      itemBuilder: (context, index) => _buildPagoCard(_pagosDelDia[index]),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Pago'),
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

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.payment_outlined, size: 64, color: Colors.grey[400]),
          const SizedBox(height: AppSpacing.md),
          Text('No hay pagos registrados en este día', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
          const SizedBox(height: AppSpacing.sm),
          Text('Registra un pago para este día', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildPagoCard(PagoSucursal pago) {
    final sucursal = _sucursalesMap[pago.sucursalId];
    final isLinked = (pago.entregaMensajeroId != null && pago.entregaMensajeroId!.trim().isNotEmpty);
    final hybridEnabled = pago.origen == OrigenPago.MENSAJERO && (pago.estadoAplicacionSucursal != null || isLinked);
    
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppColors.fondoLight,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(Icons.payment, color: AppColors.fondo),
        ),
        title: Text(sucursal?.nombre ?? 'Sucursal desconocida'),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pago.origenString),
            Text(
              DateFormat('dd/MM/yyyy HH:mm').format(pago.fecha),
              style: context.textStyles.bodySmall?.withColor(Colors.grey),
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
                  NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(pago.monto),
                  style: context.textStyles.titleSmall?.bold.withColor(AppColors.fondo),
                ),
                Text(
                  pago.moneda == MonedaBase.CUP ? 'CUP' : 'USD',
                  style: context.textStyles.bodySmall?.withColor(Colors.grey),
                ),
              ],
            ),
            if (isLinked) ...[
              const SizedBox(width: 8),
              Icon(Icons.link, color: AppColors.fondo, size: 18),
            ],
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                if (value == 'edit') {
                  _showEditDialog(pago);
                } else if (value == 'link') {
                  _showVincularEntregaDialog(pago);
                } else if (value == 'delete') {
                  _deletePago(pago);
                }
              },
              itemBuilder: (context) => [
                if (hybridEnabled)
                  const PopupMenuItem(
                    value: 'link',
                    child: Row(children: [Icon(Icons.link), SizedBox(width: 8), Text('Vincular')]),
                  ),
                const PopupMenuItem(value: 'edit', child: Row(children: [Icon(Icons.edit), SizedBox(width: 8), Text('Editar')])),
                const PopupMenuItem(value: 'delete', child: Row(children: [Icon(Icons.delete, color: Colors.red), SizedBox(width: 8), Text('Eliminar', style: TextStyle(color: Colors.red))])),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showVincularEntregaDialog(PagoSucursal pago) async {
    // Guard estricto: el sistema híbrido solo aplica a pagos con origen MENSAJERO
    // que participan explícitamente (campo presente) o ya están vinculados.
    final participates = pago.estadoAplicacionSucursal != null || (pago.entregaMensajeroId != null && pago.entregaMensajeroId!.trim().isNotEmpty);
    if (pago.origen != OrigenPago.MENSAJERO || !participates) return;
    if (pago.entregaMensajeroId != null && pago.entregaMensajeroId!.trim().isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Este pago ya está vinculado a otra entrega')));
      return;
    }

    final candidates = await _entregaService.getSucursalCandidatesBySucursalAndDay(
      sucursalId: pago.sucursalId,
      day: pago.fecha,
    );

    if (!mounted) return;

    final selectedEntrega = await showDialog<EntregaMensajero>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final sucursal = _sucursalesMap[pago.sucursalId];
        return AlertDialog(
          title: const Text('Vincular pago a entrega'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (candidates.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('No hay entregas tipo SUCURSAL para ese día.'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: candidates.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final e = candidates[index];
                        final isAlreadyLinked = (e.pagoSucursalId != null && e.pagoSucursalId!.trim().isNotEmpty);
                        final shortId = e.id.length <= 8 ? e.id : e.id.substring(e.id.length - 8);
                        return LinkCandidateTile(
                          icon: Icons.store,
                          iconColor: AppColors.acumulado,
                          title: 'Mensajero: ${e.mensajeroId} • ${e.monto.toStringAsFixed(2)} ${e.monedaSymbol}',
                          subtitles: [
                            'Fecha: ${DateFormat('dd/MM/yyyy').format(e.fecha)} • Hora: ${DateFormat('HH:mm').format(e.fecha)}',
                            'Sucursal: ${sucursal?.nombre ?? e.destino}',
                            'Origen: ${e.origenRegistro ?? '-'} • Estado: ${e.estadoAplicacionSucursal ?? '-'} • ID: $shortId',
                          ],
                          badgeText: isAlreadyLinked ? 'YA VINCULADO' : null,
                          enabled: !isAlreadyLinked,
                          onTap: () => Navigator.pop(context, e),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: theme.colorScheme.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, size: 18, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Si no encuentras la entrega, puedes crear una desde este pago (requiere seleccionar mensajero).',
                          style: context.textStyles.bodySmall?.withColor(theme.colorScheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
            FilledButton.icon(
              onPressed: () async {
                final createdOrLinked = await _crearEntregaSucursalDesdePago(pago);
                if (!mounted) return;
                if (createdOrLinked == null) return;
                Navigator.pop(context, createdOrLinked);
              },
              icon: const Icon(Icons.add),
              label: const Text('Crear entrega'),
            ),
          ],
        );
      },
    );

    if (selectedEntrega == null) return;

    try {
      await _entregaService.vincularEntregaConPagoSucursal(entrega: selectedEntrega, pago: pago);
      await _sucursalService.recalcularEstadoSucursal(pago.sucursalId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vinculado correctamente')));
      _loadData();
    } catch (e) {
      debugPrint('Error vinculando pago->entrega: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo vincular: $e'), backgroundColor: Colors.red));
    }
  }

  Future<EntregaMensajero?> _crearEntregaSucursalDesdePago(PagoSucursal pago) async {
    final participates = pago.estadoAplicacionSucursal != null || (pago.entregaMensajeroId != null && pago.entregaMensajeroId!.trim().isNotEmpty);
    if (pago.origen != OrigenPago.MENSAJERO || !participates) return null;
    if (pago.entregaMensajeroId != null && pago.entregaMensajeroId!.trim().isNotEmpty) return null;

    final sucursal = _sucursalesMap[pago.sucursalId];
    if (sucursal == null) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se encontró la sucursal del pago'), backgroundColor: Colors.red));
      return null;
    }

    final mensajeros = await _mensajeroService.getAll();
    if (!mounted) return null;
    if (mensajeros.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Primero debes crear un mensajero'), backgroundColor: Colors.red));
      return null;
    }

    String selectedMensajeroId = mensajeros.first.id;
    // Paso 1: seleccionar mensajero (sin decidir pendiente/vincular todavía).
    final pickMensajero = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Crear entrega (Sucursal)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Sucursal: ${sucursal.nombre}', style: context.textStyles.bodyMedium),
              const SizedBox(height: 6),
              Text('Monto: ${pago.monto.toStringAsFixed(2)} ${pago.moneda == MonedaBase.CUP ? 'CUP' : 'USD'}', style: context.textStyles.bodyMedium),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                value: selectedMensajeroId,
                decoration: const InputDecoration(labelText: 'Mensajero', border: OutlineInputBorder()),
                items: mensajeros
                    .map((m) => DropdownMenuItem(value: m.id, child: Text(m.nombre)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => selectedMensajeroId = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Continuar')),
          ],
        ),
      ),
    );
    if (pickMensajero != true) return null;

    final day = DateTime(pago.fecha.year, pago.fecha.month, pago.fecha.day);

    var ignoredCandidateIds = <String>{};

    // 1) Anti-duplicado inicial (popup con 3 opciones)
    final dupeAction1 = await _resolveEntregaDuplicateForPago(pago: pago, day: day);
    if (dupeAction1 is DupResolutionCancel) return null;
    if (dupeAction1 is DupResolutionLinkExisting<EntregaMensajero>) return dupeAction1.selected;
    if (dupeAction1 is DupResolutionCreateAnyway<EntregaMensajero>) {
      ignoredCandidateIds.addAll(dupeAction1.ignoredCandidateIds);
    }

    // 2) Segunda verificación anti-duplicado
    final dupeAction2 = await _resolveEntregaDuplicateForPago(pago: pago, day: day, ignoredCandidateIds: ignoredCandidateIds);
    if (dupeAction2 is DupResolutionCancel) return null;
    if (dupeAction2 is DupResolutionLinkExisting<EntregaMensajero>) return dupeAction2.selected;
    if (dupeAction2 is DupResolutionCreateAnyway<EntregaMensajero>) {
      ignoredCandidateIds.addAll(dupeAction2.ignoredCandidateIds);
    }

    // Si el usuario eligió “Crear nuevo de todas formas” en el popup de duplicados,
    // NO debemos mostrar ningún diálogo adicional. Debe ser crear+vincular directo.
    final forcedLink = ignoredCandidateIds.isNotEmpty;
    final action = forcedLink
        ? 'VINCULAR'
        : await showDialog<String>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Crear entrega (Sucursal)'),
              content: Text(
                '¿Cómo deseas crear esta entrega para ${sucursal.nombre}?',
                style: context.textStyles.bodyMedium,
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                TextButton(onPressed: () => Navigator.pop(context, 'PENDIENTE'), child: const Text('Crear pendiente')),
                FilledButton(onPressed: () => Navigator.pop(context, 'VINCULAR'), child: const Text('Crear y vincular')),
              ],
            ),
          );
    if (action == null) return null;

    final now = DateTime.now();
    final entrega = EntregaMensajero(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      mensajeroId: selectedMensajeroId,
      destino: sucursal.nombre,
      tipo: TipoDestino.SUCURSAL,
      moneda: pago.moneda,
      monto: pago.monto,
      sucursalId: pago.sucursalId,
      nombreCliente: null,
      pagoSucursalId: null,
      estadoAplicacionSucursal: action == 'PENDIENTE' ? 'PENDIENTE' : 'VINCULADO',
      origenRegistro: 'PAGO_SUCURSAL',
      fecha: pago.fecha,
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _entregaService.save(entrega);
      if (action == 'VINCULAR') {
        await _entregaService.vincularEntregaConPagoSucursal(entrega: entrega, pago: pago);
      }
      await _sucursalService.recalcularEstadoSucursal(pago.sucursalId);
      await _loadData();
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(action == 'VINCULAR' ? 'Entrega creada y vinculada' : 'Entrega creada como pendiente')),
      );
      return entrega;
    } catch (e) {
      debugPrint('Error creando entrega desde pago: $e');
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo crear: $e'), backgroundColor: Colors.red));
      return null;
    }
  }

  void _showAddDialog() async {
    final sucursales = await _sucursalService.getAll();
    
    if (sucursales.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Primero debes crear una sucursal')),
        );
      }
      return;
    }

    if (!context.mounted) return;

    final montoController = TextEditingController();
    Sucursal? selectedSucursal = sucursales.first;
    OrigenPago selectedOrigen = OrigenPago.CAJA;
    DateTime selectedDate = _selectedDate;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nuevo Pago'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Sucursal>(
                  value: selectedSucursal,
                  decoration: const InputDecoration(
                    labelText: 'Sucursal',
                    border: OutlineInputBorder(),
                  ),
                  items: sucursales.map((s) => DropdownMenuItem(
                    value: s,
                    child: Text(s.nombre),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedSucursal = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                InkWell(
                  onTap: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (pickedDate != null) {
                      setDialogState(() => selectedDate = pickedDate);
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Fecha del Pago',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(DateFormat('dd/MM/yyyy').format(selectedDate)),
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
                DropdownButtonFormField<OrigenPago>(
                  value: selectedOrigen,
                  decoration: const InputDecoration(
                    labelText: 'Origen',
                    border: OutlineInputBorder(),
                  ),
                  items: OrigenPago.values.map((o) {
                    String label;
                    switch (o) {
                      case OrigenPago.CAJA: label = 'Caja'; break;
                      case OrigenPago.MENSAJERO: label = 'Mensajero'; break;
                      case OrigenPago.AJUSTE: label = 'Ajuste'; break;
                      case OrigenPago.FONDO_INICIAL: label = 'Fondo Inicial'; break;
                    }
                    return DropdownMenuItem(value: o, child: Text(label));
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedOrigen = value);
                    }
                  },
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
                if (montoController.text.isEmpty || selectedSucursal == null) return;
                
                final monto = double.tryParse(montoController.text);
                if (monto == null) return;

                // Normalizar fecha al inicio del día seleccionado
                final fechaNormalizada = DateTime(
                  selectedDate.year,
                  selectedDate.month,
                  selectedDate.day,
                );

                final pago = PagoSucursal(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  sucursalId: selectedSucursal!.id,
                  monto: monto,
                  moneda: selectedSucursal!.monedaBase,
                  origen: selectedOrigen,
                  fecha: fechaNormalizada,
                  entregaMensajeroId: null,
                  estadoAplicacionSucursal: selectedOrigen == OrigenPago.MENSAJERO ? 'PENDIENTE' : null,
                  origenRegistro: 'PAGO_SUCURSAL',
                  createdAt: DateTime.now(),
                  updatedAt: DateTime.now(),
                );

                // Anti-duplicado (solo para pagos de mensajero): si ya existe un pago equivalente,
                // no creamos otro; sugerimos vincular.
                if (selectedOrigen == OrigenPago.MENSAJERO) {
                  final existing = await _pagoService.findMensajeroStrongMatch(
                    sucursalId: selectedSucursal!.id,
                    day: fechaNormalizada,
                    monto: monto,
                  );
                  if (existing != null) {
                    if (!context.mounted) return;
                    await showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Posible duplicado'),
                        content: Text(
                          'Ya existe un pago de mensajero con el mismo monto para este día.\n\n'
                          'Recomendación: usa el pago existente y vincúlalo a la entrega correspondiente.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
                          FilledButton(
                            onPressed: () {
                              Navigator.pop(context);
                              Navigator.pop(context); // cerrar diálogo de creación
                            },
                            child: const Text('Entendido'),
                          ),
                        ],
                      ),
                    );
                    // Cerrar sin crear.
                    _loadData();
                    return;
                  }
                }

                await _pagoService.save(pago);
                await _sucursalService.recalcularEstadoSucursal(selectedSucursal!.id);
                
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pago registrado')),
                  );
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditDialog(PagoSucursal pago) async {
    final sucursales = await _sucursalService.getAll();
    
    if (sucursales.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No hay sucursales disponibles')),
        );
      }
      return;
    }

    if (!context.mounted) return;

    final montoController = TextEditingController(text: pago.monto.toString());
    Sucursal? selectedSucursal = sucursales.firstWhere((s) => s.id == pago.sucursalId, orElse: () => sucursales.first);
    OrigenPago selectedOrigen = pago.origen;
    DateTime selectedDate = pago.fecha;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar Pago'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<Sucursal>(
                  value: selectedSucursal,
                  decoration: const InputDecoration(
                    labelText: 'Sucursal',
                    border: OutlineInputBorder(),
                  ),
                  items: sucursales.map((s) => DropdownMenuItem(
                    value: s,
                    child: Text(s.nombre),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedSucursal = value);
                    }
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                InkWell(
                  onTap: () async {
                    final pickedDate = await showDatePicker(
                      context: context,
                      initialDate: selectedDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (pickedDate != null) {
                      setDialogState(() => selectedDate = pickedDate);
                    }
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Fecha del Pago',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.calendar_today),
                    ),
                    child: Text(DateFormat('dd/MM/yyyy').format(selectedDate)),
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
                DropdownButtonFormField<OrigenPago>(
                  value: selectedOrigen,
                  decoration: const InputDecoration(
                    labelText: 'Origen',
                    border: OutlineInputBorder(),
                  ),
                  items: OrigenPago.values.map((o) {
                    String label;
                    switch (o) {
                      case OrigenPago.CAJA: label = 'Caja'; break;
                      case OrigenPago.MENSAJERO: label = 'Mensajero'; break;
                      case OrigenPago.AJUSTE: label = 'Ajuste'; break;
                      case OrigenPago.FONDO_INICIAL: label = 'Fondo Inicial'; break;
                    }
                    return DropdownMenuItem(value: o, child: Text(label));
                  }).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedOrigen = value);
                    }
                  },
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
                if (montoController.text.isEmpty || selectedSucursal == null) return;
                
                final monto = double.tryParse(montoController.text);
                if (monto == null) return;

                // Normalizar fecha al inicio del día seleccionado
                final fechaNormalizada = DateTime(
                  selectedDate.year,
                  selectedDate.month,
                  selectedDate.day,
                );

                final pagoActualizado = pago.copyWith(
                  sucursalId: selectedSucursal!.id,
                  monto: monto,
                  moneda: selectedSucursal!.monedaBase,
                  origen: selectedOrigen,
                  fecha: fechaNormalizada,
                  updatedAt: DateTime.now(),
                );
                
                await _pagoService.save(pagoActualizado);
                
                // Recalcular estado de ambas sucursales si cambió la sucursal
                if (pago.sucursalId != selectedSucursal!.id) {
                  await _sucursalService.recalcularEstadoSucursal(pago.sucursalId);
                }
                await _sucursalService.recalcularEstadoSucursal(selectedSucursal!.id);
                
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Pago actualizado')),
                  );
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deletePago(PagoSucursal pago) async {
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
      await _pagoService.delete(pago.id);
      await _sucursalService.recalcularEstadoSucursal(pago.sucursalId);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pago eliminado correctamente')),
        );
        _loadData();
      }
    } catch (e) {
      debugPrint('Error al eliminar pago: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al eliminar pago: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<DupResolution<EntregaMensajero>> _resolveEntregaDuplicateForPago({required PagoSucursal pago, required DateTime day, Set<String> ignoredCandidateIds = const {}}) async {
    final allCandidates = await _entregaService.getSucursalCandidatesBySucursalAndDay(sucursalId: pago.sucursalId, day: day);
    final matches = allCandidates.where((e) => (e.monto - pago.monto).abs() <= EntregaMensajeroService.montoTolerance).toList();
    if (matches.isEmpty) return const DupResolution.createAnyway();

    final fresh = matches.where((e) => !ignoredCandidateIds.contains(e.id)).toList();
    if (fresh.isEmpty) return const DupResolution.createAnyway();
    if (!mounted) return const DupResolution.cancel();

    final sucursal = _sucursalesMap[pago.sucursalId];
    return showDialog<DupResolution<EntregaMensajero>>(
      context: context,
      builder: (context) => DuplicateResolutionDialog<EntregaMensajero>(
        title: 'Posible duplicado',
        hint: 'Selecciona un candidato',
        candidates: fresh,
        candidateId: (e) => e.id,
        isCandidateLinked: (e) => e.pagoSucursalId != null && e.pagoSucursalId!.trim().isNotEmpty,
        icon: Icons.store,
        iconColor: AppColors.acumulado,
        titleBuilder: (e) => 'Mensajero: ${e.mensajeroId} • ${e.monto.toStringAsFixed(2)} ${e.monedaSymbol}',
        subtitleBuilder: (e) {
          final shortId = e.id.length <= 8 ? e.id : e.id.substring(e.id.length - 8);
          return [
            'Fecha: ${DateFormat('dd/MM/yyyy').format(e.fecha)} • Hora: ${DateFormat('HH:mm').format(e.fecha)}',
            'Sucursal: ${sucursal?.nombre ?? e.destino}',
            'Origen: ${e.origenRegistro ?? '-'} • Estado: ${e.estadoAplicacionSucursal ?? '-'} • ID: $shortId',
          ];
        },
        onLinkExisting: (selected) async {
          try {
            await _entregaService.vincularEntregaConPagoSucursal(entrega: selected, pago: pago);
            await _sucursalService.recalcularEstadoSucursal(pago.sucursalId);
            await _loadData();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vinculado a la entrega existente')));
          } catch (e) {
            debugPrint('Error vinculando a entrega existente: $e');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo vincular: $e'), backgroundColor: Colors.red));
            rethrow;
          }
        },
      ),
    ).then((v) => v ?? const DupResolution.cancel());
  }
}
