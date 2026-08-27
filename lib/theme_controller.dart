import 'package:flutter/material.dart';

import 'services/settings_service.dart';

/// Modo de color elegido por el usuario, compartido por toda la app.
///
/// Es un [ValueNotifier] y no un `setState` en el widget raíz porque quien lo
/// cambia (Configuración) está varios niveles más abajo que quien lo usa
/// (el [MaterialApp]); ver [ThemeControllerScope].
class ThemeController extends ValueNotifier<ThemeMode> {
  ThemeController(super.value, [this._settings = const SettingsService()]);

  final SettingsService _settings;

  /// Arranca con lo que haya guardado en el dispositivo. Si nunca se guardó
  /// nada, o la lectura falla, queda en [SettingsService.defaultThemeMode].
  static Future<ThemeController> load([
    SettingsService settings = const SettingsService(),
  ]) async {
    return ThemeController(await settings.readThemeMode(), settings);
  }

  /// Cambia el modo y lo deja guardado.
  ///
  /// La interfaz se repinta al toque; el disco va después porque un escribir
  /// que tarda no tiene por qué demorar el cambio en pantalla.
  Future<void> select(ThemeMode mode) async {
    if (mode == value) return;
    value = mode;
    await _settings.writeThemeMode(mode);
  }
}

/// Deja el [ThemeController] al alcance de cualquier pantalla.
class ThemeControllerScope extends InheritedNotifier<ThemeController> {
  const ThemeControllerScope({
    super.key,
    required ThemeController controller,
    required super.child,
  }) : super(notifier: controller);

  static ThemeController of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<ThemeControllerScope>();
    assert(
      scope != null,
      'No hay un ThemeControllerScope sobre este widget. '
      'En los tests, envuelve la pantalla con uno.',
    );
    return scope!.notifier!;
  }
}
