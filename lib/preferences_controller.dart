import 'package:flutter/material.dart';

import 'services/settings_service.dart';

/// Las preferencias de la app, compartidas por todas las pantallas.
///
/// Mismo patrón que ThemeController: un [ValueNotifier] arriba del árbol, para
/// que quien las cambia (Configuración) y quienes las usan (Inicio, Resultado)
/// no tengan que pasárselas de mano en mano.
///
/// Se leen una sola vez al arrancar y de ahí en más viven en memoria: así el
/// Inicio sabe si tiene que autoguardar sin quedarse esperando al disco en
/// mitad de una búsqueda.
class PreferencesController extends ValueNotifier<AppPreferences> {
  PreferencesController(super.value, [this._settings = const SettingsService()]);

  final SettingsService _settings;

  static Future<PreferencesController> load([
    SettingsService settings = const SettingsService(),
  ]) async {
    return PreferencesController(await settings.readPreferences(), settings);
  }

  /// Cambia una preferencia y la deja guardada.
  ///
  /// La interfaz se repinta al toque; el disco va después, igual que con el
  /// modo de color.
  Future<void> update({bool? autoSave, bool? hideAdult, String? apiKey}) async {
    final next = value.copyWith(
      autoSave: autoSave,
      hideAdult: hideAdult,
      apiKey: apiKey?.trim(),
    );
    if (next == value) return;
    value = next;
    await _settings.writePreferences(next);
  }
}

/// Deja el [PreferencesController] al alcance de cualquier pantalla.
class PreferencesScope extends InheritedNotifier<PreferencesController> {
  const PreferencesScope({
    super.key,
    required PreferencesController controller,
    required super.child,
  }) : super(notifier: controller);

  /// A diferencia de ThemeControllerScope, no exige que el scope exista: si
  /// falta, devuelve uno con los valores de fábrica.
  ///
  /// Es lo que permite renderizar una pantalla suelta —en las pruebas, o desde
  /// una ruta que se abra sin pasar por `main`— sin tener que envolverla. El
  /// modo de color no puede hacer esto porque quien lo lee es el MaterialApp,
  /// que siempre está; una preferencia, en cambio, tiene un default razonable.
  static PreferencesController of(BuildContext context) {
    final scope =
        context.dependOnInheritedWidgetOfExactType<PreferencesScope>();
    return scope?.notifier ?? _fallback;
  }

  static final _fallback = PreferencesController(const AppPreferences());
}
