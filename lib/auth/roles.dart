/// The complete role catalog (from `auth-service`'s `/roles`), kept here as
/// static reference data so screens can show a role's Spanish name and
/// description without an extra network round trip.
class Rol {
  final int id;
  final String nombre;
  final String descripcion;

  const Rol({required this.id, required this.nombre, required this.descripcion});
}

const catalogoRoles = [
  Rol(id: 1, nombre: 'Direccion', descripcion: 'Autoriza créditos, comisiones y excepciones'),
  Rol(id: 2, nombre: 'Ventas', descripcion: 'Cotizaciones, pedidos y seguimiento a clientes'),
  Rol(id: 3, nombre: 'Produccion', descripcion: 'Dosificación, programación y cargas'),
  Rol(id: 4, nombre: 'Laboratorio', descripcion: 'Control de calidad, diseños y ensayos'),
  Rol(id: 5, nombre: 'Recursos Humanos', descripcion: 'Expedientes, asistencias y nómina'),
  Rol(id: 6, nombre: 'Pagos', descripcion: 'Cobranza, facturación y conciliación'),
  Rol(
    id: 7,
    nombre: 'Operador de Olla',
    descripcion: 'App móvil de campo: hitos de entrega, firma, evidencia y GPS en ruta a obra',
  ),
  Rol(
    id: 8,
    nombre: 'Operador de Bomba',
    descripcion: 'App móvil de campo: hitos de entrega, firma y evidencia en ruta a obra',
  ),
  Rol(
    id: 9,
    nombre: 'Asesor Comercial',
    descripcion: 'App móvil de campo: agenda, visitas a obra y cotizaciones',
  ),
  Rol(
    id: 11,
    nombre: 'Jefe de Planta',
    descripcion: 'App móvil de planta: programación de pedidos, ollas y solicitudes de compra',
  ),
  Rol(
    id: 10,
    nombre: 'Jefe de Mantenimiento',
    descripcion: 'Gestiona el mantenimiento: revisa check lists y atiende reportes de las unidades',
  ),
];

/// Roles this build has real mobile screens for. Both field operators ride
/// the same Remisión through its hitos (see `AsignacionOllaBomba` in
/// vistas.md), so they share `HomeScreen` as-is — Operador de Bomba
/// additionally gets a dosificación-report entry point (still a mock
/// submission, since `InformePesadora` has no backend service yet, per
/// vistas.md) and, once a Remisión exists, the real prueba-de-concreto-fresco
/// form (see `deliveries/detalle/delivery_detail_screen.dart`).
const rolesConAppMovil = {
  'Operador de Olla',
  'Operador de Bomba',
  'Operador de Bomba y Olla',
};

/// The bomba operator rides the same Remisión flow as the olla driver, but
/// is linked to it by `conductorBombaId` instead of `conductorId`, and also
/// gets the "Turno de bombeo" tab.
const rolOperadorBomba = 'Operador de Bomba';

/// Some accounts combine both field jobs under one role: the same person
/// drives the olla and operates the bomba. That account must behave exactly
/// like [rolOperadorBomba] everywhere (Remisión by `conductorBombaId` + the
/// "Turno de bombeo" tab), so all bomba gating goes through
/// [esOperadorDeBomba] instead of comparing against a single name.
const rolOperadorBombaYOlla = 'Operador de Bomba y Olla';

/// True for any role that operates the bomba — the bomba-only role or the
/// combined bomba-and-olla one.
bool esOperadorDeBomba(String? rol) =>
    rol == rolOperadorBomba || rol == rolOperadorBombaYOlla;

/// Quality / mix-design role routed to `LaboratorioHomeScreen`.
const rolLaboratorio = 'Laboratorio';

/// Maintenance manager role routed to `MantenimientoHomeScreen` (the review
/// inbox). Routing gates on this exact name (plus its `mantenimiento.gestionar`
/// permission), so an account holding the permission under a different role is
/// not mistaken for the Jefe de Mantenimiento.
const rolJefeMantenimiento = 'Jefe de Mantenimiento';

Rol? rolPorNombre(String? nombre) {
  for (final rol in catalogoRoles) {
    if (rol.nombre == nombre) return rol;
  }
  return null;
}
