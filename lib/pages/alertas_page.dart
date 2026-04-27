import 'package:contabilidad/models/alerta.dart';
import 'package:contabilidad/services/alerta_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class AlertasPage extends StatefulWidget {
  const AlertasPage({super.key});

  @override
  State<AlertasPage> createState() => _AlertasPageState();
}

class _AlertasPageState extends State<AlertasPage> {
  final _alertaService = AlertaService();

  List<Alerta> _alertas = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      await _alertaService.generarAlertas();
      final alertas = await _alertaService.getActivas();
      setState(() => _alertas = alertas);
    } catch (e) {
      debugPrint('Error loading alertas: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Alertas', style: context.textStyles.titleLarge?.bold),
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _alertas.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: AppSpacing.paddingMd,
                children: [
                  _buildResumen(),
                  const SizedBox(height: AppSpacing.md),
                  ..._alertas.map((a) => _buildAlertaCard(a)),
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
          Icon(Icons.check_circle_outline, size: 64, color: AppColors.fondo),
          const SizedBox(height: AppSpacing.md),
          Text('Sin alertas', style: context.textStyles.titleMedium?.withColor(AppColors.fondo)),
          const SizedBox(height: AppSpacing.sm),
          Text('Todo está en orden', style: context.textStyles.bodyMedium?.withColor(Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildResumen() {
    final porTipo = <TipoAlerta, int>{};
    for (var a in _alertas) {
      porTipo[a.tipo] = (porTipo[a.tipo] ?? 0) + 1;
    }

    return Card(
      color: AppColors.alertaLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber, color: AppColors.alerta, size: 32),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_alertas.length} alertas activas', style: context.textStyles.titleMedium?.bold),
                      ...porTipo.entries.map((e) => Text(
                        '${e.value} ${_getTipoNombre(e.key)}',
                        style: context.textStyles.bodySmall,
                      )),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getTipoNombre(TipoAlerta tipo) {
    switch (tipo) {
      case TipoAlerta.MENSAJERO_DEUDA:
        return 'mensajeros en deuda';
      case TipoAlerta.PENDIENTE_VIEJO:
        return 'pendientes antiguos';
      case TipoAlerta.EXTERNO_NO_CONCILIADO:
        return 'externos no conciliados';
      case TipoAlerta.ENTREGA_NO_REGISTRADA:
        return 'entregas no registradas';
      case TipoAlerta.DATOS_NO_SINCRONIZADOS:
        return 'datos sin sincronizar';
    }
  }

  Widget _buildAlertaCard(Alerta alerta) {
    final color = _getColorForTipo(alerta.tipo);
    
    return Card(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      child: InkWell(
        onTap: () {
          // Aquí podrías navegar a la página relevante
        },
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  _getIconForTipo(alerta.tipo),
                  color: color,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alerta.titulo, style: context.textStyles.bodyMedium?.semiBold),
                    const SizedBox(height: 4),
                    Text(alerta.descripcion, style: context.textStyles.bodySmall?.withColor(Colors.grey)),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('dd/MM/yyyy HH:mm').format(alerta.fecha),
                      style: context.textStyles.labelSmall?.withColor(Colors.grey),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.check_circle_outline),
                color: AppColors.fondo,
                onPressed: () async {
                  await _alertaService.resolver(alerta.id);
                  _loadData();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _getIconForTipo(TipoAlerta tipo) {
    switch (tipo) {
      case TipoAlerta.MENSAJERO_DEUDA:
        return Icons.error;
      case TipoAlerta.PENDIENTE_VIEJO:
        return Icons.warning;
      case TipoAlerta.EXTERNO_NO_CONCILIADO:
        return Icons.sync_problem;
      case TipoAlerta.ENTREGA_NO_REGISTRADA:
        return Icons.delivery_dining;
      case TipoAlerta.DATOS_NO_SINCRONIZADOS:
        return Icons.cloud_off;
    }
  }

  Color _getColorForTipo(TipoAlerta tipo) {
    switch (tipo) {
      case TipoAlerta.MENSAJERO_DEUDA:
        return AppColors.deuda;
      case TipoAlerta.PENDIENTE_VIEJO:
        return AppColors.alerta;
      case TipoAlerta.EXTERNO_NO_CONCILIADO:
        return AppColors.acumulado;
      case TipoAlerta.ENTREGA_NO_REGISTRADA:
        return AppColors.alerta;
      case TipoAlerta.DATOS_NO_SINCRONIZADOS:
        return AppColors.acumulado;
    }
  }
}
