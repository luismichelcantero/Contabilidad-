import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/tasa_sucursal.dart';
import 'package:flutter/foundation.dart';

class TasaSucursalService {
  final _firestore = FirebaseFirestore.instance;
  final _collection = 'tasas_sucursal';

  /// Obtener tasa específica para una sucursal y método
  Future<double?> getTasa(String sucursalId, String metodoId) async {
    try {
      final snapshot = await _firestore.collection(_collection)
        .where('sucursalId', isEqualTo: sucursalId)
        .where('metodoId', isEqualTo: metodoId)
        .limit(1)
        .get();
      
      if (snapshot.docs.isEmpty) return null;
      
      final tasa = TasaSucursal.fromJson(snapshot.docs.first.data());
      return tasa.tasa;
    } catch (e) {
      debugPrint('❌ Error obteniendo tasa: $e');
      return null;
    }
  }

  /// Obtener todas las tasas de una sucursal
  Future<Map<String, double>> getTasasBySucursal(String sucursalId) async {
    try {
      final snapshot = await _firestore.collection(_collection)
        .where('sucursalId', isEqualTo: sucursalId)
        .get();
      
      final tasas = <String, double>{};
      for (final doc in snapshot.docs) {
        final tasa = TasaSucursal.fromJson(doc.data());
        tasas[tasa.metodoId] = tasa.tasa;
      }
      
      return tasas;
    } catch (e) {
      debugPrint('❌ Error obteniendo tasas de sucursal: $e');
      return {};
    }
  }

  /// Guardar o actualizar tasa
  Future<void> saveTasa({
    required String sucursalId,
    required String metodoId,
    required double tasa,
    String? updatedBy,
  }) async {
    try {
      // Buscar si ya existe una tasa para esta combinación
      final snapshot = await _firestore.collection(_collection)
        .where('sucursalId', isEqualTo: sucursalId)
        .where('metodoId', isEqualTo: metodoId)
        .limit(1)
        .get();
      
      final id = snapshot.docs.isEmpty 
        ? '${sucursalId}_${metodoId}' 
        : snapshot.docs.first.id;
      
      final tasaSucursal = TasaSucursal(
        id: id,
        sucursalId: sucursalId,
        metodoId: metodoId,
        tasa: tasa,
        updatedAt: DateTime.now(),
        updatedBy: updatedBy,
      );
      
      await _firestore.collection(_collection).doc(id).set(tasaSucursal.toJson());
      debugPrint('✅ Tasa guardada: sucursal=$sucursalId, metodo=$metodoId, tasa=$tasa');
    } catch (e, stack) {
      debugPrint('❌ Error guardando tasa: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Eliminar tasas de un método (cuando se elimina el método)
  Future<void> deleteTasasByMetodo(String metodoId) async {
    try {
      final snapshot = await _firestore.collection(_collection)
        .where('metodoId', isEqualTo: metodoId)
        .get();
      
      for (final doc in snapshot.docs) {
        await doc.reference.delete();
      }
      
      debugPrint('✅ Tasas del método eliminadas: $metodoId');
    } catch (e) {
      debugPrint('❌ Error eliminando tasas del método: $e');
    }
  }

  /// Eliminar todas las tasas de una sucursal
  Future<void> deleteTasasBySucursal(String sucursalId) async {
    try {
      final snapshot = await _firestore.collection(_collection)
        .where('sucursalId', isEqualTo: sucursalId)
        .get();
      
      for (final doc in snapshot.docs) {
        await doc.reference.delete();
      }
      
      debugPrint('✅ Tasas de sucursal eliminadas: $sucursalId');
    } catch (e) {
      debugPrint('❌ Error eliminando tasas de sucursal: $e');
    }
  }

  /// ELIMINADA: Ya no inicializamos tasas por defecto con valor 1.0
  /// Las tasas deben ser configuradas explícitamente por el usuario
  /// Este método se mantiene solo para compatibilidad pero no hace nada
  @Deprecated('Las tasas deben configurarse explícitamente, no usar valores por defecto')
  Future<void> inicializarTasasPorDefecto(String sucursalId, List<String> metodosIds, {double tasaDefault = 1.0}) async {
    // Ya no se crean tasas automáticamente
    // El usuario debe configurarlas explícitamente desde la UI
    debugPrint('⚠️ inicializarTasasPorDefecto está deprecado y no hace nada');
  }
}
