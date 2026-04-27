enum SyncStatus { PENDING_SYNC, SYNCED, SYNC_ERROR, CONFLICT }

/// Modelo para métodos de envío GLOBALES
/// 
/// ✅ Los métodos son compartidos por todas las sucursales
/// ✅ La tasa específica de cada sucursal se guarda en TasaSucursal
/// ✅ NO hay sucursalId ni tasa en este modelo
class MetodoEnvio {
  final String id;
  final String nombre;
  final bool activo;
  final int orden;
  final bool requiereConciliacionExterna;
  final String currencyCode; // Código de moneda (USD, MXN, CAD, EUR)
  final DateTime createdAt;
  final DateTime updatedAt;
  final SyncStatus syncStatus;

  MetodoEnvio({
    required this.id,
    required this.nombre,
    this.activo = true,
    this.orden = 0,
    this.requiereConciliacionExterna = false,
    this.currencyCode = 'USD', // Default USD
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = SyncStatus.PENDING_SYNC,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'activo': activo,
    'orden': orden,
    'requiereConciliacionExterna': requiereConciliacionExterna,
    'currencyCode': currencyCode,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'syncStatus': syncStatus.index,
  };

  factory MetodoEnvio.fromJson(Map<String, dynamic> json) {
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

    return MetodoEnvio(
      id: json['id'] as String,
      nombre: json['nombre'] as String,
      activo: json['activo'] as bool? ?? true,
      orden: json['orden'] as int? ?? 0,
      requiereConciliacionExterna: json['requiereConciliacionExterna'] as bool? ?? false,
      currencyCode: json['currencyCode'] as String? ?? 'USD',
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      syncStatus: parseSyncStatus(json['syncStatus']),
    );
  }

  MetodoEnvio copyWith({
    String? id,
    String? nombre,
    bool? activo,
    int? orden,
    bool? requiereConciliacionExterna,
    String? currencyCode,
    DateTime? createdAt,
    DateTime? updatedAt,
    SyncStatus? syncStatus,
  }) => MetodoEnvio(
    id: id ?? this.id,
    nombre: nombre ?? this.nombre,
    activo: activo ?? this.activo,
    orden: orden ?? this.orden,
    requiereConciliacionExterna: requiereConciliacionExterna ?? this.requiereConciliacionExterna,
    currencyCode: currencyCode ?? this.currencyCode,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    syncStatus: syncStatus ?? this.syncStatus,
  );
}
