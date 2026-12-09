import 'package:flutter/foundation.dart';
import 'package:google_navigation_flutter/google_navigation_flutter.dart'
    show CameraPerspective;
import 'package:shared_preferences/shared_preferences.dart';

/// How every map in the app should render its camera: [normal] is the flat,
/// top-down view, [tresD] is the tilted (~45°) perspective the Google
/// Navigation SDK uses for turn-by-turn. The SDK has no user-facing setting
/// for this, so the choice is the app's own — kept in a global notifier
/// (mirroring `themeNotifier` in `main.dart`) and persisted so it survives
/// restarts.
enum MapaPerspectiva { normal, tresD }

const _prefsKey = 'mapa_perspectiva_3d';

/// Current preference. Map screens read it when they set their camera; the
/// profile's switch is the only writer (via [seleccionarMapaPerspectiva]).
final ValueNotifier<MapaPerspectiva> mapaPerspectivaNotifier =
    ValueNotifier(MapaPerspectiva.normal);

/// Tilt (degrees) for a map camera matching the current preference.
double get mapaTiltActual =>
    mapaPerspectivaNotifier.value == MapaPerspectiva.tresD ? 45 : 0;

/// Camera perspective for `followMyLocation` matching the current preference.
CameraPerspective get mapaCameraPerspectiveActual =>
    mapaPerspectivaNotifier.value == MapaPerspectiva.tresD
    ? CameraPerspective.tilted
    : CameraPerspective.topDownNorthUp;

/// Restores the saved preference; call once at startup. Best-effort: any
/// storage failure just leaves the [MapaPerspectiva.normal] default.
Future<void> cargarMapaPerspectiva() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final guardado = prefs.getBool(_prefsKey);
    mapaPerspectivaNotifier.value = guardado == true
        ? MapaPerspectiva.tresD
        : MapaPerspectiva.normal;
  } catch (_) {
    // Best-effort: keep the default if storage is unavailable.
  }
}

/// Selects [perspectiva] and remembers it for the next launch.
Future<void> seleccionarMapaPerspectiva(MapaPerspectiva perspectiva) async {
  mapaPerspectivaNotifier.value = perspectiva;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, perspectiva == MapaPerspectiva.tresD);
  } catch (_) {
    // Best-effort: the in-session choice still applies.
  }
}
