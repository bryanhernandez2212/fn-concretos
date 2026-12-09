# Mensaje para el back — Configuración del día de inicio del checklist

Ajuste en el checklist de mantenimiento (`operaciones-service`). La spec completa está en `docs/especificacion_checklist_semana_inicio.md`, resumen de lo que se necesita:

## Contexto

Ya quedó la ventana de 7 días que arranca el día en que se inicia el checklist. Ahora falta que **el Jefe de Mantenimiento configure el día de inicio** (un día de la semana, global para todas las unidades), y que se puedan **llenar días atrasados** de la ventana.

## 1. Configuración nueva (global, una sola para todo el módulo)

`GET /mantenimiento/configuracion/checklist`
- Devuelve `{ "diaInicioSemana": int }` (1 = lunes … 7 = domingo).
- Si no hay configuración guardada, devuelve `1` (lunes).

`PUT /mantenimiento/configuracion/checklist`
- Body: `{ "diaInicioSemana": int }`.
- Requiere permiso `mantenimiento.gestionar` → **403** si no lo tiene.
- Valida `1 ≤ diaInicioSemana ≤ 7` → **400** si viene fuera de rango.
- Persiste y devuelve el mismo objeto.

## 2. `POST /mantenimiento/checklists/actual` (cambia la lógica del día de inicio)

Con `diaInicio = configuración.diaInicioSemana` y `hoy` = fecha del servidor (zona `America/Mexico_City`):
- `inicio = hoy - ((hoy.weekday - diaInicio + 7) % 7)`  (ocurrencia más reciente de `diaInicio` en o antes de hoy)
- `semanaFin = inicio + 6` días.
- Busca el checklist del vehículo con ventana vigente (`semanaInicio <= hoy <= semanaFin`); si existe, lo devuelve (nunca duplica). Si no, crea uno nuevo con `semanaInicio = inicio`.

## 3. `PUT /mantenimiento/checklists/{id}/respuesta-diaria` (permite días atrasados)

- Antes: `fecha == hoy`. Ahora: `semanaInicio <= fecha <= min(hoy, semanaFin)` → **400** si no.
- Es decir: se puede marcar cualquier día de la ventana que **no sea futuro** (p. ej. lunes y martes si hoy es miércoles y la ventana empezó el lunes). Marcar un día futuro sigue siendo 400.

## Sin cambios

`PUT /checklists/{id}` (la validación de las 98 respuestas sigue igual, sobre `semanaInicio..semanaFin`) y `GET /checklists`.

## Detalles de comportamiento

- Cambiar `diaInicioSemana` a mitad de ciclo **no altera** el checklist vigente; aplica desde la siguiente ventana.
- Si `hoy` cae justo en `diaInicio`, entonces `inicio = hoy`.

## Criterios de aceptación

1. Con `diaInicioSemana = lunes`, abrir el checklist un miércoles → `semanaInicio = lunes`, `semanaFin = domingo`.
2. Se pueden marcar los 7 días (incluidos los atrasados) y, con 98 respuestas, el `PUT` con `respuestasSemanales` responde 200.
3. Marcar una `fecha > hoy` → 400.
4. `PUT /configuracion/checklist` sin `mantenimiento.gestionar` → 403; valor fuera de 1..7 → 400.
5. Al cambiar `diaInicioSemana`, la siguiente ventana nueva arranca en ese día.
