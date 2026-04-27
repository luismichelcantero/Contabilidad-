# Sistema de Métodos de Envío por Sucursal

## 📋 Resumen

Este sistema implementa **métodos de envío dinámicos 100% por sucursal**, eliminando cualquier dependencia de métodos globales o enum estático.

---

## ✅ Reglas del Sistema

### 1. Métodos 100% por Sucursal
- **TODOS** los métodos tienen `sucursalId` obligatorio
- **CADA** sucursal tiene sus propios métodos independientes
- **NO** hay métodos globales
- **NO** hay fallback automático

### 2. Validación Estricta
- Al guardar método: validar que `sucursalId` no esté vacío
- Al guardar transacción: validar que el método pertenece a la sucursal
- Al crear método: asignar automáticamente la sucursal actual

### 3. Sin Ambigüedades
- Si una sucursal no tiene métodos → lista vacía
- Mostrar mensaje: "No hay métodos, crea uno"
- **NUNCA** mostrar métodos de otra sucursal

---

## 🏗️ Estructura de Datos

### MetodoEnvio
```dart
class MetodoEnvio {
  final String id;
  final String sucursalId;  // ✅ OBLIGATORIO
  final String nombre;
  final double tasa;
  final bool activo;
  final int orden;
  final bool requiereConciliacionExterna;
  // ...
}
```

**Validación en constructor:**
```dart
assert(sucursalId.isNotEmpty, 'sucursalId no puede estar vacío')
```

### Transaccion
```dart
class Transaccion {
  // ✅ Campos principales
  final String metodoId;        // ID del método
  final String metodoNombre;    // Nombre del método
  
  // ❌ Campo legacy (solo migración)
  @Deprecated('...')
  final TipoEnvio? tipo;
}
```

---

## 🔄 Flujo de Trabajo

### Crear Método de Envío
1. Usuario entra a una sucursal
2. Navega a "Gestionar Métodos"
3. Crea método → se asigna `sucursalId` automáticamente
4. Servicio valida que `sucursalId` no esté vacío
5. Método guardado ✅

### Crear Transacción
1. Usuario entra a una sucursal
2. Crea nueva transacción
3. Selector muestra **SOLO métodos de esa sucursal**
4. Usuario selecciona método
5. Al guardar: servicio valida que el método pertenece a la sucursal
6. Transacción guardada ✅

---

## 📂 Archivos Principales

### Servicios
- `lib/services/metodo_envio_service.dart`
  - `getBySucursal(sucursalId)` - Sin fallback global
  - `save(metodo)` - Valida sucursalId obligatorio
  
- `lib/services/transaccion_service.dart`
  - `save(transaccion)` - Valida que método pertenece a sucursal

### Modelos
- `lib/models/metodo_envio.dart`
  - Constructor con assert para sucursalId
  - fromJson valida sucursalId obligatorio
  
- `lib/models/transaccion.dart`
  - Usa metodoId y metodoNombre
  - TipoEnvio enum marcado como @Deprecated

### UI
- `lib/pages/metodos_envio_page.dart`
  - Muestra métodos de una sucursal específica
  - Navegación requiere sucursalId + sucursalNombre
  
- `lib/pages/sucursal_detalle_page.dart`
  - Formularios usan solo métodos de la sucursal actual
  - Si no hay métodos → mensaje claro

### Utilidades
- `lib/utils/calculos_helper.dart`
  - Funciones legacy marcadas como @Deprecated
  - Nuevas funciones usan metodoNombre (dinámico)

---

## 🚫 Lo que NO hacer

❌ **NO** cargar métodos sin filtrar por sucursal
❌ **NO** usar TipoEnvio enum en lógica principal
❌ **NO** crear métodos sin sucursalId
❌ **NO** implementar fallback a métodos globales
❌ **NO** permitir transacciones con métodos de otra sucursal

---

## ✅ Lo que SÍ hacer

✅ Siempre cargar métodos con `getBySucursal(sucursalId)`
✅ Usar metodoId y metodoNombre en transacciones
✅ Validar que método pertenece a sucursal antes de guardar
✅ Mostrar claramente qué sucursal estás editando
✅ Si no hay métodos → lista vacía + mensaje

---

## 🔧 Migración de Datos Antiguos

Para transacciones antiguas que usan TipoEnvio enum:

```dart
// En Transaccion.fromJson()
if (metodoId.isEmpty && tipo != null) {
  // Migración automática
  metodoNombre = getTipoEnvioString(tipo);
}
```

**Nota:** Esto es solo para lectura de datos antiguos. Las nuevas transacciones SIEMPRE usan metodoId + metodoNombre.

---

## 📊 Estado Actual

| Componente | Estado | Notas |
|-----------|--------|-------|
| MetodoEnvio model | ✅ Completo | sucursalId obligatorio con assert |
| MetodoEnvioService | ✅ Completo | Validación en save() |
| TransaccionService | ✅ Completo | Validación método-sucursal |
| UI Métodos | ✅ Completo | Por sucursal, sin globales |
| UI Transacciones | ✅ Completo | Solo métodos de sucursal |
| CalculosHelper | ✅ Completo | Legacy marcado @Deprecated |
| Navegación | ✅ Completo | Rutas requieren sucursalId |

---

## 🎯 Resultado Final

**Sucursal A:**
- Métodos: ZELLE (505), PAYPAL (485)
- Transacciones usan solo esos métodos
- Tasas independientes

**Sucursal B:**
- Métodos: ZELLE (510), CASHAPP (500)
- Completamente independiente de Sucursal A
- Sin conflictos ni ambigüedades

**Sistema:**
- ✅ Limpio
- ✅ Consistente
- ✅ Escalable
- ✅ Sin fallbacks ocultos
- ✅ Sin métodos globales
