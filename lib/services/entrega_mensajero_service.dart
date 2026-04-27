import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:flutter/foundation.dart';

class EntregaMensajeroService {
  final _firestore = FirebaseFirestore.instance;
  final String _collection = 'entregas_mensajero';
  final _pagoSucursalService = PagoSucursalService();

  static const double montoTolerance = 0.01;

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  /// Stream global de todas las entregas.
  ///
  /// Nota: este stream es la base para cálculos agregados (p.ej. balance de mensajeros)
  /// y evita abrir un stream por mensajero.
  Stream<List<EntregaMensajero>> getAllEntregasStream() {
    return _ref.snapshots().map((snapshot) {
      final entregas = <EntregaMensajero>[];
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega (stream) ${doc.id}: $e');
        }
      }
      return entregas;
    }).handleError((e) {
      debugPrint('❌ Error en getAllEntregasStream: $e');
    });
  }

  static bool isSameLocalDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  /// Busca una entrega tipo SUCURSAL equivalente (anti-duplicado) por regla fuerte.
  ///
  /// Match: misma sucursal + mismo día (local) + abs(monto diff) <= 0.01.
  ///
  /// Nota: no filtra por mensajeroId porque la regla confirmada no lo incluye.
  Future<EntregaMensajero?> findSucursalStrongMatch({required String sucursalId, required DateTime day, required double monto}) async {
    final candidates = await getSucursalCandidatesBySucursalAndDay(sucursalId: sucursalId, day: day);
    for (final e in candidates) {
      if ((e.monto - monto).abs() <= montoTolerance) return e;
    }
    return null;
  }

  Future<List<EntregaMensajero>> getAll() async {
    try {
      final snapshot = await _ref.get();
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    } catch (e) {
      debugPrint('Error loading entregas from Firestore: $e');
      return [];
    }
  }

  Future<List<EntregaMensajero>> getByMensajero(String mensajeroId) async {
    try {
      final snapshot = await _ref.where('mensajeroId', isEqualTo: mensajeroId).get();
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    } catch (e) {
      debugPrint('Error loading entregas by mensajero: $e');
      return [];
    }
  }

  Future<void> save(EntregaMensajero entrega) async {
    try {
      // Validaciones de integridad (evitan que luego no se refleje en la sucursal)
      if (entrega.tipo == TipoDestino.CLIENTE_SUCURSAL) {
        final sid = entrega.sucursalId;
        if (sid == null || sid.trim().isEmpty) {
          debugPrint(
            '❌ EntregaMensajeroService.save - tipo CLIENTE_SUCURSAL requiere sucursalId. entregaId=${entrega.id}',
          );
          throw Exception('Entrega CLIENTE_SUCURSAL requiere sucursalId (entregaId=${entrega.id})');
        }
      }

      // Base de datos: obtener JSON del modelo (con createdAt obligatorio)
      final data = entrega.toJson();
      
      // Adaptación Firestore: sobrescribir campos de control
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastSyncedAt'] = FieldValue.serverTimestamp();
      data['syncStatus'] = 'SYNCED';

      await _ref.doc(entrega.id).set(data);
      debugPrint('✅ Entrega guardada exitosamente: ${entrega.id}');

      // Opción 1: persistir también como PagoSucursal para histórico y para que
      // se refleje automáticamente en "Pagos del día" de la sucursal.
      if (entrega.tipo == TipoDestino.CLIENTE_SUCURSAL) {
        final sid = entrega.sucursalId;
        if (sid != null && sid.trim().isNotEmpty) {
          final pagoId = 'mensajero_${entrega.id}';
          final pago = PagoSucursal(
            id: pagoId,
            sucursalId: sid,
            monto: entrega.monto,
            moneda: entrega.moneda,
            origen: OrigenPago.MENSAJERO,
            fecha: entrega.fecha,
            // Mantener timestamps del evento para trazabilidad; Firestore
            // sobreescribirá updatedAt con serverTimestamp en el service.
            createdAt: entrega.createdAt,
            updatedAt: entrega.updatedAt,
          );
          await _pagoSucursalService.save(pago);
          debugPrint('✅ PagoSucursal espejo (mensajero) guardado: $pagoId (entrega=${entrega.id})');
        }
      }
    } catch (e) {
      debugPrint('❌ Error guardando entrega: $e');
      rethrow;
    }
  }

  /// Candidatos de EntregaMensajero para vincular con un PagoSucursal (solo tipo SUCURSAL).
  ///
  /// Regla: misma sucursal, mismo día (zona local), y `tipo == TipoDestino.SUCURSAL`.
  /// Guard adicional: solo participan registros con `estadoAplicacionSucursal` presente
  /// (o ya vinculados vía `pagoSucursalId`). Si el campo no existe (null), no participa.
  ///
  /// Nota: no filtramos por monto aquí para que el selector muestre "todos".
  Future<List<EntregaMensajero>> getSucursalCandidatesBySucursalAndDay({required String sucursalId, required DateTime day}) async {
    final entregas = await getBySucursal(sucursalId);
    final filtered = entregas
        .where((e) => e.tipo == TipoDestino.SUCURSAL && isSameLocalDay(e.fecha, day))
        .where((e) => e.estadoAplicacionSucursal != null || (e.pagoSucursalId != null && e.pagoSucursalId!.trim().isNotEmpty))
        .toList();
    filtered.sort((a, b) => b.fecha.compareTo(a.fecha));
    return filtered;
  }

  /// Vincula una entrega (tipo SUCURSAL) con un pago (origen MENSAJERO) sin duplicar.
  ///
  /// MVP: si el PagoSucursal ya está vinculado a otra entrega, se bloquea.
  Future<void> vincularEntregaConPagoSucursal({required EntregaMensajero entrega, required PagoSucursal pago}) async {
    if (entrega.tipo != TipoDestino.SUCURSAL) {
      throw Exception('Solo se permite vincular entregas tipo SUCURSAL');
    }
    if (entrega.estadoAplicacionSucursal == null && (entrega.pagoSucursalId == null || entrega.pagoSucursalId!.trim().isEmpty)) {
      throw Exception('Esta entrega no participa en el sistema híbrido (estadoAplicacionSucursal es null)');
    }
    final sid = entrega.sucursalId;
    if (sid == null || sid.trim().isEmpty) {
      throw Exception('Entrega tipo SUCURSAL requiere sucursalId');
    }
    if (pago.origen != OrigenPago.MENSAJERO) {
      throw Exception('Solo se permite vincular pagos con origen MENSAJERO');
    }
    if (pago.estadoAplicacionSucursal == null && (pago.entregaMensajeroId == null || pago.entregaMensajeroId!.trim().isEmpty)) {
      throw Exception('Este pago no participa en el sistema híbrido (estadoAplicacionSucursal es null)');
    }
    if (pago.sucursalId != sid) {
      throw Exception('La sucursal del pago no coincide con la entrega');
    }
    if (!isSameLocalDay(pago.fecha, entrega.fecha)) {
      throw Exception('La fecha (día) del pago no coincide con la entrega');
    }

    final entregaRef = _ref.doc(entrega.id);
    final pagoRef = _firestore.collection('pagos_sucursal').doc(pago.id);

    await _firestore.runTransaction((tx) async {
      final entregaSnap = await tx.get(entregaRef);
      if (!entregaSnap.exists) throw Exception('La entrega ya no existe');
      final entregaData = Map<String, dynamic>.from(entregaSnap.data() as Map<String, dynamic>);
      final currentPagoId = entregaData['pagoSucursalId'] as String?;
      if (currentPagoId != null && currentPagoId.isNotEmpty && currentPagoId != pago.id) {
        throw Exception('Esta entrega ya está vinculada a otro pago');
      }

      final pagoSnap = await tx.get(pagoRef);
      if (!pagoSnap.exists) throw Exception('El pago ya no existe');
      final pagoData = Map<String, dynamic>.from(pagoSnap.data() as Map<String, dynamic>);
      final currentEntregaId = pagoData['entregaMensajeroId'] as String?;
      if (currentEntregaId != null && currentEntregaId.isNotEmpty && currentEntregaId != entrega.id) {
        throw Exception('Este pago ya está vinculado a otra entrega');
      }

      tx.set(
        entregaRef,
        {
          'pagoSucursalId': pago.id,
          'estadoAplicacionSucursal': 'VINCULADO',
          'origenRegistro': entregaData['origenRegistro'] ?? 'MENSAJERIA',
          'updatedAt': FieldValue.serverTimestamp(),
          'lastSyncedAt': FieldValue.serverTimestamp(),
          'syncStatus': 'SYNCED',
        },
        SetOptions(merge: true),
      );

      tx.set(
        pagoRef,
        {
          'entregaMensajeroId': entrega.id,
          'estadoAplicacionSucursal': 'VINCULADO',
          'origenRegistro': pagoData['origenRegistro'] ?? 'PAGO_SUCURSAL',
          'updatedAt': FieldValue.serverTimestamp(),
          'lastSyncedAt': FieldValue.serverTimestamp(),
          'syncStatus': SyncStatus.SYNCED.index,
        },
        SetOptions(merge: true),
      );
    });
  }

  /// Obtiene pagos a clientes de una sucursal.
  ///
  /// Fuente de verdad: documentos de `entregas_mensajero`.
  ///
  /// Nota de robustez: históricamente pueden existir entregas tipo CLIENTE_SUCURSAL
  /// con `sucursalId` vacío/null. Para no perder historial, hacemos un fallback por
  /// `destino == sucursalNombre` y luego filtramos localmente.
  Future<List<EntregaMensajero>> getPagosClientesSucursal({
    required String sucursalId,
    required String sucursalNombre,
  }) async {
    try {
      final entregas = <EntregaMensajero>[];
      final ids = <String>{};

      // 1) Camino ideal: sucursalId
      final snapById = await _ref.where('sucursalId', isEqualTo: sucursalId).get();
      for (final doc in snapById.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          final e = EntregaMensajero.fromJson(data);
          if (ids.add(e.id)) entregas.add(e);
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id} (by sucursalId): $e');
        }
      }

      // 2) Fallback: destino == nombre sucursal (solo si faltó sucursalId)
      // Evitamos queries con múltiples where (índices compuestos) para no romper.
      final snapByDestino = await _ref.where('destino', isEqualTo: sucursalNombre).get();
      for (final doc in snapByDestino.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          final e = EntregaMensajero.fromJson(data);
          final sid = e.sucursalId;

          final esClienteSucursal = e.tipo == TipoDestino.CLIENTE_SUCURSAL;
          final faltaSucursalId = sid == null || sid.trim().isEmpty;
          if (esClienteSucursal && faltaSucursalId) {
            if (ids.add(e.id)) entregas.add(e);
          }
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id} (by destino): $e');
        }
      }

      return entregas;
    } catch (e) {
      debugPrint('Error loading entregas pagos clientes sucursal: $e');
      return [];
    }
  }

  Future<void> delete(String id) async {
    try {
      await _ref.doc(id).delete();
      debugPrint('✅ Entrega eliminada de Firestore: $id');

      // Mantener consistente el histórico: borrar el pago espejo si existe.
      final pagoId = 'mensajero_$id';
      try {
        await _pagoSucursalService.delete(pagoId);
      } catch (e) {
        // Si no existe, ignorar.
        debugPrint('ℹ️ No se pudo eliminar PagoSucursal espejo $pagoId (posiblemente no existe): $e');
      }
    } catch (e) {
      debugPrint('❌ Error deleting entrega from Firestore: $e');
      rethrow;
    }
  }

  /// Stream en tiempo real de todas las entregas
  Stream<List<EntregaMensajero>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    });
  }

  /// Stream en tiempo real de entregas por mensajero
  Stream<List<EntregaMensajero>> streamByMensajero(String mensajeroId) {
    return _ref
        .where('mensajeroId', isEqualTo: mensajeroId)
        .snapshots()
        .map((snapshot) {
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    });
  }

  /// Obtener pagos a clientes de una sucursal específica
  Future<List<EntregaMensajero>> getBySucursal(String sucursalId) async {
    try {
      final snapshot = await _ref.where('sucursalId', isEqualTo: sucursalId).get();
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    } catch (e) {
      debugPrint('Error loading entregas by sucursal: $e');
      return [];
    }
  }

  /// Stream en tiempo real de pagos a clientes de una sucursal
  Stream<List<EntregaMensajero>> streamBySucursal(String sucursalId) {
    return _ref
        .where('sucursalId', isEqualTo: sucursalId)
        .snapshots()
        .map((snapshot) {
      final entregas = <EntregaMensajero>[];
      
      for (final doc in snapshot.docs) {
        try {
          final data = Map<String, dynamic>.from(doc.data());
          data['id'] ??= doc.id;
          entregas.add(EntregaMensajero.fromJson(data));
        } catch (e) {
          debugPrint('⚠️ Error parsing entrega ${doc.id}: $e');
        }
      }
      
      return entregas;
    });
  }
}
