import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:flutter/foundation.dart';

class MensajeroService {
  final _firestore = FirebaseFirestore.instance;
  final String _collection = 'mensajeros';
  final _entregaService = EntregaMensajeroService();
  final _transaccionService = TransaccionService();

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  Future<List<Mensajero>> getAll() async {
    try {
      final snapshot = await _ref.get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Mensajero.fromJson(data);
      }).toList();
    } catch (e) {
      debugPrint('Error loading mensajeros from Firestore: $e');
      return [];
    }
  }

  Future<Mensajero?> getById(String id) async {
    try {
      final doc = await _ref.doc(id).get();
      if (!doc.exists) return null;
      
      final data = doc.data()!;
      data['id'] = doc.id;
      return Mensajero.fromJson(data);
    } catch (e) {
      debugPrint('Error loading mensajero by id: $e');
      return null;
    }
  }

  /// Guarda un mensajero y actualiza la referencia bidireccional del vínculo si existe
  Future<void> save(Mensajero mensajero, {String? sucursalVinculadaAnterior}) async {
    try {
      final data = mensajero.toJson();
      data['updatedAt'] = FieldValue.serverTimestamp();
      data['lastSyncedAt'] = FieldValue.serverTimestamp();
      
      if (mensajero.createdAt == null) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      
      await _ref.doc(mensajero.id).set(data, SetOptions(merge: true));
      debugPrint('✅ Mensajero guardado: ${mensajero.id}');
      
      // QUITAR VÍNCULO ANTERIOR SI CAMBIÓ LA SUCURSAL VINCULADA
      if (sucursalVinculadaAnterior != null && 
          sucursalVinculadaAnterior != mensajero.sucursalVinculadaId) {
        await _firestore.collection('sucursales').doc(sucursalVinculadaAnterior).update({
          'mensajeroVinculadoId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        debugPrint('✅ Vínculo anterior quitado: $sucursalVinculadaAnterior');
      }
      
      // CREAR NUEVO VÍNCULO SI EXISTE
      if (mensajero.sucursalVinculadaId != null) {
        await _firestore.collection('sucursales').doc(mensajero.sucursalVinculadaId!).update({
          'mensajeroVinculadoId': mensajero.id,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        debugPrint('✅ Vínculo creado con sucursal: ${mensajero.sucursalVinculadaId}');
      }
    } catch (e) {
      debugPrint('❌ Error saving mensajero: $e');
      rethrow;
    }
  }

  /// Elimina un mensajero y quita el vínculo si existe
  /// NO transfiere fondos - la sucursal vuelve a su estado original
  Future<void> delete(String id) async {
    try {
      final mensajero = await getById(id);
      
      // Si está vinculado, solo quitar el vínculo (sin transferencias)
      if (mensajero != null && mensajero.sucursalVinculadaId != null) {
        debugPrint('⚠️ Eliminando mensajero vinculado: solo quitando vínculo');
        
        await _firestore.collection('sucursales').doc(mensajero.sucursalVinculadaId!).update({
          'mensajeroVinculadoId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        debugPrint('✅ Vínculo quitado - sucursal vuelve a su estado original');
      }
      
      await _ref.doc(id).delete();
      debugPrint('✅ Mensajero eliminado: $id');
    } catch (e) {
      debugPrint('❌ Error deleting mensajero: $e');
      rethrow;
    }
  }

  Future<void> updateFondo(String id, double monto) async {
    try {
      final mensajero = await getById(id);
      if (mensajero == null) return;
      
      final updated = mensajero.copyWith(
        fondo: mensajero.fondo + monto,
        updatedAt: DateTime.now(),
      );
      await save(updated);
    } catch (e) {
      debugPrint('❌ Error updating fondo: $e');
      rethrow;
    }
  }

  Future<void> updateDeuda(String id, double monto) async {
    try {
      final mensajero = await getById(id);
      if (mensajero == null) return;
      
      final updated = mensajero.copyWith(
        deuda: mensajero.deuda + monto,
        updatedAt: DateTime.now(),
      );
      await save(updated);
    } catch (e) {
      debugPrint('❌ Error updating deuda: $e');
      rethrow;
    }
  }

  Future<List<Mensajero>> getMensajerosEnDeuda() async {
    final all = await getAll();
    final enDeuda = <Mensajero>[];
    
    for (var m in all) {
      final entregas = await _entregaService.getByMensajero(m.id);
      final calculo = CalculosHelper.calcularSaldoMensajeroReal(
        mensajero: m,
        entregas: entregas,
      );
      
      if (calculo.esDeuda) {
        enDeuda.add(m);
      }
    }
    
    return enDeuda;
  }

  Future<CalculoMensajero> calcularSaldo(String mensajeroId) async {
    final mensajero = await getById(mensajeroId);
    if (mensajero == null) {
      return CalculoMensajero(
        fondoRecibido: 0,
        totalEntregas: 0,
        totalComisiones: 0,
      );
    }
    
    final entregas = await _entregaService.getByMensajero(mensajeroId);
    
    return CalculosHelper.calcularSaldoMensajeroReal(
      mensajero: mensajero,
      entregas: entregas,
    );
  }

  /// Desvincula un mensajero de su sucursal
  /// Solo quita el vínculo - NO transfiere fondos
  /// Ambos vuelven a su estado real original
  Future<void> desvincularDeSucursal(String mensajeroId) async {
    try {
      final mensajero = await getById(mensajeroId);
      if (mensajero == null) {
        throw Exception('Mensajero no encontrado');
      }
      
      if (mensajero.sucursalVinculadaId == null) {
        throw Exception('El mensajero no está vinculado');
      }
      
      final sucursalId = mensajero.sucursalVinculadaId!;
      
      // Solo quitar el vínculo - sin transferencias
      final mensajeroDesvinculado = mensajero.copyWith(
        clearSucursalVinculada: true,
        updatedAt: DateTime.now(),
      );
      
      await _ref.doc(mensajeroId).set(mensajeroDesvinculado.toJson(), SetOptions(merge: true));
      
      // Quitar vínculo de la sucursal también
      await _firestore.collection('sucursales').doc(sucursalId).update({
        'mensajeroVinculadoId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      
      debugPrint('✅ MENSAJERO DESVINCULADO');
      debugPrint('   Mensajero: ${mensajero.nombre}');
      debugPrint('   Sucursal: $sucursalId');
      debugPrint('   Ambos vuelven a su estado real original');
    } catch (e) {
      debugPrint('❌ Error desvinculando mensajero: $e');
      rethrow;
    }
  }

  /// Valida que se pueda crear un vínculo (relación 1 a 1)
  Future<bool> puedeVincularASucursal(String mensajeroId, String sucursalId) async {
    try {
      // Verificar que el mensajero no esté ya vinculado
      final mensajero = await getById(mensajeroId);
      if (mensajero?.sucursalVinculadaId != null && 
          mensajero!.sucursalVinculadaId != sucursalId) {
        debugPrint('❌ El mensajero ya está vinculado a otra sucursal');
        return false;
      }
      
      // Verificar que la sucursal no esté ya vinculada
      final sucursalDoc = await _firestore.collection('sucursales').doc(sucursalId).get();
      if (sucursalDoc.exists) {
        final data = sucursalDoc.data()!;
        final mensajeroVinculado = data['mensajeroVinculadoId'] as String?;
        if (mensajeroVinculado != null && mensajeroVinculado != mensajeroId) {
          debugPrint('❌ La sucursal ya está vinculada a otro mensajero');
          return false;
        }
      }
      
      return true;
    } catch (e) {
      debugPrint('❌ Error validando vínculo: $e');
      return false;
    }
  }

  /// Calcula el saldo real de una sucursal (para cálculos de mensajero vinculado)
  Future<double> calcularSaldoRealSucursal(String sucursalId) async {
    try {
      final sucursalDoc = await _firestore.collection('sucursales').doc(sucursalId).get();
      if (!sucursalDoc.exists) return 0.0;
      
      final sucursalData = sucursalDoc.data()!;
      final fondoInicial = (sucursalData['fondoInicial'] as num?)?.toDouble() ?? 0.0;
      
      // Obtener pagos
      final pagosSnap = await _firestore
          .collection('pagos_sucursal')
          .where('sucursalId', isEqualTo: sucursalId)
          .get();
      
      final pagos = pagosSnap.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return PagoSucursal.fromJson(data);
      }).toList();
      
      // Obtener transacciones
      final transacciones = await _transaccionService.getBySucursal(sucursalId);
      
      return CalculosHelper.calcularSaldoRealSucursal(
        fondoInicial: fondoInicial,
        pagos: pagos,
        transacciones: transacciones,
      );
    } catch (e) {
      debugPrint('❌ Error calculando saldo real de sucursal: $e');
      return 0.0;
    }
  }

  /// Stream en tiempo real de todos los mensajeros
  Stream<List<Mensajero>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Mensajero.fromJson(data);
      }).toList();
    });
  }
}
