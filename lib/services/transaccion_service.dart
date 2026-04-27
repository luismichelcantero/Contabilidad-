import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/services/tasa_sucursal_service.dart';
import 'package:flutter/foundation.dart';

class TransaccionService {
  final _firestore = FirebaseFirestore.instance;
  final _tasaSucursalService = TasaSucursalService();
  final String _collection = 'transacciones';

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  Future<List<Transaccion>> getAll() async {
    try {
      final snapshot = await _ref.get();
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción dañada ignorada (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    } catch (e) {
      debugPrint('Error loading transacciones from Firestore: $e');
      return [];
    }
  }

  Future<List<Transaccion>> getBySucursal(String sucursalId) async {
    try {
      final snapshot = await _ref.where('sucursalId', isEqualTo: sucursalId).get();
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción dañada ignorada en sucursal $sucursalId (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    } catch (e, stackTrace) {
      debugPrint('❌ Error loading transacciones by sucursal $sucursalId: $e');
      debugPrint('StackTrace: $stackTrace');
      return [];
    }
  }

  Future<List<Transaccion>> getByFecha(DateTime fecha) async {
    try {
      final startOfDay = DateTime(fecha.year, fecha.month, fecha.day);
      final endOfDay = DateTime(fecha.year, fecha.month, fecha.day, 23, 59, 59);
      
      final snapshot = await _ref
          .where('fecha', isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay))
          .where('fecha', isLessThanOrEqualTo: Timestamp.fromDate(endOfDay))
          .get();
      
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción dañada ignorada (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    } catch (e) {
      debugPrint('Error loading transacciones by fecha: $e');
      return [];
    }
  }

  Future<List<Transaccion>> getPendientes() async {
    try {
      // EstadoTransaccion.PENDIENTE = index 1
      final snapshot = await _ref.where('estado', isEqualTo: EstadoTransaccion.PENDIENTE.index).get();
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción pendiente dañada ignorada (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    } catch (e) {
      debugPrint('Error loading pendientes: $e');
      return [];
    }
  }

  Future<List<Transaccion>> getAcumulados() async {
    try {
      // EstadoTransaccion.CONFIRMADO = index 0
      final snapshot = await _ref
          .where('esAcumulado', isEqualTo: true)
          .where('estado', isEqualTo: EstadoTransaccion.CONFIRMADO.index)
          .get();
      
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Acumulado dañado ignorado (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    } catch (e) {
      debugPrint('Error loading acumulados: $e');
      return [];
    }
  }

  Future<void> save(Transaccion transaccion) async {
    try {
      // ✅ VALIDACIÓN: solo para sucursales CUP con métodos reales (USD no usa métodos ni tasas)
      if (transaccion.metodoId != METODO_USD_DIRECTO_ID) {
        final sucursalDoc = await _firestore.collection('sucursales').doc(transaccion.sucursalId).get();
        if (sucursalDoc.exists) {
          final sucursalData = sucursalDoc.data()!;
          final monedaBase = MonedaBase.values[sucursalData['monedaBase'] ?? 0];
          
          // Solo validar método y tasa para sucursales CUP con métodos reales
          if (monedaBase == MonedaBase.CUP) {
            await _validarMetodoYTasa(transaccion.metodoId, transaccion.sucursalId);
          }
        }
      }
      
      final data = transaccion.toJson();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastSyncedAt'] = FieldValue.serverTimestamp();
      data['syncStatus'] = SyncStatus.SYNCED.index; // ✅ Guardar como índice numérico
      
      if (transaccion.createdAt == null) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      
      await _ref.doc(transaccion.id).set(data, SetOptions(merge: true));
      debugPrint('✅ Transacción guardada en Firestore: ${transaccion.id}');
    } catch (e) {
      debugPrint('❌ Error saving transacción to Firestore: $e');
      rethrow;
    }
  }

  /// Valida que el método global existe y tiene tasa configurada en la sucursal
  Future<void> _validarMetodoYTasa(String metodoId, String sucursalId) async {
    try {
      // 1. Verificar que el método global existe
      final metodoDoc = await _firestore.collection('metodos_envio').doc(metodoId).get();
      
      if (!metodoDoc.exists) {
        throw Exception('El método de envío no existe');
      }
      
      // 2. Verificar que existe tasa configurada para este método en esta sucursal
      final tasa = await _tasaSucursalService.getTasa(sucursalId, metodoId);
      
      if (tasa == null) {
        final metodoNombre = metodoDoc.data()?['nombre'] ?? 'desconocido';
        throw Exception('No hay tasa configurada para el método "$metodoNombre" en esta sucursal. Por favor configure las tasas primero.');
      }
      
      debugPrint('✅ Validación exitosa: método=$metodoId, tasa=$tasa');
    } catch (e) {
      debugPrint('❌ Error validando método y tasa: $e');
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    try {
      await _ref.doc(id).delete();
      debugPrint('✅ Transacción eliminada de Firestore: $id');
    } catch (e) {
      debugPrint('❌ Error deleting transacción from Firestore: $e');
      rethrow;
    }
  }

  Future<void> confirmarPendiente(String id) async {
    try {
      await _ref.doc(id).update({
        'estado': EstadoTransaccion.CONFIRMADO.index, // ✅ Guardar como índice numérico
        'updatedAt': FieldValue.serverTimestamp(),
        'lastSyncedAt': FieldValue.serverTimestamp(),
        'syncStatus': SyncStatus.SYNCED.index, // ✅ Guardar como índice numérico
      });
      debugPrint('✅ Pendiente confirmado en Firestore: $id');
    } catch (e) {
      debugPrint('❌ Error confirming pendiente: $e');
      rethrow;
    }
  }

  Future<void> marcarConciliadoExternamente(String id) async {
    try {
      await _ref.doc(id).update({
        'conciliadoExternamente': true,
        'updatedAt': FieldValue.serverTimestamp(),
        'lastSyncedAt': FieldValue.serverTimestamp(),
        'syncStatus': SyncStatus.SYNCED.index, // ✅ Guardar como índice numérico
      });
      debugPrint('✅ Transacción marcada como conciliada externamente: $id');
    } catch (e) {
      debugPrint('❌ Error marking as conciliado: $e');
      rethrow;
    }
  }

  /// Stream en tiempo real de todas las transacciones
  Stream<List<Transaccion>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción dañada ignorada en stream (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    });
  }

  /// Stream en tiempo real de transacciones por sucursal
  Stream<List<Transaccion>> streamBySucursal(String sucursalId) {
    return _ref
        .where('sucursalId', isEqualTo: sucursalId)
        .snapshots()
        .map((snapshot) {
      final transacciones = <Transaccion>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          transacciones.add(Transaccion.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Transacción dañada ignorada en stream sucursal $sucursalId (${doc.id}): $e');
          debugPrint('Raw data: ${doc.data()}');
          // Continuar con las demás transacciones
        }
      }
      
      return transacciones;
    });
  }
}
