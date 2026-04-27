import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';

enum OrigenPago { CAJA, MENSAJERO, AJUSTE, FONDO_INICIAL }

class PagoSucursal {
  final String id;
  final String sucursalId;
  final double monto;
  final MonedaBase moneda;
  final OrigenPago origen;
  final DateTime fecha;
  // === Sistema híbrido SUCURSAL <-> EntregaMensajero (MVP: solo vincular) ===
  // Si el campo no existe en Firestore => null (no participa).
  final String? entregaMensajeroId;
  final String? estadoAplicacionSucursal; // PENDIENTE | VINCULADO | DESVINCULADO | ANULADO
  final String? origenRegistro; // MENSAJERIA | PAGO_SUCURSAL | MANUAL
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? createdBy;
  final SyncStatus syncStatus;

  PagoSucursal({
    required this.id,
    required this.sucursalId,
    required this.monto,
    required this.moneda,
    required this.origen,
    required this.fecha,
    this.entregaMensajeroId,
    this.estadoAplicacionSucursal,
    this.origenRegistro,
    required this.createdAt,
    required this.updatedAt,
    this.createdBy,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  String get origenString {
    switch (origen) {
      case OrigenPago.CAJA: return 'Caja';
      case OrigenPago.MENSAJERO: return 'Mensajero';
      case OrigenPago.AJUSTE: return 'Ajuste';
      case OrigenPago.FONDO_INICIAL: return 'Fondo Inicial';
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'sucursalId': sucursalId,
    'monto': monto,
    'moneda': moneda.index,
    'origen': origen.index,
    'fecha': fecha.toIso8601String(),
    'entregaMensajeroId': entregaMensajeroId,
    'estadoAplicacionSucursal': estadoAplicacionSucursal,
    'origenRegistro': origenRegistro,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'createdBy': createdBy,
    'syncStatus': syncStatus.index,
  };

  factory PagoSucursal.fromJson(Map<String, dynamic> json) {
    // Helper para parsear fechas de forma segura (String o Timestamp)
    DateTime parseDateTime(dynamic value, DateTime fallback) {
      if (value == null) return fallback;
      if (value is String) return DateTime.parse(value);
      if (value is Timestamp) return value.toDate();
      return fallback;
    }

    // Helper para parsear syncStatus (int o String)
    SyncStatus parseSyncStatus(dynamic value) {
      if (value == null) return SyncStatus.PENDING_SYNC;
      if (value is int) return SyncStatus.values[value];
      if (value is String) {
        if (value == 'SYNCED') return SyncStatus.SYNCED;
        if (value == 'PENDING_SYNC') return SyncStatus.PENDING_SYNC;
        if (value == 'SYNC_ERROR') return SyncStatus.SYNC_ERROR;
        if (value == 'CONFLICT') return SyncStatus.CONFLICT;
      }
      return SyncStatus.PENDING_SYNC;
    }

    final now = DateTime.now();
    return PagoSucursal(
      id: json['id'] as String,
      sucursalId: json['sucursalId'] as String,
      monto: (json['monto'] as num).toDouble(),
      moneda: MonedaBase.values[json['moneda'] as int],
      origen: OrigenPago.values[json['origen'] as int],
      fecha: parseDateTime(json['fecha'], now),
      entregaMensajeroId: json['entregaMensajeroId'] as String?,
      estadoAplicacionSucursal: json['estadoAplicacionSucursal'] as String?,
      origenRegistro: json['origenRegistro'] as String?,
      createdAt: parseDateTime(json['createdAt'], now),
      updatedAt: parseDateTime(json['updatedAt'], now),
      createdBy: json['createdBy'] as String?,
      syncStatus: parseSyncStatus(json['syncStatus']),
    );
  }

  PagoSucursal copyWith({
    String? id,
    String? sucursalId,
    double? monto,
    MonedaBase? moneda,
    OrigenPago? origen,
    DateTime? fecha,
    String? entregaMensajeroId,
    String? estadoAplicacionSucursal,
    String? origenRegistro,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? createdBy,
    SyncStatus? syncStatus,
  }) => PagoSucursal(
    id: id ?? this.id,
    sucursalId: sucursalId ?? this.sucursalId,
    monto: monto ?? this.monto,
    moneda: moneda ?? this.moneda,
    origen: origen ?? this.origen,
    fecha: fecha ?? this.fecha,
    entregaMensajeroId: entregaMensajeroId ?? this.entregaMensajeroId,
    estadoAplicacionSucursal: estadoAplicacionSucursal ?? this.estadoAplicacionSucursal,
    origenRegistro: origenRegistro ?? this.origenRegistro,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    createdBy: createdBy ?? this.createdBy,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}
