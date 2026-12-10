import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:itsukiengine/models/anilist_info.dart';
import 'package:itsukiengine/models/trace_result.dart';
import 'package:itsukiengine/services/scene_share.dart';

/// Lo que se manda a otra app al compartir el clip: el texto que lo acompaña,
/// el nombre del archivo, y de dónde sale el video.
void main() {
  const bocchi = TraceResult(
    filename: '[SubsPlease] Bocchi the Rock! - 03 (1080p).mkv',
    imageUrl: 'https://api.trace.moe/image/abc',
    videoUrl: 'https://api.trace.moe/video/abc',
    similarity: 0.94,
    episode: '3',
    from: 184,
    to: 190,
    anilist: AnilistInfo(id: 130003, romajiTitle: 'Bocchi the Rock!'),
  );

  late Directory temp;
  final clip = Uint8List.fromList(List<int>.generate(512, (i) => i % 256));

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('itsuki-compartir-test');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('el texto dice serie, episodio y minuto', () {
    expect(
      SceneShare.captionFor(bocchi),
      'Bocchi the Rock! · episodio 3 · minuto 03:04',
    );
  });

  test('sin episodio ni minuto, sólo el título', () {
    const suelto = TraceResult(
      filename: 'pelicula.mkv',
      imageUrl: '',
      videoUrl: '',
      similarity: 0.9,
    );
    expect(SceneShare.captionFor(suelto), 'pelicula.mkv');
  });

  test('el archivo se llama como la escena, no como un UUID', () {
    // Sin "!" ni ":": hay sistemas de archivos que no los aceptan.
    expect(
      SceneShare.fileNameFor(bocchi),
      'Bocchi the Rock - ep 3 - 03m04.mp4',
    );
  });

  test('un título que no deja nada usable cae en "escena"', () {
    const japones = TraceResult(
      filename: 'ぼっち・ざ・ろっく.mkv',
      imageUrl: '',
      videoUrl: '',
      similarity: 0.9,
      anilist: AnilistInfo(id: 1, romajiTitle: 'ぼっち・ざ・ろっく'),
    );
    expect(SceneShare.fileNameFor(japones), 'escena.mp4');
  });

  test('con copia guardada, no se pide nada a trace.moe', () async {
    final local = File('${temp.path}${Platform.pathSeparator}copia.mp4');
    await local.writeAsBytes(clip);
    final share = SceneShare(
      client: MockClient((_) async => fail('no debería pedir nada')),
    );

    final out = Directory('${temp.path}${Platform.pathSeparator}salida')
      ..createSync();
    final file = await share.prepare(bocchi, local: local, into: out);

    expect(await file!.readAsBytes(), clip);
    expect(file.uri.pathSegments.last, SceneShare.fileNameFor(bocchi));
  });

  test('sin copia, lo baja en el tamaño que se ve', () async {
    Uri? pedida;
    final share = SceneShare(
      client: MockClient((request) async {
        pedida = request.url;
        return http.Response.bytes(clip, 200,
            headers: {'content-type': 'video/mp4'});
      }),
    );

    final file = await share.prepare(bocchi, into: temp);

    expect(pedida.toString(), 'https://api.trace.moe/video/abc?size=l');
    expect(await file!.readAsBytes(), clip);
  });

  test('sin copia y con la URL caducada no hay clip', () async {
    final share = SceneShare(
      client: MockClient((_) async => http.Response(
            'Preview link has expired',
            410,
            headers: {'content-type': 'text/plain'},
          )),
    );

    expect(await share.prepare(bocchi, into: temp), isNull);
    expect(temp.listSync(), isEmpty);
  });
}
