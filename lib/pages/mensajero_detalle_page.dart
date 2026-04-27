import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:contabilidad/pages/mensajero_pdf_preview_page.dart';
import 'package:contabilidad/widgets/duplicate_resolution_dialog.dart';
import 'package:contabilidad/widgets/link_candidate_tile.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

class MensajeroDetallePage extends StatefulWidget {
  final String mensajeroId;
  
  const MensajeroDetallePage({super.key, required this.mensajeroId});

  @override
  State<MensajeroDetallePage> createState() => _MensajeroDetallePageState();
}

class _MensajeroDetallePageState extends State<MensajeroDetallePage> with SingleTickerProviderStateMixin {
  final _mensajeroService = MensajeroService();
  final _entregaService = EntregaMensajeroService();
  final _sucursalService = SucursalService();
  final _pagoSucursalService = PagoSucursalService();
  
  Mensajero? _mensajero;
  List<EntregaMensajero> _todasEntregas = [];
  List<EntregaMensajero> _entregasDelDia = [];
  List<Sucursal> _sucursales = [];
  List<Sucursal> _sucursalesConfiguradas = [];
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();
  late TabController _tabController;

  // Para header financiero (sin guardar en BD; solo UI)
  EstadoVinculado? _estadoVinculado;
  double _balanceApertura = 0.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final mensajero = await _mensajeroService.getById(widget.mensajeroId);
      final todasEntregas = await _entregaService.getByMensajero(widget.mensajeroId);
      final sucursales = await _sucursalService.getAll();

      EstadoVinculado? estadoVinculado;
      double balanceApertura = mensajero?.fondo ?? 0.0;
      if (mensajero?.sucursalVinculadaId != null) {
        final saldoSucursal = await _mensajeroService.calcularSaldoRealSucursal(mensajero!.sucursalVinculadaId!);
        estadoVinculado = CalculosHelper.calcularEstadoVinculado(baseMensajero: mensajero.fondo, saldoRealSucursal: saldoSucursal);
        balanceApertura = estadoVinculado.balanceAjustadoMensajero;
      }
      
      // Filtrar sucursales configuradas
      final sucursalesConfiguradas = sucursales.where((s) => 
        mensajero?.sucursalesConClientes.contains(s.id) ?? false
      ).toList();
      
      // Normalizar el día seleccionado
      final inicioDia = DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
      final finDia = inicioDia.add(const Duration(days: 1));
      
      // Filtrar entregas del día seleccionado
      final entregasDelDia = todasEntregas.where((e) => 
        !e.fecha.isBefore(inicioDia) && e.fecha.isBefore(finDia)
      ).toList();
      
      // Ordenar por fecha descendente
      entregasDelDia.sort((a, b) => b.fecha.compareTo(a.fecha));
      
      setState(() {
        _mensajero = mensajero;
        _todasEntregas = todasEntregas;
        _entregasDelDia = entregasDelDia;
        _sucursales = sucursales;
        _sucursalesConfiguradas = sucursalesConfiguradas;
        _estadoVinculado = estadoVinculado;
        _balanceApertura = balanceApertura;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading mensajero data: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _agregarSucursalConfiguracion() async {
    // Filtrar sucursales que aún no están configuradas
    final sucursalesDisponibles = _sucursales.where((s) => 
      !(_mensajero?.sucursalesConClientes.contains(s.id) ?? false)
    ).toList();
    
    if (sucursalesDisponibles.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Todas las sucursales ya están configuradas')),
      );
      return;
    }
    
    final sucursalId = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Agregar Sucursal'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: sucursalesDisponibles.map((s) => 
                ListTile(
                  title: Text(s.nombre),
                  onTap: () => Navigator.pop(context, s.id),
                )
              ).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );
    
    if (sucursalId != null && _mensajero != null) {
      final nuevoMensajero = _mensajero!.copyWith(
        sucursalesConClientes: [..._mensajero!.sucursalesConClientes, sucursalId],
        updatedAt: DateTime.now(),
      );
      await _mensajeroService.save(nuevoMensajero);
      _loadData();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sucursal agregada')),
        );
      }
    }
  }

  Future<void> _eliminarSucursalConfiguracion(String sucursalId) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Sucursal'),
        content: const Text('¿Eliminar esta sucursal de la configuración?'),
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
    
    if (confirmado == true && _mensajero != null) {
      final nuevaLista = _mensajero!.sucursalesConClientes.where((id) => id != sucursalId).toList();
      final nuevoMensajero = _mensajero!.copyWith(
        sucursalesConClientes: nuevaLista,
        updatedAt: DateTime.now(),
      );
      await _mensajeroService.save(nuevoMensajero);
      _loadData();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sucursal eliminada')),
        );
      }
    }
  }

  Future<void> _mostrarDialogoEntrega({EntregaMensajero? entrega}) async {
    final isEdit = entrega != null;
    
    final destinoController = TextEditingController(text: entrega?.destino ?? '');
    final nombreClienteController = TextEditingController(text: entrega?.nombreCliente ?? '');
    final montoController = TextEditingController(text: entrega?.monto.toString() ?? '');
    TipoDestino tipoSeleccionado = entrega?.tipo ?? TipoDestino.CLIENTE_SUCURSAL;
    MonedaBase monedaSeleccionada = entrega?.moneda ?? MonedaBase.CUP;
    String? sucursalSeleccionada = entrega?.sucursalId;
    String? sucursalDestinoId = tipoSeleccionado == TipoDestino.SUCURSAL ? entrega?.sucursalId : null;
    
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(isEdit ? 'Editar Entrega' : 'Nueva Entrega'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Tipo de destino
                DropdownButtonFormField<TipoDestino>(
                  value: tipoSeleccionado,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de Pago',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    TipoDestino.CLIENTE_SUCURSAL,
                    TipoDestino.SUCURSAL,
                    TipoDestino.CLIENTE,
                  ].map((tipo) => DropdownMenuItem(
                    value: tipo,
                    child: Text(
                      tipo == TipoDestino.SUCURSAL 
                        ? 'A Sucursal' 
                        : tipo == TipoDestino.CLIENTE
                          ? 'A Otros'
                          : 'A Cliente de Sucursal'
                    ),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() {
                        tipoSeleccionado = value;
                        if (value == TipoDestino.SUCURSAL && _sucursales.isNotEmpty) {
                          sucursalDestinoId = _sucursales.first.id;
                          destinoController.text = _sucursales.first.nombre;
                        }
                        if (value == TipoDestino.CLIENTE_SUCURSAL && _sucursalesConfiguradas.isNotEmpty) {
                          sucursalSeleccionada = _sucursalesConfiguradas.first.id;
                        }
                      });
                    }
                  },
                ),
                const SizedBox(height: 16),
                
                // Destino según tipo
                if (tipoSeleccionado == TipoDestino.SUCURSAL)
                  DropdownButtonFormField<String>(
                    value: sucursalDestinoId,
                    decoration: const InputDecoration(
                      labelText: 'Sucursal',
                      border: OutlineInputBorder(),
                    ),
                    items: _sucursales.map((s) => DropdownMenuItem(value: s.id, child: Text(s.nombre))).toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      final suc = _sucursales.firstWhere((s) => s.id == value);
                      destinoController.text = suc.nombre;
                      setDialogState(() => sucursalDestinoId = value);
                    },
                  )
                else if (tipoSeleccionado == TipoDestino.CLIENTE)
                  TextField(
                    controller: destinoController,
                    decoration: const InputDecoration(
                      labelText: 'Nombre',
                      border: OutlineInputBorder(),
                      helperText: 'Nombre de la persona a quien se le entregó',
                    ),
                  )
                else ...[
                  // Para CLIENTE_SUCURSAL: Seleccionar sucursal
                  DropdownButtonFormField<String>(
                    value: sucursalSeleccionada,
                    decoration: const InputDecoration(
                      labelText: 'Sucursal',
                      border: OutlineInputBorder(),
                      helperText: 'Sucursal a la que pertenece el cliente',
                    ),
                    items: _sucursalesConfiguradas.map((s) => DropdownMenuItem(
                      value: s.id,
                      child: Text(s.nombre),
                    )).toList(),
                    onChanged: (value) {
                      setDialogState(() => sucursalSeleccionada = value);
                    },
                  ),
                  const SizedBox(height: 16),
                  // Nombre del cliente
                  TextField(
                    controller: nombreClienteController,
                    decoration: const InputDecoration(
                      labelText: 'Nombre del Cliente',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                
                // Moneda
                DropdownButtonFormField<MonedaBase>(
                  value: monedaSeleccionada,
                  decoration: const InputDecoration(
                    labelText: 'Moneda',
                    border: OutlineInputBorder(),
                  ),
                  items: MonedaBase.values.map((moneda) => DropdownMenuItem(
                    value: moneda,
                    child: Text(moneda == MonedaBase.CUP ? 'CUP' : 'USD'),
                  )).toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => monedaSeleccionada = value);
                    }
                  },
                ),
                const SizedBox(height: 16),
                
                // Monto
                TextField(
                  controller: montoController,
                  decoration: const InputDecoration(
                    labelText: 'Monto',
                    border: OutlineInputBorder(),
                    prefixText: '\$ ',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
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
              onPressed: () {
                final montoText = montoController.text.trim();
                
                // Validar según tipo
                if (tipoSeleccionado == TipoDestino.CLIENTE_SUCURSAL) {
                  if (sucursalSeleccionada == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Selecciona una sucursal')),
                    );
                    return;
                  }
                  if (nombreClienteController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Ingresa el nombre del cliente')),
                    );
                    return;
                  }
                } else if (tipoSeleccionado == TipoDestino.SUCURSAL) {
                  if (sucursalDestinoId == null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Selecciona una sucursal')),
                    );
                    return;
                  }
                } else {
                  if (destinoController.text.trim().isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Completa el destino')),
                    );
                    return;
                  }
                }
                
                if (montoText.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ingresa el monto')),
                  );
                  return;
                }
                
                final monto = double.tryParse(montoText);
                if (monto == null || monto <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Monto inválido')),
                  );
                  return;
                }
                
                // Determinar destino para guardar
                String destinoFinal;
                if (tipoSeleccionado == TipoDestino.CLIENTE_SUCURSAL) {
                  final sucursal = _sucursales.firstWhere((s) => s.id == sucursalSeleccionada);
                  destinoFinal = sucursal.nombre;
                } else if (tipoSeleccionado == TipoDestino.SUCURSAL) {
                  final sucursal = _sucursales.firstWhere((s) => s.id == sucursalDestinoId);
                  destinoFinal = sucursal.nombre;
                } else {
                  destinoFinal = destinoController.text.trim();
                }
                
                Navigator.pop(context, {
                  'destino': destinoFinal,
                  'tipo': tipoSeleccionado,
                  'moneda': monedaSeleccionada,
                  'monto': monto,
                  'sucursalId': tipoSeleccionado == TipoDestino.SUCURSAL ? sucursalDestinoId : sucursalSeleccionada,
                  'nombreCliente': tipoSeleccionado == TipoDestino.CLIENTE_SUCURSAL 
                    ? nombreClienteController.text.trim() 
                    : null,
                });
              },
              child: Text(isEdit ? 'Guardar' : 'Crear'),
            ),
          ],
        ),
      ),
    );
    
    if (result != null) {
      // IMPORTANTE:
      // La fecha efectiva de la entrega (campo `fecha`) debe corresponder al día
      // que el usuario está viendo en el selector ("jueves", "viernes", etc.).
      // Si usamos DateTime.now() aquí, la entrega se listará en el día actual.
      final now = DateTime.now();
      final fechaSeleccionadaConHora = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        now.hour,
        now.minute,
        now.second,
        now.millisecond,
        now.microsecond,
      );

      final nuevaEntrega = EntregaMensajero(
        id: entrega?.id ?? const Uuid().v4(),
        mensajeroId: widget.mensajeroId,
        destino: result['destino'],
        tipo: result['tipo'],
        moneda: result['moneda'],
        monto: result['monto'],
        sucursalId: result['sucursalId'],
        nombreCliente: result['nombreCliente'],
        // Sistema híbrido (solo SUCURSAL): inicia PENDIENTE hasta que se vincule.
        pagoSucursalId: entrega?.pagoSucursalId,
        estadoAplicacionSucursal: (result['tipo'] == TipoDestino.SUCURSAL)
            ? (entrega?.estadoAplicacionSucursal ?? 'PENDIENTE')
            : entrega?.estadoAplicacionSucursal,
        origenRegistro: (result['tipo'] == TipoDestino.SUCURSAL)
            ? (entrega?.origenRegistro ?? 'MENSAJERIA')
            : entrega?.origenRegistro,
        // En edición, conservar la fecha original.
        // En creación, usar el día seleccionado en la UI.
        fecha: entrega?.fecha ?? fechaSeleccionadaConHora,
        createdAt: entrega?.createdAt ?? now,
        updatedAt: DateTime.now(),
      );
      
      await _entregaService.save(nuevaEntrega);
      
      // Recargar desde Firestore y esperar a que termine
      await _loadData();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEdit ? 'Entrega actualizada' : 'Entrega creada')),
        );
      }
    }
  }

  Future<void> _eliminarEntrega(EntregaMensajero entrega) async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Entrega'),
        content: Text('¿Eliminar entrega de ${entrega.monto} ${entrega.monedaSymbol}?'),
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
    
    if (confirmado == true) {
      await _entregaService.delete(entrega.id);
      _loadData();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Entrega eliminada')),
        );
      }
    }
  }

  Future<void> _showVincularPagoSucursalDialog(EntregaMensajero entrega) async {
    // Guard estricto: el sistema híbrido solo aplica a entregas tipo SUCURSAL
    // que participan explícitamente (campo presente) o ya están vinculadas.
    final participates = entrega.estadoAplicacionSucursal != null || (entrega.pagoSucursalId != null && entrega.pagoSucursalId!.trim().isNotEmpty);
    if (entrega.tipo != TipoDestino.SUCURSAL || !participates) return;
    final sid = entrega.sucursalId;
    if (sid == null || sid.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta entrega no tiene sucursalId y no se puede vincular')),
      );
      return;
    }

    if (entrega.pagoSucursalId != null && entrega.pagoSucursalId!.trim().isNotEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Esta entrega ya está vinculada a un pago')),
      );
      return;
    }

    final pagos = await _pagoSucursalService.getMensajeroCandidatesBySucursalAndDay(
      sucursalId: sid,
      day: entrega.fecha,
    );

    if (!mounted) return;

    final selectedPago = await showDialog<PagoSucursal>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return AlertDialog(
          title: const Text('Vincular entrega a pago'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pagos.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text('No hay pagos de mensajero para esa sucursal en ese día.'),
                  )
                else
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: pagos.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final p = pagos[index];
                        final isAlreadyLinked = (p.entregaMensajeroId != null && p.entregaMensajeroId!.trim().isNotEmpty);
                        final shortId = p.id.length <= 8 ? p.id : p.id.substring(p.id.length - 8);
                        final sucursal = _sucursales.firstWhere(
                          (s) => s.id == p.sucursalId,
                          orElse: () => Sucursal(id: p.sucursalId, nombre: 'Sucursal', monedaBase: p.moneda, createdAt: DateTime.now(), updatedAt: DateTime.now()),
                        );

                        return LinkCandidateTile(
                          icon: Icons.payment,
                          iconColor: AppColors.fondo,
                          title: '${p.monto.toStringAsFixed(2)} ${p.moneda == MonedaBase.CUP ? 'CUP' : 'USD'}',
                          subtitles: [
                            'Fecha: ${DateFormat('dd/MM/yyyy').format(p.fecha)} • Hora: ${DateFormat('HH:mm').format(p.fecha)}',
                            'Sucursal: ${sucursal.nombre}',
                            'Origen: ${p.origenString} • Estado: ${p.estadoAplicacionSucursal ?? '-'} • ID: $shortId',
                          ],
                          badgeText: isAlreadyLinked ? 'YA VINCULADO' : null,
                          enabled: !isAlreadyLinked,
                          onTap: () => Navigator.pop(context, p),
                        );
                      },
                    ),
                  ),
                if (pagos.isNotEmpty) const SizedBox(height: 12),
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
                          'Si no encuentras el pago, puedes crearlo aquí mismo (con verificación anti-duplicado).',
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
            TextButton(
              onPressed: () async {
                // Dejar explícitamente en PENDIENTE (sin crear ni vincular).
                try {
                  final updated = entrega.copyWith(estadoAplicacionSucursal: 'PENDIENTE', origenRegistro: entrega.origenRegistro ?? 'MENSAJERIA', updatedAt: DateTime.now());
                  await _entregaService.save(updated);
                  if (!mounted) return;
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Marcado como pendiente')));
                  _loadData();
                } catch (e) {
                  debugPrint('Error dejando entrega pendiente: $e');
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo marcar pendiente: $e'), backgroundColor: Colors.red));
                }
              },
              child: const Text('Dejar pendiente'),
            ),
            FilledButton.icon(
              onPressed: () async {
                final createdOrLinked = await _crearPagoSucursalDesdeEntrega(entrega);
                if (!mounted) return;
                if (createdOrLinked == null) return;
                Navigator.pop(context, createdOrLinked);
              },
              icon: const Icon(Icons.add),
              label: const Text('Crear pago'),
            ),
          ],
        );
      },
    );

    if (selectedPago == null) return;

    try {
      await _entregaService.vincularEntregaConPagoSucursal(entrega: entrega, pago: selectedPago);
      await _sucursalService.recalcularEstadoSucursal(sid);
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vinculado correctamente')));
    } catch (e) {
      debugPrint('Error vinculando entrega->pago: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo vincular: $e'), backgroundColor: Colors.red),
      );
    }
  }

  Future<PagoSucursal?> _crearPagoSucursalDesdeEntrega(EntregaMensajero entrega) async {
    final participates = entrega.estadoAplicacionSucursal != null || (entrega.pagoSucursalId != null && entrega.pagoSucursalId!.trim().isNotEmpty);
    if (entrega.tipo != TipoDestino.SUCURSAL || !participates) return null;
    final sid = entrega.sucursalId;
    if (sid == null || sid.trim().isEmpty) return null;

    final sucursal = _sucursales.where((s) => s.id == sid).cast<Sucursal?>().firstWhere((s) => s != null, orElse: () => null);
    if (sucursal == null) {
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se encontró la sucursal para esta entrega'), backgroundColor: Colors.red));
      return null;
    }

    final day = DateTime(entrega.fecha.year, entrega.fecha.month, entrega.fecha.day);
    var ignoredCandidateIds = <String>{};

    // 1) Verificación anti-duplicado inicial (popup con 3 opciones)
    final dupeAction1 = await _resolvePagoDuplicateForEntrega(entrega: entrega, sid: sid, day: day);
    if (dupeAction1 is DupResolutionCancel) return null;
    if (dupeAction1 is DupResolutionLinkExisting<PagoSucursal>) return dupeAction1.selected;
    if (dupeAction1 is DupResolutionCreateAnyway<PagoSucursal>) {
      ignoredCandidateIds.addAll(dupeAction1.ignoredCandidateIds);
    }

    // Si el usuario eligió “Crear nuevo de todas formas” en el popup de duplicados,
    // NO debemos mostrar el diálogo “Crear pendiente / Crear y vincular”. Debe ir directo a crear+vincular.
    final forcedLink = ignoredCandidateIds.isNotEmpty;

    if (!mounted) return null;
    final action = forcedLink
        ? 'VINCULAR'
        : await showDialog<String>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Crear pago de sucursal'),
              content: Text(
                'Se creará un PagoSucursal (origen: Mensajero) por ${entrega.monto.toStringAsFixed(2)} ${sucursal.monedaBase == MonedaBase.CUP ? 'CUP' : 'USD'} para ${sucursal.nombre} el día ${DateFormat('dd/MM/yyyy').format(entrega.fecha)}.',
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
                TextButton(onPressed: () => Navigator.pop(context, 'PENDIENTE'), child: const Text('Crear pendiente')),
                FilledButton(onPressed: () => Navigator.pop(context, 'VINCULAR'), child: const Text('Crear y vincular')),
              ],
            ),
          );
    if (action == null) return null;

    // 2) Segunda verificación anti-duplicado justo antes de crear
    final dupeAction2 = await _resolvePagoDuplicateForEntrega(entrega: entrega, sid: sid, day: day, ignoredCandidateIds: ignoredCandidateIds);
    if (dupeAction2 is DupResolutionCancel) return null;
    if (dupeAction2 is DupResolutionLinkExisting<PagoSucursal>) return dupeAction2.selected;
    if (dupeAction2 is DupResolutionCreateAnyway<PagoSucursal>) {
      ignoredCandidateIds.addAll(dupeAction2.ignoredCandidateIds);
    }

    final now = DateTime.now();
    final pago = PagoSucursal(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      sucursalId: sid,
      monto: entrega.monto,
      moneda: sucursal.monedaBase,
      origen: OrigenPago.MENSAJERO,
      fecha: entrega.fecha,
      entregaMensajeroId: null,
      estadoAplicacionSucursal: action == 'PENDIENTE' ? 'PENDIENTE' : 'VINCULADO',
      origenRegistro: 'MENSAJERIA',
      createdAt: now,
      updatedAt: now,
    );

    try {
      await _pagoSucursalService.save(pago);
      if (action == 'VINCULAR') {
        await _entregaService.vincularEntregaConPagoSucursal(entrega: entrega, pago: pago);
      } else {
        // asegurar estado explícito en entrega cuando se decide dejar pendiente desde aquí
        final updatedEntrega = entrega.copyWith(estadoAplicacionSucursal: 'PENDIENTE', origenRegistro: entrega.origenRegistro ?? 'MENSAJERIA', updatedAt: DateTime.now());
        await _entregaService.save(updatedEntrega);
      }
      await _sucursalService.recalcularEstadoSucursal(sid);
      await _loadData();
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(action == 'VINCULAR' ? 'Pago creado y vinculado' : 'Pago creado como pendiente')),
      );
      return pago;
    } catch (e) {
      debugPrint('Error creando pago desde entrega: $e');
      if (!mounted) return null;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo crear: $e'), backgroundColor: Colors.red));
      return null;
    }
  }

  Future<DupResolution<PagoSucursal>> _resolvePagoDuplicateForEntrega({required EntregaMensajero entrega, required String sid, required DateTime day, Set<String> ignoredCandidateIds = const {}}) async {
    final allCandidates = await _pagoSucursalService.getMensajeroCandidatesBySucursalAndDay(sucursalId: sid, day: day);
    final matches = allCandidates.where((p) => (p.monto - entrega.monto).abs() <= PagoSucursalService.montoTolerance).toList();
    if (matches.isEmpty) return const DupResolution.createAnyway();

    // Si el usuario ya eligió "Crear nuevo de todas formas" para estos mismos candidatos,
    // no volver a mostrar el popup a menos que aparezca un candidato con ID nuevo.
    final fresh = matches.where((p) => !ignoredCandidateIds.contains(p.id)).toList();
    if (fresh.isEmpty) return const DupResolution.createAnyway();
    if (!mounted) return const DupResolution.cancel();

    final sucursal = _sucursales.where((s) => s.id == sid).cast<Sucursal?>().firstWhere((s) => s != null, orElse: () => null);
    return showDialog<DupResolution<PagoSucursal>>(
      context: context,
      builder: (context) => DuplicateResolutionDialog<PagoSucursal>(
        title: 'Posible duplicado',
        hint: 'Selecciona un candidato',
        candidates: fresh,
        candidateId: (p) => p.id,
        isCandidateLinked: (p) => p.entregaMensajeroId != null && p.entregaMensajeroId!.trim().isNotEmpty,
        icon: Icons.payments,
        iconColor: AppColors.acumulado,
        titleBuilder: (p) => 'Monto: ${p.monto.toStringAsFixed(2)} ${p.moneda == MonedaBase.CUP ? 'CUP' : 'USD'}',
        subtitleBuilder: (p) {
          final shortId = p.id.length <= 8 ? p.id : p.id.substring(p.id.length - 8);
          return [
            'Fecha: ${DateFormat('dd/MM/yyyy').format(p.fecha)} • Hora: ${DateFormat('HH:mm').format(p.fecha)}',
            'Sucursal: ${sucursal?.nombre ?? sid}',
            'Origen: ${p.origenRegistro ?? '-'} • Estado: ${p.estadoAplicacionSucursal ?? '-'} • ID: $shortId',
          ];
        },
        onLinkExisting: (selected) async {
          try {
            await _entregaService.vincularEntregaConPagoSucursal(entrega: entrega, pago: selected);
            await _sucursalService.recalcularEstadoSucursal(sid);
            await _loadData();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vinculado al pago existente')));
          } catch (e) {
            debugPrint('Error vinculando a pago existente: $e');
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo vincular: $e'), backgroundColor: Colors.red));
            rethrow;
          }
        },
      ),
    ).then((v) => v ?? const DupResolution.cancel());
  }

  Map<String, double> _calcularTotales() {
    double totalCUP = 0;
    double totalUSD = 0;
    
    for (var entrega in _entregasDelDia) {
      if (entrega.moneda == MonedaBase.CUP) {
        totalCUP += entrega.monto;
      } else {
        totalUSD += entrega.monto;
      }
    }
    
    return {'CUP': totalCUP, 'USD': totalUSD};
  }

  String _getTipoText(TipoDestino tipo) {
    switch (tipo) {
      case TipoDestino.SUCURSAL:
        return 'Sucursal';
      case TipoDestino.CLIENTE:
        return 'Otros';
      case TipoDestino.CLIENTE_SUCURSAL:
        return 'Cliente de Sucursal';
    }
  }

  Color _getTipoColor(TipoDestino tipo) {
    switch (tipo) {
      case TipoDestino.SUCURSAL:
        return AppColors.acumulado;
      case TipoDestino.CLIENTE:
        return Colors.orange;
      case TipoDestino.CLIENTE_SUCURSAL:
        return Colors.purple;
    }
  }

  IconData _getTipoIcon(TipoDestino tipo) {
    switch (tipo) {
      case TipoDestino.SUCURSAL:
        return Icons.store;
      case TipoDestino.CLIENTE:
        return Icons.person;
      case TipoDestino.CLIENTE_SUCURSAL:
        return Icons.business;
    }
  }

  Widget _buildEntregasTab() {
    final totales = _calcularTotales();
    final formatCurrency = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

    final cantidadEntregas = _entregasDelDia.length;
    final totalComision = cantidadEntregas * CalculosHelper.COMISION_POR_ENTREGA;
    final totalEntregadoCUP = totales['CUP'] ?? 0.0;
    final totalEntregadoUSD = totales['USD'] ?? 0.0;
    final balanceCierre = _balanceApertura - totalEntregadoCUP - totalComision;
    
    return Column(
      children: [
        // Header con selector de fecha y totales
        Container(
          color: AppColors.acumuladoLight,
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              // Selector de fecha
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
                          lastDate: DateTime(2030),
                        );
                        if (date != null) {
                          setState(() => _selectedDate = date);
                          _loadData();
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          DateFormat('EEEE, d MMMM yyyy', 'es').format(_selectedDate),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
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
              const SizedBox(height: 16),

              // Grid 2x3 (compacto)
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.9,
                children: [
                  _HeaderMetricTile(label: 'CUP', value: formatCurrency.format(totalEntregadoCUP), valueSuffix: 'CUP', icon: Icons.payments, iconColor: AppColors.acumulado),
                  _HeaderMetricTile(label: 'Comisión', value: formatCurrency.format(totalComision), valueSuffix: 'CUP', icon: Icons.percent, iconColor: AppColors.pendiente),
                  _HeaderMetricTile(label: 'Balance Cierre', value: formatCurrency.format(balanceCierre), valueSuffix: 'CUP', icon: Icons.account_balance_wallet, iconColor: balanceCierre >= 0 ? Colors.green : Colors.red),
                  _HeaderMetricTile(label: 'Balance Apertura', value: formatCurrency.format(_balanceApertura), valueSuffix: 'CUP', icon: Icons.wallet, iconColor: _estadoVinculado != null ? AppColors.alerta : Colors.black87),
                  _HeaderMetricTile(label: 'Entregas', value: '$cantidadEntregas', icon: Icons.local_shipping, iconColor: AppColors.acumulado),
                  _HeaderMetricTile(label: 'USD', value: formatCurrency.format(totalEntregadoUSD), valueSuffix: 'USD', icon: Icons.attach_money, iconColor: AppColors.acumulado),
                ],
              ),
            ],
          ),
        ),
        
        // Lista de entregas
        Expanded(
          child: _entregasDelDia.isEmpty
            ? const Center(
                child: Text(
                  'No hay entregas para este día',
                  style: TextStyle(color: Colors.grey),
                ),
              )
            : ListView.builder(
                itemCount: _entregasDelDia.length,
                itemBuilder: (context, index) {
                  final entrega = _entregasDelDia[index];
                  final hybridEnabled = entrega.tipo == TipoDestino.SUCURSAL && (entrega.estadoAplicacionSucursal != null || (entrega.pagoSucursalId != null && entrega.pagoSucursalId!.trim().isNotEmpty));
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _getTipoColor(entrega.tipo),
                        child: Icon(
                          _getTipoIcon(entrega.tipo),
                          color: Colors.white,
                        ),
                      ),
                      title: Text(
                        entrega.tipo == TipoDestino.CLIENTE_SUCURSAL 
                          ? entrega.nombreCliente ?? 'Cliente' 
                          : entrega.destino
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${_getTipoText(entrega.tipo)} • ${DateFormat('HH:mm').format(entrega.fecha)}'),
                          if (entrega.tipo == TipoDestino.CLIENTE_SUCURSAL)
                            Text(
                              'Sucursal: ${entrega.destino}',
                              style: const TextStyle(fontSize: 11, color: Colors.grey),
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
                                formatCurrency.format(entrega.monto),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                entrega.monedaSymbol,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                          PopupMenuButton<String>(
                            onSelected: (value) {
                              if (value == 'edit') {
                                _mostrarDialogoEntrega(entrega: entrega);
                              } else if (value == 'link') {
                                _showVincularPagoSucursalDialog(entrega);
                              } else if (value == 'delete') {
                                _eliminarEntrega(entrega);
                              }
                            },
                            itemBuilder: (context) => [
                              if (hybridEnabled)
                                const PopupMenuItem(
                                  value: 'link',
                                  child: Row(
                                    children: [
                                      Icon(Icons.link, size: 20),
                                      SizedBox(width: 8),
                                      Text('Vincular pago sucursal'),
                                    ],
                                  ),
                                ),
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(
                                  children: [
                                    Icon(Icons.edit, size: 20),
                                    SizedBox(width: 8),
                                    Text('Editar'),
                                  ],
                                ),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(
                                  children: [
                                    Icon(Icons.delete, size: 20, color: Colors.red),
                                    SizedBox(width: 8),
                                    Text('Eliminar', style: TextStyle(color: Colors.red)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
        ),
      ],
    );
  }

  Widget _buildConfiguracionTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.acumuladoLight,
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'Sucursales con Clientes',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle),
                onPressed: _agregarSucursalConfiguracion,
                tooltip: 'Agregar Sucursal',
              ),
            ],
          ),
        ),
        Expanded(
          child: _sucursalesConfiguradas.isEmpty
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.store_outlined, size: 64, color: Colors.grey),
                    SizedBox(height: 16),
                    Text(
                      'No hay sucursales configuradas',
                      style: TextStyle(color: Colors.grey),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Presiona + para agregar una sucursal',
                      style: TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ],
                ),
              )
            : ListView.builder(
                itemCount: _sucursalesConfiguradas.length,
                itemBuilder: (context, index) {
                  final sucursal = _sucursalesConfiguradas[index];
                  return Card(
                    margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: ListTile(
                      leading: const CircleAvatar(
                        backgroundColor: AppColors.acumulado,
                        child: Icon(Icons.store, color: Colors.white),
                      ),
                      title: Text(sucursal.nombre),
                      subtitle: Text('Moneda: ${sucursal.monedaBase == MonedaBase.CUP ? 'CUP' : 'USD'}'),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => _eliminarSucursalConfiguracion(sucursal.id),
                      ),
                    ),
                  );
                },
              ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.blue.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, color: Colors.blue),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Estas son las sucursales a las que el mensajero paga clientes. Los pagos se mostrarán en el detalle de cada sucursal.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    
    if (_mensajero == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Error')),
        body: const Center(child: Text('Mensajero no encontrado')),
      );
    }
    
    return Scaffold(
      appBar: AppBar(
        title: Text(_mensajero!.nombre),
        actions: [
          if (_entregasDelDia.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              onPressed: () {
                final totales = _calcularTotales();
                final totalCUP = totales['CUP'] ?? 0.0;
                final totalUSD = totales['USD'] ?? 0.0;
                final totalComision = _entregasDelDia.length * CalculosHelper.COMISION_POR_ENTREGA;

                final args = MensajeroPdfPreviewArgs(
                  mensajeroNombre: _mensajero!.nombre,
                  fecha: _selectedDate,
                  entregasDelDia: List<EntregaMensajero>.from(_entregasDelDia),
                  balanceApertura: _balanceApertura,
                  totalEntregadoCUP: totalCUP,
                  totalComisionCUP: totalComision,
                  totalEntregadoUSD: totalUSD,
                );

                context.push('/mensajeros/${_mensajero!.id}/pdf', extra: args);
              },
              tooltip: 'Generar PDF',
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Entregas del Día'),
            Tab(text: 'Configuración'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildEntregasTab(),
          _buildConfiguracionTab(),
        ],
      ),
      floatingActionButton: _tabController.index == 0
        ? FloatingActionButton.extended(
            onPressed: () => _mostrarDialogoEntrega(),
            icon: const Icon(Icons.add),
            label: const Text('Nueva Entrega'),
          )
        : null,
    );
  }
}

class _HeaderMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String? valueSuffix;
  final IconData icon;
  final Color iconColor;

  const _HeaderMetricTile({required this.label, required this.value, this.valueSuffix, required this.icon, required this.iconColor});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: iconColor),
                const SizedBox(width: 6),
                Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.textStyles.labelSmall?.copyWith(color: Colors.grey.shade700))),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.textStyles.titleMedium?.bold)),
                if (valueSuffix != null) ...[
                  const SizedBox(width: 6),
                  Text(valueSuffix!, style: context.textStyles.labelSmall?.copyWith(color: Colors.grey.shade700)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
