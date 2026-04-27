import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/alerta_service.dart';
import 'package:contabilidad/services/sync_service.dart';
import 'package:contabilidad/theme.dart';
import 'package:contabilidad/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final _sucursalService = SucursalService();
  final _transaccionService = TransaccionService();
  final _mensajeroService = MensajeroService();
  final _alertaService = AlertaService();
  final _syncService = SyncService();

  List<Sucursal> _sucursales = [];
  List<Transaccion> _pendientes = [];
  List<Mensajero> _mensajerosEnDeuda = [];
  SyncState? _syncState;
  bool _isLoading = true;
  bool _isSyncing = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final sucursales = await _sucursalService.getAll();
      final pendientes = await _transaccionService.getPendientes();
      final mensajeros = await _mensajeroService.getMensajerosEnDeuda();
      final syncState = await _syncService.getSyncState();
      
      setState(() {
        _sucursales = sucursales;
        _pendientes = pendientes;
        _mensajerosEnDeuda = mensajeros;
        _syncState = syncState;
      });
    } catch (e) {
      debugPrint('Error loading dashboard: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _syncNow() async {
    setState(() => _isSyncing = true);
    try {
      final success = await _syncService.syncAll();
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Sincronización completada')),
        );
        await _loadData();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('❌ Error en sincronización')),
        );
      }
    } catch (e) {
      debugPrint('Error syncing: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('❌ Error: $e')),
        );
      }
    } finally {
      setState(() => _isSyncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        title: Text('Sistema de Contabilidad', style: context.textStyles.titleLarge?.bold),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => context.push('/alertas'),
          ),
        ],
      ),
      body: _isLoading
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _loadData,
            child: ListView(
              padding: AppSpacing.paddingMd,
              children: [
                _buildSyncStatusCard(),
                const SizedBox(height: AppSpacing.md),
                _buildResumenCard(),
                const SizedBox(height: AppSpacing.md),
                _buildAccesosRapidos(),
                if (_pendientes.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  _buildAlertasCard(),
                ],
              ],
            ),
          ),
    );
  }

  Widget _buildResumenCard() {
    double totalFondoCUP = 0;
    double totalDeudaCUP = 0;
    double totalFondoUSD = 0;
    double totalDeudaUSD = 0;

    for (var s in _sucursales) {
      if (s.monedaBase == MonedaBase.CUP) {
        totalFondoCUP += s.fondoActual;
        totalDeudaCUP += s.deuda;
      } else {
        totalFondoUSD += s.fondoActual;
        totalDeudaUSD += s.deuda;
      }
    }

    return Card(
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.dashboard, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: AppSpacing.sm),
                Text('Resumen General', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _buildResumenItem(
                    'CUP',
                    totalFondoCUP,
                    totalDeudaCUP,
                    totalFondoCUP - totalDeudaCUP,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: _buildResumenItem(
                    'USD',
                    totalFondoUSD,
                    totalDeudaUSD,
                    totalFondoUSD - totalDeudaUSD,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResumenItem(String moneda, double fondo, double deuda, double balance) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(moneda, style: context.textStyles.labelLarge?.semiBold),
        const SizedBox(height: AppSpacing.xs),
        _buildMontoRow('Fondo', fondo, AppColors.fondo),
        _buildMontoRow('Deuda', deuda, AppColors.deuda),
        const Divider(height: AppSpacing.sm),
        _buildMontoRow('Balance', balance, balance >= 0 ? AppColors.fondo : AppColors.deuda),
      ],
    );
  }

  Widget _buildMontoRow(String label, double monto, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: context.textStyles.bodySmall),
          Text(
            NumberFormat.currency(symbol: '\$', decimalDigits: 2).format(monto),
            style: context.textStyles.bodySmall?.semiBold.withColor(color),
          ),
        ],
      ),
    );
  }

  Widget _buildAccesosRapidos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Accesos Rápidos', style: context.textStyles.titleMedium?.bold),
        const SizedBox(height: AppSpacing.sm),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: AppSpacing.sm,
          crossAxisSpacing: AppSpacing.sm,
          childAspectRatio: 1.4,
          children: [
            _buildAccesoCard(
              'Sucursales',
              Icons.store,
              _sucursales.length,
              AppColors.fondo,
              () => context.push('/sucursales'),
            ),
            _buildAccesoCard(
              'Mensajeros',
              Icons.delivery_dining,
              _mensajerosEnDeuda.length,
              AppColors.alerta,
              () => context.push('/mensajeros'),
            ),
            _buildAccesoCard(
              'Pendientes',
              Icons.pending_actions,
              _pendientes.length,
              AppColors.pendiente,
              () => context.push('/pendientes'),
            ),
            _buildAccesoCard(
              'Pagos',
              Icons.payment,
              0,
              AppColors.fondo,
              () => context.push('/pagos'),
            ),
            _buildAccesoCard(
              'Cuadre',
              Icons.calculate,
              0,
              AppColors.acumulado,
              () => context.push('/cuadre'),
            ),
            _buildAccesoCard(
              'Alertas',
              Icons.warning_amber,
              _mensajerosEnDeuda.length + _pendientes.where((p) => 
                DateTime.now().difference(p.fecha).inDays > 3
              ).length,
              AppColors.alerta,
              () => context.push('/alertas'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildAccesoCard(String title, IconData icon, int count, Color color, VoidCallback onTap) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: AppSpacing.paddingMd,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: color),
              const SizedBox(height: AppSpacing.xs),
              Text(title, style: context.textStyles.labelLarge?.semiBold),
              if (count > 0) ...[
                const SizedBox(height: AppSpacing.xs),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    count.toString(),
                    style: context.textStyles.labelSmall?.semiBold.withColor(color),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlertasCard() {
    return Card(
      color: AppColors.alertaLight,
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber, color: AppColors.alerta),
                const SizedBox(width: AppSpacing.sm),
                Text('Alertas', style: context.textStyles.titleMedium?.bold),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${_pendientes.length} transacciones pendientes',
              style: context.textStyles.bodyMedium,
            ),
            if (_mensajerosEnDeuda.isNotEmpty)
              Text(
                '${_mensajerosEnDeuda.length} mensajeros en deuda',
                style: context.textStyles.bodyMedium,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSyncStatusCard() {
    if (_syncState == null) {
      return const SizedBox.shrink();
    }

    final state = _syncState!;
    Color statusColor;
    IconData statusIcon;
    String statusText;
    
    // Determinar estado y color
    if (_isSyncing) {
      statusColor = AppColors.acumulado;
      statusIcon = Icons.sync;
      statusText = 'Sincronizando...';
    } else if (state.hasErrors) {
      statusColor = AppColors.alerta;
      statusIcon = Icons.cloud_off;
      statusText = 'Error de sincronización';
    } else if (state.hasConflicts) {
      statusColor = AppColors.deuda;
      statusIcon = Icons.warning;
      statusText = 'Conflictos de sincronización';
    } else if (state.pendingChanges > 0) {
      statusColor = AppColors.pendiente;
      statusIcon = Icons.cloud_upload;
      statusText = 'Cambios pendientes';
    } else if (state.isOutdated) {
      statusColor = Colors.orange;
      statusIcon = Icons.cloud_queue;
      statusText = 'Sincronización desactualizada';
    } else {
      statusColor = AppColors.fondo;
      statusIcon = Icons.cloud_done;
      statusText = 'Sincronizado';
    }
    
    return Card(
      color: statusColor.withValues(alpha: 0.1),
      child: Padding(
        padding: AppSpacing.paddingMd,
        child: Row(
          children: [
            _isSyncing 
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation(statusColor),
                  ),
                )
              : Icon(statusIcon, color: statusColor),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(statusText, style: context.textStyles.labelMedium?.semiBold),
                  if (state.lastSyncAt != null) Builder(
                    builder: (context) {
                      final diff = DateTime.now().difference(state.lastSyncAt!);
                      final timeAgo = diff.inMinutes < 60 
                        ? '${diff.inMinutes}m' 
                        : diff.inHours < 24
                          ? '${diff.inHours}h'
                          : '${diff.inDays}d';
                      return Text(
                        'Última sincronización: $timeAgo atrás',
                        style: context.textStyles.bodySmall?.withColor(Colors.grey),
                      );
                    },
                  ),
                  if (state.lastSyncAt == null)
                    Text(
                      'Nunca sincronizado',
                      style: context.textStyles.bodySmall?.withColor(Colors.grey),
                    ),
                  if (state.pendingChanges > 0)
                    Text(
                      '${state.pendingChanges} registros pendientes',
                      style: context.textStyles.bodySmall?.withColor(statusColor),
                    ),
                  if (state.hasConflicts)
                    Text(
                      '${state.conflicts.length} conflictos requieren resolución',
                      style: context.textStyles.bodySmall?.withColor(AppColors.deuda),
                    ),
                ],
              ),
            ),
            if (!_isSyncing && (
              state.hasErrors || 
              state.hasConflicts || 
              state.lastSyncAt == null || 
              state.isOutdated || 
              state.pendingChanges > 0
            ))
              IconButton(
                icon: Icon(Icons.sync, color: statusColor),
                onPressed: _syncNow,
                tooltip: 'Sincronizar ahora',
              ),
          ],
        ),
      ),
    );
  }
}
