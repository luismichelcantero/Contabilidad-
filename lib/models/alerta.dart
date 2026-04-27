enum TipoAlerta {
  MENSAJERO_DEUDA,
  PENDIENTE_VIEJO,
  EXTERNO_NO_CONCILIADO,
  ENTREGA_NO_REGISTRADA,
  DATOS_NO_SINCRONIZADOS,
}

class Alerta {
  final String id;
  final TipoAlerta tipo;
  final String titulo;
  final String descripcion;
  final String? referenciaId;
  final DateTime fecha;
  final bool resuelta;

  Alerta({
    required this.id,
    required this.tipo,
    required this.titulo,
    required this.descripcion,
    this.referenciaId,
    required this.fecha,
    this.resuelta = false,
  });

  String get tipoString {
    switch (tipo) {
      case TipoAlerta.MENSAJERO_DEUDA:
        return 'Mensajero en Deuda';
      case TipoAlerta.PENDIENTE_VIEJO:
        return 'Pendiente Antiguo';
      case TipoAlerta.EXTERNO_NO_CONCILIADO:
        return 'Externo No Conciliado';
      case TipoAlerta.ENTREGA_NO_REGISTRADA:
        return 'Entrega No Registrada';
      case TipoAlerta.DATOS_NO_SINCRONIZADOS:
        return 'Datos Sin Sincronizar';
    }
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'tipo': tipo.index,
    'titulo': titulo,
    'descripcion': descripcion,
    'referenciaId': referenciaId,
    'fecha': fecha.toIso8601String(),
    'resuelta': resuelta,
  };

  factory Alerta.fromJson(Map<String, dynamic> json) => Alerta(
    id: json['id'] as String,
    tipo: TipoAlerta.values[json['tipo'] as int],
    titulo: json['titulo'] as String,
    descripcion: json['descripcion'] as String,
    referenciaId: json['referenciaId'] as String?,
    fecha: DateTime.parse(json['fecha'] as String),
    resuelta: json['resuelta'] as bool? ?? false,
  );

  Alerta copyWith({
    String? id,
    TipoAlerta? tipo,
    String? titulo,
    String? descripcion,
    String? referenciaId,
    DateTime? fecha,
    bool? resuelta,
  }) => Alerta(
    id: id ?? this.id,
    tipo: tipo ?? this.tipo,
    titulo: titulo ?? this.titulo,
    descripcion: descripcion ?? this.descripcion,
    referenciaId: referenciaId ?? this.referenciaId,
    fecha: fecha ?? this.fecha,
    resuelta: resuelta ?? this.resuelta,
  );
}
