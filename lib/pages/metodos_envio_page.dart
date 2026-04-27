import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/services/metodo_envio_service.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:contabilidad/theme.dart';
import 'package:flutter/material.dart';

/// Página para administrar el catálogo GLOBAL de métodos de envío
/// 
/// Los métodos son compartidos por todas las sucursales.
/// La tasa específica de cada método se configura por sucursal.
class MetodosEnvioPage extends StatefulWidget {
  const MetodosEnvioPage({super.key});

  @override
  State<MetodosEnvioPage> createState() => _MetodosEnvioPageState();
}

class _MetodosEnvioPageState extends State<MetodosEnvioPage> {
  final _service = MetodoEnvioService();
  List<MetodoEnvio> _metodos = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final metodos = await _service.getAll(soloActivos: false);
      setState(() => _metodos = metodos);
    } catch (e) {
      debugPrint('Error loading metodos: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Métodos de Envío', style: context.textStyles.titleMedium?.bold),
            Text('Catálogo Global', style: context.textStyles.bodySmall?.withColor(Colors.grey)),
          ],
        ),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _metodos.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.payment, size: 64, color: Colors.grey.withValues(alpha: 0.3)),
                  const SizedBox(height: AppSpacing.md),
                  Text('No hay métodos configurados', style: context.textStyles.titleMedium?.withColor(Colors.grey)),
                  const SizedBox(height: AppSpacing.sm),
                  Text('Crea métodos de envío para toda la app', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
                ],
              ),
            )
          : ListView.builder(
              padding: AppSpacing.paddingMd,
              itemCount: _metodos.length,
              itemBuilder: (context, index) {
                final metodo = _metodos[index];
                return Card(
                  margin: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: metodo.activo ? AppColors.acumulado : Colors.grey,
                      child: Text(
                        metodo.nombre.substring(0, 1),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                    ),
                    title: Text(metodo.nombre, style: context.textStyles.titleSmall?.semiBold),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metodo.activo ? 'Activo' : 'Inactivo',
                          style: context.textStyles.bodySmall?.withColor(
                            metodo.activo ? AppColors.acumulado : Colors.grey,
                          ),
                        ),
                        Text(
                          'Moneda: ${metodo.currencyCode}',
                          style: context.textStyles.bodySmall?.withColor(Colors.blue.shade700),
                        ),
                        if (metodo.requiereConciliacionExterna)
                          Text(
                            'Requiere conciliación externa',
                            style: context.textStyles.labelSmall?.withColor(Colors.orange),
                          ),
                      ],
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) {
                        switch (value) {
                          case 'editar':
                            _showEditDialog(metodo);
                            break;
                          case 'toggle':
                            _toggleActivo(metodo);
                            break;
                          case 'eliminar':
                            _showDeleteConfirmation(metodo);
                            break;
                        }
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(value: 'editar', child: Text('✏️ Editar')),
                        PopupMenuItem(
                          value: 'toggle',
                          child: Text(metodo.activo ? '🚫 Desactivar' : '✅ Activar'),
                        ),
                        const PopupMenuItem(value: 'eliminar', child: Text('🗑️ Eliminar')),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Método'),
      ),
    );
  }

  void _showAddDialog() {
    final nombreController = TextEditingController();
    final currencyController = TextEditingController(text: 'USD');
    bool requiereConciliacion = false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Nuevo Método de Envío'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nombreController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del Método',
                  border: OutlineInputBorder(),
                  hintText: 'Ej: ZELLE, PAYPAL',
                ),
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: currencyController,
                decoration: const InputDecoration(
                  labelText: 'Código de moneda',
                  border: OutlineInputBorder(),
                  hintText: 'USD, MXN, EUR',
                ),
                textCapitalization: TextCapitalization.characters,
                maxLength: 5,
              ),
              const SizedBox(height: AppSpacing.md),
              CheckboxListTile(
                title: const Text('Requiere conciliación externa'),
                subtitle: const Text('Para transferencias internacionales'),
                value: requiereConciliacion,
                onChanged: (value) {
                  setDialogState(() => requiereConciliacion = value ?? false);
                },
                dense: true,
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
                if (nombreController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('❌ Ingresa un nombre')),
                  );
                  return;
                }

                if (currencyController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('❌ Ingresa un código de moneda')),
                  );
                  return;
                }

                try {
                  // Verificar si ya existe un método con ese nombre
                  final existeDuplicado = await _service.existeMetodoConNombre(nombreController.text);
                  if (existeDuplicado) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('❌ Ya existe un método con ese nombre')),
                      );
                    }
                    return;
                  }

                  final metodo = MetodoEnvio(
                    id: _service.generarIdEstable(nombreController.text),
                    nombre: nombreController.text.toUpperCase(),
                    orden: _metodos.length + 1,
                    requiereConciliacionExterna: requiereConciliacion,
                    currencyCode: currencyController.text.toUpperCase(),
                    createdAt: DateTime.now(),
                    updatedAt: DateTime.now(),
                  );

                  await _service.save(metodo);

                  if (context.mounted) {
                    Navigator.pop(context);
                    _loadData();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('✅ Método creado')),
                    );
                  }
                } catch (e) {
                  debugPrint('❌ Error creando método: $e');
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
        ),
      ),
    );
  }

  void _showEditDialog(MetodoEnvio metodo) {
    final nombreController = TextEditingController(text: metodo.nombre);
    final currencyController = TextEditingController(text: metodo.currencyCode);
    bool requiereConciliacion = metodo.requiereConciliacionExterna;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar Método de Envío'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nombreController,
                decoration: const InputDecoration(
                  labelText: 'Nombre del Método',
                  border: OutlineInputBorder(),
                ),
                autofocus: true,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: currencyController,
                decoration: const InputDecoration(
                  labelText: 'Código de moneda',
                  border: OutlineInputBorder(),
                  hintText: 'USD, MXN, EUR',
                ),
                textCapitalization: TextCapitalization.characters,
                maxLength: 5,
              ),
              const SizedBox(height: AppSpacing.md),
              CheckboxListTile(
                title: const Text('Requiere conciliación externa'),
                subtitle: const Text('Para transferencias internacionales'),
                value: requiereConciliacion,
                onChanged: (value) {
                  setDialogState(() => requiereConciliacion = value ?? false);
                },
                dense: true,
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
                if (nombreController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('❌ Ingresa un nombre')),
                  );
                  return;
                }

                if (currencyController.text.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('❌ Ingresa un código de moneda')),
                  );
                  return;
                }

                try {
                  // Verificar si ya existe otro método con ese nombre (excluyendo el actual)
                  final existeDuplicado = await _service.existeMetodoConNombre(
                    nombreController.text,
                    excludeId: metodo.id,
                  );
                  if (existeDuplicado) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('❌ Ya existe un método con ese nombre')),
                      );
                    }
                    return;
                  }

                  final metodoActualizado = metodo.copyWith(
                    nombre: nombreController.text.toUpperCase(),
                    requiereConciliacionExterna: requiereConciliacion,
                    currencyCode: currencyController.text.toUpperCase(),
                    updatedAt: DateTime.now(),
                  );

                  await _service.save(metodoActualizado);

                  if (context.mounted) {
                    Navigator.pop(context);
                    _loadData();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('✅ Método actualizado')),
                    );
                  }
                } catch (e) {
                  debugPrint('❌ Error actualizando método: $e');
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
        ),
      ),
    );
  }

  Future<void> _toggleActivo(MetodoEnvio metodo) async {
    try {
      await _service.toggleActivo(metodo.id, !metodo.activo);
      _loadData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(metodo.activo ? '🚫 Método desactivado' : '✅ Método activado')),
        );
      }
    } catch (e) {
      debugPrint('❌ Error cambiando estado: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e')),
        );
      }
    }
  }

  void _showDeleteConfirmation(MetodoEnvio metodo) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Método'),
        content: Text('¿Eliminar "${metodo.nombre}"?\n\nEste método se eliminará de todas las sucursales.\nSolo elimina métodos que no estén en uso.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.deuda),
            onPressed: () async {
              try {
                await _service.delete(metodo.id);
                
                if (context.mounted) {
                  Navigator.pop(context);
                  _loadData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('✅ Método eliminado')),
                  );
                }
              } catch (e) {
                debugPrint('❌ Error eliminando método: $e');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('❌ Error: $e')),
                  );
                }
              }
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}
