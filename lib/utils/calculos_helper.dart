import 'package:flutter/foundation.dart';
import 'package:contabilidad/models/transaccion.dart';
import 'package:contabilidad/models/pago_sucursal.dart';
import 'package:contabilidad/models/mensajero.dart';
import 'package:contabilidad/models/entrega_mensajero.dart';
import 'package:contabilidad/models/metodo_envio.dart';
import 'package:contabilidad/models/sucursal.dart';

/// @deprecated Clase legacy para compatibilidad. Usar SubtotalMetodo para métodos dinámicos
@Deprecated('Usar SubtotalMetodo para métodos dinámicos')
class SubtotalTipo {
  final TipoEnvio tipo;
  final double totalConfirmado;
  final double totalPendiente;
  final int cantidadConfirmada;
  final int cantidadPendiente;

  SubtotalTipo({
    required this.tipo,
    required this.totalConfirmado,
    required this.totalPendiente,
    required this.cantidadConfirmada,
    required this.cantidadPendiente,
  });

  double get total => totalConfirmado + totalPendiente;
  int get cantidad => cantidadConfirmada + cantidadPendiente;
}

class SubtotalMetodo {
  final String metodoNombre;
  final double totalConfirmado;
  final double totalPendiente;
  final int cantidadConfirmada;
  final int cantidadPendiente;

  SubtotalMetodo({
    required this.metodoNombre,
    required this.totalConfirmado,
    required this.totalPendiente,
    required this.cantidadConfirmada,
    required this.cantidadPendiente,
  });

  double get total => totalConfirmado + totalPendiente;
  int get cantidad => cantidadConfirmada + cantidadPendiente;
}

class SubtotalTasa {
  final double tasa;
  final double total;
  final int cantidad;

  SubtotalTasa({
    required this.tasa,
    required this.total,
    required this.cantidad,
  });
}

class SubtotalContadora {
  final String nombre;
  final double total;
  final int cantidad;

  SubtotalContadora({
    required this.nombre,
    required this.total,
    required this.cantidad,
  });
}

class CalculoFondoSucursal {
  final double fondoInicial;
  final double totalPagos;
  final double totalTransaccionesConfirmadas;
  final double fondoFinal;
  final bool esDeuda;

  CalculoFondoSucursal({
    required this.fondoInicial,
    required this.totalPagos,
    required this.totalTransaccionesConfirmadas,
  }) : fondoFinal = fondoInicial + totalPagos - totalTransaccionesConfirmadas,
       esDeuda = (fondoInicial + totalPagos - totalTransaccionesConfirmadas) < 0;
       
  double get saldoReal => fondoFinal;
}

class CalculoMensajero {
  final double fondoRecibido;
  final double totalEntregas;
  final double totalComisiones;
  final double totalTransacciones; // Solo si está vinculado a sucursal
  final double totalPagos; // Solo si está vinculado - pagos desde la vinculación
  final double balanceInicialVinculacion; // Balance transferido al vincular
  final double saldo;
  final bool esDeuda;
  final bool estaVinculado;

  CalculoMensajero({
    required this.fondoRecibido,
    required this.totalEntregas,
    required this.totalComisiones,
    this.totalTransacciones = 0.0,
    this.totalPagos = 0.0,
    this.balanceInicialVinculacion = 0.0,
    this.estaVinculado = false,
  }) : saldo = estaVinculado 
         ? balanceInicialVinculacion + totalPagos - totalEntregas - totalComisiones - totalTransacciones
         : fondoRecibido - totalEntregas - totalComisiones,
       esDeuda = estaVinculado
         ? (balanceInicialVinculacion + totalPagos - totalEntregas - totalComisiones - totalTransacciones) < 0
         : (fondoRecibido - totalEntregas - totalComisiones) < 0;
       
  double get saldoReal => saldo;
  double get deudaReal => esDeuda ? saldo.abs() : 0.0;
  double get fondoRestante => esDeuda ? 0.0 : saldoReal;
}

/// Estado de vinculación dinámica entre mensajero y sucursal
/// Esta clase representa la capa temporal/dinámica del vínculo
class EstadoVinculado {
  final double baseMensajero; // fondo original del mensajero
  final double saldoRealSucursal; // saldo real de la sucursal (sin ajuste)
  final double fondoComun; // baseMensajero + saldoRealSucursal
  final double transferenciaDeSaldo; // -saldoRealSucursal (para neutralizar)
  final double balanceAjustadoMensajero; // lo que muestra el mensajero
  final double saldoAjustadoSucursal; // lo que muestra la sucursal (siempre 0)

  EstadoVinculado({
    required this.baseMensajero,
    required this.saldoRealSucursal,
  })  : fondoComun = baseMensajero + saldoRealSucursal,
        transferenciaDeSaldo = -saldoRealSucursal,
        balanceAjustadoMensajero = baseMensajero + saldoRealSucursal,
        saldoAjustadoSucursal = 0.0;
}

class ResumenMensajeriaGlobal {
  final double totalFondoRecibido;
  final double totalEntregas;
  final double totalComision;
  final double totalDeudas;
  final double totalFondosPositivos;

  ResumenMensajeriaGlobal({
    required this.totalFondoRecibido,
    required this.totalEntregas,
    required this.totalComision,
    required this.totalDeudas,
    required this.totalFondosPositivos,
  });

  /// Balance real de mensajería
  /// = Fondos recibidos - Entregas - Comisiones
  double get balanceReal => totalFondoRecibido - totalEntregas - totalComision;
  
  /// Balance neto considerando deudas
  /// = Fondos positivos - Deudas
  double get balanceNeto => totalFondosPositivos - totalDeudas;
}

class CalculosHelper {
  // Comisión por entrega (centralizada)
  static const double COMISION_POR_ENTREGA = 100.0;

  /// Calcula subtotales por tipo de envío, separando confirmados y pendientes
  /// @deprecated Usar calcularSubtotalesPorMetodo para métodos dinámicos
  @Deprecated('Usar calcularSubtotalesPorMetodo para métodos dinámicos')
  static List<SubtotalTipo> calcularSubtotalesPorTipo(List<Transaccion> transacciones) {
    final Map<TipoEnvio, List<Transaccion>> porTipo = {};
    
    for (var t in transacciones) {
      if (t.tipo == null) continue;
      porTipo.putIfAbsent(t.tipo!, () => []).add(t);
    }
    
    final subtotales = <SubtotalTipo>[];
    for (var tipo in TipoEnvio.values) {
      if (!porTipo.containsKey(tipo)) continue;
      
      final confirmadas = porTipo[tipo]!.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();
      final pendientes = porTipo[tipo]!.where((t) => t.estado == EstadoTransaccion.PENDIENTE).toList();
      
      subtotales.add(SubtotalTipo(
        tipo: tipo,
        totalConfirmado: confirmadas.fold(0.0, (sum, t) => sum + t.montoConvertido),
        totalPendiente: pendientes.fold(0.0, (sum, t) => sum + t.montoConvertido),
        cantidadConfirmada: confirmadas.length,
        cantidadPendiente: pendientes.length,
      ));
    }
    
    subtotales.sort((a, b) => a.tipo.index.compareTo(b.tipo.index));
    return subtotales;
  }

  /// Calcula subtotales por método de envío dinámico, separando confirmados y pendientes
  static List<SubtotalMetodo> calcularSubtotalesPorMetodo(List<Transaccion> transacciones) {
    final Map<String, List<Transaccion>> porMetodo = {};
    
    for (var t in transacciones) {
      porMetodo.putIfAbsent(t.metodoNombre, () => []).add(t);
    }
    
    final subtotales = <SubtotalMetodo>[];
    for (var entry in porMetodo.entries) {
      final confirmadas = entry.value.where((t) => t.estado == EstadoTransaccion.CONFIRMADO).toList();
      final pendientes = entry.value.where((t) => t.estado == EstadoTransaccion.PENDIENTE).toList();
      
      subtotales.add(SubtotalMetodo(
        metodoNombre: entry.key,
        totalConfirmado: confirmadas.fold(0.0, (sum, t) => sum + t.montoConvertido),
        totalPendiente: pendientes.fold(0.0, (sum, t) => sum + t.montoConvertido),
        cantidadConfirmada: confirmadas.length,
        cantidadPendiente: pendientes.length,
      ));
    }
    
    subtotales.sort((a, b) => a.metodoNombre.compareTo(b.metodoNombre));
    return subtotales;
  }

  /// Calcula subtotales por tasa dentro de un tipo específico
  /// @deprecated Usar calcularSubtotalesPorTasaMetodo para métodos dinámicos
  @Deprecated('Usar calcularSubtotalesPorTasaMetodo para métodos dinámicos')
  static List<SubtotalTasa> calcularSubtotalesPorTasa(
    List<Transaccion> transacciones,
    TipoEnvio tipo,
    {bool soloConfirmados = true}
  ) {
    final Map<double, List<Transaccion>> porTasa = {};
    
    for (var t in transacciones) {
      if (t.tipo != tipo) continue;
      if (soloConfirmados && t.estado != EstadoTransaccion.CONFIRMADO) continue;
      if (t.tasa == null) continue;
      
      porTasa.putIfAbsent(t.tasa!, () => []).add(t);
    }
    
    final subtotales = <SubtotalTasa>[];
    for (var entry in porTasa.entries) {
      subtotales.add(SubtotalTasa(
        tasa: entry.key,
        total: entry.value.fold(0.0, (sum, t) => sum + t.montoConvertido),
        cantidad: entry.value.length,
      ));
    }
    
    subtotales.sort((a, b) => a.tasa.compareTo(b.tasa));
    return subtotales;
  }

  /// Calcula subtotales por tasa dentro de un método específico (dinámico)
  static List<SubtotalTasa> calcularSubtotalesPorTasaMetodo(
    List<Transaccion> transacciones,
    String metodoNombre,
    {bool soloConfirmados = true}
  ) {
    final Map<double, List<Transaccion>> porTasa = {};
    
    for (var t in transacciones) {
      if (t.metodoNombre != metodoNombre) continue;
      if (soloConfirmados && t.estado != EstadoTransaccion.CONFIRMADO) continue;
      if (t.tasa == null) continue;
      
      porTasa.putIfAbsent(t.tasa!, () => []).add(t);
    }
    
    final subtotales = <SubtotalTasa>[];
    for (var entry in porTasa.entries) {
      subtotales.add(SubtotalTasa(
        tasa: entry.key,
        total: entry.value.fold(0.0, (sum, t) => sum + t.montoConvertido),
        cantidad: entry.value.length,
      ));
    }
    
    subtotales.sort((a, b) => a.tasa.compareTo(b.tasa));
    return subtotales;
  }

  /// Agrupa transacciones por tipo y tasa
  /// @deprecated Usar agruparPorMetodoYTasa para métodos dinámicos
  @Deprecated('Usar agruparPorMetodoYTasa para métodos dinámicos')
  static Map<TipoEnvio, Map<double, List<Transaccion>>> agruparPorTipoYTasa(
    List<Transaccion> transacciones,
    {bool soloConfirmados = true}
  ) {
    final Map<TipoEnvio, Map<double, List<Transaccion>>> agrupado = {};
    
    for (var t in transacciones) {
      if (soloConfirmados && t.estado != EstadoTransaccion.CONFIRMADO) continue;
      if (t.tipo == null) continue;
      
      agrupado.putIfAbsent(t.tipo!, () => {});
      final tasaKey = t.tasa ?? 0.0;
      agrupado[t.tipo]!.putIfAbsent(tasaKey, () => []).add(t);
    }
    
    return agrupado;
  }

  /// Agrupa transacciones por método y tasa (dinámico)
  static Map<String, Map<double, List<Transaccion>>> agruparPorMetodoYTasa(
    List<Transaccion> transacciones,
    {bool soloConfirmados = true}
  ) {
    final Map<String, Map<double, List<Transaccion>>> agrupado = {};
    
    for (var t in transacciones) {
      if (soloConfirmados && t.estado != EstadoTransaccion.CONFIRMADO) continue;
      
      agrupado.putIfAbsent(t.metodoNombre, () => {});
      final tasaKey = t.tasa ?? 0.0;
      agrupado[t.metodoNombre]!.putIfAbsent(tasaKey, () => []).add(t);
    }
    
    return agrupado;
  }

  /// Calcula subtotales por contadora
  static List<SubtotalContadora> calcularSubtotalesPorContadora(List<Transaccion> transacciones) {
    final Map<String, List<Transaccion>> porContadora = {};
    
    for (var t in transacciones.where((t) => t.estado == EstadoTransaccion.CONFIRMADO && t.createdBy != null)) {
      porContadora.putIfAbsent(t.createdBy!, () => []).add(t);
    }
    
    final subtotales = <SubtotalContadora>[];
    for (var entry in porContadora.entries) {
      subtotales.add(SubtotalContadora(
        nombre: entry.key,
        total: entry.value.fold(0.0, (sum, t) => sum + t.montoConvertido),
        cantidad: entry.value.length,
      ));
    }
    
    subtotales.sort((a, b) => b.total.compareTo(a.total));
    return subtotales;
  }

  /// Calcula el fondo real de una sucursal dinámicamente
  /// Fórmula: Fondo inicial + Pagos - Transacciones CONFIRMADAS
  /// Los pendientes NO descuentan
  static CalculoFondoSucursal calcularFondoSucursal({
    required double fondoInicial,
    required List<PagoSucursal> pagos,
    required List<Transaccion> transacciones,
  }) {
    final totalPagos = pagos.fold(0.0, (sum, p) => sum + p.monto);
    final totalConfirmadas = transacciones
      .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
      .fold(0.0, (sum, t) => sum + t.montoConvertido);
    
    return CalculoFondoSucursal(
      fondoInicial: fondoInicial,
      totalPagos: totalPagos,
      totalTransaccionesConfirmadas: totalConfirmadas,
    );
  }

  /// Calcula el saldo real de un mensajero dinámicamente
  /// Fórmula: Fondo - Entregas - Comisiones
  /// Esta es la ÚNICA fuente de verdad para cálculos de mensajería
  static CalculoMensajero calcularSaldoMensajeroReal({
    required Mensajero mensajero,
    required List<EntregaMensajero> entregas,
    List<Transaccion>? transacciones,
    List<PagoSucursal>? pagos,
  }) {
    final totalEntregas = entregas.fold(0.0, (sum, e) => sum + e.monto);
    final totalComisiones = entregas.length * COMISION_POR_ENTREGA;
    
    return CalculoMensajero(
      fondoRecibido: mensajero.fondo,
      totalEntregas: totalEntregas,
      totalComisiones: totalComisiones,
      totalTransacciones: 0.0,
      totalPagos: 0.0,
      balanceInicialVinculacion: 0.0,
      estaVinculado: false,
    );
  }
  
  /// Calcula el saldo real de una sucursal (sin ajuste por vínculo)
  /// Fórmula: Fondo inicial + Pagos - Transacciones CONFIRMADAS
  static double calcularSaldoRealSucursal({
    required double fondoInicial,
    required List<PagoSucursal> pagos,
    required List<Transaccion> transacciones,
  }) {
    final totalPagos = pagos.fold(0.0, (sum, p) => sum + p.monto);
    final totalConfirmadas = transacciones
      .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
      .fold(0.0, (sum, t) => sum + t.montoConvertido);
    
    return fondoInicial + totalPagos - totalConfirmadas;
  }
  
  /// Calcula el balance ajustado de un mensajero vinculado
  /// Fórmula: mensajero.fondo + saldoRealSucursalVinculada
  /// IMPORTANTE: Esto es solo para MOSTRAR, NO se guarda
  static double calcularBalanceMensajeroVinculado({
    required double fondoMensajero,
    required double saldoRealSucursal,
  }) {
    return fondoMensajero + saldoRealSucursal;
  }
  
  /// Calcula el saldo ajustado de una sucursal vinculada para mostrar
  /// Siempre retorna 0 (neutralizado mientras el vínculo está activo)
  /// IMPORTANTE: Esto es solo para MOSTRAR, NO se guarda
  /// @deprecated Usar calcularEstadoVinculado() como fuente única de verdad
  @Deprecated('Usar calcularEstadoVinculado() como fuente única de verdad')
  static double calcularSaldoSucursalVinculada() {
    return 0.0;
  }
  
  /// FUENTE ÚNICA DE VERDAD para vinculación mensajero-sucursal
  /// 
  /// Calcula el estado dinámico del vínculo entre un mensajero y una sucursal.
  /// Este es el ÚNICO método que debe usarse para obtener valores ajustados por vínculo.
  /// 
  /// IMPORTANTE:
  /// - Los valores retornados son para MOSTRAR, NO se guardan en BD
  /// - El vínculo es una capa dinámica reversible
  /// - Al desvincular, ambos vuelven a sus valores originales sin modificar historial
  /// 
  /// Fórmula:
  /// - fondoComun = baseMensajero + saldoRealSucursal
  /// - balanceAjustadoMensajero = fondoComun
  /// - saldoAjustadoSucursal = 0 (neutralizado)
  /// - transferenciaDeSaldo = -saldoRealSucursal (para PDF)
  static EstadoVinculado calcularEstadoVinculado({
    required double baseMensajero,
    required double saldoRealSucursal,
  }) {
    return EstadoVinculado(
      baseMensajero: baseMensajero,
      saldoRealSucursal: saldoRealSucursal,
    );
  }

  /// Calcula la comisión total de mensajería
  static double calcularComisionMensajero(List<EntregaMensajero> entregas) {
    return entregas.length * COMISION_POR_ENTREGA;
  }

  /// Calcula la deuda real de un mensajero
  static double calcularDeudaMensajeroReal({
    required Mensajero mensajero,
    required List<EntregaMensajero> entregas,
  }) {
    final calculo = calcularSaldoMensajeroReal(
      mensajero: mensajero,
      entregas: entregas,
    );
    return calculo.deudaReal;
  }

  /// Calcula el resumen global de mensajería
  /// Esta es la ÚNICA fuente de verdad para reportes generales de mensajería
  static ResumenMensajeriaGlobal calcularResumenMensajeriaGlobal({
    required List<Mensajero> mensajeros,
    required Map<String, List<EntregaMensajero>> entregasPorMensajero,
  }) {
    double totalFondoRecibido = 0;
    double totalEntregas = 0;
    double totalComision = 0;
    double totalDeudas = 0;
    double totalFondosPositivos = 0;
    
    for (var m in mensajeros) {
      final entregas = entregasPorMensajero[m.id] ?? [];
      final calculo = calcularSaldoMensajeroReal(
        mensajero: m,
        entregas: entregas,
      );
      
      totalFondoRecibido += calculo.fondoRecibido;
      totalEntregas += calculo.totalEntregas;
      totalComision += calculo.totalComisiones;
      
      if (calculo.esDeuda) {
        totalDeudas += calculo.deudaReal;
      } else {
        totalFondosPositivos += calculo.saldoReal;
      }
    }
    
    return ResumenMensajeriaGlobal(
      totalFondoRecibido: totalFondoRecibido,
      totalEntregas: totalEntregas,
      totalComision: totalComision,
      totalDeudas: totalDeudas,
      totalFondosPositivos: totalFondosPositivos,
    );
  }

  /// Calcula acumulados externos (Mexico, Canada, IBAN) - Versión enum
  /// @deprecated Usar calcularAcumuladosExternosPorMetodo para métodos dinámicos
  @Deprecated('Usar calcularAcumuladosExternosPorMetodo para métodos dinámicos')
  static Map<TipoEnvio, double> calcularAcumuladosExternos(List<Transaccion> acumulados) {
    final resultado = <TipoEnvio, double>{};
    
    for (var tipo in [TipoEnvio.MEXICO, TipoEnvio.CANADA, TipoEnvio.IBAN]) {
      resultado[tipo] = acumulados
        .where((t) => t.tipo != null && t.tipo == tipo && t.estado == EstadoTransaccion.CONFIRMADO)
        .fold(0.0, (sum, t) => sum + t.montoConvertido);
    }
    
    return resultado;
  }

  /// Calcula acumulados externos por nombre de método (dinámico)
  static Map<String, double> calcularAcumuladosExternosPorMetodo(List<Transaccion> acumulados) {
    final resultado = <String, double>{};
    
    final metodosExternos = ['MEXICO', 'CANADA', 'IBAN'];
    
    for (var metodoNombre in metodosExternos) {
      resultado[metodoNombre] = acumulados
        .where((t) => t.metodoNombre == metodoNombre && t.estado == EstadoTransaccion.CONFIRMADO)
        .fold(0.0, (sum, t) => sum + t.montoConvertido);
    }
    
    return resultado;
  }

  /// Obtiene transacciones que requieren conciliación externa
  static List<Transaccion> obtenerTransaccionesRequierenConciliacion(List<Transaccion> transacciones) {
    return transacciones.where((t) => 
      t.requiereConciliacionExterna && 
      !t.conciliadoExternamente &&
      t.estado == EstadoTransaccion.CONFIRMADO
    ).toList();
  }

  /// Calcula el cierre del día de una sucursal para una fecha específica
  /// Basado en la lógica de sucursal_detalle_page
  /// NO recalcula - usa datos existentes
  static double calcularCierreDiaSucursal({
    required double fondoInicial,
    required List<PagoSucursal> todosPagos,
    required List<Transaccion> todasTransacciones,
    required DateTime fecha,
  }) {
    final inicioDia = DateTime(fecha.year, fecha.month, fecha.day);
    final finDia = inicioDia.add(const Duration(days: 1));
    
    // Saldo de apertura (todo hasta ANTES del día)
    final transaccionesHastaAyer = todasTransacciones.where((t) => 
      t.fecha.isBefore(inicioDia) &&
      t.estado == EstadoTransaccion.CONFIRMADO
    ).toList();
    final pagosHastaAyer = todosPagos.where((p) => 
      p.fecha.isBefore(inicioDia)
    ).toList();
    
    final totalPagosHastaAyer = pagosHastaAyer.fold(0.0, (sum, p) => sum + p.monto);
    final totalTransaccionesHastaAyer = transaccionesHastaAyer.fold(0.0, (sum, t) => sum + t.montoConvertido);
    final saldoApertura = fondoInicial + totalPagosHastaAyer - totalTransaccionesHastaAyer;
    
    // Movimientos del día
    final pagosDelDia = todosPagos.where((p) => 
      !p.fecha.isBefore(inicioDia) && p.fecha.isBefore(finDia)
    ).toList();
    final transaccionesDelDia = todasTransacciones.where((t) => 
      !t.fecha.isBefore(inicioDia) && t.fecha.isBefore(finDia) &&
      t.estado == EstadoTransaccion.CONFIRMADO
    ).toList();
    
    final totalPagosDelDia = pagosDelDia.fold(0.0, (sum, p) => sum + p.monto);
    final totalTransaccionesDelDia = transaccionesDelDia.fold(0.0, (sum, t) => sum + t.montoConvertido);
    
    // Cierre del día
    return saldoApertura + totalPagosDelDia - totalTransaccionesDelDia;
  }

  /// Calcula "Recogido en el Día" separando ZELLE CUP y ZELLE USD
  /// Retorna un mapa con:
  /// - 'metodos': Map<String, Map<String, double>> - otros métodos con {moneda: subtotal}
  /// - 'zelleCUP': double - suma de subtotales zelle de sucursales CUP (en USD)
  /// - 'zelleUSD': double - suma de subtotales zelle de sucursales USD (en USD)
  /// - 'totalConsumido': double - suma de subtotales convertidos de sucursales CUP (en CUP)
  static Map<String, dynamic> calcularRecogidoEnElDia({
    required List<Transaccion> transaccionesDelDia,
    required List<Sucursal> sucursales,
    required Map<String, MetodoEnvio> metodosMap,
  }) {
    debugPrint('🔍 Calculando Recogido en el Día:');
    debugPrint('   - Transacciones del día: ${transaccionesDelDia.length}');
    debugPrint('   - Sucursales: ${sucursales.length}');
    
    // Filtrar solo transacciones confirmadas
    final transaccionesConfirmadas = transaccionesDelDia
        .where((t) => t.estado == EstadoTransaccion.CONFIRMADO)
        .toList();
    
    debugPrint('   - Transacciones confirmadas: ${transaccionesConfirmadas.length}');
    
    // Estructura para acumular por método: metodoNombre -> {currencyCode: subtotal}
    final Map<String, Map<String, double>> metodosTotales = {};
    double zelleCUP = 0.0;
    double zelleUSD = 0.0;
    double totalConsumido = 0.0;
    
    // Agrupar transacciones por sucursal para calcular subtotales
    for (var sucursal in sucursales) {
      final transaccionesSucursal = transaccionesConfirmadas
          .where((t) => t.sucursalId == sucursal.id)
          .toList();
      
      if (transaccionesSucursal.isEmpty) continue;
      
      final esCUP = sucursal.monedaBase == MonedaBase.CUP;
      debugPrint('   📍 Sucursal: ${sucursal.nombre} (${esCUP ? 'CUP' : 'USD'}) - ${transaccionesSucursal.length} transacciones');
      
      // Calcular subtotales por método para esta sucursal
      final Map<String, double> subtotalesSucursal = {};
      double totalConvertidoSucursal = 0.0;
      double zelleSubtotalSucursal = 0.0;
      
      for (var t in transaccionesSucursal) {
        // Para sucursales USD, TODAS las transacciones se cuentan como ZELLE USD
        if (!esCUP) {
          zelleSubtotalSucursal += t.monto;
          debugPrint('      📝 Transacción USD: ${t.metodoNombre} - ${t.monto} USD -> ZELLE USD');
          continue;
        }
        
        // Para sucursales CUP, verificar el método
        final metodo = metodosMap[t.metodoId];
        if (metodo == null) {
          debugPrint('      ⚠️ Método null para ID: ${t.metodoId}');
          continue;
        }
        
        final esZelle = t.metodoId == 'zelle';
        debugPrint('      📝 Transacción CUP: ${t.metodoNombre} - ${t.monto} (esZelle: $esZelle)');
        
        // ZELLE: Acumular directamente por tipo de sucursal
        if (esZelle) {
          zelleSubtotalSucursal += t.monto;
          debugPrint('         ✅ Acumulado en ZELLE CUP: ${t.monto}');
        } else {
          // Otros métodos: Acumular en el mapa de subtotales
          subtotalesSucursal[t.metodoNombre] = (subtotalesSucursal[t.metodoNombre] ?? 0) + t.monto;
          debugPrint('         ✅ Acumulado en subtotalesSucursal[${t.metodoNombre}]: ${t.monto}');
        }
        
        // Acumular total convertido para TOTAL CONSUMIDO (solo sucursales CUP)
        totalConvertidoSucursal += t.montoConvertido;
      }
      
      // Agregar ZELLE de esta sucursal al total general
      if (zelleSubtotalSucursal > 0) {
        if (esCUP) {
          zelleCUP += zelleSubtotalSucursal;
          debugPrint('      ZELLE CUP: +${zelleSubtotalSucursal.toStringAsFixed(2)} USD');
        } else {
          zelleUSD += zelleSubtotalSucursal;
          debugPrint('      ZELLE USD: +${zelleSubtotalSucursal.toStringAsFixed(2)} USD');
        }
      }
      
      // Agregar otros métodos de esta sucursal al total general
      for (var entry in subtotalesSucursal.entries) {
        final metodoNombre = entry.key;
        final subtotal = entry.value;
        final metodo = metodosMap.values.firstWhere(
          (m) => m.nombre == metodoNombre,
          orElse: () => metodosMap.values.first,
        );
        
        // Agrupar por nombre y moneda
        metodosTotales.putIfAbsent(metodoNombre, () => {});
        final moneda = metodo.currencyCode;
        metodosTotales[metodoNombre]![moneda] = (metodosTotales[metodoNombre]![moneda] ?? 0) + subtotal;
        debugPrint('      $metodoNombre: +${subtotal.toStringAsFixed(2)} $moneda');
      }
      
      // Agregar total consumido de esta sucursal
      if (esCUP && totalConvertidoSucursal > 0) {
        totalConsumido += totalConvertidoSucursal;
        debugPrint('      TOTAL CONSUMIDO: +${totalConvertidoSucursal.toStringAsFixed(2)} CUP');
      }
    }
    
    debugPrint('✅ Resultados:');
    debugPrint('   - ZELLE CUP: ${zelleCUP.toStringAsFixed(2)} USD');
    debugPrint('   - ZELLE USD: ${zelleUSD.toStringAsFixed(2)} USD');
    debugPrint('   - TOTAL CONSUMIDO: ${totalConsumido.toStringAsFixed(2)} CUP');
    debugPrint('   - Otros métodos: ${metodosTotales.length}');
    debugPrint('   - Detalles de metodosTotales:');
    for (var entry in metodosTotales.entries) {
      debugPrint('      ${entry.key}: ${entry.value}');
    }
    
    return {
      'metodos': metodosTotales,
      'zelleCUP': zelleCUP,
      'zelleUSD': zelleUSD,
      'totalConsumido': totalConsumido,
    };
  }

  /// Calcula resumen global por método del día conservando moneda original
  /// Suma los subtotales del "Resumen del Día" de cada sucursal, agrupados por método
  /// 
  /// LÓGICA:
  /// 1. Para cada sucursal, calcular sus subtotales por método del día (como en _buildSubtotales())
  /// 2. Agrupar esos subtotales por método, sumando los totales
  /// 3. Regla especial para ZELLE: sumar ZELLE de sucursales CUP + USD en un solo subtotal
  static List<SubtotalMetodoGlobal> calcularResumenGlobalPorMetodoDelDia({
    required List<Transaccion> transaccionesDelDia,
    required List<Sucursal> sucursales,
    required Map<String, MetodoEnvio> metodosMap,
  }) {
    // Debug: verificar datos de entrada
    debugPrint('🔍 Calculando resumen global por método:');
    debugPrint('   - Transacciones del día: ${transaccionesDelDia.length}');
    debugPrint('   - Sucursales: ${sucursales.length}');
    debugPrint('   - Métodos: ${metodosMap.length}');
    
    // Estructura: metodoNombre -> { currencyCode, confirmadas: [], pendientes: [] }
    final Map<String, Map<String, dynamic>> agrupado = {};
    
    // Recorrer todas las transacciones del día
    for (var t in transaccionesDelDia) {
      final metodo = metodosMap[t.metodoId];
      if (metodo == null) {
        debugPrint('⚠️ Método no encontrado para transacción: ${t.metodoId}');
        continue;
      }
      
      // Obtener sucursal para verificar moneda base
      final sucursal = sucursales.firstWhere(
        (s) => s.id == t.sucursalId, 
        orElse: () {
          debugPrint('❌ Sucursal no encontrada: ${t.sucursalId}');
          throw Exception('Sucursal no encontrada: ${t.sucursalId}');
        },
      );
      
      // REGLA DE FILTRADO (igual que en _buildSubtotales() del detalle de sucursal):
      // - Sucursales CUP: incluir TODOS los métodos
      // - Sucursales USD: incluir SOLO ZELLE
      final esCUP = sucursal.monedaBase == MonedaBase.CUP;
      final esZelle = t.metodoId == 'zelle';
      final incluirTransaccion = esCUP || esZelle;
      
      if (!incluirTransaccion) {
        debugPrint('   Transacción filtrada: ${t.metodoNombre} en sucursal ${sucursal.nombre} (USD)');
        continue;
      }
      
      // Para ZELLE: usar clave única para sumar CUP + USD en un solo subtotal
      final claveMetodo = esZelle ? 'ZELLE' : t.metodoNombre;
      
      // Inicializar estructura si no existe
      agrupado.putIfAbsent(claveMetodo, () => {
        'currencyCode': metodo.currencyCode,
        'metodoNombre': t.metodoNombre,
        'confirmadas': <Transaccion>[],
        'pendientes': <Transaccion>[],
      });
      
      // Agregar transacción según su estado
      if (t.estado == EstadoTransaccion.CONFIRMADO) {
        (agrupado[claveMetodo]!['confirmadas'] as List<Transaccion>).add(t);
      } else {
        (agrupado[claveMetodo]!['pendientes'] as List<Transaccion>).add(t);
      }
    }
    
    debugPrint('📊 Métodos agrupados: ${agrupado.keys.toList()}');
    
    // Crear subtotales por método
    final subtotales = <SubtotalMetodoGlobal>[];
    
    for (var entry in agrupado.entries) {
      final claveMetodo = entry.key;
      final datos = entry.value;
      final confirmadas = datos['confirmadas'] as List<Transaccion>;
      final pendientes = datos['pendientes'] as List<Transaccion>;
      
      // Sumar montos ORIGINALES (campo monto, NO montoConvertido)
      final totalConfirmado = confirmadas.fold<double>(0, (sum, t) => sum + t.monto);
      final totalPendiente = pendientes.fold<double>(0, (sum, t) => sum + t.monto);
      
      // Obtener código de moneda y nombre del método
      String currencyCode = datos['currencyCode'] as String;
      String metodoNombre = datos['metodoNombre'] as String;
      
      // Para ZELLE, obtener del mapa de métodos
      if (claveMetodo == 'ZELLE') {
        final zelleMetodo = metodosMap['zelle'];
        currencyCode = zelleMetodo?.currencyCode ?? 'USD';
        metodoNombre = zelleMetodo?.nombre ?? 'ZELLE';
      }
      
      debugPrint('   $metodoNombre: Conf=${totalConfirmado.toStringAsFixed(2)} $currencyCode, Pend=${totalPendiente.toStringAsFixed(2)} $currencyCode');
      
      subtotales.add(SubtotalMetodoGlobal(
        metodoNombre: metodoNombre,
        currencyCode: currencyCode,
        totalConfirmado: totalConfirmado,
        totalPendiente: totalPendiente,
      ));
    }
    
    // Ordenar por nombre de método
    subtotales.sort((a, b) => a.metodoNombre.compareTo(b.metodoNombre));
    
    debugPrint('✅ Subtotales calculados: ${subtotales.length}');
    
    return subtotales;
  }

  /// Formatea un número con hasta 2 decimales, pero:
  /// - si no tiene parte decimal => no muestra decimales (100)
  /// - si tiene parte decimal => muestra 1-2 decimales sin ceros finales (100.5 / 100.25)
  ///
  /// Se redondea a 2 decimales para evitar artefactos de double.
  static String formatNumberSmart(double value) {
    final rounded = (value * 100).roundToDouble() / 100;
    if (rounded % 1 == 0) return rounded.toInt().toString();
    var s = rounded.toStringAsFixed(2);
    s = s.replaceFirst(RegExp(r'0+$'), '');
    s = s.replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  /// Formatea un monto con código de moneda (si existe), siempre en MAYÚSCULAS.
  /// Ej: `100 MXN`, `100.5 USD`.
  static String formatAmountWithCurrency(double value, String? currencyCode) {
    final code = (currencyCode ?? '').trim().toUpperCase();
    final number = formatNumberSmart(value);
    if (code.isEmpty) return number;
    return '$number $code';
  }
}

/// Resultado del cierre del día de una sucursal
class CierreDiaSucursal {
  final String sucursalId;
  final String sucursalNombre;
  final double cierre;
  final bool esDeuda;
  
  CierreDiaSucursal({
    required this.sucursalId,
    required this.sucursalNombre,
    required this.cierre,
  }) : esDeuda = cierre < 0;
  
  double get fondo => esDeuda ? 0.0 : cierre;
  double get deuda => esDeuda ? cierre.abs() : 0.0;
}

/// Conciliación de un método externo
class ConciliacionMetodo {
  final String metodoNombre;
  final double totalSucursales;
  final double acumuladoExterno;
  final bool cuadra;
  
  ConciliacionMetodo({
    required this.metodoNombre,
    required this.totalSucursales,
    required this.acumuladoExterno,
  }) : cuadra = (totalSucursales - acumuladoExterno).abs() < 0.01;
  
  double get diferencia => totalSucursales - acumuladoExterno;
}

/// Subtotal global por método conservando moneda original
class SubtotalMetodoGlobal {
  final String metodoNombre;
  final String currencyCode;
  final double totalConfirmado;
  final double totalPendiente;
  
  SubtotalMetodoGlobal({
    required this.metodoNombre,
    required this.currencyCode,
    required this.totalConfirmado,
    required this.totalPendiente,
  });
  
  bool get tieneConfirmados => totalConfirmado > 0;
  bool get tienePendientes => totalPendiente > 0;
}
