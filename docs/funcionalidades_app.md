# Manual Funcional — App Móvil FN Concretos

Documento de referencia de **todo lo que hace la aplicación móvil** (`fn_concretos`, Flutter).
Está organizado por rol y por pestaña/pantalla, e incluye las funciones transversales
(sesión, notificaciones, perfil, offline) y qué servicios de backend consume cada módulo.

> Convenciones de la app: interfaz en español; sin paquetes de estado ni router (se usa
> `Navigator.push`); identidad visual amarillo/negro (`AppColors.accent` = `#FFCC00`).

---

## 1. Visión general

- **Qué es:** cliente móvil de FN Concretos para personal de campo y de planta
  (operadores, jefe de planta, jefe de mantenimiento, dirección, producción,
  laboratorio y asesores comerciales).
- **Plataforma:** Flutter, Android e iOS (OneSignal push es solo Android por ahora).
- **Autenticación:** JWT con refresh token; MFA (TOTP) opcional/obligatorio por política;
  biometría como candado **local del dispositivo**.
- **Backend:** seis microservicios reales en `https://fnconcretos.app/sandbox/...`
  (auth, comercial, catalogo, operaciones, finanzas, administracion). La app no tiene
  datos de negocio mock, salvo donde se indica (ver §9).
- **Enrutamiento:** la pantalla inicial se decide por **rol o permiso** al iniciar/restaurar
  sesión, no por el nombre del rol.

---

## 2. Acceso y sesión (`auth/`)

Flujo de arranque: `SplashScreen` reproduce `splash.mp4` mientras corre
`AuthService.restoreSession()` en paralelo; después va a `LoginScreen` o a la pantalla
destino, y si la biometría está activa primero pasa por `BiometricLockScreen`.

Acciones disponibles:

- **Iniciar sesión** con usuario y contraseña (`LoginScreen`).
- **Recordar sesión** (refresh token en almacenamiento seguro) para restaurar la sesión.
- **Verificación en dos pasos (MFA/TOTP)** de 6 dígitos si la cuenta la tiene activa
  (`MfaVerificationDialog`).
- **Desbloqueo biométrico** (Face ID / huella) al restaurar sesión si está habilitado
  (`BiometricLockScreen`). Es solo un candado local, no existe concepto en backend.
- **Recuperar contraseña** en dos pasos: solicitar código/enlace al correo y
  restablecer contraseña (`ForgotPasswordScreen`).
- **Cerrar sesión** desde Perfil.
- **Aviso de MFA para Dirección:** al entrar sin MFA configurado se muestra un recordatorio
  descartable (el backend no lo obliga).

---

## 3. Enrutamiento por sesión (orden real de prioridad)

`destinationForSession()` en
[`login_screen.dart`](../lib/auth/login/login_screen.dart#L22-L42) decide el destino así:

| # | Condición (rol o permiso) | Pantalla destino | Pestañas |
| :-: | :--- | :--- | :--- |
| 1 | Rol `Operador de Olla` | `HomeScreen` | Entregas · Vehículo · Mantenimiento · Perfil |
| 1 | Rol `Operador de Bomba` | `HomeScreen` | Entregas · **Turno** · Vehículo · Mantenimiento · Perfil |
| 2 | Permiso `mantenimiento.gestionar` | `MantenimientoHomeScreen` | Check lists · Reportes · Perfil |
| 3 | Permiso `pedidos.autorizar_credito` | `DireccionHomeScreen` | Autorizaciones · Compras *(condicional)* · Conciliados · Rutas · Perfil |
| 4 | Permiso `pedidos.autorizar_logistica` | `JefePlantaHomeScreen` | Programación · Ollas · Solicitudes · Perfil |
| 5 | Permiso `remisiones.registrar_pesaje` | `ProduccionHomeScreen` | Pesaje · Perfil |
| 6 | Rol `Laboratorio` | `LaboratorioHomeScreen` | Recetas · Humedades · Programación · Perfil |
| 7 | Permiso `agenda.administrar` | `AsesorComercialHomeScreen` | Visitas · Cotizaciones · Pedidos · Programación · Comisiones *(condicional)* · Perfil |
| 8 | Sin coincidencia | `RoleUnavailableScreen` | Pantalla informativa + cerrar sesión |

Notas:
- El orden importa: Dirección/Jefe de Planta/Jefe de Mantenimiento se resuelven por
  **permiso** porque el backend puede mover permisos entre roles.
- Las pestañas se mantienen montadas y se hace un cross-fade entre ellas
  (`AnimatedOpacity`), no `IndexedStack`.

---

## 4. Funciones transversales (todos los roles)

### 4.1 Notificaciones (`notifications/`)
- **Bandeja de notificaciones** desde el botón de campana en las cabeceras
  (`NotificacionesScreen`), con paginación infinita.
- **Marcar una notificación como leída** al tocarla y **marcar todas como leídas**.
- **Push (Android, OneSignal):** los envía el backend; al tocar uno se abre la bandeja de
  notificaciones (aún sin deep links porque el backend no manda `referenciaTipo`).
- **Live Update de navegación (Android):** notificación en pantalla de bloqueo durante la
  navegación de una entrega; al tocarla abre el detalle de esa remisión.

### 4.2 Perfil y seguridad (`profile/`)
- **Ver ficha personal**: usuario, rol, correo, puesto, área y teléfono (`ProfileScreen`).
- **Actualizar foto de perfil** (cámara o galería) y verla en pantalla completa.
- **Cambiar apariencia (tema)**: Claro / Oscuro / Sistema.
- **Activar/desactivar notificaciones** (preferencia local).
- **Activar/desactivar inicio rápido biométrico** (Face ID / huella).
- **Cambiar contraseña** actual (`ChangePasswordScreen`).
- **Configurar MFA** (`MfaScreen`): genera la clave secreta TOTP y confirma con un código
  de 6 dígitos.
- **Cerrar sesión**.

### 4.3 Uso sin conexión y conectividad (`offline/`, `config/`)
- **Banner de estado de conexión** (`ConnectivityStatusBar` / `ConnectivityBannerOverlay`).
- **Cola offline de hitos de entrega:** si un avance de hito no llega al servidor, se
  encola en el dispositivo y se reenvía en orden al volver la conexión
  (`SincronizadorOffline`). Como el backend no es idempotente, antes de reenviar se
  reconcilia contra el servidor para no duplicar la operación.

### 4.4 Documentos y PDF
- **Check list semanal**: PDF tamaño carta con la mítica tabla de verificación
  (palomita ✓ / tache ✗) y firma del responsable. Se puede **imprimir/exportar** y
  **compartir** (`MantenimientoPdf`).
- **Solicitudes de mantenimiento**: PDF imprimible y compartible.
- **Prefactura de pedido** (Asesor Comercial): abre la liga pública imprimible
  `https://fnconcretos.app/prefactura/{token}`.

---

## 5. Operador de Olla y Operador de Bomba

**Shell:** `HomeScreen`. Ambos operadores comparten el flujo de la remisión (hitos);
el de bomba añade la pestaña **Turno** y la lógica de `conductorBombaId`.

**Permisos operativos clave:** `remisiones.operar` (GPS y hitos) y
`vehiculos.reportar_pendiente`.

### 5.1 Pestaña Entregas (`deliveries/`)
- **Tablero “Mis entregas del día”**: rutas asignadas, en ruta, entregadas y pendientes
  del día, con pull-to-refresh (`DeliveriesScreen`).
- **Rutas prioritarias** (top 3 pendientes, priorizando atrasos/incidencias).
- **Todas las entregas de hoy** (`TodasLasRutasScreen`).
- **Historial de entregas** por fecha pasada (hasta 90 días atrás) (`HistorialEntregasScreen`).
- **Próximas entregas** por fecha futura (hasta 90 días adelante) (`ProximasEntregasScreen`).
- **Detalle de una remisión** (`DeliveryDetailScreen`):
  - Resumen del pedido/remisión, volúmenes y tarjeta de contacto en obra (llamada / WhatsApp).
  - Estado del rastreo GPS (`GPS móvil` o `Samsara`).
  - **Iniciar / Regresar a la ruta** (`RouteNavigationScreen`): navegación giro a giro con
    Google Navigation SDK, avance automático de hitos (`salio_planta`, `en_camino`,
    `proximo_llegar` a 1 km, `en_obra` al llegar) y envío de coordenadas cada 15 s cuando
    el origen GPS es el teléfono.
  - **Avanzar hito manualmente** en la línea de tiempo
    (`cargando_planta → salio_planta → en_camino → proximo_llegar → en_obra → descargando → entregado`).
  - **Firma digital de entrega** (se habilita desde `descargando`; solo una firma, luego
    queda en solo lectura) (`SignatureScreen`).
  - **Fotos / evidencia de entrega** (desde `descargando`; galería si ya existen)
    (`DeliveryPhotoScreen` / `EvidenciaFotosScreen`).
- **Operador de Bomba — adicional:**
  - Remisiones asignadas por `conductorBombaId` (incluye remisiones “solo bomba”).
  - Tarjeta de info de bombeo (unidad bomba, operador, hora de inicio, m³ a bombear y
    bombeados).
  - **Capturar m³ bombeados** al avanzar a `entregado` cuando la remisión tiene
    `vehiculoBombaId`.
  - **Registrar prueba de concreto fresco** (`PruebaConcretoScreen`, real contra
    `POST /pruebas-concreto-fresco`): revenimiento, masa unitaria, temperatura, rendimiento
    y observaciones.
  - **Reporte de dosificación** (`DosificacionScreen`) — *aún en modo demostración/mock*.

### 5.2 Pestaña Turno (solo Operador de Bomba, `deliveries/turno_bombeo/`)
- **Abrir turno de bombeo** (`AbrirTurnoScreen`): horómetro inicial, auxiliar, cliente,
  dirección, entre calles, teléfono, solicitado por y observaciones.
- **Consultar turno activo** y sus remisiones ligadas (acceso directo al detalle).
- **Cerrar turno** (`CerrarTurnoScreen`): horómetro final, precio por m³, indicador/folio/
  importe de recibo, encargado de obra y observaciones. El backend calcula el volumen a cobrar.

### 5.3 Pestaña Vehículo (`vehicle/`)
- **Ficha técnica del vehículo asignado**: identificación, especificaciones, asignación,
  equipamiento GPS/Samsara, aviso si está en mantenimiento, historial y **visor de modelo 3D**
  interactivo (`VehicleScreen`).
- **Reportar pendiente del vehículo** (falla mecánica, llanta o mantenimiento) con
  descripción y foto opcional (`VehiclePendingScreen`).
- **Registrar y consultar cargas de combustible** (litros obligatorio; odómetro y foto de
  ticket opcionales) (`VehicleCombustibleScreen`).
- **Consultar documentos** del vehículo y alertas de vigencia/vencimiento
  (`VehicleDocumentsScreen`).
- **Consultar reportes/pendientes** filtrando abiertos/resueltos y ver detalle
  (`VehiclePendientesScreen` / `VehiclePendienteDetailScreen`).

### 5.4 Pestaña Mantenimiento (operador, `mantenimiento/operador/`)
- **Resumen “Datos de turno”**: operador, planta, vehículo, fecha, y selector de unidad si
  el operador tiene varias asignadas.
- **Check list semanal** (`ChecklistScreen`):
  - 14 conceptos **diarios** (marcado ✓/✗) y 5 conceptos **semanales** con comentarios /
    lecturas.
  - Ventana de 7 días; se marca el **día de hoy** del servidor.
  - Confirmación visual y por aviso (**AppSnack**) al completar el check diario, y del check
    semanal al enviarlo (con firma del responsable).
  - Bloqueo de la sección semanal hasta completar los 7 días diarios.
  - **PDF imprimible/compartible** del check list.
- **Reporte de siniestro** (`SiniestroFormScreen`): tipo (Choque/Volcadura/Golpe/Avería/Robo),
  fecha/hora, lugar, descripción, daños, lesionados, terceros y fotos.
- **Solicitud de servicio** (`ServicioFormScreen`): tipo (Preventivo/Correctivo), urgencia
  (Baja/Media/Alta), descripción y fotos.
- **Cambio de llantas** (`LlantasFormScreen`): posiciones afectadas, motivo
  (Desgaste/Ponchadura/Daño), estado y fotos.
- **“Mis reportes”**: lista de las solicitudes enviadas y su estado; detalle con
  **imprimir/compartir PDF** (`SolicitudDetailScreen`). Los cambios de estado del jefe se
  ven reflejados aquí.

---

## 6. Dirección

**Shell:** `DireccionHomeScreen`. Al entrar sin MFA, muestra aviso recordatorio.

### 6.1 Pestaña Autorizaciones (`direccion/autorizaciones/`, `direccion/pedidos/`)
- **Bandeja de pedidos pendientes de autorización de crédito** (`AutorizacionesScreen`).
- **Detalle de pedido** (`PedidoDetailScreen`): resumen, partidas y montos, forma de pago,
  contacto de obra, estado de cuenta del cliente y ubicación en vivo de remisiones activas
  (auto-actualiza cada 15 s).
- **Aprobar / rechazar autorización de pago (crédito)** (motivo obligatorio al rechazar).
- **Aprobar / rechazar autorización de logística** (si además tiene
  `pedidos.autorizar_logistica`).

### 6.2 Pestaña Compras (condicional a `ordenes_compra.autorizar`)
- **Lista de órdenes de compra pendientes de autorizar** (`OrdenesCompraScreen`).
- **Detalle de OC** (`OrdenCompraDetailScreen`): proveedor, planta, vehículo destino,
  partidas, totales y bitácora.
- **Autorizar / rechazar orden de compra** (motivo obligatorio al rechazar).

### 6.3 Pestaña Conciliados (`direccion/conciliacion_agregados/`)
Tres subsecciones:
1. **Vales de Entrada:** listar/filtrar por búsqueda, proveedor y estatus
   (`registrado`, `conciliado`, `con_diferencia`, `autorizado_pago`), **registrar vale**
   (`RegistrarValeSheet`) y cambiar su estatus.
2. **Entrada de Mercancía:** buscar/listar materiales, insumos y servicios; **crear y editar**
   (con permiso `catalogo.administrar`) (`AgregadoDetailScreen`).
3. **Conciliación de Proveedores:** elegir proveedor, ver sus conciliaciones periódicas,
   **abrir conciliación** de un periodo (`AbrirConciliacionSheet`), **ver detalle**
   (`ConciliacionProveedorDetailScreen`), **agregar renglones** (Vale vs. Entrada, diferencia
   y observaciones) y **cambiar estatus** (`BORRADOR`, `CONCILIADO`, `CON_DIFERENCIA`,
   `APROBADO`, `PAGADO`, `CANCELADO`).

### 6.4 Pestaña Rutas (`direccion/rutas/`)
- **Resumen operativo del día** de toda la flota (asignadas, en ruta, entregadas, pendientes).
- **Monitoreo de rutas activas en mapa en vivo** (`RutasActivasScreen`): todas las remisiones
  en tránsito en un mapa con refresco cada 15 s, trazado por calles, ruta restante estimada,
  velocidad, ETA y modo pantalla completa.

---

## 7. Jefe de Planta

**Shell:** `JefePlantaHomeScreen`. Filtra por la planta asignada al usuario (o todas si no
tiene). El `plantaId` sale de `GET /empleados/{id}`.

### 7.1 Pestaña Programación (`jefe_planta/programacion/`)
- **Calendario** (selector rápido de días o calendario completo) de la producción de su planta.
- **Programar pedidos pendientes** (`Por programar` → `ProgramarSheet`): fecha, hora de
  arranque, dosificador y personal.
- **Aprobar programación** (además autoriza la logística del pedido).
- **Reprogramar** fecha, hora, dosificador o personal.
- **Cancelar programación** (con confirmación).

### 7.2 Pestaña Ollas (`jefe_planta/ollas/`)
- **Listado de ollas** de su planta (alternando `Mi planta` / `Todas`), con operador asignado
  y estatus operativo (`operando`, `parada`, `en_reparacion`, `accidentada`, o “en ruta”).
- **Mapa en vivo de ollas** (`MapaOllasScreen`): ubicación de la flota o de una olla, con
  refresco cada 15 s y aviso de “sin señal reciente”.
- **Mover olla a otra planta** (`MoverOllaSheet`, requiere `vehiculos.cambiar_planta` y que
  la olla no esté en ruta).

### 7.3 Pestaña Solicitudes (`jefe_planta/solicitudes/`)
- **Solicitudes de compra** de su planta, filtrables (`Todas`, `Pendiente`, `Autorizada`,
  `OC generada`, `Rechazada`).
- **Crear solicitud** (`SolicitudFormScreen`): concepto (obligatorio), motivo, monto estimado,
  área, vehículo y foto de cotización (cámara/galería).
- **Detalle y bitácora** (`SolicitudDetailScreen`), con apertura del archivo de cotización.
- **Generar Orden de Compra** desde una solicitud autorizada (`GenerarOcScreen`, requiere
  `ordenes_compra.crear`): proveedor, condición de pago (`contado`/`credito`), IVA 16%,
  artículos de catálogo o manuales; crea la OC y la envía a autorización.

---

## 8. Producción

**Shell:** `ProduccionHomeScreen`. **Permiso de acceso:** `remisiones.registrar_pesaje`.

### Pestaña Pesaje (`produccion/informe_pesadora/`)
- **Remisiones pendientes de pesaje** en planta (`estatus=cargando_planta`) con pull-to-refresh
  (`RemisionesPesajeScreen`).
- **Informe de pesadora (“por cargas”)** (`InformePesadoraScreen`):
  - Consulta el **valor teórico ajustado por humedad** por material/aditivo
    (`GET /remisiones/{id}/receta-ajuste-humedad`).
  - Captura materiales obligatorios (**Cemento, Arena, Grava, Agua, Acelerante**) y opcionales
    según receta (**Gravilla, Polvo, Retardante, Fibra**, aditivo legado o aditivos nombrados).
  - Cada campo (`CampoPesajeCargas`): valor total directo o botón **`+` para capturar varias
    cargas/bachadas** con suma automática y opción de eliminar.
  - **Desviación en vivo coloreada** contra el teórico (verde ≤ 2%, ámbar ≤ 5%, rojo > 5%).
  - Tipo de **Fraguado** (`Normal`/`Rápido`) y **TMA**.
  - **Enviar informe** (`POST /remisiones/{id}/informe-pesadora`) con los totales sumados y
    `ajustadoManualmente: true`.

---

## 9. Laboratorio

**Shell:** `LaboratorioHomeScreen` (se enruta por rol `Laboratorio`).

### 9.1 Pestaña Recetas / diseños (`laboratorio/disenos/`)
- **Listar diseños de mezcla** (`GET /disenos-mezcla`) con búsqueda y filtros por planta y
  estatus (`borrador` / `validado`) (`DisenosMezclaScreen`).
- **Crear diseño** (`DisenoFormScreen`, `POST /disenos-mezcla`): cemento/arena/grava/agua y
  aditivos por m³, con producto y planta.
- **Detalle del diseño** (`DisenoDetailScreen`): ver detalle, **editar**
  (`PUT /disenos-mezcla/{id}`), **validar** (`PATCH .../validar`) e **historial de cambios**
  (`GET .../historial`). *(El Jefe de Planta puede ver, no editar.)*

### 9.2 Pestaña Humedades (`laboratorio/humedades/`)
- **Listar humedades de agregados** por planta y fecha (`GET /humedades-agregados`)
  (`HumedadesScreen`), navegando entre días.
- **Registrar lectura de humedad** (`POST /humedades-agregados`) para
  Arena, Grava, Gravilla o Polvo (y materiales personalizados).

### 9.3 Pestaña Programación (`laboratorio/programacion/`)
- **Vista de solo lectura** de la programación de producción (`ProgramacionLabScreen`); no
  expone crear, editar, aprobar ni cancelar.

---

## 10. Jefe de Mantenimiento

**Shell:** `MantenimientoHomeScreen`. Se enruta por permiso `mantenimiento.gestionar`.

### 10.1 Pestaña Check lists (`mantenimiento/jefe/`)
- **Check lists de operadores pendientes de revisión** (estado `enviado`)
  (`JefeChecklistsScreen`).
- **Ver** un check list a detalle (`ChecklistScreen` en solo lectura para el jefe) y
  **marcar revisado** (`revisarChecklist`).

### 10.2 Pestaña Reportes (`mantenimiento/jefe/`)
- **Bandeja de todos los reportes** (siniestros, servicios, llantas) con filtros por
  **estado** (Todas / Pendientes / Atendidas / Cerradas), **tipo** y **unidad**
  (`JefeReportesScreen`).
- **Detalle del reporte** (`SolicitudDetailScreen`) y **cambio de estado**
  (`en_revision`, `atendida`, `cerrada`), con **imprimir/compartir PDF**.

---

## 11. Asesor Comercial

**Shell:** `AsesorComercialHomeScreen` (se enruta por permiso `agenda.administrar`).

### 11.1 Pestaña Visitas (`asesor_comercial/visitas/`, `clientes_obras/`)
- **Agenda/resumen de visitas por día** (selector de fecha ±90 días).
- **Alta de cliente** (`ClienteFormScreen`).
- **Alta de obra** (`ObraFormScreen`) fijando pin en mapa interactivo
  (`ObraLocationPickerScreen`) con autocompletado inverso de dirección.
- **Registrar o programar visita** (`VisitaFormScreen`): **“Al instante”** (encadena al
  check-in) o **“Programar”** para fecha futura.
- **Detalle de visita** (`VisitaDetailScreen`): mapa de la obra, abrir ubicación completa
  (`ObraLocationViewScreen`), contacto y foto de check-in.
- **Check-in geolocalizado** con foto opcional (`VisitaCheckinScreen`).
- **Solicitar diseño especial de mezcla** a laboratorio (`SolicitudDisenoScreen`).
- **Iniciar cotización** desde una visita completada.

### 11.2 Pestaña Cotizaciones (`asesor_comercial/cotizaciones/`)
- **Listar/filtrar cotizaciones propias** (`Todas`, `En negociación`, `Lista`, `Convertida`,
  `Cancelada`) (`CotizacionesScreen`).
- **Crear cotización** (`CotizacionFormScreen`): cliente, obra, planta, servicio, forma de
  pago, descuento, fecha de suministro y múltiples partidas (producto/bombeo/servicio).
- **Editar** mientras no esté convertida.
- **Detalle** (`CotizacionDetailScreen`): marcar **Lista**, **convertir a pedido**
  (`ConvertirPedidoSheet`: fecha programada, condición de pago `liquidado`/`anticipo`/
  `credito`/`liquidar_obra`, días de crédito y pago inicial opcional), **notificar por
  WhatsApp**, **duplicar** y **cancelar**.

### 11.3 Pestaña Pedidos (`asesor_comercial/pedidos/`)
- **Listar/buscar pedidos propios** (folio/cliente/obra) y filtrar (`Todos`, `Pendientes`,
  `En proceso`, `Completados`), con insignias de pago y facturación (`PedidosScreen`).
- **Detalle** (`PedidoAsesorDetailScreen`): autorizaciones (pago/logística), saldo pagado,
  programación, prefacturas y partidas.
- **Enviar seguimiento por WhatsApp**.
- **Generar prefactura** (con volumen entregado y sin prefactura activa).
- **Ver / imprimir prefactura** (liga pública externa).

### 11.4 Pestaña Programación (`asesor_comercial/programacion/`)
- **Vista de solo lectura** de previas y programaciones de sus cotizaciones/pedidos
  (`ProgramacionAsesorScreen`), con búsqueda y filtros (`Previas`, `Programadas`, `Todas`).
- **Seguimiento en mapa en vivo** de las remisiones en ruta de un pedido
  (`SeguimientoMapaScreen`).

### 11.5 Pestaña Comisiones (`asesor_comercial/comisiones/`)
- **Proyección de comisiones** de pedidos aún no procesados en corte (con el aviso de que es
  una proyección) (`ComisionesScreen`).
- **Historial de periodos** procesados y detalle de cada periodo
  (`ComisionPeriodoDetailScreen`).

---

## 12. Servicios de backend consumidos

| Servicio | Uso principal |
| :--- | :--- |
| **auth** | Login, MFA, contraseñas, `/auth/me`, logout y la bandeja de notificaciones. |
| **comercial** | Pedidos, clientes, obras, contactos y estado de cuenta. |
| **asesor_comercial** | Asesores, visitas, cotizaciones y solicitudes de diseño. |
| **catalogo** | Plantas, productos, precios por planta, elementos constructivos y catálogo de agregados (materiales/insumos/servicios). |
| **operaciones** | Programación de producción, remisiones, hitos, GPS, firma/archivos/evidencias, pruebas de concreto y vehículos/mantenimientos/documentos/modelos 3D. |
| **finanzas** | Comisiones, órdenes de compra, conciliación de proveedores, vales y solicitudes de compra. |
| **administracion** | `GET /empleados/{id}` (perfil, planta), dosificadores y áreas; actualización de foto. |

Reglas de transporte: todas las llamadas usan `AuthService.authHeaders()` (bearer + refresh
antes de cada request). Los errores de red se convierten en
`AuthException('No se pudo conectar con el servidor')`.

---

## 13. Roles del catálogo sin módulo móvil propio

Estos roles existen en el catálogo pero operan en la web y, salvo que su cuenta tenga alguno
de los permisos móviles anteriores, ven `RoleUnavailableScreen`:

- **Ventas** (id 2)
- **Producción** (id 3) — *salvo que tenga `remisiones.registrar_pesaje`*
- **Recursos Humanos** (id 5)
- **Pagos** (id 6)

---

## 14. Notas y limitaciones conocidas

- **Dosificación** (operador de bomba) sigue en modo demostración/mock.
- Los push de OneSignal son **solo Android** por ahora.
- La biometría es un candado local; no hay concepto en backend.
- Rutas de datos productivas (`fnconcretos.app/api/...`) no se usan: la app trabaja contra el
  **sandbox**.
