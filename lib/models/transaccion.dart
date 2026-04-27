import 'package:flutter/foundation.dart';

/// Constantes para transacciones USD sin método de envío real
const String METODO_USD_DIRECTO_ID = 'usd_directo';
const String METODO_USD_DIRECTO_NOMBRE = 'ZELLE';

/// ⚠️ ENUM LEGACY - Solo para migración de datos antiguos
/// ✅ NO usar en lógica principal
/// ✅ Usar metodoId y metodoNombre en su lugar
@Deprecated('Usar metodoId y metodoNombre de métodos dinámicos')
enum TipoEnvio { ZELLE, PAYPAL, CASHAPP, MEXICO, CANADA, IBAN, OTROS }

enum EstadoTransaccion { CONFIRMADO, PENDIENTE }

enum SyncStatus { PENDING_SYNC, SYNCED, SYNC_ERROR, CONFLICT }

/// Modelo de transacción con métodos de envío dinámicos
/// 
/// ✅ USA: metodoId y metodoNombre (campos dinámicos por sucursal)
/// ❌ NO USAR: tipo (enum TipoEnvio - solo legacy)
class Transaccion {
  final String id;
  final String sucursalId;
  final String nombre;
  final double monto;
  
  // ✅ Campos principales para métodos dinámicos
  final String metodoId;        // ID del método en la colección metodos_envio
  final String metodoNombre;    // Nombre del método (ZELLE, PAYPAL, etc.)
  
  final EstadoTransaccion estado;
  final double? tasa;
  final String? contadora;
  final String? createdBy;
  final DateTime fecha;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool esAcumulado;
  final bool requiereConciliacionExterna;
  final bool conciliadoExternamente;
  final SyncStatus syncStatus;
  final int? sortOrder; // Orden manual para reordenamiento (menor = más arriba)
  
  // ❌ Campo legacy solo para migración de datos antiguos
  @Deprecated('Usar metodoId y metodoNombre en su lugar')
  final TipoEnvio? tipo;

  Transaccion({
    required this.id,
    required this.sucursalId,
    required this.nombre,
    required this.monto,
    required this.metodoId,
    required this.metodoNombre,
    required this.estado,
    this.tasa,
    this.contadora,
    this.createdBy,
    required this.fecha,
    required this.createdAt,
    required this.updatedAt,
    this.esAcumulado = false,
    this.requiereConciliacionExterna = false,
    this.conciliadoExternamente = false,
    this.syncStatus = SyncStatus.PENDING_SYNC,
    this.sortOrder,
    this.tipo,
  });

  double get montoConvertido => tasa != null ? monto * tasa! : monto;

  static String getTipoEnvioString(TipoEnvio tipo) {
    switch (tipo) {
      case TipoEnvio.ZELLE: return 'ZELLE';
      case TipoEnvio.PAYPAL: return 'PAYPAL';
      case TipoEnvio.CASHAPP: return 'CASHAPP';
      case TipoEnvio.MEXICO: return 'MEXICO';
      case TipoEnvio.CANADA: return 'CANADA';
      case TipoEnvio.IBAN: return 'IBAN';
      case TipoEnvio.OTROS: return 'OTROS';
    }
  }

  static int getTipoEnvioOrden(TipoEnvio tipo) => tipo.index + 1;

  Map<String, dynamic> toJson() => {
    'id': id,
    'sucursalId': sucursalId,
    'nombre': nombre,
    'monto': monto,
    'metodoId': metodoId,
    'metodoNombre': metodoNombre,
    'estado': estado.index,
    'tasa': tasa,
    'contadora': contadora,
    'createdBy': createdBy,
    'fecha': fecha.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'esAcumulado': esAcumulado,
    'requiereConciliacionExterna': requiereConciliacionExterna,
    'conciliadoExternamente': conciliadoExternamente,
    'syncStatus': syncStatus.index,
    'sortOrder': sortOrder,
  };

  /// Parsea fecha desde múltiples formatos (String, int, Firestore Timestamp, null)
  static DateTime _parseDate(dynamic value) {
    if (value == null) return DateTime.now();
    if (value is DateTime) return value;
    if (value is String) return DateTime.parse(value);
    if (value is int) return DateTime.fromMillisecondsSinceEpoch(value);
    
    // Firestore Timestamp tiene método toDate()
    if (value.runtimeType.toString() == 'Timestamp') {
      return (value as dynamic).toDate();
    }
    
    return DateTime.now();
  }

  /// Parsea EstadoTransaccion desde int o String (compatibilidad)
  static EstadoTransaccion _parseEstado(dynamic value) {
    if (value == null) return EstadoTransaccion.PENDIENTE;
    if (value is int) return EstadoTransaccion.values[value];
    if (value is String) {
      switch (value.toUpperCase()) {
        case 'CONFIRMADO': return EstadoTransaccion.CONFIRMADO;
        case 'PENDIENTE': return EstadoTransaccion.PENDIENTE;
        default: return EstadoTransaccion.PENDIENTE;
      }
    }
    return EstadoTransaccion.PENDIENTE;
  }

  /// Parsea SyncStatus desde int o String (compatibilidad)
  static SyncStatus _parseSyncStatus(dynamic value) {
    if (value == null) return SyncStatus.PENDING_SYNC;
    if (value is int) return SyncStatus.values[value];
    if (value is String) {
      switch (value.toUpperCase()) {
        case 'PENDING_SYNC': return SyncStatus.PENDING_SYNC;
        case 'SYNCED': return SyncStatus.SYNCED;
        case 'SYNC_ERROR': return SyncStatus.SYNC_ERROR;
        case 'CONFLICT': return SyncStatus.CONFLICT;
        default: return SyncStatus.PENDING_SYNC;
      }
    }
    return SyncStatus.PENDING_SYNC;
  }

  /// Parsea TipoEnvio desde int o String (compatibilidad)
  static TipoEnvio _parseTipo(dynamic value) {
    if (value == null) return TipoEnvio.OTROS;
    if (value is int) return TipoEnvio.values[value];
    if (value is String) {
      switch (value.toUpperCase()) {
        case 'ZELLE': return TipoEnvio.ZELLE;
        case 'PAYPAL': return TipoEnvio.PAYPAL;
        case 'CASHAPP': return TipoEnvio.CASHAPP;
        case 'MEXICO': return TipoEnvio.MEXICO;
        case 'CANADA': return TipoEnvio.CANADA;
        case 'IBAN': return TipoEnvio.IBAN;
        case 'OTROS': return TipoEnvio.OTROS;
        default: return TipoEnvio.OTROS;
      }
    }
    return TipoEnvio.OTROS;
  }

  factory Transaccion.fromJson(Map<String, dynamic> json) {
    try {
      // Compatibilidad: si tiene 'tipo' (viejo) pero no 'metodoId' (nuevo), migrar
      String metodoId;
      String metodoNombre;
      
      if (json['metodoId'] != null) {
        // Formato nuevo
        metodoId = json['metodoId'] as String;
        metodoNombre = json['metodoNombre'] as String;
      } else if (json['tipo'] != null) {
        // Migración desde enum viejo
        final tipo = _parseTipo(json['tipo']);
        metodoNombre = getTipoEnvioString(tipo);
        metodoId = metodoNombre.toLowerCase();
      } else {
        // Valor por defecto
        metodoId = 'otros';
        metodoNombre = 'OTROS';
      }
      
      return Transaccion(
        id: json['id'] as String,
        sucursalId: json['sucursalId'] as String,
        nombre: json['nombre'] as String,
        monto: (json['monto'] as num).toDouble(),
        metodoId: metodoId,
        metodoNombre: metodoNombre,
        estado: _parseEstado(json['estado']),
        tasa: (json['tasa'] as num?)?.toDouble(),
        contadora: json['contadora'] as String?,
        createdBy: json['createdBy'] as String?,
        fecha: _parseDate(json['fecha']),
        createdAt: _parseDate(json['createdAt']),
        updatedAt: _parseDate(json['updatedAt']),
        esAcumulado: json['esAcumulado'] as bool? ?? false,
        requiereConciliacionExterna: json['requiereConciliacionExterna'] as bool? ?? false,
        conciliadoExternamente: json['conciliadoExternamente'] as bool? ?? false,
        syncStatus: _parseSyncStatus(json['syncStatus']),
        sortOrder: json['sortOrder'] as int?,
        tipo: json['tipo'] != null ? _parseTipo(json['tipo']) : null,
      );
    } catch (e, stackTrace) {
      debugPrint('❌ Error parsing Transaccion from JSON: $e');
      debugPrint('JSON data: $json');
      debugPrint('StackTrace: $stackTrace');
      rethrow;
    }
  }

  Transaccion copyWith({
    String? id,
    String? sucursalId,
    String? nombre,
    double? monto,
    String? metodoId,
    String? metodoNombre,
    EstadoTransaccion? estado,
    double? tasa,
    String? contadora,
    String? createdBy,
    DateTime? fecha,
    DateTime? createdAt,
    DateTime? updatedAt,
    bool? esAcumulado,
    bool? requiereConciliacionExterna,
    bool? conciliadoExternamente,
    SyncStatus? syncStatus,
    int? sortOrder,
    TipoEnvio? tipo,
  }) => Transaccion(
    id: id ?? this.id,
    sucursalId: sucursalId ?? this.sucursalId,
    nombre: nombre ?? this.nombre,
    monto: monto ?? this.monto,
    metodoId: metodoId ?? this.metodoId,
    metodoNombre: metodoNombre ?? this.metodoNombre,
    estado: estado ?? this.estado,
    tasa: tasa ?? this.tasa,
    contadora: contadora ?? this.contadora,
    createdBy: createdBy ?? this.createdBy,
    fecha: fecha ?? this.fecha,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    esAcumulado: esAcumulado ?? this.esAcumulado,
    requiereConciliacionExterna: requiereConciliacionExterna ?? this.requiereConciliacionExterna,
    conciliadoExternamente: conciliadoExternamente ?? this.conciliadoExternamente,
    syncStatus: syncStatus ?? this.syncStatus,
    sortOrder: sortOrder ?? this.sortOrder,
    tipo: tipo ?? this.tipo,
  );
}
