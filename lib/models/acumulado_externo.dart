import 'package:contabilidad/models/transaccion.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Modelo para definir un acumulado externo (catálogo)
/// Representa un tipo de acumulado que se gestiona manualmente
class AcumuladoExterno {
  final String id;
  final String nombre; // México, Canadá, IBAN, etc.
  final String? metodoEnvioId; // Vínculo con método de envío para comparación
  final double fondoInicial;
  final bool activo;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  AcumuladoExterno({
    required this.id,
    required this.nombre,
    this.metodoEnvioId,
    this.fondoInicial = 0.0,
    this.activo = true,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'metodoEnvioId': metodoEnvioId,
    'fondoInicial': fondoInicial,
    'activo': activo,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'syncStatus': syncStatus.index,
  };

  factory AcumuladoExterno.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is String) return DateTime.parse(value);
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      if (value.runtimeType.toString() == 'Timestamp') {
        return (value as dynamic).toDate();
      }
      return DateTime.now();
    }

    SyncStatus parseSyncStatus(dynamic value) {
      if (value == null) return SyncStatus.PENDING_SYNC;
      if (value is int) return SyncStatus.values[value];
      if (value is String) {
        switch (value) {
          case 'SYNCED': return SyncStatus.SYNCED;
          case 'PENDING_SYNC': return SyncStatus.PENDING_SYNC;
          case 'SYNC_ERROR': return SyncStatus.SYNC_ERROR;
          case 'CONFLICT': return SyncStatus.CONFLICT;
          default: return SyncStatus.PENDING_SYNC;
        }
      }
      return SyncStatus.PENDING_SYNC;
    }

    return AcumuladoExterno(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      metodoEnvioId: json['metodoEnvioId'] as String?,
      fondoInicial: (json['fondoInicial'] as num?)?.toDouble() ?? 0.0,
      activo: json['activo'] as bool? ?? true,
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      syncStatus: parseSyncStatus(json['syncStatus']),
    );
  }

  AcumuladoExterno copyWith({
    String? id,
    String? nombre,
    String? metodoEnvioId,
    double? fondoInicial,
    bool? activo,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) => AcumuladoExterno(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    metodoEnvioId: metodoEnvioId ?? this.metodoEnvioId,
    fondoInicial: fondoInicial ?? this.fondoInicial,
    activo: activo ?? this.activo,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

/// Modelo para movimientos manuales dentro de un acumulado externo
class MovimientoAcumulado {
  final String id;
  final String acumuladoId; // ID del acumulado externo al que pertenece
  final DateTime fecha;
  final String descripcion;
  final double monto;
  final String? observacion;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  MovimientoAcumulado({
    required this.id,
    required this.acumuladoId,
    required this.fecha,
    required this.descripcion,
    required this.monto,
    this.observacion,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'acumuladoId': acumuladoId,
    // IMPORTANT: must be stored as Firestore Timestamp/DateTime so range queries work.
    // If this is stored as String, `.where('fecha', isGreaterThanOrEqualTo: ...)` will not match.
    'fecha': Timestamp.fromDate(fecha),
    'descripcion': descripcion,
    'monto': monto,
    'observacion': observacion,
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': Timestamp.fromDate(updatedAt),
    'syncStatus': syncStatus.index,
  };

  factory MovimientoAcumulado.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is String) return DateTime.parse(value);
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      if (value.runtimeType.toString() == 'Timestamp') {
        return (value as dynamic).toDate();
      }
      return DateTime.now();
    }

    SyncStatus parseSyncStatus(dynamic value) {
      if (value == null) return SyncStatus.PENDING_SYNC;
      if (value is int) return SyncStatus.values[value];
      if (value is String) {
        switch (value) {
          case 'SYNCED': return SyncStatus.SYNCED;
          case 'PENDING_SYNC': return SyncStatus.PENDING_SYNC;
          case 'SYNC_ERROR': return SyncStatus.SYNC_ERROR;
          case 'CONFLICT': return SyncStatus.CONFLICT;
          default: return SyncStatus.PENDING_SYNC;
        }
      }
      return SyncStatus.PENDING_SYNC;
    }

    return MovimientoAcumulado(
      id: json['id'] as String,
      acumuladoId: json['acumuladoId'] as String,
      fecha: parseDate(json['fecha']),
      descripcion: json['descripcion'] as String,
      monto: (json['monto'] as num).toDouble(),
      observacion: json['observacion'] as String?,
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      syncStatus: parseSyncStatus(json['syncStatus']),
    );
  }

  MovimientoAcumulado copyWith({
    String? id,
    String? acumuladoId,
    DateTime? fecha,
    String? descripcion,
    double? monto,
    String? observacion,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) => MovimientoAcumulado(
    id: id ?? this.id,
    acumuladoId: acumuladoId ?? this.acumuladoId,
    fecha: fecha ?? this.fecha,
    descripcion: descripcion ?? this.descripcion,
    monto: monto ?? this.monto,
    observacion: observacion ?? this.observacion,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}

/// Resumen de comparación de un acumulado externo
class ResumenAcumulado {
  final String acumuladoNombre;
  final double totalManual;
  final double totalSistema;
  final double diferencia;

  ResumenAcumulado({
    required this.acumuladoNombre,
    required this.totalManual,
    required this.totalSistema,
  }) : diferencia = totalManual - totalSistema;

  bool get cuadra => diferencia.abs() < 0.01; // Margen de error de 1 centavo
}
