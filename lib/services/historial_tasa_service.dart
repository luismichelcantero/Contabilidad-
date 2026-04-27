import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/historial_tasa.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:flutter/foundation.dart';

class HistorialTasaService {
  final _firestore = FirebaseFirestore.instance;
  final _collection = 'historial_tasas';

  /// Guardar cambio de tasa
  Future<void> save(HistorialTasa historial) async {
    try {
      await _firestore.collection(_collection).doc(historial.id).set(historial.toJson());
      debugPrint('✅ Historial de tasa guardado: ${historial.id}');
    } catch (e, stack) {
      debugPrint('❌ Error guardando historial de tasa: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Obtener historial por sucursal
  Future<List<HistorialTasa>> getBySucursal(String sucursalId) async {
    try {
      final snapshot = await _firestore
          .collection(_collection)
          .where('sucursalId', isEqualTo: sucursalId)
          .orderBy('createdAt', descending: true)
          .get();
      
      return snapshot.docs.map((doc) => HistorialTasa.fromJson(doc.data())).toList();
    } catch (e) {
      debugPrint('❌ Error obteniendo historial de tasa: $e');
      return [];
    }
  }

  /// Obtener última tasa activa de una sucursal
  Future<HistorialTasa?> getUltimaTasa(String sucursalId) async {
    try {
      final snapshot = await _firestore
          .collection(_collection)
          .where('sucursalId', isEqualTo: sucursalId)
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();
      
      if (snapshot.docs.isEmpty) return null;
      return HistorialTasa.fromJson(snapshot.docs.first.data());
    } catch (e) {
      debugPrint('❌ Error obteniendo última tasa: $e');
      return null;
    }
  }

  /// Obtener última tasa específica para un tipo de envío
  Future<HistorialTasa?> getUltimaTasaPorTipo(String sucursalId, TipoEnvio tipoEnvio) async {
    try {
      final snapshot = await _firestore
          .collection(_collection)
          .where('sucursalId', isEqualTo: sucursalId)
          .where('tipoEnvio', isEqualTo: tipoEnvio.index)
          .orderBy('createdAt', descending: true)
          .limit(1)
          .get();
      
      if (snapshot.docs.isEmpty) return null;
      return HistorialTasa.fromJson(snapshot.docs.first.data());
    } catch (e) {
      debugPrint('❌ Error obteniendo última tasa por tipo: $e');
      return null;
    }
  }

  /// Obtener tasas actuales de todos los tipos de envío para una sucursal
  Future<Map<TipoEnvio, double>> getTasasPorTipo(String sucursalId) async {
    try {
      final tasas = <TipoEnvio, double>{};
      
      for (final tipo in TipoEnvio.values) {
        final historial = await getUltimaTasaPorTipo(sucursalId, tipo);
        if (historial != null) {
          tasas[tipo] = historial.tasa;
        }
      }
      
      return tasas;
    } catch (e) {
      debugPrint('❌ Error obteniendo tasas por tipo: $e');
      return {};
    }
  }

  /// Guardar múltiples tasas (una por cada tipo de envío)
  Future<void> saveMultiple(List<HistorialTasa> historiales) async {
    try {
      final batch = _firestore.batch();
      
      for (final historial in historiales) {
        final docRef = _firestore.collection(_collection).doc(historial.id);
        batch.set(docRef, historial.toJson());
      }
      
      await batch.commit();
      debugPrint('✅ ${historiales.length} tasas guardadas en lote');
    } catch (e, stack) {
      debugPrint('❌ Error guardando tasas múltiples: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }
}
