import 'package:intl/intl.dart';
import 'package:contabilidad/models/transaccion.dart';

enum MonedaBase { CUP, USD }

class Sucursal {
  final String id;
  final String nombre;
  final MonedaBase monedaBase;
  final double fondoInicial;
  final double fondoActual;
  final double deuda;
  final double? tasaActual; // Tasa activa actual de la sucursal
  final String? mensajeroVinculadoId; // ID del mensajero vinculado (null si no vinculada)
  /// Control explícito: si esta sucursal CUP permite que el mensajero pague a clientes
  /// y esos pagos deben contar como 2da fuente de ingreso del día.
  ///
  /// Default: false (para mantener compatibilidad con datos existentes).
  final bool mensajeroPagaAClientes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  Sucursal({
    required this.id,
    required this.nombre,
    required this.monedaBase,
    this.fondoInicial = 0.0,
    this.fondoActual = 0.0,
    this.deuda = 0.0,
    this.tasaActual,
    this.mensajeroVinculadoId,
    this.mensajeroPagaAClientes = false,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  double get balance => fondoActual - deuda;
  bool get estaVinculadaAMensajero => mensajeroVinculadoId != null;

  String get monedaSymbol => monedaBase == MonedaBase.CUP ? 'CUP' : 'USD';

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'monedaBase': monedaBase.index,
    'fondoInicial': fondoInicial,
    'fondoActual': fondoActual,
    'deuda': deuda,
    'tasaActual': tasaActual,
    'mensajeroVinculadoId': mensajeroVinculadoId,
    'mensajeroPagaAClientes': mensajeroPagaAClientes,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'syncStatus': syncStatus.index,
  };

  factory Sucursal.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is String) return DateTime.parse(value);
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      // Handle Firestore Timestamp
      if (value.runtimeType.toString() == 'Timestamp') {
        return (value as dynamic).toDate();
      }
      return DateTime.now();
    }

    SyncStatus parseSyncStatus(dynamic value) {
      if (value == null) return SyncStatus.PENDING_SYNC;
      if (value is int) return SyncStatus.values[value];
      if (value is String) {
        // Handle old string values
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

    return Sucursal(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      monedaBase: MonedaBase.values[json['monedaBase'] as int],
      fondoInicial: (json['fondoInicial'] as num?)?.toDouble() ?? 0.0,
      fondoActual: (json['fondoActual'] as num?)?.toDouble() ?? 0.0,
      deuda: (json['deuda'] as num?)?.toDouble() ?? 0.0,
      tasaActual: (json['tasaActual'] as num?)?.toDouble(),
      mensajeroVinculadoId: json['mensajeroVinculadoId'] as String?,
      mensajeroPagaAClientes: json['mensajeroPagaAClientes'] as bool? ?? false,
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      syncStatus: parseSyncStatus(json['syncStatus']),
    );
  }

  Sucursal copyWith({
    String? id,
    String? nombre,
    MonedaBase? monedaBase,
    double? fondoInicial,
    double? fondoActual,
    double? deuda,
    double? tasaActual,
    String? mensajeroVinculadoId,
    bool clearMensajeroVinculado = false,
    bool? mensajeroPagaAClientes,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) => Sucursal(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    monedaBase: monedaBase ?? this.monedaBase,
    fondoInicial: fondoInicial ?? this.fondoInicial,
    fondoActual: fondoActual ?? this.fondoActual,
    deuda: deuda ?? this.deuda,
    tasaActual: tasaActual ?? this.tasaActual,
    mensajeroVinculadoId: clearMensajeroVinculado ? null : (mensajeroVinculadoId ?? this.mensajeroVinculadoId),
    mensajeroPagaAClientes: mensajeroPagaAClientes ?? this.mensajeroPagaAClientes,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}
