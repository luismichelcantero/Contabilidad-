import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/tasa_sucursal.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Servicio de migración de datos para normalizar métodos globales y tasas
/// Se ejecuta una sola vez al iniciar la app
class MigrationService {
  final _firestore = FirebaseFirestore.instance;
  static const String _migrationKey = 'migration_v1_completed';

  /// Métodos base que deben tener IDs estables
  static const Map<String, String> metodosBaseIds = {
    'ZELLE': 'zelle',
    'PAYPAL': 'paypal',
    'CASHAPP': 'cashapp',
    'MEXICO': 'mexico',
    'CANADA': 'canada',
    'IBAN': 'iban',
  };

  /// Ejecutar todas las migraciones necesarias (solo una vez)
  Future<void> ejecutarMigraciones() async {
    try {
      // Verificar si la migración ya se ejecutó
      final prefs = await SharedPreferences.getInstance();
      final migrationCompleted = prefs.getBool(_migrationKey) ?? false;
      
      if (migrationCompleted) {
        debugPrint('✅ Migraciones ya ejecutadas previamente');
        return;
      }

      debugPrint('🔄 Iniciando normalización de datos...');

      // 1. Normalizar métodos globales
      await _normalizarMetodosGlobales();

      // 2. Normalizar tasas de sucursal
      await _normalizarTasasDeSucursal();

      // 3. Limpiar duplicados
      await _limpiarDuplicados();

      // Marcar migración como completada
      await prefs.setBool(_migrationKey, true);
      debugPrint('✅ Normalización de datos completada');
    } catch (e, stack) {
      debugPrint('❌ Error en migración: $e');
      debugPrint('Stack: $stack');
      // No marcamos como completada para que se reintente en el próximo inicio
    }
  }

  /// Normaliza los métodos globales para que los métodos base tengan IDs estables
  Future<void> _normalizarMetodosGlobales() async {
    try {
      final metodosSnapshot = await _firestore.collection('metodos_envio').get();
      final batch = _firestore.batch();
      int cambios = 0;

      // Agrupar métodos por nombre normalizado
      final metodosPorNombre = <String, List<QueryDocumentSnapshot>>{};
      
      for (final doc in metodosSnapshot.docs) {
        final metodo = MetodoEnvio.fromJson(doc.data());
        final nombreNormalizado = metodo.nombre.trim().toUpperCase();
        
        metodosPorNombre.putIfAbsent(nombreNormalizado, () => []);
        metodosPorNombre[nombreNormalizado]!.add(doc);
      }

      // Procesar cada grupo de métodos con el mismo nombre
      for (final nombreNormalizado in metodosPorNombre.keys) {
        final docs = metodosPorNombre[nombreNormalizado]!;
        
        // Si es un método base, asegurar que tenga ID estable
        if (metodosBaseIds.containsKey(nombreNormalizado)) {
          final idEstable = metodosBaseIds[nombreNormalizado]!;
          
          // Buscar si ya existe un método con el ID estable
          final metodoConIdEstable = docs.firstWhere(
            (d) => d.id == idEstable,
            orElse: () => docs.first,
          );
          
          // Si el método correcto ya existe, desactivar/eliminar los demás
          if (metodoConIdEstable.id == idEstable) {
            for (final doc in docs) {
              if (doc.id != idEstable) {
                // Desactivar métodos legacy duplicados
                batch.update(doc.reference, {
                  'activo': false,
                  'updatedAt': DateTime.now().toIso8601String(),
                });
                cambios++;
                debugPrint('⚠️ Desactivando método legacy: ${doc.id} ($nombreNormalizado)');
              }
            }
          } else {
            // El método correcto tiene ID legacy, crear uno nuevo con ID estable
            final metodoLegacy = MetodoEnvio.fromJson(metodoConIdEstable.data() as Map<String, dynamic>);
            final metodoNuevo = metodoLegacy.copyWith(
              id: idEstable,
              updatedAt: DateTime.now(),
            );
            
            batch.set(_firestore.collection('metodos_envio').doc(idEstable), metodoNuevo.toJson());
            
            // Desactivar el método legacy
            batch.update(metodoConIdEstable.reference, {
              'activo': false,
              'updatedAt': DateTime.now().toIso8601String(),
            });
            
            cambios++;
            debugPrint('✅ Migrando $nombreNormalizado: ${metodoConIdEstable.id} → $idEstable');
          }
        } else {
          // No es un método base, solo validar que no haya duplicados activos
          final metodosActivos = docs.where((d) {
            final metodo = MetodoEnvio.fromJson(d.data() as Map<String, dynamic>);
            return metodo.activo;
          }).toList();
          
          if (metodosActivos.length > 1) {
            // Mantener solo el primero, desactivar los demás
            for (int i = 1; i < metodosActivos.length; i++) {
              batch.update(metodosActivos[i].reference, {
                'activo': false,
                'updatedAt': DateTime.now().toIso8601String(),
              });
              cambios++;
              debugPrint('⚠️ Desactivando duplicado de $nombreNormalizado: ${metodosActivos[i].id}');
            }
          }
        }
      }

      if (cambios > 0) {
        await batch.commit();
        debugPrint('✅ Métodos globales normalizados: $cambios cambios');
      } else {
        debugPrint('✅ Métodos globales ya están normalizados');
      }
    } catch (e, stack) {
      debugPrint('❌ Error normalizando métodos globales: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Normaliza las tasas de sucursal para usar los IDs estables de métodos
  Future<void> _normalizarTasasDeSucursal() async {
    try {
      final tasasSnapshot = await _firestore.collection('tasas_sucursal').get();
      final metodosSnapshot = await _firestore.collection('metodos_envio').get();
      
      // Crear mapeo de IDs legacy → ID estable
      final mapeoIds = <String, String>{};
      
      for (final doc in metodosSnapshot.docs) {
        final metodo = MetodoEnvio.fromJson(doc.data());
        final nombreNormalizado = metodo.nombre.trim().toUpperCase();
        
        if (metodosBaseIds.containsKey(nombreNormalizado)) {
          final idEstable = metodosBaseIds[nombreNormalizado]!;
          if (doc.id != idEstable) {
            mapeoIds[doc.id] = idEstable;
          }
        }
      }

      if (mapeoIds.isEmpty) {
        debugPrint('✅ No hay tasas legacy para migrar');
        return;
      }

      final batch = _firestore.batch();
      int cambios = 0;

      for (final doc in tasasSnapshot.docs) {
        final tasa = TasaSucursal.fromJson(doc.data());
        
        // Si esta tasa usa un ID legacy, migrarla al ID estable
        if (mapeoIds.containsKey(tasa.metodoId)) {
          final idEstable = mapeoIds[tasa.metodoId]!;
          
          // Verificar si ya existe una tasa para el ID estable
          final tasaEstableSnapshot = await _firestore.collection('tasas_sucursal')
            .where('sucursalId', isEqualTo: tasa.sucursalId)
            .where('metodoId', isEqualTo: idEstable)
            .limit(1)
            .get();
          
          if (tasaEstableSnapshot.docs.isEmpty) {
            // No existe tasa con ID estable, crear nueva
            final tasaNueva = tasa.copyWith(
              id: '${tasa.sucursalId}_$idEstable',
              metodoId: idEstable,
              updatedAt: DateTime.now(),
            );
            
            batch.set(_firestore.collection('tasas_sucursal').doc(tasaNueva.id), tasaNueva.toJson());
            debugPrint('✅ Migrando tasa: ${tasa.sucursalId} / ${tasa.metodoId} → $idEstable (valor: ${tasa.tasa})');
          } else {
            // Ya existe tasa con ID estable, conservar la más reciente
            final tasaExistente = TasaSucursal.fromJson(tasaEstableSnapshot.docs.first.data());
            
            if (tasa.updatedAt.isAfter(tasaExistente.updatedAt)) {
              // La tasa legacy es más reciente, actualizar la estable
              batch.update(tasaEstableSnapshot.docs.first.reference, {
                'tasa': tasa.tasa,
                'updatedAt': tasa.updatedAt.toIso8601String(),
                'updatedBy': tasa.updatedBy,
              });
              debugPrint('✅ Actualizando tasa existente: ${tasa.sucursalId} / $idEstable (valor: ${tasa.tasa})');
            }
          }
          
          // Eliminar la tasa legacy
          batch.delete(doc.reference);
          cambios++;
        }
      }

      if (cambios > 0) {
        await batch.commit();
        debugPrint('✅ Tasas de sucursal normalizadas: $cambios cambios');
      } else {
        debugPrint('✅ Tasas de sucursal ya están normalizadas');
      }
    } catch (e, stack) {
      debugPrint('❌ Error normalizando tasas de sucursal: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Limpia duplicados que puedan quedar después de la migración
  Future<void> _limpiarDuplicados() async {
    try {
      final tasasSnapshot = await _firestore.collection('tasas_sucursal').get();
      final batch = _firestore.batch();
      int eliminados = 0;

      // Agrupar por sucursalId + metodoId
      final tasasPorCombinacion = <String, List<QueryDocumentSnapshot>>{};
      
      for (final doc in tasasSnapshot.docs) {
        final tasa = TasaSucursal.fromJson(doc.data());
        final clave = '${tasa.sucursalId}_${tasa.metodoId}';
        
        tasasPorCombinacion.putIfAbsent(clave, () => []);
        tasasPorCombinacion[clave]!.add(doc);
      }

      // Si hay duplicados, conservar solo el más reciente
      for (final clave in tasasPorCombinacion.keys) {
        final docs = tasasPorCombinacion[clave]!;
        
        if (docs.length > 1) {
          // Ordenar por fecha de actualización (más reciente primero)
          docs.sort((a, b) {
            final tasaA = TasaSucursal.fromJson(a.data() as Map<String, dynamic>);
            final tasaB = TasaSucursal.fromJson(b.data() as Map<String, dynamic>);
            return tasaB.updatedAt.compareTo(tasaA.updatedAt);
          });
          
          // Eliminar todos excepto el primero (más reciente)
          for (int i = 1; i < docs.length; i++) {
            batch.delete(docs[i].reference);
            eliminados++;
            debugPrint('⚠️ Eliminando duplicado: $clave (doc ${docs[i].id})');
          }
        }
      }

      if (eliminados > 0) {
        await batch.commit();
        debugPrint('✅ Duplicados eliminados: $eliminados');
      } else {
        debugPrint('✅ No hay duplicados para limpiar');
      }
    } catch (e, stack) {
      debugPrint('❌ Error limpiando duplicados: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Resetear flag de migración (solo para testing/debugging)
  Future<void> resetMigrationFlag() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_migrationKey);
    debugPrint('⚠️ Flag de migración reseteado');
  }
}
