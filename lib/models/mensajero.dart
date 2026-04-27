import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/transaccion.dart';

class Mensajero {
  final String id;
  final String nombre;
  final double fondo;
  final double deuda;
  final double comision;
  final List<String> sucursalesConClientes; // IDs de sucursales a las que paga clientes
  final String? sucursalVinculadaId; // ID de la sucursal vinculada (null si no vinculado)
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  Mensajero({
    required this.id,
    required this.nombre,
    this.fondo = 0.0,
    this.deuda = 0.0,
    this.comision = 100.0,
    this.sucursalesConClientes = const [],
    this.sucursalVinculadaId,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  double get balance => fondo - deuda - comision;
  bool get tieneDeuda => balance < 0;
  bool get estaVinculado => sucursalVinculadaId != null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'fondo': fondo,
    'deuda': deuda,
    'comision': comision,
    'sucursalesConClientes': sucursalesConClientes,
    'sucursalVinculadaId': sucursalVinculadaId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'syncStatus': syncStatus.index,
  };

  factory Mensajero.fromJson(Map<String, dynamic> json) => Mensajero(
    id: json['id'] as String,
    nombre: json['nombre'] as String,
    fondo: (json['fondo'] as num?)?.toDouble() ?? 0.0,
    deuda: (json['deuda'] as num?)?.toDouble() ?? 0.0,
    comision: (json['comision'] as num?)?.toDouble() ?? 100.0,
    sucursalesConClientes: (json['sucursalesConClientes'] as List<dynamic>?)
      ?.map((e) => e as String)
      .toList() ?? [],
    sucursalVinculadaId: json['sucursalVinculadaId'] as String?,
    createdAt: _parseDateTime(json['createdAt']),
    updatedAt: _parseDateTime(json['updatedAt']),
    syncStatus: _parseSyncStatus(json['syncStatus']),
  );

  static SyncStatus _parseSyncStatus(dynamic value) {
    if (value == null) return SyncStatus.PENDING_SYNC;
    if (value is int) return SyncStatus.values[value];
    if (value is String) {
      // Manejar strings antiguos guardados en Firestore
      return SyncStatus.values.firstWhere(
        (s) => s.toString().split('.').last == value,
        orElse: () => SyncStatus.PENDING_SYNC,
      );
    }
    return SyncStatus.PENDING_SYNC;
  }

  static DateTime _parseDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.parse(value);
    return DateTime.now();
  }

  Mensajero copyWith({
    String? id,
    String? nombre,
    double? fondo,
    double? deuda,
    double? comision,
    List<String>? sucursalesConClientes,
    String? sucursalVinculadaId,
    bool clearSucursalVinculada = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) => Mensajero(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    fondo: fondo ?? this.fondo,
    deuda: deuda ?? this.deuda,
    comision: comision ?? this.comision,
    sucursalesConClientes: sucursalesConClientes ?? this.sucursalesConClientes,
    sucursalVinculadaId: clearSucursalVinculada ? null : (sucursalVinculadaId ?? this.sucursalVinculadaId),
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}
