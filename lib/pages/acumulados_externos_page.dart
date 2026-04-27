import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/services/acumulado_externo_service.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

class AcumuladosExternosPage extends StatefulWidget {
  const AcumuladosExternosPage({super.key});

  @override
  State<AcumuladosExternosPage> createState() => _AcumuladosExternosPageState();
}

class _AcumuladosExternosPageState extends State<AcumuladosExternosPage> {
  final _service = AcumuladoExternoService();
  List<AcumuladoExterno> _acumulados = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final acumulados = await _service.getAll();
      setState(() => _acumulados = acumulados);
    } catch (e) {
      debugPrint('Error loading acumulados: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Acumulados Externos', style: context.textStyles.titleLarge?.bold),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _loadData,
            child: _acumulados.isEmpty
              ? _buildEmptyState()
              : _buildAcumuladosList(),
          ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _crearAcumulado,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Acumulado'),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      padding: AppSpacing.paddingLg,
      children: [
        const SizedBox(height: 60),
        Icon(Icons.savings_outlined, size: 80, color: Colors.grey.withValues(alpha: 0.3)),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Sin acumulados externos',
          textAlign: TextAlign.center,
          style: context.textStyles.titleMedium?.withColor(Colors.grey),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Crea un acumulado externo para registrar y comparar movimientos manuales con el sistema',
          textAlign: TextAlign.center,
          style: context.textStyles.bodySmall?.withColor(Colors.grey),
        ),
      ],
    );
  }

  Widget _buildAcumuladosList() {
    return ListView.builder(
      padding: AppSpacing.paddingMd,
      itemCount: _acumulados.length,
      itemBuilder: (context, index) {
        final acumulado = _acumulados[index];
        return Card(
          margin: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: acumulado.activo ? AppColors.acumulado : Colors.grey,
              child: Icon(
                Icons.account_balance_wallet,
                color: Colors.white,
              ),
            ),
            title: Text(
              acumulado.nombre,
              style: context.textStyles.bodyLarge?.semiBold,
            ),
            subtitle: acumulado.metodoEnvioId != null
              ? Text('Vinculado a método de envío', style: context.textStyles.bodySmall)
              : Text('Sin vínculo', style: context.textStyles.bodySmall?.withColor(Colors.grey)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!acumulado.activo)
                  Chip(
                    label: Text('Inactivo', style: context.textStyles.bodySmall),
                    backgroundColor: Colors.grey.withValues(alpha: 0.2),
                    padding: EdgeInsets.zero,
                  ),
                PopupMenuButton<String>(
                  tooltip: 'Opciones',
                  onSelected: (value) async {
                    switch (value) {
                      case 'editar':
                        await _editarAcumulado(acumulado);
                        break;
                      case 'toggle':
                        await _toggleActivo(acumulado);
                        break;
                      case 'eliminar':
                        await _eliminarAcumulado(acumulado);
                        break;
                    }
                  },
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: 'editar', child: Text('✏️ Editar')),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(acumulado.activo ? '🚫 Desactivar' : '✅ Activar'),
                    ),
                    const PopupMenuItem(value: 'eliminar', child: Text('🗑️ Eliminar')),
                  ],
                ),
                const Icon(Icons.chevron_right),
              ],
            ),
            onTap: () => context.push('/acumulados-externos/${acumulado.id}'),
            onLongPress: () => _mostrarOpciones(acumulado),
          ),
        );
      },
    );
  }

  Future<void> _crearAcumulado() async {
    final result = await showDialog<AcumuladoExterno>(
      context: context,
      builder: (context) => const _AcumuladoDialog(),
    );
    
    if (result != null) {
      try {
        await _service.createAcumulado(result);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Acumulado creado exitosamente'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Error al crear: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _mostrarOpciones(AcumuladoExterno acumulado) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Editar'),
              onTap: () => Navigator.pop(context, 'editar'),
            ),
            ListTile(
              leading: Icon(
                acumulado.activo ? Icons.visibility_off : Icons.visibility,
              ),
              title: Text(acumulado.activo ? 'Desactivar' : 'Activar'),
              onTap: () => Navigator.pop(context, 'toggle'),
            ),
            ListTile(
              leading: const Icon(Icons.delete, color: AppColors.alerta),
              title: Text('Eliminar', style: TextStyle(color: AppColors.alerta)),
              onTap: () => Navigator.pop(context, 'eliminar'),
            ),
          ],
        ),
      ),
    );
    
    if (result == 'editar') {
      await _editarAcumulado(acumulado);
    } else if (result == 'toggle') {
      await _toggleActivo(acumulado);
    } else if (result == 'eliminar') {
      await _eliminarAcumulado(acumulado);
    }
  }

  Future<void> _editarAcumulado(AcumuladoExterno acumulado) async {
    final result = await showDialog<AcumuladoExterno>(
      context: context,
      builder: (context) => _AcumuladoDialog(acumulado: acumulado),
    );
    
    if (result != null) {
      try {
        await _service.updateAcumulado(result);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Acumulado actualizado exitosamente'),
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

  Future<void> _toggleActivo(AcumuladoExterno acumulado) async {
    try {
      await _service.updateAcumulado(acumulado.copyWith(activo: !acumulado.activo));
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(acumulado.activo ? 'Acumulado desactivado' : 'Acumulado activado'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _eliminarAcumulado(AcumuladoExterno acumulado) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar eliminación'),
        content: Text(
          '¿Eliminar "${acumulado.nombre}"?\n\nSe eliminarán también todos los movimientos asociados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    
    if (confirmar == true) {
      try {
        await _service.deleteAcumulado(acumulado.id);
        _loadData();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Acumulado eliminado'),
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

class _AcumuladoDialog extends StatefulWidget {
  final AcumuladoExterno? acumulado;
  
  const _AcumuladoDialog({this.acumulado});

  @override
  State<_AcumuladoDialog> createState() => _AcumuladoDialogState();
}

class _AcumuladoDialogState extends State<_AcumuladoDialog> {
  final _nombreController = TextEditingController();
  final _fondoInicialController = TextEditingController();
  final _metodoEnvioService = MetodoEnvioService();
  final _formKey = GlobalKey<FormState>();
  
  String? _metodoEnvioId;
  List<MetodoEnvio> _metodos = [];
  bool _isLoadingMetodos = true;

  @override
  void initState() {
    super.initState();
    if (widget.acumulado != null) {
      _nombreController.text = widget.acumulado!.nombre;
      _metodoEnvioId = widget.acumulado!.metodoEnvioId;
      _fondoInicialController.text = widget.acumulado!.fondoInicial.toString();
    } else {
      _fondoInicialController.text = '0.0';
    }
    _loadMetodos();
  }

  Future<void> _loadMetodos() async {
    try {
      final metodos = await _metodoEnvioService.getAll(soloActivos: true);
      setState(() {
        _metodos = metodos;
        _isLoadingMetodos = false;
      });
    } catch (e) {
      debugPrint('Error loading métodos: $e');
      setState(() => _isLoadingMetodos = false);
    }
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _fondoInicialController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.acumulado == null ? 'Nuevo Acumulado' : 'Editar Acumulado'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextFormField(
                controller: _nombreController,
                decoration: const InputDecoration(
                  labelText: 'Nombre *',
                  hintText: 'México, Canadá, IBAN, etc.',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'El nombre es requerido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _fondoInicialController,
                decoration: const InputDecoration(
                  labelText: 'Fondo inicial',
                  prefixText: '\$ ',
                  hintText: '0.00',
                  border: OutlineInputBorder(),
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
                ],
                validator: (value) {
                  if (value == null || value.trim().isEmpty) return null;
                  final parsed = double.tryParse(value.trim());
                  if (parsed == null) return 'Número inválido';
                  if (parsed < 0) return 'No puede ser negativo';
                  return null;
                },
              ),
              const SizedBox(height: 16),
              Text('Vínculo con método de envío', style: context.textStyles.bodySmall),
              const SizedBox(height: 8),
              _isLoadingMetodos
                ? const Center(child: CircularProgressIndicator())
                : DropdownButtonFormField<String?>(
                    value: _metodoEnvioId,
                    decoration: const InputDecoration(
                      hintText: 'Opcional',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sin vínculo'),
                      ),
                      ..._metodos.map((metodo) => DropdownMenuItem(
                        value: metodo.id,
                        child: Text(metodo.nombre),
                      )),
                    ],
                    onChanged: (value) => setState(() => _metodoEnvioId = value),
                  ),
              const SizedBox(height: 8),
              Text(
                'El vínculo permite comparar automáticamente los movimientos manuales con las transacciones del sistema',
                style: context.textStyles.bodySmall?.withColor(Colors.grey),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardar,
          child: Text(widget.acumulado == null ? 'Crear' : 'Guardar'),
        ),
      ],
    );
  }

  void _guardar() {
    if (!_formKey.currentState!.validate()) return;

    final fondoInicial = double.tryParse(_fondoInicialController.text.trim()) ?? 0.0;
    
    final acumulado = AcumuladoExterno(
      id: widget.acumulado?.id ?? '',
      nombre: _nombreController.text.trim(),
      metodoEnvioId: _metodoEnvioId,
      fondoInicial: fondoInicial,
      activo: widget.acumulado?.activo ?? true,
      createdAt: widget.acumulado?.createdAt ?? DateTime.now(),
      updatedAt: DateTime.now(),
    );
    
    Navigator.pop(context, acumulado);
  }
}
