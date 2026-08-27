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

/// Cuántas búsquedas quedan.
///
/// trace.moe da 100 búsquedas diarias por IP a quien no paga, contadas en una
/// ventana móvil de 24 horas (https://soruly.github.io/trace.moe-api/#/limits).
/// Las que fallan no cuentan: "Failed search requests like HTTP 4xx and 5xx
/// don't count".
class TraceMoeQuota {
  const TraceMoeQuota({required this.limit, required this.used});

  /// Búsquedas por día que permite la cuenta.
  final int limit;

  /// Cuántas se gastaron en las últimas 24 horas.
  final int used;

  int get remaining => (limit - used).clamp(0, limit);

  bool get isExhausted => remaining <= 0;

  /// Cuando queda poco, la app lo avisa antes de que el 402 llegue solo.
  bool get isLow => remaining <= 10;

  /// Lee `quota`/`quotaUsed`, que vienen tanto en `/me` como en la respuesta de
  /// una búsqueda. Devuelve null si el cuerpo no los trae.
  static TraceMoeQuota? fromJson(Map<String, dynamic> json) {
    final limit = (json['quota'] as num?)?.toInt();
    final used = (json['quotaUsed'] as num?)?.toInt();
    if (limit == null || used == null) return null;
    return TraceMoeQuota(limit: limit, used: used);
  }
}

/// Cliente de la API pública de trace.moe.
class TraceMoeApi {
  TraceMoeApi({http.Client? client, this.apiKey = ''})
      : _client = client ?? http.Client();

  final http.Client _client;

  /// Clave de API opcional, de quien patrocina el proyecto. Vacía = anónimo,
  /// que es lo normal y lo que la propia documentación recomienda para una app
  /// distribuida: "If your program is a distributed app like a mobile app, send
  /// the API request directly from your clients without using an API Key",
  /// porque así cada usuario gasta la cuota de su propia IP en vez de que todos
  /// compartan la de una sola clave.
  ///
  /// Es mutable porque sale de Configuración y puede cambiar sin reiniciar.
  String apiKey;

  /// Cabecera con la que viaja la clave. La API también acepta `?key=`, pero
  /// ahí la ignora en silencio; sólo esta cabecera la valida de verdad.
  static const _apiKeyHeader = 'x-trace-key';

  /// - `cutBorders`: trace.moe detecta y recorta las franjas negras, que si no
  ///   "would affect search result accuracy". Es gratis y ayuda con capturas
  ///   de teléfono que traen barras.
  /// - `anilistInfo`: adjunta los datos del anime (título, portada, enlaces).
  ///   Sin esto lo único que identifica al resultado es el nombre del archivo
  ///   del release.
  ///
  /// La documentación sugiere evitar los dos para no ocupar al servidor de más,
  /// pero eso apunta a bots que disparan búsquedas en paralelo y chocan con el
  /// límite de concurrencia. Acá hay una persona buscando de a una imagen.
  static final Uri _searchEndpoint =
      Uri.parse('https://api.trace.moe/search?cutBorders&anilistInfo');

  /// Devuelve la cuota sin gastar una búsqueda.
  static final Uri _meEndpoint = Uri.parse('https://api.trace.moe/me');

  /// Límite de subida directa de trace.moe (HTTP 413 si se pasa).
  static const _maxUploadBytes = 25 * 1024 * 1024;

  Map<String, String> get _headers =>
      apiKey.isEmpty ? const {} : {_apiKeyHeader: apiKey};

  /// Cuántas búsquedas quedan, o null si no se pudo averiguar.
  ///
  /// No lanza: esto alimenta un dato informativo de la interfaz, y quedarse sin
  /// saber la cuota no es motivo para mostrarle un error a nadie. `/me` no
  /// consume cuota.
  Future<TraceMoeQuota?> fetchQuota() async {
    try {
      final response = await _client.get(_meEndpoint, headers: _headers);
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body);
      if (body is! Map<String, dynamic>) return null;
      return TraceMoeQuota.fromJson(body);
    } catch (_) {
      return null;
    }
  }

  /// Sube la imagen a trace.moe y devuelve las coincidencias junto con la cuota
  /// que quedó después de gastarla.
  ///
  /// El proyecto Expo subía la imagen a Firebase Storage y le pasaba la URL
  /// pública a la API, que iba a descargarla. La API acepta el archivo directo
  /// por multipart, así que ese rodeo (y toda la dependencia de Firebase) sobra.
  ///
  /// Recibe bytes y no un `File` para que funcione igual en web, donde
  /// `dart:io` no existe.
  ///
  /// Con [hideAdult] se descartan las coincidencias que AniList marca como +18.
  Future<({List<TraceResult> results, TraceMoeQuota? quota})> search(
    PickedImage image, {
    bool hideAdult = false,
  }) async {
    if (image.bytes.length > _maxUploadBytes) {
      throw TraceMoeException(
        'La imagen pesa más de 25 MB, que es el máximo que acepta trace.moe.',
      );
    }

    final request = http.MultipartRequest('POST', _searchEndpoint)
      ..headers.addAll(_headers)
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
      throw TraceMoeException(
          'No se pudo contactar a trace.moe: ${error.message}');
    }

    return _parse(response, hideAdult: hideAdult);
  }

  ({List<TraceResult> results, TraceMoeQuota? quota}) _parse(
    http.Response response, {
    required bool hideAdult,
  }) {
    if (response.statusCode == 402) {
      // 402 es cuota agotada y también "mandaste dos búsquedas a la vez", que
      // con una sola persona usando la app no debería pasar.
      throw TraceMoeException(
        'Se agotaron las búsquedas de trace.moe por hoy. El límite gratuito es '
        'de 100 al día y se va liberando solo con las horas.',
      );
    }
    if (response.statusCode == 403) {
      throw TraceMoeException(
        'trace.moe rechazó la clave de API. Revísala en Configuración, o '
        'déjala vacía para buscar como anónimo.',
      );
    }
    if (response.statusCode == 429) {
      throw TraceMoeException(
        'Demasiadas búsquedas seguidas. Espera unos segundos y reintenta.',
      );
    }
    if (response.statusCode == 503) {
      throw TraceMoeException(
        'trace.moe está saturado en este momento. Reintenta en un rato.',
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

    final quota = TraceMoeQuota.fromJson(body);
    final all = (body['result'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(TraceResult.fromJson)
        .toList();

    if (all.isEmpty) {
      throw TraceMoeException(
        'No se encontró ningún anime que coincida con esa imagen.',
      );
    }

    if (!hideAdult) return (results: all, quota: quota);

    final aptos = all.where((r) => !r.isAdult).toList();
    if (aptos.isEmpty) {
      // Se distingue de "no se encontró nada": acá sí hubo resultado, y decir
      // lo contrario mandaría a buscar de nuevo (y a gastar otra búsqueda) por
      // algo que fue una decisión de la propia app.
      throw TraceMoeException(
        'La única coincidencia está marcada como contenido para adultos y el '
        'filtro está activo. Puedes desactivarlo en Configuración.',
      );
    }
    return (results: aptos, quota: quota);
  }
}
