import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/models/anilist_info.dart';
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

  /// Las copias de la miniatura y del clip, que es lo que queda cuando las URLs
  /// de trace.moe ya caducaron.
  group('copias de la escena', () {
    final best = entry.results.first;
    final conCopias = entry.copyWith(
      media: {
        best.videoUrl: '/datos/historial/abc-123-clip.mp4',
        best.imageUrl: '/datos/historial/abc-123-mini.jpg',
      },
    );

    test('sobreviven la ida y vuelta, con la ruta rearmada', () {
      final json = jsonDecode(jsonEncode(conCopias.toJson()))
          as Map<String, dynamic>;

      // En disco va sólo el nombre del archivo, igual que con la imagen.
      expect(
        (json['media'] as Map<String, dynamic>)[best.videoUrl],
        'abc-123-clip.mp4',
      );

      final restored =
          SavedSearch.fromJson(json, directory: '/contenedor-nuevo/historial');
      // En su subcarpeta, que es la que queda fuera del respaldo de Android.
      final sep = Platform.pathSeparator;
      final escenas = '/contenedor-nuevo/historial${sep}escenas$sep';
      expect(
        restored.localVideoOf(restored.best)!.path,
        '${escenas}abc-123-clip.mp4',
      );
      expect(
        restored.localImageOf(restored.best)!.path,
        '${escenas}abc-123-mini.jpg',
      );
      expect(restored.hasClip, isTrue);
    });

    test('una entrada de antes de guardar clips se lee sin copias', () {
      final json = jsonDecode(jsonEncode(entry.toJson())) as Map<String, dynamic>
        ..remove('media');

      final restored = SavedSearch.fromJson(json, directory: '/datos');
      expect(restored.media, isEmpty);
      expect(restored.localVideoOf(restored.best), isNull);
    });

    test('falta el clip de la principal y las miniaturas con URL', () {
      final missing = entry.missingMedia;

      // El clip se pide igual que se reproduce: tamaño grande y con audio.
      expect(missing[best.videoUrl].toString(),
          'https://trace.moe/video.mp4?size=l');
      expect(missing[best.imageUrl].toString(), 'https://trace.moe/image.jpg');
      // La segunda coincidencia no trae URLs: no hay nada que bajar de ella.
      expect(missing, hasLength(2));
    });

    test('lo que ya está bajado no vuelve a pedirse', () {
      expect(conCopias.missingMedia, isEmpty);
    });

    test('una URL vacía nunca tiene copia', () {
      final second = conCopias.results[1];
      expect(conCopias.localImageOf(second), isNull);
      expect(conCopias.localVideoOf(second), isNull);
      expect(entry.hasClip, isFalse);
    });
  });

  group('nota', () {
    test('sobrevive la ida y vuelta', () {
      final conNota = entry.copyWith(note: 'La canción del ending');
      final restored = SavedSearch.fromJson(
        jsonDecode(jsonEncode(conNota.toJson())) as Map<String, dynamic>,
        directory: '/datos/historial',
      );

      expect(restored.note, 'La canción del ending');
    });

    test('una entrada de antes de las notas se lee sin nota', () {
      final json = entry.toJson()..remove('note');
      expect(SavedSearch.fromJson(json, directory: '/datos').note, '');
    });

    test('el buscador también mira la nota', () {
      final conNota = entry.copyWith(note: 'Recomendársela a Cami');

      expect(conNota.matches('cami'), isTrue);
      expect(conNota.matches('recomendarsela'), isTrue); // sin tilde
      expect(entry.matches('cami'), isFalse);
    });
  });

  /// Lo que teclea el usuario en el buscador del historial.
  group('buscar en el historial', () {
    SavedSearch conAnime({
      required String romaji,
      String? english,
      List<String> synonyms = const [],
      String filename = 'archivo.mkv',
      String otroFilename = 'otra_cosa.mkv',
    }) {
      return SavedSearch(
        id: 'x',
        searchedAt: DateTime(2026, 8, 26),
        imagePath: '/h/x.jpg',
        imageHash: 'abc',
        results: [
          TraceResult(
            filename: filename,
            imageUrl: '',
            videoUrl: '',
            similarity: 0.9,
            anilist: AnilistInfo.fromJson({
              'id': 1,
              'title': {'romaji': romaji, 'english': english},
              'synonyms': synonyms,
            }),
          ),
          TraceResult(
            filename: otroFilename,
            imageUrl: '',
            videoUrl: '',
            similarity: 0.4,
          ),
        ],
      );
    }

    test('encuentra por título, sin importar mayúsculas', () {
      final saved = conAnime(romaji: 'Bocchi the Rock!');

      expect(saved.matches('bocchi'), isTrue);
      expect(saved.matches('ROCK'), isTrue);
      expect(saved.matches('naruto'), isFalse);
    });

    test('el buscador vacío no filtra nada', () {
      expect(conAnime(romaji: 'x').matches(''), isTrue);
      expect(conAnime(romaji: 'x').matches('   '), isTrue);
    });

    test('la puntuación no hace fallar la búsqueda', () {
      // "Re:ZERO" y "Re Zero" son la misma serie escrita de dos maneras, y
      // nadie va a teclear los dos puntos.
      final saved = conAnime(romaji: 'Re:ZERO -Starting Life in Another World-');

      expect(saved.matches('rezero'), isTrue);
      expect(saved.matches('re zero'), isTrue);
      expect(saved.matches('starting life'), isTrue);
    });

    test('las tildes no hacen falta', () {
      final saved = conAnime(romaji: 'Pokémon', english: 'Pokemon');

      expect(saved.matches('pokemon'), isTrue);
      expect(saved.matches('pokémon'), isTrue);
    });

    test('encuentra por título alternativo y por título en inglés', () {
      final saved = conAnime(
        romaji: 'Gochuumon wa Usagi desu ka??',
        english: 'Is the Order a Rabbit?',
        synonyms: ['Gochiusa'],
      );

      expect(saved.matches('gochiusa'), isTrue);
      expect(saved.matches('order a rabbit'), isTrue);
    });

    test('encuentra por el nombre del archivo', () {
      // Es lo único que tienen las búsquedas guardadas antes de que la app
      // pidiera los datos de AniList.
      final saved = conAnime(romaji: 'Serie', filename: '[Judas] Kaguya 05.mkv');

      expect(saved.matches('judas'), isTrue);
      expect(saved.matches('kaguya'), isTrue);
    });

    test('también mira las coincidencias que no eran la principal', () {
      // Si el resultado bueno era el tercero de la lista, buscarlo por su
      // nombre tiene que encontrar igual la entrada donde está.
      final saved = conAnime(romaji: 'La principal', otroFilename: 'Chainsaw');

      expect(saved.matches('chainsaw'), isTrue);
    });
  });
}
