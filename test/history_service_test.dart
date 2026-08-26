import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

void main() {
  late Directory root;
  late File sample;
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

    sample = File('${root.path}${Platform.pathSeparator}elegida.jpg');
    await sample.writeAsBytes(List<int>.generate(2048, (i) => i % 256));
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  test('el historial arranca vacío', () async {
    expect(await history.all(), isEmpty);
  });

  test('guardar copia la imagen y deja la entrada legible', () async {
    final hash = await HistoryService.hashOf(sample);
    final saved = await history.save(
      image: sample,
      hash: hash,
      results: results,
    );

    // La copia es un archivo distinto del original: el que devuelve
    // image_picker vive en un temporal que el sistema puede borrar.
    expect(saved.imagePath, isNot(sample.path));
    expect(await saved.imageFile.exists(), isTrue);
    expect(await saved.imageFile.length(), await sample.length());

    final all = await history.all();
    expect(all, hasLength(1));
    expect(all.single.id, saved.id);
    expect(all.single.best.filename, 'Bocchi_the_Rock_-_03.mkv');
    expect(await all.single.imageFile.exists(), isTrue);
  });

  test('reconoce una imagen ya buscada por su hash', () async {
    final hash = await HistoryService.hashOf(sample);
    await history.save(image: sample, hash: hash, results: results);

    // Otro archivo, mismo contenido: es la misma imagen.
    final copy = await sample.copy('${root.path}${Platform.pathSeparator}otra.jpg');
    expect(await HistoryService.hashOf(copy), hash);
    expect(await history.findByHash(hash), isNotNull);

    // Contenido distinto: no debe encontrarla.
    final different = File('${root.path}${Platform.pathSeparator}distinta.jpg');
    await different.writeAsBytes([1, 2, 3]);
    final otherHash = await HistoryService.hashOf(different);
    expect(await history.findByHash(otherHash), isNull);
  });

  test('borrar quita la entrada y su imagen', () async {
    final saved = await history.save(
      image: sample,
      hash: await HistoryService.hashOf(sample),
      results: results,
    );
    final copyPath = saved.imagePath;

    await history.delete(saved.id);

    expect(await history.all(), isEmpty);
    expect(await File(copyPath).exists(), isFalse);
  });

  test('ordena de la más reciente a la más antigua', () async {
    final older = File('${root.path}${Platform.pathSeparator}vieja.jpg');
    await older.writeAsBytes([9, 9, 9]);

    await history.save(
      image: older,
      hash: await HistoryService.hashOf(older),
      results: results,
      searchedAt: DateTime(2026, 1, 1),
    );
    final recent = await history.save(
      image: sample,
      hash: await HistoryService.hashOf(sample),
      results: results,
      searchedAt: DateTime(2026, 8, 26),
    );

    final all = await history.all();
    expect(all.map((e) => e.id).first, recent.id);
  });

  test('borrar todo deja el historial vacío y sin archivos', () async {
    await history.save(
      image: sample,
      hash: await HistoryService.hashOf(sample),
      results: results,
    );
    expect(await history.sizeInBytes(), greaterThan(0));

    await history.clear();

    expect(await history.all(), isEmpty);
    expect(await history.sizeInBytes(), 0);
  });

  test('un índice corrupto no rompe la pantalla', () async {
    await history.save(
      image: sample,
      hash: await HistoryService.hashOf(sample),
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
