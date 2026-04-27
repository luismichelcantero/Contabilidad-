import 'package:contabilidad/models/transaccion.dart';

/// Historial de cambios de tasa por sucursal
class HistorialTasa {
  final String id;
  final String sucursalId;
  final double tasa;
  final String contadora;
  final TipoEnvio? tipoEnvio; // Opcional: para tasas específicas por tipo de envío
  final DateTime createdAt;

  HistorialTasa({
    required this.id,
    required this.sucursalId,
    required this.tasa,
    required this.contadora,
    this.tipoEnvio,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'sucursalId': sucursalId,
    'tasa': tasa,
    'contadora': contadora,
    'tipoEnvio': tipoEnvio?.index,
    'createdAt': createdAt.toIso8601String(),
  };

  factory HistorialTasa.fromJson(Map<String, dynamic> json) {
    DateTime parseDate(dynamic value) {
      if (value == null) return DateTime.now();
      if (value is String) return DateTime.parse(value);
      if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
      if (value.runtimeType.toString() == 'Timestamp') {
        return (value as dynamic).toDate();
      }
      return DateTime.now();
    }

    return HistorialTasa(
      id: json['id'] as String,
      sucursalId: json['sucursalId'] as String,
      tasa: (json['tasa'] as num).toDouble(),
      contadora: json['contadora'] as String,
      tipoEnvio: json['tipoEnvio'] != null ? TipoEnvio.values[json['tipoEnvio'] as int] : null,
      createdAt: parseDate(json['createdAt']),
    );
  }
}
