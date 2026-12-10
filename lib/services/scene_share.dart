import 'dart:async';
import 'dart:io';
import 'dart:ui' show Rect;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/trace_result.dart';

/// Manda el clip de una escena a otra app por la hoja de compartir del
/// sistema: un chat, o la galería a través de Google Fotos o Archivos.
class SceneShare {
  /// [client] es para las pruebas; la app usa el de siempre.
  SceneShare({this._client});

  http.Client? _client;
  http.Client get _http => _client ??= http.Client();

  static const _downloadTimeout = Duration(seconds: 30);

  /// Lo que acompaña al clip. Las apps que lo usan (WhatsApp, Telegram) lo
  /// ponen como texto del mensaje: sin esto llega un video suelto que no dice
  /// de qué serie es.
  static String captionFor(TraceResult result) {
    final parts = [
      result.title,
      if (result.episode != null) 'episodio ${result.episode}',
      if (result.timestamp != null) 'minuto ${result.timestamp}',
    ];
    return parts.join(' · ');
  }

  /// Con qué nombre llega el archivo. El de la copia del historial es un UUID,
  /// que en Archivos o en un correo no le dice nada a nadie.
  ///
  /// Sólo caracteres que aceptan todos los sistemas de archivos; un título que
  /// queda vacío así (uno en japonés, por ejemplo) cae en "escena".
  static String fileNameFor(TraceResult result) {
    String clean(String text) => text
        .replaceAll(RegExp(r'[^A-Za-z0-9 ._-]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    var name = clean(result.title);
    if (name.length > 60) name = name.substring(0, 60).trim();
    if (name.isEmpty) name = 'escena';

    final extras = [
      if (result.episode != null) 'ep ${clean(result.episode!)}',
      if (result.timestamp != null) result.timestamp!.replaceAll(':', 'm'),
    ].where((e) => e.isNotEmpty);
    return '${[name, ...extras].join(' - ')}.mp4';
  }

  /// Deja el clip en [into] con el nombre de [fileNameFor], listo para
  /// compartir. Sale de la copia guardada si la hay y, si no, de trace.moe.
  ///
  /// Null si no hay de dónde sacarlo: sin copia y con la URL caducada o sin
  /// red.
  Future<File?> prepare(
    TraceResult result, {
    File? local,
    required Directory into,
  }) async {
    final target = File(
      '${into.path}${Platform.pathSeparator}${fileNameFor(result)}',
    );

    if (local != null && await local.exists()) {
      return local.copy(target.path);
    }

    final uri = result.previewVideoUri;
    if (uri == null) return null;
    try {
      final response = await _http.get(uri).timeout(_downloadTimeout);
      final type = response.headers['content-type'] ?? '';
      if (response.statusCode != 200 ||
          response.bodyBytes.isEmpty ||
          (type.isNotEmpty && !type.startsWith('video/'))) {
        return null;
      }
      await target.writeAsBytes(response.bodyBytes, flush: true);
      return target;
    } catch (_) {
      return null;
    }
  }

  /// Abre la hoja de compartir con el clip. Devuelve false si no hubo clip que
  /// compartir; los errores de la propia hoja sí se lanzan.
  ///
  /// [origin] es dónde está el botón: en iPad la hoja sale como globo anclado
  /// a ese rectángulo y sin él no se abre.
  Future<bool> share(TraceResult result, {File? local, Rect? origin}) async {
    final temp = await getTemporaryDirectory();
    final file = await prepare(result, local: local, into: temp);
    if (file == null) return false;

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'video/mp4')],
        text: captionFor(result),
        sharePositionOrigin: origin,
      ),
    );
    return true;
  }
}
