import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:itsukiengine/models/picked_image.dart';
import 'package:itsukiengine/models/saved_search.dart';
import 'package:itsukiengine/models/trace_result.dart';
import 'package:itsukiengine/services/history_service.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

/// Apunta path_provider a una carpeta temporal real, así el servicio trabaja
/// contra el disco de verdad en vez de contra un doble.
class _TempPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TempPathProvider(this.root);

  final Directory root;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}

PickedImage _image(List<int> bytes, [String name = 'elegida.jpg']) =>
    PickedImage(bytes: Uint8List.fromList(bytes), name: name);

void main() {
  late Directory root;
  late PickedImage sample;
  late HistoryService history;

  const results = [
    TraceResult(
      filename: 'Bocchi_the_Rock_-_03.mkv',
      imageUrl: 'https://trace.moe/image.jpg',
      videoUrl: 'https://trace.moe/video.mp4',
      similarity: 0.9431,
      episode: '3',
      from: 184,
      to: 190,
    ),
  ];

  setUp(() async {
    root = await Directory.systemTemp.createTemp('itsuki-historial-test');
    PathProviderPlatform.instance = _TempPathProvider(root);
    history = HistoryService();

    sample = _image(List<int>.generate(2048, (i) => i % 256));
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('el historial arranca vacío', () async {
    expect(await history.all(), isEmpty);
  });

  test('guardar escribe la imagen y deja la entrada legible', () async {
    final saved = await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results,
    );

    // La imagen queda dentro de la carpeta del historial, con los mismos
    // bytes que se enviaron a buscar.
    expect(await saved.imageFile.exists(), isTrue);
    expect(await saved.imageFile.readAsBytes(), sample.bytes);
    expect(saved.imagePath, endsWith('.jpg'));

    final all = await history.all();
    expect(all, hasLength(1));
    expect(all.single.id, saved.id);
    expect(all.single.best.filename, 'Bocchi_the_Rock_-_03.mkv');
  });

  test('conserva la extensión del original', () async {
    final png = _image([1, 2, 3, 4], 'captura.png');
    final saved = await history.save(
      image: png,
      hash: HistoryService.hashOf(png.bytes),
      results: results,
    );

    expect(saved.imagePath, endsWith('.png'));
  });

  test('reconoce una imagen ya buscada por su hash', () async {
    final hash = HistoryService.hashOf(sample.bytes);
    await history.save(image: sample, hash: hash, results: results);

    // Otro objeto, mismos bytes: es la misma imagen.
    final copy = _image(sample.bytes, 'otro-nombre.jpg');
    expect(HistoryService.hashOf(copy.bytes), hash);
    expect(await history.findByHash(hash), isNotNull);

    // Contenido distinto: no debe encontrarla.
    final different = _image([1, 2, 3]);
    expect(await history.findByHash(HistoryService.hashOf(different.bytes)),
        isNull);
  });

  test('borrar quita la entrada y su imagen', () async {
    final saved = await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results,
    );
    final copyPath = saved.imagePath;

    await history.delete(saved.id);

    expect(await history.all(), isEmpty);
    expect(await File(copyPath).exists(), isFalse);
  });

  test('ordena de la más reciente a la más antigua', () async {
    final older = _image([9, 9, 9], 'vieja.jpg');

    await history.save(
      image: older,
      hash: HistoryService.hashOf(older.bytes),
      results: results,
      searchedAt: DateTime(2026, 1, 1),
    );
    final recent = await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results,
      searchedAt: DateTime(2026, 8, 26),
    );

    final all = await history.all();
    expect(all.map((e) => e.id).first, recent.id);
  });

  test('borrar todo deja el historial vacío y sin archivos', () async {
    await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results,
    );
    expect(await history.sizeInBytes(), greaterThan(0));

    await history.clear();

    expect(await history.all(), isEmpty);
    expect(await history.sizeInBytes(), 0);
  });

  test('guardar la misma imagen dos veces no la duplica', () async {
    // Con el guardado automático, repetir una búsqueda pasa por acá cada vez.
    final hash = HistoryService.hashOf(sample.bytes);
    final primera = await history.save(
      image: sample,
      hash: hash,
      results: results,
    );
    final segunda = await history.save(
      image: _image(sample.bytes, 'otro-nombre.jpg'),
      hash: hash,
      results: results,
    );

    expect(segunda.id, primera.id);
    expect(await history.all(), hasLength(1));
  });

  test('volver a buscar una imagen guardada actualiza su resultado', () async {
    // Es lo que pasa al elegir "Buscar de nuevo" sobre una imagen que ya
    // estaba en el historial: lo que vale es lo que acaba de responder la API.
    final hash = HistoryService.hashOf(sample.bytes);
    final primera = await history.save(
      image: sample,
      hash: hash,
      results: results,
      searchedAt: DateTime(2026, 1, 1),
    );

    await history.save(
      image: sample,
      hash: hash,
      results: const [
        TraceResult(
          filename: 'Otro_match_mejor.mkv',
          imageUrl: '',
          videoUrl: '',
          similarity: 0.99,
        ),
      ],
      searchedAt: DateTime(2026, 8, 26),
    );

    final all = await history.all();
    expect(all, hasLength(1));
    expect(all.single.id, primera.id);
    expect(all.single.best.filename, 'Otro_match_mejor.mkv');
    expect(all.single.searchedAt, DateTime(2026, 8, 26));
    // Y la copia de la imagen sigue siendo la misma, sin reescribirse.
    expect(all.single.imagePath, primera.imagePath);
    expect(await all.single.imageFile.exists(), isTrue);
  });

  test('el buscador filtra por título y por nombre de archivo', () async {
    final otra = _image([7, 7, 7], 'otra.jpg');
    await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results, // Bocchi_the_Rock_-_03.mkv
    );
    await history.save(
      image: otra,
      hash: HistoryService.hashOf(otra.bytes),
      results: const [
        TraceResult(
          filename: 'Kaguya-sama_-_05.mkv',
          imageUrl: '',
          videoUrl: '',
          similarity: 0.88,
        ),
      ],
    );

    expect(await history.search('bocchi'), hasLength(1));
    expect((await history.search('kaguya')).single.title,
        'Kaguya-sama_-_05.mkv');
    expect(await history.search('naruto'), isEmpty);
    // Sin nada escrito, el historial completo.
    expect(await history.search('  '), hasLength(2));
  });

  /// Las URLs de la miniatura y del clip caducan, así que lo que se quiere
  /// volver a ver tiene que bajarse al guardar.
  group('copias de la escena', () {
    const conEscena = [
      TraceResult(
        filename: 'Bocchi_the_Rock_-_03.mkv',
        imageUrl: 'https://api.trace.moe/image/abc',
        videoUrl: 'https://api.trace.moe/video/abc',
        similarity: 0.9431,
      ),
      TraceResult(
        filename: 'Otra_cosa.mkv',
        imageUrl: 'https://api.trace.moe/image/def',
        videoUrl: 'https://api.trace.moe/video/def',
        similarity: 0.51,
      ),
    ];

    final clip = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
    final mini = Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]);

    http.Response trace(http.Request request) {
      if (request.url.path.startsWith('/video/')) {
        return http.Response.bytes(clip, 200,
            headers: {'content-type': 'video/mp4'});
      }
      return http.Response.bytes(mini, 200,
          headers: {'content-type': 'image/jpeg'});
    }

    /// Lo que hay en la carpeta del historial, escenas incluidas, sin el
    /// índice.
    List<String> files() => Directory(
          '${root.path}${Platform.pathSeparator}historial',
        )
            .listSync(recursive: true)
            .whereType<File>()
            .map((f) => f.uri.pathSegments.last)
            .where((name) => !name.startsWith('index.json'))
            .toList();

    Future<SavedSearch> guardar(HistoryService service) => service.save(
          image: sample,
          hash: HistoryService.hashOf(sample.bytes),
          results: conEscena,
        );

    test('baja el clip de la principal y la miniatura de cada una', () async {
      final pedidas = <Uri>[];
      final service = HistoryService(
        client: MockClient((request) async {
          pedidas.add(request.url);
          return trace(request);
        }),
      );

      final saved = await guardar(service);
      final updated = await service.saveMedia(saved);

      expect(updated, isNotNull);
      expect(await updated!.localVideoOf(updated.best)!.readAsBytes(), clip);
      expect(await updated.localImageOf(updated.best)!.readAsBytes(), mini);
      expect(updated.localImageOf(updated.results[1]), isNotNull);
      // Sólo la principal muestra video: el de la otra no se baja.
      expect(updated.localVideoOf(updated.results[1]), isNull);
      // El clip se pide igual que se reproduce, en el tamaño grande.
      expect(pedidas, contains(Uri.parse('${conEscena[0].videoUrl}?size=l')));
      expect(pedidas, hasLength(3));

      // Y queda anotado en el índice, para cuando se abra días después.
      final reread = (await service.all()).single;
      expect(await reread.localVideoOf(reread.best)!.exists(), isTrue);
      expect(reread.missingMedia, isEmpty);

      // En la subcarpeta que queda fuera del respaldo de Android.
      expect(
        reread.localVideoOf(reread.best)!.parent.uri.pathSegments,
        contains('escenas'),
      );
      // Y cuenta en lo que Configuración dice que ocupa el historial.
      expect(
        await service.sizeInBytes(),
        greaterThanOrEqualTo(sample.bytes.length + clip.length),
      );
    });

    test('las copias que ya no están se quitan del índice', () async {
      // Es lo que deja restaurar un respaldo de Android: el índice vuelve,
      // la carpeta de escenas no.
      var caducado = false;
      final service = HistoryService(
        client: MockClient((request) async =>
            caducado ? http.Response('', 410) : trace(request)),
      );

      final saved = (await service.saveMedia(await guardar(service)))!;
      expect(saved.hasClip, isTrue);

      await Directory(
        '${root.path}${Platform.pathSeparator}historial'
        '${Platform.pathSeparator}escenas',
      ).delete(recursive: true);
      caducado = true;

      final pruned = await service.saveMedia(saved);
      expect(pruned, isNotNull);
      expect(pruned!.hasClip, isFalse);
      expect(pruned.media, isEmpty);
      expect((await service.all()).single.hasClip, isFalse);
    });

    test('si las URLs ya caducaron no queda nada a medias', () async {
      final service = HistoryService(
        client: MockClient((_) async => http.Response(
              'Preview link has expired',
              410,
              headers: {'content-type': 'text/plain'},
            )),
      );

      final saved = await guardar(service);
      expect(await service.saveMedia(saved), isNull);

      expect((await service.all()).single.media, isEmpty);
      // Sólo la imagen buscada.
      expect(files(), hasLength(1));
    });

    test('una respuesta que no es imagen ni video se descarta', () async {
      final service = HistoryService(
        client: MockClient((_) async => http.Response(
              '<html>error</html>',
              200,
              headers: {'content-type': 'text/html'},
            )),
      );

      final saved = await guardar(service);
      expect(await service.saveMedia(saved), isNull);
      expect(files(), hasLength(1));
    });

    test('lo que no llegó se reintenta y lo que llegó no', () async {
      var clipCaducado = true;
      final pedidas = <Uri>[];
      final service = HistoryService(
        client: MockClient((request) async {
          pedidas.add(request.url);
          if (request.url.path.startsWith('/video/') && clipCaducado) {
            return http.Response('', 503);
          }
          return trace(request);
        }),
      );

      final saved = await guardar(service);
      final primera = await service.saveMedia(saved);
      expect(primera!.localImageOf(primera.best), isNotNull);
      expect(primera.localVideoOf(primera.best), isNull);

      clipCaducado = false;
      pedidas.clear();
      final segunda = await service.saveMedia(primera);

      expect(pedidas, hasLength(1));
      expect(pedidas.single.path, '/video/abc');
      expect(segunda!.localVideoOf(segunda.best), isNotNull);
    });

    test('borrar la entrada borra también el clip y las miniaturas', () async {
      final service = HistoryService(client: MockClient((r) async => trace(r)));

      final saved = await service.saveMedia(await guardar(service));
      expect(files(), hasLength(4)); // imagen + clip + dos miniaturas

      await service.delete(saved!.id);
      expect(files(), isEmpty);
    });

    test('si se borra mientras se baja, lo bajado no queda suelto', () async {
      final respuesta = Completer<void>();
      final service = HistoryService(
        client: MockClient((request) async {
          await respuesta.future;
          return trace(request);
        }),
      );

      final saved = await guardar(service);
      final descarga = service.saveMedia(saved);

      // Se quita del historial con la descarga a medio camino.
      await service.delete(saved.id);
      respuesta.complete();

      expect(await descarga, isNull);
      expect(await service.all(), isEmpty);
      expect(files(), isEmpty);
    });

    test('volver a buscar descarta las copias del resultado viejo', () async {
      final service = HistoryService(client: MockClient((r) async => trace(r)));

      final saved = await service.saveMedia(await guardar(service));
      final clipViejo = saved!.localVideoOf(saved.best)!;

      // Las URLs nuevas llevan otro token: las copias de antes ya no son de
      // este resultado.
      final nueva = await service.save(
        image: sample,
        hash: HistoryService.hashOf(sample.bytes),
        results: const [
          TraceResult(
            filename: 'Bocchi_the_Rock_-_03.mkv',
            imageUrl: 'https://api.trace.moe/image/xyz',
            videoUrl: 'https://api.trace.moe/video/xyz',
            similarity: 0.95,
          ),
        ],
      );

      expect(nueva.media, isEmpty);
      expect(await clipViejo.exists(), isFalse);
      expect(nueva.missingMedia, hasLength(2));
      expect(files(), hasLength(1)); // la imagen buscada sigue
    });

    test('borrar todo con una descarga en curso no deja archivos', () async {
      final respuesta = Completer<void>();
      final service = HistoryService(
        client: MockClient((request) async {
          await respuesta.future;
          return trace(request);
        }),
      );

      final saved = await guardar(service);
      final descarga = service.saveMedia(saved);

      await HistoryService().clear();
      respuesta.complete();

      expect(await descarga, isNull);
      expect(await service.all(), isEmpty);
      expect(files(), isEmpty);
    });
  });

  group('nota', () {
    test('se guarda y se lee', () async {
      final saved = await history.save(
        image: sample,
        hash: HistoryService.hashOf(sample.bytes),
        results: results,
      );

      final updated =
          await history.setNote(saved.id, '  La canción del ending  ');

      // Sin los espacios sobrantes del teclado.
      expect(updated!.note, 'La canción del ending');
      expect((await history.all()).single.note, 'La canción del ending');
      expect(await history.search('ending'), hasLength(1));
    });

    test('sobre una entrada que ya no está no hace nada', () async {
      expect(await history.setNote('no-existe', 'algo'), isNull);
      expect(await history.all(), isEmpty);
    });

    test('volver a buscar la misma imagen no borra la nota', () async {
      // El resultado se reemplaza por el nuevo; el motivo por el que se
      // guardó sigue siendo el mismo.
      final hash = HistoryService.hashOf(sample.bytes);
      final saved =
          await history.save(image: sample, hash: hash, results: results);
      await history.setNote(saved.id, 'Para Cami');

      final again =
          await history.save(image: sample, hash: hash, results: results);

      expect(again.note, 'Para Cami');
    });
  });

  test('un índice corrupto no rompe la pantalla', () async {
    await history.save(
      image: sample,
      hash: HistoryService.hashOf(sample.bytes),
      results: results,
    );

    final index = File(
      '${root.path}${Platform.pathSeparator}historial'
      '${Platform.pathSeparator}index.json',
    );
    await index.writeAsString('{ esto no es json válido');

    expect(await history.all(), isEmpty);
  });
}
