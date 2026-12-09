# Especificación — Ventana de 7 días del checklist de mantenimiento desde el día de inicio

Servicio: `operaciones-service` — `https://fnconcretos.app/sandbox/operaciones`
Recurso: `/mantenimiento/checklists`

## 1. Resumen

Cambiar la ventana del checklist semanal de mantenimiento para que empiece en el **día de inicio que configura el Jefe de Mantenimiento** —un **día de la semana**, en una configuración **global** para todas las unidades— y dure **7 días consecutivos**, en lugar de la semana calendario **lunes–domingo**.

Con esto el ciclo arranca siempre en el día que fija la empresa (p. ej. lunes, o el día de entrega de turno), el operador dispone de los 7 días completos y puede **marcar días atrasados** dentro de la ventana vigente si no alcanzó a llenar un día.

## 2. Problema actual

Hoy el backend:
- `POST /mantenimiento/checklists/actual` → *"obtener o crear el borrador de la semana actual (lunes a domingo)"*.
- `PUT /mantenimiento/checklists/{id}/respuesta-diaria` → *"solo para el día de hoy del servidor"*.
- `PUT /mantenimiento/checklists/{id}` → *"respuestasSemanales solo se admite si los 14 conceptos diarios ya están contestados en los 7 días de la semana (98 respuestas) — 400 si no"*.

Como solo se puede contestar el día de hoy, un operador que abre el checklist a mitad de semana **nunca** junta los 7 días:

- Ejemplo: hoy es día **8**; la ventana ya es **7–13**. Los días 7 y anteriores no se pueden contestar → máximo 6 días → 84 respuestas < 98 → **el check semanal nunca se habilita**.
- Al llegar al 13, la ventana se cierra y arranca otra "lunes–domingo", perdiendo días.

Además, la regla lunes–domingo no siempre coincide con el ciclo real de la empresa, y el operador no puede recuperar días que no marcó a tiempo.

## 3. Cambio solicitado

- **Configuración global** (una sola para todo el módulo): el **día de la semana** en que empieza el ciclo (`diaInicioSemana`, 1 = lunes … 7 = domingo). La define el **Jefe de Mantenimiento**.
- `semanaInicio` = ocurrencia más reciente de `diaInicioSemana` en o antes de hoy (si hoy cae justo en ese día, `semanaInicio = hoy`).
- `semanaFin` = `semanaInicio + 6` días.
- La respuesta diaria deja de ser "solo hoy": se permite marcar **cualquier día de la ventana que no sea futuro** (`semanaInicio ≤ fecha ≤ hoy`).

## 4. Contrato (endpoints afectados)

No cambian firmas ni esquemas JSON; se ajustan reglas de negocio y se **agregan dos endpoints de configuración**.

### 4.1 `POST /mantenimiento/checklists/actual`
- Request: `ChecklistActualRequest { vehiculoId?: int64 }` (sin cambios).
- Response: `MantenimientoChecklistResponse` (sin cambios de esquema).
- Cambia la lógica de creación/selección (§5.1).

### 4.2 `PUT /mantenimiento/checklists/{id}`
- Request: `MantenimientoChecklistUpdateRequest { realizo?, fallasObservaciones?, firmaUrl?, respuestasSemanales? }` (sin cambios).
- Cambia la validación de `respuestasSemanales` (§5.3).

### 4.3 `PUT /mantenimiento/checklists/{id}/respuesta-diaria`
- Request: `RespuestaDiariaRequest { itemId: int32, fecha: date, cumple?: boolean }` (sin cambios).
- Cambia la validación de `fecha` (§5.2).

### 4.4 `GET /mantenimiento/checklists`
- Sin cambios. El filtro `semanaInicio` sigue operando sobre la fecha almacenada.

### 4.5 `GET /mantenimiento/configuracion/checklist` (nuevo)
- Response: `ConfiguracionChecklistResponse { diaInicioSemana: int32 }` (1 = lunes … 7 = domingo).
- Requiere sesión de mantenimiento (cualquier rol del módulo puede leerla).
- Si no hay configuración guardada, devuelve el valor por defecto `1` (lunes).

### 4.6 `PUT /mantenimiento/configuracion/checklist` (nuevo)
- Request: `ConfiguracionChecklistUpdateRequest { diaInicioSemana: int32 }`.
- Requiere permiso **`mantenimiento.gestionar`** (Jefe de Mantenimiento); 403 si no lo tiene.
- Valida `1 ≤ diaInicioSemana ≤ 7`; 400 si viene fuera de rango.
- Persiste el valor y devuelve `ConfiguracionChecklistResponse`.

## 5. Reglas de negocio

Definiciones:
- `hoy` = fecha actual del **servidor** en la zona horaria del negocio (§8).
- `diaInicioSemana` = día de la semana configurado por el Jefe (1 = lunes … 7 = domingo), global.
- **Ventana vigente**: `semanaInicio <= hoy <= semanaFin`.

### 5.1 Crear/obtener el checklist actual

```
POST /mantenimiento/checklists/actual (vehiculoId?)
  vehiculo  = vehiculoId ?? vehiculo asignado al conductor del token
  hoy       = fechaActualServidor()
  diaInicio = configuracion.diaInicioSemana        # 1..7 (lunes..domingo), default 1

  # ocurrencia más reciente de `diaInicio` en o antes de hoy
  inicio = hoy - ((hoy.weekday - diaInicio + 7) % 7)
  fin    = inicio + 6 días

  existente = checklist de `vehiculo` cuya ventana esté vigente
              (semanaInicio <= hoy <= semanaFin)
              si hay más de uno, el de semanaInicio más reciente

  si existente != null:
      return existente                       # nunca duplica

  crear Checklist(
      vehiculo,
      semanaInicio = inicio,
      semanaFin    = fin,
      estado       = 'borrador',
      folio        = <generar>
  )
  return nuevo
```

- Si `hoy` cae justo en `diaInicio`, entonces `inicio = hoy`.
- `semanaInicio` deja de ser siempre lunes: depende de `diaInicioSemana`.
- Se elimina la clave "vehiculo + lunes de la semana".

### 5.2 Marcar respuesta diaria

```
PUT /mantenimiento/checklists/{id}/respuesta-diaria { itemId, fecha, cumple }
  el checklist debe existir y estar en estado 'borrador'
  debe cumplirse:  semanaInicio <= fecha <= min(hoy, semanaFin)
  si no → 400
```

Ya **no** se exige `fecha == hoy`: se permite marcar **días atrasados** de la ventana vigente (p. ej. lunes y martes si hoy es miércoles y la ventana empezó el lunes). No se permite marcar días futuros (`fecha > hoy`) ni fuera de la ventana.

### 5.3 Actualizar (incluye conceptos semanales)

```
PUT /mantenimiento/checklists/{id} { realizo?, fallasObservaciones?, firmaUrl?, respuestasSemanales? }
  respuestasSemanales se admite solo si los 14 conceptos diarios (1–14) están
  contestados (cumple != null) en CADA uno de los 7 días de la ventana
  (semanaInicio .. semanaFin)  => 98 respuestas
  si no → 400
```

Cambia únicamente el **rango de días evaluado** (antes lunes–domingo; ahora `semanaInicio..semanaFin`). El conteo (98 = 14 × 7) no cambia.

### 5.4 Configuración del día de inicio

```
GET /mantenimiento/configuracion/checklist
  return { diaInicioSemana }               # default 1 (lunes) si no existe

PUT /mantenimiento/configuracion/checklist { diaInicioSemana }   # permiso mantenimiento.gestionar
  if diaInicioSemana not in 1..7 → 400
  persistir
  return { diaInicioSemana }
```

- La configuración es **global** (una sola para todas las unidades y plantas).
- Aplica a las ventanas **nuevas**: al siguiente `POST /checklists/actual` que no encuentre una ventana vigente.
- Un checklist **vigente** conserva su `semanaInicio`/`semanaFin` aunque el Jefe cambie la configuración a mitad de ciclo (para no perder días ya contestados). Lo recomendable es cambiarla en el borde del ciclo.

## 6. Casos borde

- **Reapertura el mismo día**: devuelve el mismo checklist (no duplica).
- **Primer día de la ventana** (`semanaInicio == hoy`): 0/7 hasta empezar a marcar.
- **Operador que abre a mitad de la ventana** (p. ej. día de inicio = lunes, hoy = miércoles): `semanaInicio = lunes`; puede marcar lunes, martes y miércoles (días atrasados) y así completar los 7 días.
- **Último día** (`hoy == semanaFin`): la ventana sigue vigente; se puede marcar y, con 98 respuestas, enviar el semanal. Al día siguiente (`semanaFin + 1`) `POST /actual` crea uno nuevo.
- **Cambio de configuración a mitad de ciclo**: el checklist vigente no se altera; el nuevo día de inicio aplica desde la siguiente ventana.
- **Checklist enviado/revisado dentro de su ventana**: `POST /actual` lo devuelve igual (no crea otro). Por defecto no se crea un segundo ciclo hasta que termine la ventana.
- **Checklist vencido sin enviar** (borrador con `semanaFin < hoy`): `POST /actual` crea uno nuevo; se recomienda marcar el viejo como `vencido`/`cerrado` (job diario) para que no quede "abierto" indefinidamente.
- **Varias unidades**: la ventana es por vehículo (independiente).
- **Datos históricos**: los checklists existentes conservan su `semanaInicio`; la nueva regla aplica a los vigentes/nuevos.

## 7. Migración / compatibilidad

- No se cambian columnas ni el esquema JSON; solo la semántica de `semanaInicio`/`semanaFin` para registros nuevos, más una tabla/registro de configuración.
- Si existe un constraint único tipo `UNIQUE(vehiculoId, semanaInicio)`, se mantiene (la fecha ya no será siempre lunes).
- El cliente Flutter no requiere cambios de contrato para los endpoints existentes.

## 8. Zona horaria

`hoy` y la fecha de inicio deben calcularse en la **zona horaria del negocio** (p. ej. `America/Mexico_City`), no en UTC, para que el operador en campo no vea un día distinto al del sistema. Definir y documentar la zona.

## 9. Impacto en la app Flutter (cliente)

- La app ya construye los 7 días como `semanaInicio + índice (0..6)` y muestra `Del {semanaInicio} al {semanaFin}` → sigue funcionando.
- El bloqueo del semanal ("Completa los 14 conceptos en los 7 días", `X/7`) se mantiene y **ahora sí es alcanzable**, incluso arrancando a mitad de la ventana.
- El marcado diario del cliente se relaja: se puede marcar cualquier día de la ventana **que no sea futuro**; los días futuros quedan bloqueados con aviso.
- Se agrega en el módulo del **Jefe de Mantenimiento** una pantalla de **configuración del día de inicio** que consume `GET/PUT /mantenimiento/configuracion/checklist`.

## 10. Criterios de aceptación

1. Con `diaInicioSemana = lunes` (default), abrir el checklist un miércoles crea `semanaInicio = lunes` y `semanaFin = domingo`.
2. Al día siguiente, `POST /actual` devuelve el mismo checklist (sin duplicar).
3. Se pueden marcar los 7 días consecutivos (incluidos los días atrasados de la ventana) y, con 98 respuestas, el `PUT` con `respuestasSemanales` responde 200.
4. Al día 8 (`semanaFin + 1`), `POST /actual` crea un checklist nuevo con `semanaInicio = esa fecha`.
5. Marcar una `fecha` futura (`> hoy`) responde 400.
6. Con menos de 98 respuestas, enviar `respuestasSemanales` responde 400.
7. `PUT /mantenimiento/configuracion/checklist` sin `mantenimiento.gestionar` responde 403; con un valor fuera de 1..7 responde 400.
8. Tras cambiar `diaInicioSemana` a otro día, la siguiente ventana nueva arranca en ese día; el checklist vigente no se altera.

## 11. Plan de pruebas (backend)

- **Unitarias**: cálculo de ventana (inicio = ocurrencia más reciente de `diaInicioSemana` ≤ hoy, fin = +6, vigencia), validación 1..7 y permiso de la configuración.
- **Integración**: ciclo completo de 7 días con reloj inyectable (simular `hoy`), incluyendo arranque a mitad de la ventana y marcado de días atrasados.
- **Regresión**: un registro histórico con `semanaInicio` = lunes sigue consultable con el filtro `semanaInicio`.
