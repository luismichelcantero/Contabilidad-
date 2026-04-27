/// Modelo para tasas de métodos de envío por sucursal
/// 
/// Cada sucursal puede tener tasas diferentes para el mismo método global
class TasaSucursal {
  final String id;
  final String sucursalId;
  final String metodoId;
  final double tasa;
  final DateTime updatedAt;
  final String? updatedBy;

  TasaSucursal({
    required this.id,
    required this.sucursalId,
    required this.metodoId,
    required this.tasa,
    required this.updatedAt,
    this.updatedBy,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'sucursalId': sucursalId,
    'metodoId': metodoId,
    'tasa': tasa,
    'updatedAt': updatedAt.toIso8601String(),
    if (updatedBy != null) 'updatedBy': updatedBy,
  };

  factory TasaSucursal.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is String) return DateTime.parse(value);
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      if (value.runtimeType.toString() == 'Timestamp') {
        return (value as dynamic).toDate();
      }
      return DateTime.now();
    }

    return TasaSucursal(
      id: json['id'] as String,
      sucursalId: json['sucursalId'] as String,
      metodoId: json['metodoId'] as String,
      tasa: (json['tasa'] as num).toDouble(),
      updatedAt: parseDate(json['updatedAt']),
      updatedBy: json['updatedBy'] as String?,
    );
  }

  TasaSucursal copyWith({
    String? id,
    String? sucursalId,
    String? metodoId,
    double? tasa,
    DateTime? updatedAt,
    String? updatedBy,
  }) => TasaSucursal(
    id: id ?? this.id,
    sucursalId: sucursalId ?? this.sucursalId,
    metodoId: metodoId ?? this.metodoId,
    tasa: tasa ?? this.tasa,
    updatedAt: updatedAt ?? this.updatedAt,
    updatedBy: updatedBy ?? this.updatedBy,
  );
}
