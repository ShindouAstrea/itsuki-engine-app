import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/models/anilist_info.dart';
import 'package:itsukiengine/models/trace_result.dart';

/// Un resultado tal como lo devuelve trace.moe con `anilistInfo`, recortado a
/// los campos que la app mira. La forma sale de una respuesta real de la API
/// (https://api.trace.moe/search?anilistInfo&url=…), no de la documentación:
/// el objeto `anilist` trae bastante más de lo que está documentado, y lo que
/// importa es que lo que se lee esté donde se lo espera.
Map<String, dynamic> get _respuestaReal => jsonDecode('''
{
  "anilist": {
    "id": 21034,
    "type": "ANIME",
    "idMal": 29787,
    "title": {
      "native": "ご注文はうさぎですか？？",
      "romaji": "Gochuumon wa Usagi desu ka??",
      "chinese": "請問您今天要來點兔子嗎？？",
      "english": "Is the Order a Rabbit?? Season 2"
    },
    "format": "TV",
    "genres": ["Slice of Life"],
    "season": "FALL",
    "status": "FINISHED",
    "isAdult": false,
    "siteUrl": "https://anilist.co/anime/21034",
    "episodes": 12,
    "synonyms": ["Gochiusa 2", "ごちうさ 2"],
    "seasonYear": 2015,
    "coverImage": {
      "color": "#f1d6ae",
      "large": "https://s4.anilist.co/cover/large/bx21034.jpg",
      "medium": "https://s4.anilist.co/cover/small/bx21034.jpg"
    }
  },
  "filename": "Gochuumon wa Usagi Desuka 2 - 01 (BD 1280x720 x264 AAC).mp4",
  "episode": 1,
  "from": 272.1886,
  "to": 282.6574,
  "similarity": 0.9922267343483719,
  "video": "https://api.trace.moe/video/gYmhM86TErnddXoC27htHOI",
  "image": "https://api.trace.moe/image/gYmhM86TErnddXoC27htHOI"
}
''') as Map<String, dynamic>;

void main() {
  group('AnilistInfo', () {
    test('lee la respuesta de la API', () {
      final anime = AnilistInfo.fromJson(_respuestaReal['anilist'])!;

      expect(anime.id, 21034);
      expect(anime.idMal, 29787);
      expect(anime.romajiTitle, 'Gochuumon wa Usagi desu ka??');
      expect(anime.englishTitle, 'Is the Order a Rabbit?? Season 2');
      expect(anime.nativeTitle, 'ご注文はうさぎですか？？');
      expect(anime.synonyms, ['Gochiusa 2', 'ごちうさ 2']);
      expect(anime.isAdult, isFalse);
      expect(anime.episodes, 12);
      expect(anime.seasonYear, 2015);
      expect(anime.genres, ['Slice of Life']);
      // El mediano y no el extraLarge: se muestra a 56px de ancho.
      expect(anime.coverImageUrl, endsWith('small/bx21034.jpg'));
    });

    test('el título principal es el romaji, y el inglés queda de apoyo', () {
      final anime = AnilistInfo.fromJson(_respuestaReal['anilist'])!;

      expect(anime.displayTitle, 'Gochuumon wa Usagi desu ka??');
      expect(anime.secondaryTitle, 'Is the Order a Rabbit?? Season 2');
    });

    test('sin romaji cae al inglés, y sin inglés al japonés', () {
      const soloIngles = {
        'id': 1,
        'title': {'romaji': null, 'english': 'Cowboy Bebop', 'native': 'x'},
      };
      expect(AnilistInfo.fromJson(soloIngles)!.displayTitle, 'Cowboy Bebop');

      const soloNativo = {
        'id': 1,
        'title': {'native': '君の名は。'},
      };
      final anime = AnilistInfo.fromJson(soloNativo)!;
      expect(anime.displayTitle, '君の名は。');
      // Y no se repite abajo lo mismo que ya está arriba.
      expect(anime.secondaryTitle, isNull);
    });

    test('sin id no hay AnilistInfo', () {
      // Sin id no hay a qué enlazar, y el resto de los campos no alcanzan para
      // identificar la serie.
      expect(AnilistInfo.fromJson(const {'title': {'romaji': 'x'}}), isNull);
      expect(AnilistInfo.fromJson(null), isNull);
      expect(AnilistInfo.fromJson('no es un mapa'), isNull);
    });

    test('arma los enlaces a AniList y a MyAnimeList', () {
      final anime = AnilistInfo.fromJson(_respuestaReal['anilist'])!;

      expect(anime.anilistUrl.toString(), 'https://anilist.co/anime/21034');
      expect(anime.malUrl.toString(), 'https://myanimelist.net/anime/29787');

      // Hay títulos que no están en MyAnimeList: ahí el botón no se ofrece.
      const sinMal = {'id': 5, 'idMal': null};
      expect(AnilistInfo.fromJson(sinMal)!.malUrl, isNull);
    });

    test('la línea de contexto junta formato, año y episodios', () {
      final anime = AnilistInfo.fromJson(_respuestaReal['anilist'])!;
      expect(anime.subtitle, 'TV · 2015 · 12 episodios');

      // Con un solo episodio, en singular; sin datos, no hay línea.
      const pelicula = {'id': 1, 'format': 'MOVIE', 'episodes': 1};
      expect(AnilistInfo.fromJson(pelicula)!.subtitle, 'Película · 1 episodio');
      expect(AnilistInfo.fromJson(const {'id': 1})!.subtitle, isNull);
    });

    test('sobrevive a la ida y vuelta al historial', () {
      final original = AnilistInfo.fromJson(_respuestaReal['anilist'])!;
      final guardado = AnilistInfo.fromJson(
        jsonDecode(jsonEncode(original.toJson())),
      )!;

      expect(guardado.id, original.id);
      expect(guardado.idMal, original.idMal);
      expect(guardado.displayTitle, original.displayTitle);
      expect(guardado.secondaryTitle, original.secondaryTitle);
      expect(guardado.synonyms, original.synonyms);
      expect(guardado.subtitle, original.subtitle);
      expect(guardado.coverImageUrl, original.coverImageUrl);
    });
  });

  group('TraceResult con datos de AniList', () {
    test('el título del resultado es el del anime, no el del archivo', () {
      final result = TraceResult.fromJson(_respuestaReal);

      expect(result.title, 'Gochuumon wa Usagi desu ka??');
      // El nombre del release sigue estando: dice el grupo y la calidad.
      expect(result.filename, startsWith('Gochuumon wa Usagi Desuka 2 - 01'));
    });

    test('sin datos de AniList el título sigue siendo el nombre del archivo',
        () {
      // Es el caso de las entradas guardadas antes de que la app pidiera
      // anilistInfo: el historial las tiene que seguir mostrando.
      const vieja = {
        'filename': 'Bocchi_the_Rock_-_03.mkv',
        'image': '',
        'video': '',
        'similarity': 0.94,
      };
      final result = TraceResult.fromJson(vieja);

      expect(result.anilist, isNull);
      expect(result.title, 'Bocchi_the_Rock_-_03.mkv');
      expect(result.isAdult, isFalse);
    });

    test('el clip de la escena se pide en el tamaño grande', () {
      final result = TraceResult.fromJson(_respuestaReal);
      expect(
        result.previewVideoUri.toString(),
        'https://api.trace.moe/video/gYmhM86TErnddXoC27htHOI?size=l',
      );
    });

    test('sin video no hay clip que reproducir', () {
      // Pasa con las coincidencias sin preview y con el historial viejo.
      const sinVideo = {'filename': 'x.mkv', 'video': '', 'similarity': 0.5};
      expect(TraceResult.fromJson(sinVideo).previewVideoUri, isNull);

      const rota = {'filename': 'x.mkv', 'video': 'no-es-una-url'};
      expect(TraceResult.fromJson(rota).previewVideoUri, isNull);
    });

    test('sobrevive a la ida y vuelta al historial', () {
      final original = TraceResult.fromJson(_respuestaReal);
      final guardado = TraceResult.fromJson(
        jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
      );

      expect(guardado.title, original.title);
      expect(guardado.filename, original.filename);
      expect(guardado.similarity, original.similarity);
      expect(guardado.episode, original.episode);
      expect(guardado.timestamp, original.timestamp);
      expect(guardado.anilist?.id, original.anilist?.id);
    });
  });
}
