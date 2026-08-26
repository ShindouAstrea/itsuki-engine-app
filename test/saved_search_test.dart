import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/models/saved_search.dart';
import 'package:itsukiengine/models/trace_result.dart';

/// El historial se guarda como JSON en disco, así que lo que importa es que lo
/// escrito se pueda volver a leer igual — incluida la ruta de la imagen, que se
/// persiste como nombre de archivo y se rearma contra la carpeta del historial.
void main() {
  final entry = SavedSearch(
    id: 'abc-123',
    searchedAt: DateTime(2026, 8, 26, 15, 4),
    imagePath: '/datos/historial/abc-123.jpg',
    imageHash: 'deadbeef',
    results: const [
      TraceResult(
        filename: 'Bocchi_the_Rock_-_03.mkv',
        imageUrl: 'https://trace.moe/image.jpg',
        videoUrl: 'https://trace.moe/video.mp4',
        similarity: 0.9431,
        episode: '3',
        from: 184.0,
        to: 190.0,
      ),
      TraceResult(
        filename: 'Otra_cosa.mkv',
        imageUrl: '',
        videoUrl: '',
        similarity: 0.51,
      ),
    ],
  );

  test('sobrevive la ida y vuelta a JSON', () {
    final restored = SavedSearch.fromJson(
      jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>,
      directory: '/otra/ruta/historial',
    );

    expect(restored.id, entry.id);
    expect(restored.searchedAt, entry.searchedAt);
    expect(restored.imageHash, entry.imageHash);
    expect(restored.results.length, 2);
    expect(restored.best.filename, 'Bocchi_the_Rock_-_03.mkv');
    expect(restored.best.similarityPercent, '94.31');
    expect(restored.best.episode, '3');
    expect(restored.best.timestamp, '03:04');
  });

  test('la ruta de la imagen se rearma contra la carpeta que se le pase', () {
    // En iOS el contenedor de la app cambia de UUID entre instalaciones: si la
    // ruta absoluta se guardara tal cual, el historial quedaría sin imágenes.
    final restored = SavedSearch.fromJson(
      entry.toJson(),
      directory: '/contenedor-nuevo/historial',
    );

    expect(
      restored.imagePath,
      '/contenedor-nuevo/historial${Platform.pathSeparator}abc-123.jpg',
    );
    expect(restored.imageFileName, 'abc-123.jpg');
  });

  test('no se pierden campos opcionales ausentes', () {
    final restored = SavedSearch.fromJson(
      jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>,
      directory: '/datos/historial',
    );

    final second = restored.results[1];
    expect(second.episode, isNull);
    expect(second.timestamp, isNull);
    expect(second.similarityPercent, '51.00');
  });
}
