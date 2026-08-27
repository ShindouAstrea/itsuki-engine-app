import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../models/picked_image.dart';
import '../models/trace_result.dart';

/// Error de negocio de la búsqueda; su mensaje es apto para mostrar al usuario.
class TraceMoeException implements Exception {
  TraceMoeException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Cliente de la API pública de trace.moe.
class TraceMoeApi {
  TraceMoeApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// `cutBorders` viene de la documentación: trace.moe detecta y recorta las
  /// franjas negras, que si no "would affect search result accuracy". Es
  /// gratis y ayuda con capturas de teléfono que traen barras.
  static final Uri _endpoint =
      Uri.parse('https://api.trace.moe/search?cutBorders');

  /// Límite de subida directa de trace.moe (HTTP 413 si se pasa).
  static const _maxUploadBytes = 25 * 1024 * 1024;

  /// Sube la imagen a trace.moe y devuelve las coincidencias.
  ///
  /// El proyecto Expo subía la imagen a Firebase Storage y le pasaba la URL
  /// pública a la API, que iba a descargarla. La API acepta el archivo directo
  /// por multipart, así que ese rodeo (y toda la dependencia de Firebase) sobra.
  ///
  /// Recibe bytes y no un `File` para que funcione igual en web, donde
  /// `dart:io` no existe.
  Future<List<TraceResult>> search(PickedImage image) async {
    if (image.bytes.length > _maxUploadBytes) {
      throw TraceMoeException(
        'La imagen pesa más de 25 MB, que es el máximo que acepta trace.moe.',
      );
    }

    final request = http.MultipartRequest('POST', _endpoint)
      ..files.add(
        http.MultipartFile.fromBytes(
          'image',
          image.bytes,
          filename: image.name,
        ),
      );

    final http.Response response;
    try {
      response = await http.Response.fromStream(await _client.send(request));
    } on SocketException {
      throw TraceMoeException(
        'No hay conexión a internet, o trace.moe no responde.',
      );
    } on http.ClientException catch (error) {
      throw TraceMoeException('No se pudo contactar a trace.moe: ${error.message}');
    }

    return _parse(response);
  }

  List<TraceResult> _parse(http.Response response) {
    if (response.statusCode == 402) {
      throw TraceMoeException(
        'Se agotó la cuota de búsquedas de trace.moe por hoy. Intenta más tarde.',
      );
    }
    if (response.statusCode == 429) {
      throw TraceMoeException(
        'Demasiadas búsquedas seguidas. Espera unos segundos y reintenta.',
      );
    }
    if (response.statusCode != 200) {
      throw TraceMoeException(
        'trace.moe respondió con un error (${response.statusCode}).',
      );
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;

    final error = body['error'];
    if (error is String && error.isNotEmpty) {
      throw TraceMoeException(error);
    }

    final results = (body['result'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(TraceResult.fromJson)
        .toList();

    if (results.isEmpty) {
      throw TraceMoeException(
        'No se encontró ningún anime que coincida con esa imagen.',
      );
    }

    return results;
  }
}
