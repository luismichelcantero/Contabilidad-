import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:flutter/foundation.dart';

class PagoSucursalService {
  final _firestore = FirebaseFirestore.instance;
  final String _collection = 'pagos_sucursal';

  static const double montoTolerance = 0.01;

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  static bool isSameLocalDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  Future<List<PagoSucursal>> getAll() async {
    try {
      final snapshot = await _ref.get();
      final pagos = <PagoSucursal>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          pagos.add(PagoSucursal.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parseando pago ${doc.id}: $e - continuando...');
        }
      }
      
      return pagos;
    } catch (e) {
      debugPrint('Error loading pagos from Firestore: $e');
      return [];
    }
  }

  Future<List<PagoSucursal>> getBySucursal(String sucursalId) async {
    try {
      final snapshot = await _ref.where('sucursalId', isEqualTo: sucursalId).get();
      final pagos = <PagoSucursal>[];
      
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          pagos.add(PagoSucursal.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parseando pago ${doc.id}: $e - continuando...');
        }
      }
      
      return pagos;
    } catch (e) {
      debugPrint('Error loading pagos by sucursal: $e');
      return [];
    }
  }

  Future<void> save(PagoSucursal pago) async {
    try {
      final data = pago.toJson();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastSyncedAt'] = FieldValue.serverTimestamp();
      data['syncStatus'] = SyncStatus.SYNCED.index;  // Guardar como int, no String
      
      await _ref.doc(pago.id).set(data, SetOptions(merge: true));
      debugPrint('✅ Pago guardado en Firestore: ${pago.id}');
    } catch (e) {
      debugPrint('❌ Error saving pago to Firestore: $e');
      rethrow;
    }
  }

  Future<void> delete(String id) async {
    try {
      await _ref.doc(id).delete();
      debugPrint('✅ Pago eliminado de Firestore: $id');
    } catch (e) {
      debugPrint('❌ Error deleting pago from Firestore: $e');
      rethrow;
    }
  }

  /// Stream en tiempo real de todos los pagos
  Stream<List<PagoSucursal>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      final pagos = <PagoSucursal>[];
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          pagos.add(PagoSucursal.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parseando pago ${doc.id} en stream: $e');
        }
      }
      return pagos;
    });
  }

  /// Stream en tiempo real de pagos por sucursal
  Stream<List<PagoSucursal>> streamBySucursal(String sucursalId) {
    return _ref
        .where('sucursalId', isEqualTo: sucursalId)
        .snapshots()
        .map((snapshot) {
      final pagos = <PagoSucursal>[];
      for (var doc in snapshot.docs) {
        try {
          final data = doc.data();
          data['id'] = doc.id;
          pagos.add(PagoSucursal.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parseando pago ${doc.id} en stream: $e');
        }
      }
      return pagos;
    });
  }

  /// Candidatos de PagoSucursal para vincular con una EntregaMensajero tipo SUCURSAL.
  ///
  /// Regla: misma sucursal, mismo día (zona local), y `origen == OrigenPago.MENSAJERO`.
  /// Guard adicional: solo participan registros con `estadoAplicacionSucursal` presente
  /// (o ya vinculados vía `entregaMensajeroId`). Si el campo no existe (null), no participa.
  ///
  /// Nota: no filtramos por monto aquí para que el selector muestre "todos".
  Future<List<PagoSucursal>> getMensajeroCandidatesBySucursalAndDay({required String sucursalId, required DateTime day}) async {
    final pagos = await getBySucursal(sucursalId);
    final filtered = pagos
        .where((p) => p.origen == OrigenPago.MENSAJERO && isSameLocalDay(p.fecha, day))
        .where((p) => p.estadoAplicacionSucursal != null || (p.entregaMensajeroId != null && p.entregaMensajeroId!.trim().isNotEmpty))
        .toList();
    filtered.sort((a, b) => b.fecha.compareTo(a.fecha));
    return filtered;
  }

  /// Busca un pago existente (origen mensajero) que cumpla el match fuerte.
  ///
  /// Match: misma sucursal + mismo día + abs(monto diff) <= 0.01.
  Future<PagoSucursal?> findMensajeroStrongMatch({required String sucursalId, required DateTime day, required double monto}) async {
    final candidates = await getMensajeroCandidatesBySucursalAndDay(sucursalId: sucursalId, day: day);
    for (final p in candidates) {
      if ((p.monto - monto).abs() <= montoTolerance) return p;
    }
    return null;
  }
}
