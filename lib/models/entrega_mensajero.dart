import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:contabilidad/models/sucursal.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:flutter/foundation.dart';

enum TipoDestino { SUCURSAL, CLIENTE, CLIENTE_SUCURSAL }

class EntregaMensajero {
  final String id;
  final String mensajeroId;
  final String destino;
  final TipoDestino tipo;
  final double monto;
  final MonedaBase moneda;
  final String? sucursalId; // Solo para CLIENTE_SUCURSAL
  final String? nombreCliente; // Solo para CLIENTE_SUCURSAL
  // === Sistema híbrido SUCURSAL <-> PagoSucursal (MVP: solo vincular) ===
  // Si el campo no existe en Firestore => null (no participa).
  final String? pagoSucursalId;
  final String? estadoAplicacionSucursal; // PENDIENTE | VINCULADO | DESVINCULADO | ANULADO
  final String? origenRegistro; // MENSAJERIA | PAGO_SUCURSAL | MANUAL
  final DateTime fecha;
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;
  final DateTime? lastSyncedAt;

  EntregaMensajero({
    required this.id,
    required this.mensajeroId,
    required this.destino,
    required this.tipo,
    required this.monto,
    required this.moneda,
    this.sucursalId,
    this.nombreCliente,
    this.pagoSucursalId,
    this.estadoAplicacionSucursal,
    this.origenRegistro,
    required this.fecha,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
    this.lastSyncedAt,
  });

  String get monedaSymbol => moneda == MonedaBase.CUP ? 'CUP' : 'USD';

  Map<String, dynamic> toJson() => {
    'id': id,
    'mensajeroId': mensajeroId,
    'destino': destino,
    'tipo': tipo.index,
    'monto': monto,
    'moneda': moneda.index,
    'sucursalId': sucursalId,
    'nombreCliente': nombreCliente,
    'pagoSucursalId': pagoSucursalId,
    'estadoAplicacionSucursal': estadoAplicacionSucursal,
    'origenRegistro': origenRegistro,
    'fecha': fecha.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'syncStatus': syncStatus.index,
    'lastSyncedAt': lastSyncedAt?.toIso8601String(),
  };

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  static int _parseSyncStatus(dynamic value) {
    if (value == null) return SyncStatus.PENDING_SYNC.index;
    if (value is int) return value;
    if (value is String) {
      switch (value.toUpperCase()) {
        case 'SYNCED': return SyncStatus.SYNCED.index;
        case 'PENDING_SYNC': return SyncStatus.PENDING_SYNC.index;
        case 'SYNC_ERROR': return SyncStatus.SYNC_ERROR.index;
        default: return SyncStatus.PENDING_SYNC.index;
      }
    }
    return SyncStatus.PENDING_SYNC.index;
  }

  factory EntregaMensajero.fromJson(Map<String, dynamic> json) {
    final fecha = _parseDateTime(json['fecha']);
    final createdAt = _parseDateTime(json['createdAt']);
    final updatedAt = _parseDateTime(json['updatedAt']);

    // Validar campos obligatorios de fecha
    if (fecha == null) {
      debugPrint('❌ ERROR: EntregaMensajero.fromJson - campo "fecha" es null o inválido para doc ID: ${json['id']}');
      throw Exception('Campo obligatorio "fecha" es null o inválido para EntregaMensajero ID: ${json['id']}');
    }
    if (createdAt == null) {
      debugPrint('❌ ERROR: EntregaMensajero.fromJson - campo "createdAt" es null o inválido para doc ID: ${json['id']}');
      throw Exception('Campo obligatorio "createdAt" es null o inválido para EntregaMensajero ID: ${json['id']}');
    }
    if (updatedAt == null) {
      debugPrint('❌ ERROR: EntregaMensajero.fromJson - campo "updatedAt" es null o inválido para doc ID: ${json['id']}');
      throw Exception('Campo obligatorio "updatedAt" es null o inválido para EntregaMensajero ID: ${json['id']}');
    }

    return EntregaMensajero(
      id: json['id'] as String,
      mensajeroId: json['mensajeroId'] as String,
      destino: json['destino'] as String,
      tipo: TipoDestino.values[json['tipo'] as int],
      monto: (json['monto'] as num).toDouble(),
      moneda: MonedaBase.values[json['moneda'] as int],
      sucursalId: json['sucursalId'] as String?,
      nombreCliente: json['nombreCliente'] as String?,
      pagoSucursalId: json['pagoSucursalId'] as String?,
      estadoAplicacionSucursal: json['estadoAplicacionSucursal'] as String?,
      origenRegistro: json['origenRegistro'] as String?,
      fecha: fecha,
      createdAt: createdAt,
      updatedAt: updatedAt,
      syncStatus: SyncStatus.values[_parseSyncStatus(json['syncStatus'])],
      lastSyncedAt: _parseDateTime(json['lastSyncedAt']),
    );
  }

  EntregaMensajero copyWith({
    String? id,
    String? mensajeroId,
    String? destino,
    TipoDestino? tipo,
    double? monto,
    MonedaBase? moneda,
    String? sucursalId,
    String? nombreCliente,
    String? pagoSucursalId,
    String? estadoAplicacionSucursal,
    String? origenRegistro,
    DateTime? fecha,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
    DateTime? lastSyncedAt,
  }) => EntregaMensajero(
    id: id ?? this.id,
    mensajeroId: mensajeroId ?? this.mensajeroId,
    destino: destino ?? this.destino,
    tipo: tipo ?? this.tipo,
    monto: monto ?? this.monto,
    moneda: moneda ?? this.moneda,
    sucursalId: sucursalId ?? this.sucursalId,
    nombreCliente: nombreCliente ?? this.nombreCliente,
    pagoSucursalId: pagoSucursalId ?? this.pagoSucursalId,
    estadoAplicacionSucursal: estadoAplicacionSucursal ?? this.estadoAplicacionSucursal,
    origenRegistro: origenRegistro ?? this.origenRegistro,
    fecha: fecha ?? this.fecha,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
    lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
  );
}
