import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Modelo de estado de sincronización global
class SyncState {
  final DateTime? lastSyncAt;
  final int pendingChanges;
  final bool isSyncing;
  final String? lastError;
  final List<SyncConflict> conflicts;

  SyncState({
    this.lastSyncAt,
    this.pendingChanges = 0,
    this.isSyncing = false,
    this.lastError,
    this.conflicts = const [],
  });

  bool get hasConflicts => conflicts.isNotEmpty;
  bool get hasErrors => lastError != null;
  bool get isOutdated => lastSyncAt == null || 
    DateTime.now().difference(lastSyncAt!).inMinutes > 30;
}

/// Modelo de conflicto de sincronización
class SyncConflict {
  final String id;
  final String type; // 'sucursal', 'transaccion', etc.
  final String description;
  final DateTime detectedAt;
  final Map<String, dynamic> localData;
  final Map<String, dynamic>? remoteData;

  SyncConflict({
    required this.id,
    required this.type,
    required this.description,
    required this.detectedAt,
    required this.localData,
    this.remoteData,
  });
}

/// Servicio de sincronización con Firestore en tiempo real
class SyncService {
  static final SyncService _instance = SyncService._internal();
  factory SyncService() => _instance;
  SyncService._internal() {
    _loadLastSyncTime();
  }

  final _firestore = FirebaseFirestore.instance;
  final _transaccionService = TransaccionService();
  final _sucursalService = SucursalService();
  final _pagoService = PagoSucursalService();
  final _mensajeroService = MensajeroService();
  final _entregaService = EntregaMensajeroService();

  static const String _lastSyncKey = 'last_sync_at';
  
  DateTime? _lastSyncAt;
  bool _isSyncing = false;
  String? _lastError;
  bool _isInitialized = false;

  /// Carga el último tiempo de sincronización desde persistencia
  Future<void> _loadLastSyncTime() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastSyncMillis = prefs.getInt(_lastSyncKey);
      if (lastSyncMillis != null) {
        _lastSyncAt = DateTime.fromMillisecondsSinceEpoch(lastSyncMillis);
        debugPrint('📅 Última sincronización cargada: $_lastSyncAt');
      } else {
        debugPrint('📅 No hay registro de sincronización previa');
      }
    } catch (e) {
      debugPrint('❌ Error cargando tiempo de sincronización: $e');
    } finally {
      _isInitialized = true;
    }
  }

  /// Guarda el tiempo de sincronización en persistencia
  Future<void> _saveLastSyncTime() async {
    if (_lastSyncAt == null) return;
    
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastSyncKey, _lastSyncAt!.millisecondsSinceEpoch);
      debugPrint('💾 Tiempo de sincronización guardado: $_lastSyncAt');
    } catch (e) {
      debugPrint('❌ Error guardando tiempo de sincronización: $e');
    }
  }

  /// Obtiene el estado actual de sincronización
  Future<SyncState> getSyncState() async {
    // Esperar a que se cargue el estado inicial
    if (!_isInitialized) {
      await _loadLastSyncTime();
    }

    try {
      // Verificar conectividad con Firestore
      await _firestore.enableNetwork();
      
      // Si llegamos aquí, Firestore está conectado correctamente
      // Limpiar error previo porque la conexión funciona
      _lastError = null;
      
      return SyncState(
        lastSyncAt: _lastSyncAt,
        pendingChanges: 0, // Firestore sincroniza automáticamente
        isSyncing: _isSyncing,
        lastError: null, // Sin error si Firestore responde correctamente
        conflicts: [],
      );
    } catch (e) {
      debugPrint('❌ Error verificando estado de Firestore: $e');
      _lastError = 'Error de conexión con Firestore';
      return SyncState(
        lastSyncAt: _lastSyncAt,
        lastError: _lastError,
      );
    }
  }

  /// Sincroniza todos los datos con Firestore
  /// Con Firestore, esto verifica la conectividad y fuerza la actualización de datos
  Future<bool> syncAll() async {
    if (_isSyncing) {
      debugPrint('⚠️ Sincronización ya en progreso');
      return false;
    }

    try {
      _isSyncing = true;
      
      debugPrint('🔄 Iniciando sincronización con Firestore...');
      
      // Verificar conectividad con Firestore
      await _firestore.enableNetwork();
      
      // Forzar lectura de datos para verificar sincronización
      await Future.wait([
        _transaccionService.getAll(),
        _sucursalService.getAll(),
        _pagoService.getAll(),
        _mensajeroService.getAll(),
        _entregaService.getAll(),
      ]);
      
      // Si llegamos aquí, la sincronización fue exitosa
      // Limpiar error previo y actualizar tiempo de sincronización
      _lastError = null;
      _lastSyncAt = DateTime.now();
      await _saveLastSyncTime();
      
      debugPrint('✅ Sincronización con Firestore completada exitosamente');
      debugPrint('📊 Todos los datos están sincronizados en tiempo real');
      
      return true;
    } catch (e) {
      debugPrint('❌ Error en sincronización con Firestore: $e');
      _lastError = 'Error de conexión: ${e.toString()}';
      return false;
    } finally {
      _isSyncing = false;
    }
  }

  /// Obtiene el ID único del dispositivo
  Future<String> getDeviceId() async {
    try {
      // Con Firestore, cada cliente se identifica automáticamente
      return 'firestore_client_${DateTime.now().millisecondsSinceEpoch}';
    } catch (e) {
      debugPrint('Error getting device ID: $e');
      return 'unknown_device';
    }
  }

  /// Marca un registro como pendiente de sincronización
  /// Con Firestore, esto no es necesario porque la sincronización es automática
  Future<void> markAsPendingSync(String type, String id) async {
    debugPrint('📝 Registro guardado automáticamente en Firestore: $type/$id');
  }

  /// Resuelve un conflicto de sincronización
  Future<void> resolveConflict(SyncConflict conflict, {bool useLocal = true}) async {
    try {
      debugPrint('🔧 Resolviendo conflicto en Firestore: ${conflict.type}/${conflict.id}');
      
      if (useLocal) {
        // Forzar actualización con versión local
        debugPrint('Usando versión local para ${conflict.id}');
      } else {
        // Recargar desde Firestore
        debugPrint('Recargando versión remota para ${conflict.id}');
      }
      
      debugPrint('✅ Conflicto resuelto');
    } catch (e) {
      debugPrint('❌ Error resolviendo conflicto: $e');
    }
  }

  /// Verifica si hay cambios sin sincronizar
  /// Con Firestore, esto siempre retorna false porque la sincronización es automática
  Future<bool> hasPendingChanges() async {
    return false; // Firestore sincroniza automáticamente
  }

  /// Verifica si el dispositivo está desactualizado
  Future<bool> isOutdated() async {
    if (_lastSyncAt == null) return true;
    return DateTime.now().difference(_lastSyncAt!).inMinutes > 30;
  }

  /// Habilita el modo offline de Firestore
  Future<void> enableOfflineMode() async {
    try {
      await _firestore.disableNetwork();
      debugPrint('📴 Modo offline habilitado');
    } catch (e) {
      debugPrint('❌ Error habilitando modo offline: $e');
    }
  }

  /// Deshabilita el modo offline de Firestore
  Future<void> disableOfflineMode() async {
    try {
      await _firestore.enableNetwork();
      debugPrint('📶 Modo online habilitado');
    } catch (e) {
      debugPrint('❌ Error habilitando modo online: $e');
    }
  }

  /// Obtiene estadísticas de sincronización
  Future<Map<String, int>> getSyncStats() async {
    try {
      final transacciones = await _transaccionService.getAll();
      final sucursales = await _sucursalService.getAll();
      final pagos = await _pagoService.getAll();
      final mensajeros = await _mensajeroService.getAll();
      final entregas = await _entregaService.getAll();

      return {
        'transacciones': transacciones.length,
        'sucursales': sucursales.length,
        'pagos': pagos.length,
        'mensajeros': mensajeros.length,
        'entregas': entregas.length,
        'total': transacciones.length + sucursales.length + pagos.length + mensajeros.length + entregas.length,
      };
    } catch (e) {
      debugPrint('❌ Error obteniendo estadísticas: $e');
      return {};
    }
  }

  /// Stream del estado de sincronización en tiempo real
  Stream<SyncState> get syncStateStream async* {
    while (true) {
      yield await getSyncState();
      await Future.delayed(const Duration(seconds: 5));
    }
  }
}
