import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:path_provider/path_provider.dart';

/// Las preferencias que no son el modo de color.
///
/// El modo de color va aparte porque lo consume el [MaterialApp] entero y ya
/// tenía su propio controlador; ver [ThemeController].
class AppPreferences {
  const AppPreferences({
    this.autoSave = true,
    this.hideAdult = false,
    this.apiKey = '',
  });

  /// Guardar en el historial toda búsqueda, sin tener que tocar el marcador.
  ///
  /// Viene activado: el historial es lo que permite reconocer que una imagen ya
  /// se buscó y devolver el resultado sin gastar otra consulta, y eso sólo
  /// funciona si la búsqueda quedó guardada. Dejarlo librado a que el usuario
  /// se acuerde de marcar significaba desperdiciar cuota (100 búsquedas
  /// diarias) en imágenes que la app ya había resuelto antes.
  final bool autoSave;

  /// Descartar las coincidencias que AniList marca como +18.
  final bool hideAdult;

  /// Clave de API de trace.moe. Vacía es lo normal: se busca como anónimo.
  final String apiKey;

  AppPreferences copyWith({bool? autoSave, bool? hideAdult, String? apiKey}) {
    return AppPreferences(
      autoSave: autoSave ?? this.autoSave,
      hideAdult: hideAdult ?? this.hideAdult,
      apiKey: apiKey ?? this.apiKey,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppPreferences &&
      other.autoSave == autoSave &&
      other.hideAdult == hideAdult &&
      other.apiKey == apiKey;

  @override
  int get hashCode => Object.hash(autoSave, hideAdult, apiKey);
}

/// Preferencias de la app guardadas en el dispositivo.
///
/// Viven en `<datos de la app>/ajustes.json`, al lado de la carpeta `historial/`
/// y no dentro: "Borrar todo el historial" arrasa con esa carpeta entera, y las
/// preferencias no tienen por qué irse con las búsquedas.
///
/// Son cuatro valores y se leen una vez al arrancar, así que un JSON suelto
/// basta; no hace falta traer `shared_preferences` sólo para esto.
class SettingsService {
  const SettingsService();

  static const _fileName = 'ajustes.json';
  static const _themeModeKey = 'themeMode';
  static const _autoSaveKey = 'autoSave';
  static const _hideAdultKey = 'hideAdult';
  static const _apiKeyKey = 'apiKey';

  /// El original forzaba `"userInterfaceStyle": "light"`, así que la app se
  /// sigue viendo igual mientras el usuario no diga otra cosa.
  static const defaultThemeMode = ThemeMode.light;

  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}${Platform.pathSeparator}$_fileName');
  }

  /// Todo el archivo, o un mapa vacío si no hay nada legible.
  ///
  /// Cualquier fallo cae al default a propósito: la primera vez el archivo no
  /// existe, en web `path_provider` ni siquiera está implementado y un archivo
  /// corrupto no es dato que el usuario pueda recuperar de otro lado. En
  /// ninguno de los tres casos vale la pena romper el arranque.
  Future<Map<String, dynamic>> _read() async {
    try {
      final file = await _file();
      if (!await file.exists()) return const {};

      final json = jsonDecode(await file.readAsString());
      return json is Map<String, dynamic> ? json : const {};
    } catch (_) {
      return const {};
    }
  }

  /// Escribe [changes] encima de lo que ya había.
  ///
  /// Es una fusión y no un reemplazo: si guardar el modo de color reescribiera
  /// el archivo entero, se llevaría por delante el resto de las preferencias.
  ///
  /// Si escribir falla, el cambio igual queda aplicado en esta sesión: se
  /// pierde recién al cerrar la app.
  Future<void> _merge(Map<String, dynamic> changes) async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode({...await _read(), ...changes}));
    } catch (_) {
      // Ver el comentario de _read.
    }
  }

  /// El modo guardado, o [defaultThemeMode] si no hay nada que leer.
  Future<ThemeMode> readThemeMode() async =>
      _parseThemeMode((await _read())[_themeModeKey]);

  /// Guarda el modo elegido.
  Future<void> writeThemeMode(ThemeMode mode) =>
      _merge({_themeModeKey: mode.name});

  /// El resto de las preferencias, con los valores de fábrica para lo que
  /// falte: así una versión vieja del archivo no necesita migración.
  Future<AppPreferences> readPreferences() async {
    final json = await _read();
    const fallback = AppPreferences();
    return AppPreferences(
      autoSave: json[_autoSaveKey] is bool
          ? json[_autoSaveKey] as bool
          : fallback.autoSave,
      hideAdult: json[_hideAdultKey] is bool
          ? json[_hideAdultKey] as bool
          : fallback.hideAdult,
      apiKey: json[_apiKeyKey] is String
          ? (json[_apiKeyKey] as String).trim()
          : fallback.apiKey,
    );
  }

  Future<void> writePreferences(AppPreferences preferences) => _merge({
        _autoSaveKey: preferences.autoSave,
        _hideAdultKey: preferences.hideAdult,
        _apiKeyKey: preferences.apiKey,
      });

  /// `ThemeMode.values.byName` lanza si el texto no calza; acá un valor raro
  /// (archivo editado a mano, formato viejo) tiene que caer al default.
  static ThemeMode _parseThemeMode(Object? raw) {
    for (final mode in ThemeMode.values) {
      if (mode.name == raw) return mode;
    }
    return defaultThemeMode;
  }
}
