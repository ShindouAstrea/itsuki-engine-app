import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:itsukiengine/models/picked_image.dart';
import 'package:itsukiengine/services/trace_moe_api.dart';

/// Un resultado con la forma que devuelve la API de verdad, al que se le puede
/// cambiar lo que interesa en cada caso.
Map<String, dynamic> resultado({
  String filename = 'Serie - 01.mkv',
  double similarity = 0.99,
  int anilistId = 21034,
  String romaji = 'Gochuumon wa Usagi desu ka??',
  bool isAdult = false,
}) => {
      'anilist': {
        'id': anilistId,
        'idMal': 29787,
        'title': {'romaji': romaji, 'english': null, 'native': null},
        'isAdult': isAdult,
      },
      'filename': filename,
      'episode': 1,
      'from': 272.1886,
      'to': 282.6574,
      'similarity': similarity,
      'video': 'https://api.trace.moe/video/abc',
      'image': 'https://api.trace.moe/image/abc',
    };

String cuerpo({
  required List<Map<String, dynamic>> resultados,
  int quota = 100,
  int quotaUsed = 13,
}) =>
    jsonEncode({
      'quota': quota,
      'quotaUsed': quotaUsed,
      'error': '',
      'result': resultados,
    });

PickedImage get _imagen =>
    PickedImage(bytes: Uint8List.fromList([1, 2, 3, 4]), name: 'captura.jpg');

void main() {
  /// Guarda la última petición para poder mirarla después.
  late http.Request ultima;

  TraceMoeApi apiQueResponde(
    String body, {
    int status = 200,
    String apiKey = '',
  }) {
    return TraceMoeApi(
      apiKey: apiKey,
      client: MockClient((request) async {
        ultima = request;
        return http.Response(
          body,
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
  }

  group('búsqueda', () {
    test('pide a la API los datos del anime y el recorte de franjas', () async {
      final api = apiQueResponde(cuerpo(resultados: [resultado()]));
      await api.search(_imagen);

      // Sin anilistInfo, lo único que identifica al resultado es el nombre del
      // archivo del release.
      expect(ultima.url.toString(), contains('anilistInfo'));
      expect(ultima.url.toString(), contains('cutBorders'));
      expect(ultima.method, 'POST');
    });

    test('devuelve el título del anime, no el del archivo', () async {
      final api = apiQueResponde(
        cuerpo(resultados: [resultado(romaji: 'Bocchi the Rock!')]),
      );

      final response = await api.search(_imagen);

      expect(response.results.single.title, 'Bocchi the Rock!');
      expect(response.results.single.anilist?.idMal, 29787);
    });

    test('informa cuánta cuota quedó', () async {
      final api = apiQueResponde(
        cuerpo(resultados: [resultado()], quota: 100, quotaUsed: 13),
      );

      final response = await api.search(_imagen);

      expect(response.quota!.limit, 100);
      expect(response.quota!.used, 13);
      expect(response.quota!.remaining, 87);
      expect(response.quota!.isLow, isFalse);
    });

    test('sin clave no se manda ninguna cabecera de clave', () async {
      final api = apiQueResponde(cuerpo(resultados: [resultado()]));
      await api.search(_imagen);

      expect(ultima.headers.containsKey('x-trace-key'), isFalse);
    });

    test('con clave, va en la cabecera que valida la API', () async {
      // La API también acepta `?key=`, pero ahí la ignora en silencio.
      final api = apiQueResponde(
        cuerpo(resultados: [resultado()]),
        apiKey: 'mi-clave',
      );
      await api.search(_imagen);

      expect(ultima.headers['x-trace-key'], 'mi-clave');
    });
  });

  group('filtro de contenido para adultos', () {
    test('descarta los +18 y deja el resto', () async {
      final api = apiQueResponde(
        cuerpo(resultados: [
          resultado(filename: 'adulto.mkv', isAdult: true),
          resultado(filename: 'apto.mkv', similarity: 0.8),
        ]),
      );

      final response = await api.search(_imagen, hideAdult: true);

      expect(response.results, hasLength(1));
      expect(response.results.single.filename, 'apto.mkv');
    });

    test('apagado, no descarta nada', () async {
      final api = apiQueResponde(
        cuerpo(resultados: [resultado(isAdult: true)]),
      );

      final response = await api.search(_imagen, hideAdult: false);

      expect(response.results.single.isAdult, isTrue);
    });

    test('si no queda nada, lo dice sin hacer creer que no hubo resultado',
        () async {
      // Decir "no se encontró nada" mandaría a buscar de nuevo, y a gastar
      // otra búsqueda, por algo que decidió la propia app.
      final api = apiQueResponde(
        cuerpo(resultados: [resultado(isAdult: true)]),
      );

      await expectLater(
        api.search(_imagen, hideAdult: true),
        throwsA(
          isA<TraceMoeException>().having(
            (e) => e.message,
            'mensaje',
            contains('filtro'),
          ),
        ),
      );
    });
  });

  group('errores', () {
    Future<void> esperaMensaje(int status, Matcher matcher) async {
      final api = apiQueResponde('{}', status: status);
      await expectLater(
        api.search(_imagen),
        throwsA(isA<TraceMoeException>().having((e) => e.message, 'm', matcher)),
      );
    }

    test('402 es la cuota diaria agotada', () async {
      await esperaMensaje(402, contains('100 al día'));
    });

    test('403 es la clave rechazada', () async {
      await esperaMensaje(403, contains('clave'));
    });

    test('429 es haber ido demasiado rápido', () async {
      await esperaMensaje(429, contains('Espera'));
    });

    test('503 es el servidor saturado, no un fallo de la app', () async {
      await esperaMensaje(503, contains('saturado'));
    });

    test('una respuesta vacía no es un error de red', () async {
      final api = apiQueResponde(cuerpo(resultados: []));
      await expectLater(
        api.search(_imagen),
        throwsA(isA<TraceMoeException>().having(
          (e) => e.message,
          'm',
          contains('No se encontró'),
        )),
      );
    });
  });

  group('cuota', () {
    test('/me la devuelve sin gastar una búsqueda', () async {
      final api = TraceMoeApi(
        client: MockClient((request) async {
          ultima = request;
          return http.Response(
            jsonEncode({'id': '1.2.3.4', 'quota': 100, 'quotaUsed': 95}),
            200,
          );
        }),
      );

      final quota = await api.fetchQuota();

      expect(ultima.url.path, '/me');
      expect(ultima.method, 'GET');
      expect(quota!.remaining, 5);
      // Con cinco búsquedas por delante conviene avisar antes de que falle.
      expect(quota.isLow, isTrue);
    });

    test('si falla, se queda sin saber en vez de romper', () async {
      // Esto alimenta un dato informativo de la pantalla: no hay nada que
      // contarle al usuario si no se pudo consultar.
      final api = TraceMoeApi(
        client: MockClient((_) async => http.Response('no autorizado', 403)),
      );

      expect(await api.fetchQuota(), isNull);
    });

    test('nunca informa menos de cero búsquedas', () async {
      final api = TraceMoeApi(
        client: MockClient(
          (_) async => http.Response(
            jsonEncode({'quota': 100, 'quotaUsed': 140}),
            200,
          ),
        ),
      );

      final quota = await api.fetchQuota();

      expect(quota!.remaining, 0);
      expect(quota.isExhausted, isTrue);
    });
  });
}
