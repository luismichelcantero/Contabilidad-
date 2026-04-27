import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:flutter/foundation.dart';

class SucursalService {
  final _firestore = FirebaseFirestore.instance;
  final String _collection = 'sucursales';

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  Future<List<Sucursal>> getAll() async {
    try {
      final snapshot = await _ref.get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Sucursal.fromJson(data);
      }).toList();
    } catch (e) {
      debugPrint('Error loading sucursales from Firestore: $e');
      return [];
    }
  }

  Future<Sucursal?> getById(String id) async {
    try {
      final doc = await _ref.doc(id).get();
      if (!doc.exists) return null;
      
      final data = doc.data()!;
      data['id'] = doc.id;
      return Sucursal.fromJson(data);
    } catch (e) {
      debugPrint('Error loading sucursal by id: $e');
      return null;
    }
  }

  Future<void> save(Sucursal sucursal) async {
    try {
      final data = sucursal.toJson();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastSyncedAt'] = FieldValue.serverTimestamp();
      data['syncStatus'] = SyncStatus.SYNCED.index;
      
      if (sucursal.createdAt == null) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      
      await _ref.doc(sucursal.id).set(data, SetOptions(merge: true));
      debugPrint('✅ Sucursal guardada en Firestore: ${sucursal.id}');
    } catch (e) {
      debugPrint('❌ Error saving sucursal to Firestore: $e');
      rethrow;
    }
  }

  /// Elimina una sucursal y quita el vínculo con el mensajero si existe
  /// NO transfiere fondos - el mensajero vuelve a su estado original
  Future<void> delete(String id) async {
    try {
      final sucursal = await getById(id);
      
      // Si está vinculada, solo quitar el vínculo (sin transferencias)
      if (sucursal != null && sucursal.mensajeroVinculadoId != null) {
        debugPrint('⚠️ Eliminando sucursal vinculada: solo quitando vínculo');
        
        await _firestore.collection('mensajeros').doc(sucursal.mensajeroVinculadoId!).update({
          'sucursalVinculadaId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        debugPrint('✅ Vínculo quitado - mensajero vuelve a su estado original');
      }
      
      await _ref.doc(id).delete();
      debugPrint('✅ Sucursal eliminada de Firestore: $id');
    } catch (e) {
      debugPrint('❌ Error deleting sucursal from Firestore: $e');
      rethrow;
    }
  }

  /// Recalcula el estado real de una sucursal basado en transacciones y pagos
  /// 
  /// Lógica correcta del negocio:
  /// saldoReal = fondoInicial + pagosAcumulados - transferenciasConfirmadasAcumuladas
  /// 
  /// Si saldoReal >= 0:
  ///   - Fondo = saldoReal
  ///   - Deuda = 0
  /// 
  /// Si saldoReal < 0:
  ///   - Fondo = 0
  ///   - Deuda = abs(saldoReal)
  Future<void> recalcularEstadoSucursal(String sucursalId) async {
    try {
      debugPrint('🔵 Recalculando estado de sucursal: $sucursalId');
      
      final sucursal = await getById(sucursalId);
      if (sucursal == null) {
        debugPrint('⚠️ Sucursal no encontrada: $sucursalId');
        return;
      }
      
      // Obtener todas las transacciones confirmadas
      final transaccionesSnap = await _firestore
          .collection('transacciones')
          .where('sucursalId', isEqualTo: sucursalId)
          .where('estado', isEqualTo: EstadoTransaccion.CONFIRMADO.index)
          .get();
      
      double totalTransferencias = 0.0;
      for (var doc in transaccionesSnap.docs) {
        try {
          final data = doc.data();
          final montoConvertido = (data['montoConvertido'] as num?)?.toDouble() ?? 0.0;
          totalTransferencias += montoConvertido;
        } catch (e) {
          debugPrint('⚠️ Error procesando transacción ${doc.id}: $e');
        }
      }
      
      // Obtener todos los pagos
      final pagosSnap = await _firestore
          .collection('pagos_sucursal')
          .where('sucursalId', isEqualTo: sucursalId)
          .get();
      
      double totalPagos = 0.0;
      for (var doc in pagosSnap.docs) {
        try {
          final data = doc.data();
          final monto = (data['monto'] as num?)?.toDouble() ?? 0.0;
          totalPagos += monto;
        } catch (e) {
          debugPrint('⚠️ Error procesando pago ${doc.id}: $e');
        }
      }
      
      // Calcular saldo real
      final saldoReal = sucursal.fondoInicial + totalPagos - totalTransferencias;
      
      debugPrint('📊 Cálculo de saldo:');
      debugPrint('   Fondo inicial: ${sucursal.fondoInicial}');
      debugPrint('   Pagos acumulados: $totalPagos');
      debugPrint('   Transferencias confirmadas: $totalTransferencias');
      debugPrint('   Saldo real: $saldoReal');
      
      // Aplicar regla de negocio
      double nuevoFondo;
      double nuevaDeuda;
      
      if (saldoReal >= 0) {
        nuevoFondo = saldoReal;
        nuevaDeuda = 0.0;
      } else {
        nuevoFondo = 0.0;
        nuevaDeuda = saldoReal.abs();
      }
      
      debugPrint('✅ Nuevo estado: Fondo=$nuevoFondo, Deuda=$nuevaDeuda');
      
      // Actualizar sucursal
      final updated = sucursal.copyWith(
        fondoActual: nuevoFondo,
        deuda: nuevaDeuda,
        updatedAt: DateTime.now(),
      );
      
      await save(updated);
      debugPrint('✅ Estado de sucursal recalculado correctamente');
    } catch (e, stackTrace) {
      debugPrint('❌ Error recalculando estado de sucursal: $e');
      debugPrint('StackTrace: $stackTrace');
      rethrow;
    }
  }

  Future<void> updateTasaActual(String id, double tasa) async {
    try {
      final sucursal = await getById(id);
      if (sucursal == null) return;
      
      final updated = sucursal.copyWith(
        tasaActual: tasa,
        updatedAt: DateTime.now(),
      );
      await save(updated);
      debugPrint('✅ Tasa activa actualizada: $tasa para sucursal $id');
    } catch (e) {
      debugPrint('❌ Error updating tasa activa: $e');
      rethrow;
    }
  }

  /// Stream en tiempo real de todas las sucursales
  Stream<List<Sucursal>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Sucursal.fromJson(data);
      }).toList();
    });
  }

  /// Stream en tiempo real de una sucursal específica
  Stream<Sucursal?> streamById(String id) {
    return _ref.doc(id).snapshots().map((doc) {
      if (!doc.exists) return null;
      final data = doc.data()!;
      data['id'] = doc.id;
      return Sucursal.fromJson(data);
    });
  }
}
