import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/acumulado_externo.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

class AcumuladoExternoService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final _collectionAcumulados = 'acumulados_externos';
  final _collectionMovimientos = 'movimientos_acumulados';

  // ============================================================================
  // ACUMULADOS EXTERNOS (Catálogo)
  // ============================================================================

  /// Obtiene todos los acumulados externos
  Future<List<AcumuladoExterno>> getAll() async {
    try {
      final snapshot = await _db.collection(_collectionAcumulados)
        .orderBy('nombre')
        .get();
      return snapshot.docs.map((doc) => 
        AcumuladoExterno.fromJson({...doc.data(), 'id': doc.id})
      ).toList();
    } catch (e) {
      debugPrint('Error loading acumulados externos: $e');
      return [];
    }
  }

  /// Obtiene acumulados externos activos
  Future<List<AcumuladoExterno>> getActivos() async {
    try {
      final snapshot = await _db.collection(_collectionAcumulados)
        .where('activo', isEqualTo: true)
        .orderBy('nombre')
        .get();
      return snapshot.docs.map((doc) => 
        AcumuladoExterno.fromJson({...doc.data(), 'id': doc.id})
      ).toList();
    } catch (e) {
      debugPrint('Error loading acumulados activos: $e');
      return [];
    }
  }

  /// Obtiene acumulado externo por ID
  Future<AcumuladoExterno?> getById(String id) async {
    try {
      final doc = await _db.collection(_collectionAcumulados).doc(id).get();
      if (!doc.exists) return null;
      return AcumuladoExterno.fromJson({...doc.data()!, 'id': doc.id});
    } catch (e) {
      debugPrint('Error loading acumulado externo: $e');
      return null;
    }
  }

  /// Crea un nuevo acumulado externo
  Future<AcumuladoExterno> createAcumulado(AcumuladoExterno acumulado) async {
    final id = acumulado.id.isEmpty ? const Uuid().v4() : acumulado.id;
    final now = DateTime.now();
    
    final nuevo = acumulado.copyWith(
      id: id,
      createdAt: now,
      updatedAt: now,
    );
    
    await _db.collection(_collectionAcumulados).doc(id).set(nuevo.toJson());
    return nuevo;
  }

  /// Actualiza un acumulado externo existente
  Future<void> updateAcumulado(AcumuladoExterno acumulado) async {
    final actualizado = acumulado.copyWith(updatedAt: DateTime.now());
    await _db.collection(_collectionAcumulados).doc(acumulado.id).update(actualizado.toJson());
  }

  /// Elimina un acumulado externo
  Future<void> deleteAcumulado(String id) async {
    // Eliminar también todos los movimientos asociados
    final movimientos = await getMovimientosByAcumulado(id);
    for (var mov in movimientos) {
      await deleteMovimiento(mov.id);
    }
    await _db.collection(_collectionAcumulados).doc(id).delete();
  }

  // ============================================================================
  // MOVIMIENTOS DE ACUMULADOS
  // ============================================================================

  /// Obtiene todos los movimientos de un acumulado
  Future<List<MovimientoAcumulado>> getMovimientosByAcumulado(String acumuladoId) async {
    try {
      final snapshot = await _db.collection(_collectionMovimientos)
        .where('acumuladoId', isEqualTo: acumuladoId)
        .orderBy('fecha', descending: true)
        .get();
      return snapshot.docs.map((doc) => 
        MovimientoAcumulado.fromJson({...doc.data(), 'id': doc.id})
      ).toList();
    } catch (e) {
      debugPrint('Error loading movimientos: $e');
      return [];
    }
  }

  /// Obtiene movimientos de un acumulado por fecha específica
  Future<List<MovimientoAcumulado>> getMovimientosByAcumuladoFecha(
    String acumuladoId,
    DateTime fecha,
  ) async {
    final inicioDia = DateTime(fecha.year, fecha.month, fecha.day);
    final finDia = inicioDia.add(const Duration(days: 1));

    // Prefer server-side filtering (best performance) BUT be resilient:
    // If older docs stored `fecha` as String (or types got mixed), Firestore range queries can fail
    // or return empty. In that case we fallback to client-side filtering.
    try {
      final snapshot = await _db.collection(_collectionMovimientos)
        .where('acumuladoId', isEqualTo: acumuladoId)
        .where('fecha', isGreaterThanOrEqualTo: inicioDia)
        .where('fecha', isLessThan: finDia)
        .orderBy('fecha', descending: true)
        .get();

      return snapshot.docs.map((doc) => MovimientoAcumulado.fromJson({...doc.data(), 'id': doc.id})).toList();
    } catch (e) {
      debugPrint('Error loading movimientos by fecha (fallback to in-memory filter): $e');
      try {
        final snapshot = await _db.collection(_collectionMovimientos)
          .where('acumuladoId', isEqualTo: acumuladoId)
          .get();

        final movimientos = snapshot.docs
          .map((doc) => MovimientoAcumulado.fromJson({...doc.data(), 'id': doc.id}))
          .where((m) => !m.fecha.isBefore(inicioDia) && m.fecha.isBefore(finDia))
          .toList();
        movimientos.sort((a, b) => b.fecha.compareTo(a.fecha));
        return movimientos;
      } catch (e2) {
        debugPrint('Fallback also failed: $e2');
        return [];
      }
    }
  }

  /// Obtiene movimiento por ID
  Future<MovimientoAcumulado?> getMovimientoById(String id) async {
    try {
      final doc = await _db.collection(_collectionMovimientos).doc(id).get();
      if (!doc.exists) return null;
      return MovimientoAcumulado.fromJson({...doc.data()!, 'id': doc.id});
    } catch (e) {
      debugPrint('Error loading movimiento: $e');
      return null;
    }
  }

  /// Crea un nuevo movimiento
  Future<MovimientoAcumulado> createMovimiento(MovimientoAcumulado movimiento) async {
    final id = movimiento.id.isEmpty ? const Uuid().v4() : movimiento.id;
    final now = DateTime.now();
    
    final nuevo = movimiento.copyWith(
      id: id,
      createdAt: now,
      updatedAt: now,
    );
    
    await _db.collection(_collectionMovimientos).doc(id).set(nuevo.toJson());
    return nuevo;
  }

  /// Actualiza un movimiento existente
  Future<void> updateMovimiento(MovimientoAcumulado movimiento) async {
    final actualizado = movimiento.copyWith(updatedAt: DateTime.now());
    await _db.collection(_collectionMovimientos).doc(movimiento.id).update(actualizado.toJson());
  }

  /// Elimina un movimiento
  Future<void> deleteMovimiento(String id) async {
    await _db.collection(_collectionMovimientos).doc(id).delete();
  }

  // ============================================================================
  // CÁLCULOS Y RESÚMENES
  // ============================================================================

  /// Calcula el total manual de un acumulado para una fecha
  Future<double> calcularTotalManual(String acumuladoId, DateTime fecha) async {
    final movimientos = await getMovimientosByAcumuladoFecha(acumuladoId, fecha);
    return movimientos.fold<double>(0.0, (double sum, MovimientoAcumulado m) => sum + m.monto);
  }

  /// Calcula la suma de TODOS los movimientos manuales anteriores a la fecha seleccionada.
  /// Regla: incluye cualquier tipo/descripcion, y es estrictamente fecha < inicioDia(fecha).
  Future<double> calcularTotalManualAnterior(String acumuladoId, DateTime fecha) async {
    try {
      final inicioDia = DateTime(fecha.year, fecha.month, fecha.day);
      final snapshot = await _db.collection(_collectionMovimientos)
        .where('acumuladoId', isEqualTo: acumuladoId)
        .where('fecha', isLessThan: inicioDia)
        .get();

      double total = 0.0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final monto = data['monto'];
        if (monto is num) total += monto.toDouble();
      }
      return total;
    } catch (e) {
      debugPrint('Error calcularTotalManualAnterior: $e');
      return 0.0;
    }
  }

  /// Obtiene totales manuales de todos los acumulados activos para una fecha
  Future<Map<String, double>> getTotalesManualesByFecha(DateTime fecha) async {
    final acumulados = await getActivos();
    final totales = <String, double>{};
    
    for (var acumulado in acumulados) {
      final total = await calcularTotalManual(acumulado.id, fecha);
      if (total > 0) {
        totales[acumulado.nombre] = total;
      }
    }
    
    return totales;
  }
}
