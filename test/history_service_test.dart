import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/models/picked_image.dart';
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
