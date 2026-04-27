import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/alerta.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/services/transaccion_service.dart';
import 'package:contabilidad/services/mensajero_service.dart';
import 'package:contabilidad/services/entrega_mensajero_service.dart';
import 'package:contabilidad/services/pago_sucursal_service.dart';
import 'package:contabilidad/services/sucursal_service.dart';
import 'package:contabilidad/utils/calculos_helper.dart';
import 'package:flutter/foundation.dart';

class AlertaService {
  final _firestore = FirebaseFirestore.instance;
  final String _collection = 'alertas';
  
  final _transaccionService = TransaccionService();
  final _mensajeroService = MensajeroService();
  final _entregaService = EntregaMensajeroService();
  final _pagoService = PagoSucursalService();
  final _sucursalService = SucursalService();

  CollectionReference<Map<String, dynamic>> get _ref => _firestore.collection(_collection);

  Future<List<Alerta>> getAll() async {
    try {
      final snapshot = await _ref.get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Alerta.fromJson(data);
      }).toList();
    } catch (e) {
      debugPrint('Error loading alertas from Firestore: $e');
      return [];
    }
  }

  Future<List<Alerta>> getActivas() async {
    try {
      final snapshot = await _ref.where('resuelta', isEqualTo: false).get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Alerta.fromJson(data);
      }).toList();
    } catch (e) {
      debugPrint('Error loading alertas activas: $e');
      return [];
    }
  }

  Future<void> save(Alerta alerta) async {
    try {
      final data = alerta.toJson();
      data['updatedAt'] = FieldValue.serverTimestamp();
      
      if (alerta.fecha == null) {
        data['fecha'] = FieldValue.serverTimestamp();
      }
      
      await _ref.doc(alerta.id).set(data, SetOptions(merge: true));
      debugPrint('✅ Alerta guardada en Firestore: ${alerta.id}');
    } catch (e) {
      debugPrint('❌ Error saving alerta to Firestore: $e');
      rethrow;
    }
  }

  Future<void> resolver(String id) async {
    try {
      await _ref.doc(id).update({
        'resuelta': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      debugPrint('✅ Alerta resuelta en Firestore: $id');
    } catch (e) {
      debugPrint('❌ Error resolving alerta: $e');
      rethrow;
    }
  }

  /// Genera todas las alertas del sistema
  Future<void> generarAlertas() async {
    final alertas = <Alerta>[];
    
    // 1. Alertas de mensajeros en deuda
    alertas.addAll(await _generarAlertasMensajerosDeuda());
    
    // 2. Alertas de pendientes viejos
    alertas.addAll(await _generarAlertasPendientesViejos());
    
    // 3. Alertas de entregas no registradas
    alertas.addAll(await _generarAlertasEntregasNoRegistradas());
    
    // 4. Alertas de conciliación externa
    alertas.addAll(await _generarAlertasConciliacionExterna());
    
    // 5. Alertas de sincronización
    alertas.addAll(await _generarAlertasSincronizacion());
    
    // Guardar todas las alertas nuevas
    for (var alerta in alertas) {
      await save(alerta);
    }
  }

  Future<List<Alerta>> _generarAlertasMensajerosDeuda() async {
    final alertas = <Alerta>[];
    final mensajeros = await _mensajeroService.getAll();
    final entregas = await _entregaService.getAll();
    
    for (var m in mensajeros) {
      final entregasMensajero = entregas.where((e) => e.mensajeroId == m.id).toList();
      
      final transacciones = (m.estaVinculado && m.sucursalVinculadaId != null)
        ? await _transaccionService.getBySucursal(m.sucursalVinculadaId!)
        : null;
      
      final calculo = CalculosHelper.calcularSaldoMensajeroReal(
        mensajero: m,
        entregas: entregasMensajero,
        transacciones: transacciones,
      );
      
      if (calculo.esDeuda) {
        alertas.add(Alerta(
          id: 'mensajero_deuda_${m.id}',
          tipo: TipoAlerta.MENSAJERO_DEUDA,
          titulo: 'Mensajero en Deuda: ${m.nombre}',
          descripcion: 'Deuda: \$${calculo.deudaReal.toStringAsFixed(2)}',
          referenciaId: m.id,
          fecha: DateTime.now(),
        ));
      }
    }
    
    return alertas;
  }

  Future<List<Alerta>> _generarAlertasPendientesViejos() async {
    final alertas = <Alerta>[];
    final pendientes = await _transaccionService.getPendientes();
    final ahora = DateTime.now();
    
    for (var p in pendientes) {
      final dias = ahora.difference(p.createdAt).inDays;
      if (dias > 3) {
        alertas.add(Alerta(
          id: 'pendiente_viejo_${p.id}',
          tipo: TipoAlerta.PENDIENTE_VIEJO,
          titulo: 'Pendiente de hace $dias días',
          descripcion: '${p.nombre} - \$${p.montoConvertido.toStringAsFixed(2)}',
          referenciaId: p.id,
          fecha: DateTime.now(),
        ));
      }
    }
    
    return alertas;
  }

  Future<List<Alerta>> _generarAlertasEntregasNoRegistradas() async {
    final alertas = <Alerta>[];
    final entregas = await _entregaService.getAll();
    final pagos = await _pagoService.getAll();
    
    for (var entrega in entregas.where((e) => e.tipo == TipoDestino.SUCURSAL)) {
      final tieneRegistro = pagos.any((p) => 
        p.sucursalId == entrega.destino && 
        p.monto == entrega.monto &&
        p.fecha.day == entrega.fecha.day &&
        p.fecha.month == entrega.fecha.month
      );
      
      if (!tieneRegistro) {
        alertas.add(Alerta(
          id: 'entrega_no_registrada_${entrega.id}',
          tipo: TipoAlerta.ENTREGA_NO_REGISTRADA,
          titulo: 'Entrega sin registrar',
          descripcion: 'Entrega a ${entrega.destino} de \$${entrega.monto} no registrada',
          referenciaId: entrega.id,
          fecha: DateTime.now(),
        ));
      }
    }
    
    return alertas;
  }

  /// Genera alertas para transacciones que requieren conciliación externa
  Future<List<Alerta>> _generarAlertasConciliacionExterna() async {
    final alertas = <Alerta>[];
    final todasTransacciones = await _transaccionService.getAll();
    final sucursales = await _sucursalService.getAll();
    final sucursalesMap = {for (var s in sucursales) s.id: s};
    
    final requierenConciliacion = CalculosHelper.obtenerTransaccionesRequierenConciliacion(todasTransacciones);
    
    for (var t in requierenConciliacion) {
      final sucursal = sucursalesMap[t.sucursalId];
      final tipoString = t.metodoNombre;
      
      alertas.add(Alerta(
        id: 'externo_no_conciliado_${t.id}',
        tipo: TipoAlerta.EXTERNO_NO_CONCILIADO,
        titulo: 'Conciliación Externa Pendiente: $tipoString',
        descripcion: '${sucursal?.nombre ?? "Sucursal"} - ${t.nombre} - \$${t.montoConvertido.toStringAsFixed(2)}${t.createdBy != null ? " (${t.createdBy})" : ""}',
        referenciaId: t.id,
        fecha: DateTime.now(),
      ));
    }
    
    return alertas;
  }

  /// Genera alertas relacionadas con sincronización
  Future<List<Alerta>> _generarAlertasSincronizacion() async {
    final alertas = <Alerta>[];
    
    // Con Firestore, todos los datos están sincronizados automáticamente
    // Solo generamos alertas si hay errores de conexión
    
    return alertas;
  }

  /// Stream en tiempo real de todas las alertas
  Stream<List<Alerta>> streamAll() {
    return _ref.snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Alerta.fromJson(data);
      }).toList();
    });
  }

  /// Stream en tiempo real de alertas activas
  Stream<List<Alerta>> streamActivas() {
    return _ref.where('resuelta', isEqualTo: false).snapshots().map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return Alerta.fromJson(data);
      }).toList();
    });
  }
}
