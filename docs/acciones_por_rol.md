# Catálogo de Acciones por Rol — App Móvil FN Concretos

Este documento describe todas las pantallas, pestañas, permisos y acciones reales implementadas en la aplicación móvil Flutter (`fn_concretos`), clasificadas por rol de usuario.

---

## 1. Enrutamiento de Sesión

Al iniciar sesión (o restaurar la sesión), `destinationForSession()` en [`login_screen.dart`](../lib/auth/login/login_screen.dart#L18-L36) dirige al usuario a su pantalla principal siguiendo este orden de prioridad:

| Orden | Condición (Rol o Permiso) | Pantalla destino | Pestañas principales |
| :---: | :--- | :--- | :--- |
| 1 | Rol = `Operador de Olla` | `HomeScreen` | Entregas · Vehículo · Perfil |
| 1 | Rol = `Operador de Bomba` | `HomeScreen` | Entregas · Turno · Vehículo · Perfil |
| 2 | Permiso `pedidos.autorizar_credito` | `DireccionHomeScreen` | Autorizaciones · Compras *(condicional)* · Conciliados · Rutas · Perfil |
| 3 | Permiso `pedidos.autorizar_logistica` | `JefePlantaHomeScreen` | Programación · Ollas · Solicitudes · Perfil |
| 4 | Permiso `remisiones.registrar_pesaje` | `ProduccionHomeScreen` | Pesaje · Perfil |
| 5 | Permiso `agenda.administrar` | `AsesorComercialHomeScreen` | Visitas · Cotizaciones · Pedidos · Programación · Comisiones *(condicional)* · Perfil |
| 6 | Sin coincidencia (p. ej. Ventas, Laboratorio, RRHH, Pagos) | `RoleUnavailableScreen` | Solo pantalla informativa y cierre de sesión |

---

## 2. Acciones Comunes (Todos los Roles)

### Acceso y Sesión (`auth/`)
- **Iniciar sesión** con usuario y contraseña (`LoginScreen`).
- **Recordar sesión** mediante almacenamiento seguro del refresh token.
- **Verificar MFA (2FA)** ingresando código TOTP de 6 dígitos si la cuenta tiene verificación en dos pasos activa (`MfaVerificationDialog`).
- **Desbloqueo biométrico** (Face ID / huella) al restaurar sesión si está habilitado en el dispositivo (`BiometricLockScreen`).
- **Recuperar contraseña** en dos pasos: solicitar código/enlace al correo y restablecer contraseña (`ForgotPasswordScreen`).

### Notificaciones (`notifications/`)
- **Consultar bandeja de notificaciones** desde el botón de campana en las cabeceras (`NotificacionesScreen`), con paginación infinita.
- **Marcar una notificación como leída** al tocarla.
- **Marcar todas las notificaciones como leídas**.

### Perfil y Seguridad (`profile/`)
- **Ver ficha personal**: usuario, rol, correo, puesto, área y teléfono (`ProfileScreen`).
- **Actualizar foto de perfil** tomando fotografía con cámara o eligiendo de galería, y visualizar la foto en pantalla completa.
- **Cambiar apariencia (tema)**: Claro, Oscuro o Sistema.
- **Activar/desactivar notificaciones** (preferencia local).
- **Activar/desactivar inicio rápido biométrico** (Face ID / huella).
- **Cambiar contraseña** actual (`ChangePasswordScreen`).
- **Configurar MFA (verificación en dos pasos)**: generar clave secreta TOTP y confirmar con código de 6 dígitos (`MfaScreen`).
- **Cerrar sesión**.

---

## 3. Operador de Olla

**Shell:** `HomeScreen` (3 pestañas: **Entregas**, **Vehículo**, **Perfil**).  
**Permisos operativos clave:** `remisiones.operar` (GPS y hitos) y `vehiculos.reportar_pendiente`.

### Pestaña 1: Entregas (`deliveries/`)
- **Ver tablero "Mis entregas del día"**: resumen de rutas asignadas, en ruta, entregadas y pendientes del día (`DeliveriesScreen`), con actualización por pull-to-refresh.
- **Ver rutas prioritarias** (top 3 pendientes, priorizando atrasos o incidencias).
- **Ver todas las entregas de hoy** (`TodasLasRutasScreen`).
- **Consultar historial de entregas** por fecha pasada (hasta 90 días atrás) (`HistorialEntregasScreen`).
- **Consultar próximas entregas** por fecha futura (hasta 90 días adelante) (`ProximasEntregasScreen`).
- **Abrir detalle de una remisión** (`DeliveryDetailScreen`):
  - Consultar resumen del pedido/remisión, volúmenes y tarjeta de contacto en obra (con llamada / WhatsApp).
  - Consultar estado de rastreo GPS del vehículo (`GPS móvil` o `Samsara`).
  - **Iniciar / Regresar a la ruta** (`RouteNavigationScreen`): navegación giro a giro integrada con Google Navigation SDK, actualización automática de hitos (`salio_planta`, `en_camino`, `proximo_llegar` a 1 km, `en_obra` al llegar), envío de coordenadas GPS cada 15 s (solo cuando el origen GPS es `app_movil`), y notificación en pantalla de bloqueo (*Live Update* en Android).
  - **Avanzar hito de entrega manualmente** en la línea de tiempo (`cargando_planta` → `salio_planta` → `en_camino` → `proximo_llegar` → `en_obra` → `descargando` → `entregado`), requiriendo `remisiones.operar`.
  - **Capturar firma digital de entrega** (disponible a partir de `descargando`; una vez firmada, pasa a solo lectura para ver la firma) (`SignatureScreen`).
  - **Subir foto / evidencia de entrega** (disponible a partir de `descargando`; si ya existen fotos, permite consultar la galería de evidencias) (`DeliveryPhotoScreen` / `EvidenciaFotosScreen`).

### Pestaña 2: Vehículo (`vehicle/`)
- **Ver ficha técnica del vehículo asignado**: identificación, especificaciones, asignación, equipamiento GPS/Samsara, aviso si está en mantenimiento, registro histórico y visor de **modelo 3D** interactivo (`VehicleScreen`).
- **Reportar pendiente del vehículo**: falla mecánica, llanta o mantenimiento, con descripción y fotografía opcional (`VehiclePendingScreen`).
- **Registrar y consultar cargas de combustible**: ver historial y registrar nueva carga con litros (obligatorio), odómetro y foto de ticket opcionales (`VehicleCombustibleScreen`).
- **Consultar documentos del vehículo** y alertas de vigencia/vencimiento (`VehicleDocumentsScreen`).
- **Consultar reportes/pendientes del vehículo** filtrando entre pendientes abiertos y resueltos, y ver detalle (`VehiclePendientesScreen` / `VehiclePendienteDetailScreen`).

---

## 4. Operador de Bomba

**Shell:** `HomeScreen` (4 pestañas: **Entregas**, **Turno**, **Vehículo**, **Perfil**).  
Incluye **todas las acciones del Operador de Olla**, más las funciones específicas de bombeo:

### Acciones adicionales en Entregas (`deliveries/`)
- **Consultar remisiones asignadas por `conductorBombaId`** (incluidas remisiones "solo bomba", que omiten el paso `cargando_planta` en la máquina de hitos).
- **Ver tarjeta de información de bombeo** en el detalle (unidad bomba, operador, hora de inicio de bombeo, m³ a bombear y m³ bombeados).
- **Capturar m³ bombeados** al avanzar al hito `entregado` (fin de bombeo) cuando la remisión tiene `vehiculoBombaId`.
- **Registrar prueba de concreto fresco** (`PruebaConcretoScreen`, real contra `POST /pruebas-concreto-fresco`): revenimiento, masa unitaria, temperatura, rendimiento y observaciones.
- **Abrir Reporte de dosificación** (`DosificacionScreen`): formulario de cemento, arena, grava, agua, aditivo y acelerante *(actualmente en modo demostración / mock en la app)*.

### Pestaña exclusiva: Turno (`deliveries/turno_bombeo/`)
- **Abrir turno de bombeo** (`AbrirTurnoScreen`): captura horómetro inicial, auxiliar, cliente, dirección, entre calles, teléfono, solicitado por y observaciones.
- **Consultar turno activo** y el listado de remisiones ligadas a ese turno (con acceso directo al detalle de cada remisión).
- **Cerrar turno de bombeo** (`CerrarTurnoScreen`): captura horómetro final, precio por m³, indicador/folio/importe de recibo, nombre del encargado de obra y observaciones.

---

## 5. Dirección

**Shell:** `DireccionHomeScreen` (4 o 5 pestañas: **Autorizaciones**, **Compras** *[solo con permiso `ordenes_compra.autorizar`]*, **Conciliados**, **Rutas**, **Perfil**).  
Al iniciar sesión sin MFA activado, muestra aviso recordatorio para configurarlo.

### Pestaña 1: Autorizaciones (`direccion/autorizaciones/` y `direccion/pedidos/`)
- **Ver bandeja de pedidos pendientes de autorización de crédito** (`AutorizacionesScreen`).
- **Consultar detalle completo de pedido** (`PedidoDetailScreen`): resumen, partidas y montos, forma de pago, contacto de obra, estado de cuenta del cliente, ubicación en vivo de remisiones activas (auto-actualizada cada 15 s).
- **Aprobar o rechazar autorización de pago (crédito)** (con diálogo obligatorio de motivo en rechazo).
- **Aprobar o rechazar autorización de logística** (visible si también cuenta con el permiso `pedidos.autorizar_logistica`).

### Pestaña 2: Compras (`direccion/ordenes_compra/`, condicional a `ordenes_compra.autorizar`)
- **Ver lista de órdenes de compra pendientes de autorizar** (`OrdenesCompraScreen`).
- **Consultar detalle de orden de compra** (`OrdenCompraDetailScreen`): proveedor, planta, vehículo destino, partidas, totales y bitácora de movimientos.
- **Autorizar o rechazar orden de compra** (con motivo obligatorio al rechazar).

### Pestaña 3: Conciliados (`direccion/conciliacion_agregados/`)
Dividida en 3 subsecciones:
1. **Vales de Entrada:**
   - Listar y filtrar vales por búsqueda, proveedor y estatus (`registrado`, `conciliado`, `con_diferencia`, `autorizado_pago`).
   - **Registrar nuevo vale de entrada de material** (`RegistrarValeSheet`).
   - **Cambiar estatus de un vale**.
2. **Entrada de Mercancía (Catálogo de Materiales, Insumos y Servicios):**
   - Buscar y listar materiales, insumos y servicios.
   - **Crear y editar materiales, insumos y servicios** (`AgregadoDetailScreen`, si tiene el permiso `catalogo.administrar`).
3. **Conciliación de Proveedores:**
   - Seleccionar proveedor y consultar sus conciliaciones periódicas.
   - **Abrir una nueva conciliación de proveedor** para un periodo (`AbrirConciliacionSheet`).
   - **Ver detalle de conciliación** (`ConciliacionProveedorDetailScreen`), **agregar renglones** (Vale vs. Entrada, diferencia en monto y observaciones) y **cambiar estatus de la conciliación** (`BORRADOR`, `CONCILIADO`, `CON_DIFERENCIA`, `APROBADO`, `PAGADO`, `CANCELADO`).

### Pestaña 4: Rutas (`direccion/rutas/`)
- **Ver resumen operativo de entregas del día** de toda la flota (asignadas, en ruta, entregadas, pendientes).
- **Monitorear rutas activas en mapa en vivo** (`RutasActivasScreen`): ubica todas las remisiones en tránsito en un solo mapa con actualización cada 15 s, trazado por calles, ruta restante estimada, velocidad, ETA y modo pantalla completa.

---

## 6. Jefe de Planta

**Shell:** `JefePlantaHomeScreen` (4 pestañas: **Programación**, **Ollas**, **Solicitudes**, **Perfil**).  
Filtra automáticamente por la planta asignada al usuario (o todas las plantas si no tiene una asignada).

### Pestaña 1: Programación (`jefe_planta/programacion/`)
- **Navegar por calendario** (selector rápido de días o calendario completo) para consultar la programación de producción de su planta.
- **Programar pedidos pendientes** (`Por programar` → `ProgramarSheet`): asignar fecha, hora de arranque, dosificador y personal requerido.
- **Gestionar pedidos programados**:
  - **Aprobar programación** (lo que además autoriza la logística del pedido).
  - **Reprogramar** fecha, hora, dosificador o personal.
  - **Cancelar programación** (con confirmación).

### Pestaña 2: Ollas (`jefe_planta/ollas/`)
- **Consultar listado de ollas** de su planta (con opción de alternar entre `Mi planta` y `Todas las plantas`), viendo operador asignado y estatus operativo (`operando`, `parada`, `en_reparacion`, `accidentada`, o si está en ruta).
- **Ver ollas en mapa en vivo** (`MapaOllasScreen`): ubicación de la flota o de una olla específica con refresco cada 15 s.
- **Mover olla a otra planta** (`MoverOllaSheet`, requiere permiso `vehiculos.cambiar_planta` y que la olla no esté en ruta).

### Pestaña 3: Solicitudes (`jefe_planta/solicitudes/`)
- **Consultar solicitudes de compra de su planta**, filtrables por estatus (`Todas`, `Pendiente`, `Autorizada`, `OC generada`, `Rechazada`).
- **Crear nueva solicitud de compra** (`SolicitudFormScreen`): capturar concepto (obligatorio), motivo, monto estimado, área, vehículo y adjuntar foto de cotización (cámara o galería).
- **Ver detalle y bitácora de solicitud** (`SolicitudDetailScreen`), incluyendo abrir el archivo de cotización adjunto.
- **Generar Orden de Compra (OC)** desde una solicitud autorizada (`GenerarOcScreen`, requiere permiso `ordenes_compra.crear`): elegir proveedor, condición de pago (`contado`/`credito`), IVA, agregar artículos de catálogo o manuales, crear la OC y enviarla a autorización.

---

## 7. Producción

**Shell:** `ProduccionHomeScreen` (2 pestañas: **Pesaje**, **Perfil**).  
**Permiso de acceso:** `remisiones.registrar_pesaje`.

### Pestaña 1: Pesaje (`produccion/informe_pesadora/`)
- **Consultar remisiones pendientes de pesaje** en planta (`estatus=cargando_planta`) con pull-to-refresh (`RemisionesPesajeScreen`).
- **Capturar informe de pesadora ("por cargas" en botonera)** (`InformePesadoraScreen`):
  - Consultar el **valor teórico ajustado por humedad** como referencia visual por cada material y aditivo nombrado (`GET /remisiones/{id}/receta-ajuste-humedad`).
  - Capturar materiales obligatorios (**Cemento**, **Arena**, **Grava**, **Agua**, **Acelerante**) y opcionales según receta (**Gravilla**, **Polvo**, **Retardante**, **Fibra**, **Aditivo legado** o **Aditivos nombrados**).
  - En cada campo (`CampoPesajeCargas`): capturar **valor total directo** o usar el **botón `+` para capturar múltiples cargas/bachadas** (`Carga 1`, `Carga 2`, ...) con suma automática en tiempo real y opción de eliminar cargas.
  - Visualizar en vivo el **porcentaje de desviación coloreado** frente al teórico (verde `≤ 2%`, ámbar `≤ 5%`, rojo `> 5%`).
  - Seleccionar tipo de **Fraguado** (`Normal` / `Rápido`) y capturar **TMA**.
  - **Enviar informe de pesadora** (`POST /remisiones/{id}/informe-pesadora`) enviando los totales sumados con `ajustadoManualmente: true`.

---

## 8. Asesor Comercial

**Shell:** `AsesorComercialHomeScreen` (5 o 6 pestañas: **Visitas**, **Cotizaciones**, **Pedidos**, **Programación**, **Comisiones** *[oculta si `GET /asesores/me` devuelve 404]*, **Perfil**).

### Pestaña 1: Visitas (`asesor_comercial/visitas/` y `clientes_obras/`)
- **Consultar agenda/resumen de visitas por día** (selector de fecha ±90 días).
- **Dar de alta cliente nuevo** (`ClienteFormScreen`).
- **Dar de alta obra nueva** (`ObraFormScreen`) fijando pin exacto en mapa interactivo (`ObraLocationPickerScreen`) con autocompletado inverso de dirección.
- **Registrar o programar una visita** (`VisitaFormScreen`): modo **Visita al instante** (encadena directo al check-in) o **Programar visita** futura.
- **Ver detalle de visita** (`VisitaDetailScreen`): mapa de la obra, abrir ubicación completa (`ObraLocationViewScreen`), ver contacto y foto de check-in.
- **Registrar check-in geolocalizado** en obra con fotografía opcional de cámara (`VisitaCheckinScreen`).
- **Solicitar diseño especial de mezcla** a laboratorio (`SolicitudDisenoScreen`).
- **Iniciar cotización directamente desde una visita completada**.

### Pestaña 2: Cotizaciones (`asesor_comercial/cotizaciones/`)
- **Listar y filtrar cotizaciones propias** por estatus (`Todas`, `En negociación`, `Lista`, `Convertida`, `Cancelada`).
- **Crear nueva cotización** (`CotizacionFormScreen`) seleccionando cliente, obra, planta, servicio, forma de pago, descuento, fecha de suministro y múltiples partidas (producto, bombeo, servicio).
- **Editar cotización existente** (mientras no esté convertida).
- **Gestionar acciones en el detalle** (`CotizacionDetailScreen`):
  - Marcar como **Lista** (desde `negociacion`).
  - **Convertir a pedido** (`ConvertirPedidoSheet`): elegir fecha programada, condición de pago (`liquidado`, `anticipo`, `credito`, `liquidar_obra`), días de crédito y opcionalmente registrar pago inicial de anticipo.
  - **Notificar cotización por WhatsApp**.
  - **Duplicar cotización** para renegociar.
  - **Cancelar cotización**.

### Pestaña 3: Pedidos (`asesor_comercial/pedidos/`)
- **Listar y buscar pedidos propios** (por folio, cliente u obra) y filtrar por estatus (`Todos`, `Pendientes`, `En proceso`, `Completados`), visualizando insignias de pago y facturación.
- **Ver detalle del pedido** (`PedidoAsesorDetailScreen`): estado de autorizaciones (pago y logística), saldo pagado, programación, prefacturas y partidas.
- **Enviar seguimiento del pedido por WhatsApp**.
- **Generar prefactura** del pedido (una vez que exista volumen entregado y sin prefactura activa).
- **Ver / imprimir prefactura** abriendo su liga pública externa.

### Pestaña 4: Programación (`asesor_comercial/programacion/`)
- **Consultar vista de solo lectura** de previas y programaciones de sus cotizaciones y pedidos (`ProgramacionAsesorScreen`), con búsqueda y filtros (`Previas`, `Programadas`, `Todas`).
- **Ver seguimiento en mapa en vivo** de remisiones en ruta asociadas a un pedido (`SeguimientoMapaScreen`).

### Pestaña 5: Comisiones (`asesor_comercial/comisiones/`)
- **Consultar proyección de comisiones** para pedidos aún no procesados en corte.
- **Consultar historial de periodos de comisión** procesados y ver el detalle de cada periodo (`ComisionPeriodoDetailScreen`).

---

## 9. Otros Roles del Catálogo sin Módulo Móvil Propio

De acuerdo con [`roles.dart`](../lib/auth/roles.dart#L12-L39), el sistema contempla también los siguientes roles, los cuales operan en el panel web de escritorio y muestran `RoleUnavailableScreen` en la app móvil (salvo que la cuenta posea explícitamente alguno de los permisos móviles anteriores):

- **Ventas** (`id: 2`)
- **Laboratorio** (`id: 4`)
- **Recursos Humanos** (`id: 5`)
- **Pagos** (`id: 6`)
