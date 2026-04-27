import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:flutter/foundation.dart';

class MetodoEnvioService {
  final _firestore = FirebaseFirestore.instance;
  final _collection = 'metodos_envio';

  /// Inicializar métodos de envío GLOBALES por defecto
  Future<void> inicializarMetodosPorDefecto({List<String>? nombresMetodos}) async {
    try {
      // Verificar si ya hay métodos
      final snapshot = await _firestore.collection(_collection).limit(1).get();
      
      if (snapshot.docs.isNotEmpty) return; // Ya tiene métodos

      final metodosDefault = nombresMetodos ?? ['ZELLE', 'PAYPAL', 'CASHAPP', 'MEXICO', 'CANADA', 'IBAN'];
      
      for (int i = 0; i < metodosDefault.length; i++) {
        final nombre = metodosDefault[i];
        final metodo = MetodoEnvio(
          id: nombre.toLowerCase(), // ID estable sin timestamp
          nombre: nombre,
          orden: i + 1,
          requiereConciliacionExterna: ['MEXICO', 'CANADA', 'IBAN'].contains(nombre),
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
        
        await _firestore.collection(_collection).doc(metodo.id).set(metodo.toJson());
      }
      
      debugPrint('✅ Métodos de envío globales inicializados');
    } catch (e, stack) {
      debugPrint('❌ Error inicializando métodos de envío: $e');
      debugPrint('Stack: $stack');
    }
  }

  /// Guardar método de envío global
  Future<void> save(MetodoEnvio metodo) async {
    try {
      await _firestore.collection(_collection).doc(metodo.id).set(metodo.toJson());
      debugPrint('✅ Método de envío guardado: ${metodo.id}');
    } catch (e, stack) {
      debugPrint('❌ Error guardando método de envío: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Obtener todos los métodos de envío globales
  Future<List<MetodoEnvio>> getAll({bool soloActivos = true}) async {
    try {
      // Evitar consulta compuesta (where + orderBy) que requiere índice compuesto.
      // En su lugar, cargar todos ordenados y filtrar en memoria.
      final snapshot = await _firestore.collection(_collection).orderBy('orden').get();
      
      final metodos = snapshot.docs
        .map((doc) => MetodoEnvio.fromJson(doc.data() as Map<String, dynamic>))
        .toList();
      
      // Filtrar en memoria si solo se requieren activos
      if (soloActivos) {
        final metodosActivos = metodos.where((m) => m.activo).toList();
        debugPrint('✅ Métodos activos cargados: ${metodosActivos.length} de ${metodos.length} totales');
        return metodosActivos;
      }
      
      debugPrint('✅ Métodos totales cargados: ${metodos.length}');
      return metodos;
    } catch (e, stack) {
      debugPrint('❌ Error obteniendo métodos de envío: $e');
      debugPrint('Stack: $stack');
      return [];
    }
  }

  /// Obtener método por ID
  Future<MetodoEnvio?> getById(String id) async {
    try {
      final doc = await _firestore.collection(_collection).doc(id).get();
      if (!doc.exists) return null;
      return MetodoEnvio.fromJson(doc.data()!);
    } catch (e) {
      debugPrint('❌ Error obteniendo método de envío: $e');
      return null;
    }
  }

  /// Eliminar método de envío
  Future<void> delete(String id) async {
    try {
      await _firestore.collection(_collection).doc(id).delete();
      debugPrint('✅ Método de envío eliminado: $id');
    } catch (e, stack) {
      debugPrint('❌ Error eliminando método de envío: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Activar/desactivar método
  Future<void> toggleActivo(String id, bool activo) async {
    try {
      await _firestore.collection(_collection).doc(id).update({
        'activo': activo,
        'updatedAt': DateTime.now().toIso8601String(),
      });
      debugPrint('✅ Método de envío actualizado: $id');
    } catch (e, stack) {
      debugPrint('❌ Error actualizando método de envío: $e');
      debugPrint('Stack: $stack');
      rethrow;
    }
  }

  /// Contar cuántos métodos hay en total
  Future<int> contarMetodos() async {
    try {
      final snapshot = await _firestore.collection(_collection).count().get();
      return snapshot.count ?? 0;
    } catch (e) {
      debugPrint('❌ Error contando métodos: $e');
      return 0;
    }
  }

  /// Verificar si ya existe un método con el mismo nombre (ignorando mayúsculas/minúsculas y espacios)
  Future<bool> existeMetodoConNombre(String nombre, {String? excludeId}) async {
    try {
      final nombreNormalizado = nombre.trim().toUpperCase();
      final snapshot = await _firestore.collection(_collection).get();
      
      for (final doc in snapshot.docs) {
        final metodo = MetodoEnvio.fromJson(doc.data());
        if (metodo.id == excludeId) continue; // Excluir el método actual al editar
        
        if (metodo.nombre.trim().toUpperCase() == nombreNormalizado) {
          return true;
        }
      }
      
      return false;
    } catch (e) {
      debugPrint('❌ Error verificando duplicados: $e');
      return false;
    }
  }

  /// Generar ID estable para un método nuevo basado en su nombre
  String generarIdEstable(String nombre) {
    return nombre.trim().toLowerCase().replaceAll(' ', '_');
  }
}
