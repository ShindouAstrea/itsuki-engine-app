import 'dart:typed_data';


import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:itsukiengine/models/anilist_info.dart';
import 'package:itsukiengine/models/picked_image.dart';
import 'package:itsukiengine/models/saved_search.dart';
import 'package:itsukiengine/models/trace_result.dart';
import 'package:itsukiengine/screens/home_screen.dart';
import 'package:itsukiengine/screens/more_results_screen.dart';
import 'package:itsukiengine/screens/response_screen.dart';
import 'package:itsukiengine/theme.dart';

/// Estas pruebas existen porque no hay forma de mirar la app en un dispositivo
/// desde acá. Renderizan cada pantalla en tamaños chicos: si algo se sale del
/// ancho, `flutter_test` convierte el "RenderFlex overflowed" en un fallo.
///
/// El cuadro selector del Inicio era un `SizedBox` fijo de 350x350 y con el
/// padding pedía 382px, así que en 360dp se desbordaba. Esto lo habría cazado.
void main() {
  const results = [
    TraceResult(
      filename: 'Bocchi_the_Rock_-_03_[1080p].mkv',
      imageUrl: 'https://trace.moe/image.jpg',
      videoUrl: 'https://trace.moe/video.mp4',
      similarity: 0.9431,
      episode: '3',
      from: 184,
      to: 190,
    ),
    TraceResult(
      filename: 'Un_nombre_de_archivo_bastante_largo_para_ver_si_corta_bien.mkv',
      imageUrl: 'https://trace.moe/otra.jpg',
      videoUrl: '',
      similarity: 0.8123,
      episode: '12',
      from: 61,
      to: 65,
    ),
    TraceResult(
      filename: 'Coincidencia_mala.mkv',
      imageUrl: '',
      videoUrl: '',
      similarity: 0.42,
    ),
  ];

  /// Tamaños reales: un teléfono chico de gama baja y uno estándar.
  const sizes = <String, Size>{
    '320x568': Size(320, 568),
    '360x640': Size(360, 640),
    '412x915': Size(412, 915),
  };

  Widget wrap(Widget child, {Brightness brightness = Brightness.light}) {
    return MaterialApp(
      theme: buildAppTheme(brightness: brightness),
      home: child,
    );
  }

  Future<void> pumpAt(
    WidgetTester tester,
    Widget widget,
    Size size,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pump(); // deja resolver los placeholders de imagen
  }

  for (final entry in sizes.entries) {
    final label = entry.key;
    final size = entry.value;

    testWidgets('Inicio entra en $label', (tester) async {
      await pumpAt(tester, wrap(const HomeScreen()), size);

      expect(find.text('Toca para elegir una imagen'), findsOneWidget);
      // Sin imagen elegida el botón tiene que estar deshabilitado.
      final button = tester.widget<ElevatedButton>(
        find.byType(ElevatedButton),
      );
      expect(button.onPressed, isNull);
    });

    testWidgets('Resultado entra en $label', (tester) async {
      await pumpAt(
        tester,
        wrap(
          ResponseScreen(
            results: results,
            source: _blankImage(),
            imageHash: 'abc',
          ),
        ),
        size,
      );

      expect(find.text('94.31%'), findsOneWidget);
      expect(find.text('Coincidencia muy probable'), findsOneWidget);
      expect(find.text('Ver otras 2 coincidencias'), findsOneWidget);
      expect(find.text('3'), findsOneWidget); // episodio
      expect(find.text('03:04'), findsOneWidget); // minuto
    });

    testWidgets('Más resultados entra en $label', (tester) async {
      await pumpAt(
        tester,
        wrap(MoreResultsScreen(results: results.skip(1).toList())),
        size,
      );

      expect(find.byType(Card), findsNWidgets(2));
      expect(find.text('81.2%'), findsOneWidget);
    });
  }

  /// Con los datos de AniList el resultado deja de encabezarse con el nombre
  /// del archivo del release y pasa a mostrar el título de la serie.
  const conAnime = TraceResult(
    filename: '[SubsPlease] Bocchi the Rock! - 03 (1080p) [A1B2C3].mkv',
    imageUrl: 'https://trace.moe/image.jpg',
    videoUrl: 'https://trace.moe/video.mp4',
    similarity: 0.9431,
    episode: '3',
    from: 184,
    to: 190,
    anilist: AnilistInfo(
      id: 130003,
      idMal: 47917,
      romajiTitle: 'Bocchi the Rock!',
      englishTitle: 'BOCCHI THE ROCK!',
      format: 'TV',
      seasonYear: 2022,
      episodes: 12,
      coverImageUrl: 'https://s4.anilist.co/cover.jpg',
    ),
  );

  for (final entry in sizes.entries) {
    testWidgets('Resultado con datos de AniList entra en ${entry.key}',
        (tester) async {
      await pumpAt(
        tester,
        wrap(
          ResponseScreen(
            results: const [conAnime],
            source: _blankImage(),
            imageHash: 'abc',
          ),
        ),
        entry.value,
      );

      expect(find.text('Bocchi the Rock!'), findsOneWidget);
      expect(find.text('TV · 2022 · 12 episodios'), findsOneWidget);
      // El nombre del release sigue estando, como dato secundario.
      expect(find.text('Nombre del archivo'), findsOneWidget);
      // Y desde acá se sale a los dos sitios donde seguir la serie.
      expect(find.text('AniList'), findsOneWidget);
      expect(find.text('MyAnimeList'), findsOneWidget);
    });
  }

  testWidgets('sin idMal no se ofrece el botón de MyAnimeList', (tester) async {
    await pumpAt(
      tester,
      wrap(
        ResponseScreen(
          results: const [
            TraceResult(
              filename: 'x.mkv',
              imageUrl: '',
              videoUrl: '',
              similarity: 0.9,
              anilist: AnilistInfo(id: 1, romajiTitle: 'Sólo en AniList'),
            ),
          ],
          source: _blankImage(),
          imageHash: 'abc',
        ),
      ),
      const Size(360, 640),
    );

    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MyAnimeList'), findsNothing);
  });

  testWidgets('el contenido +18 se avisa en el resultado', (tester) async {
    await pumpAt(
      tester,
      wrap(
        ResponseScreen(
          results: const [
            TraceResult(
              filename: 'x.mkv',
              imageUrl: '',
              videoUrl: '',
              similarity: 0.9,
              anilist: AnilistInfo(id: 1, romajiTitle: 'Serie', isAdult: true),
            ),
          ],
          source: _blankImage(),
          imageHash: 'abc',
        ),
      ),
      const Size(360, 640),
    );

    // Llega hasta acá con el filtro apagado; con el filtro puesto, la API ni
    // devuelve el resultado (ver trace_moe_api_test).
    expect(find.text('Contenido +18'), findsOneWidget);
  });

  testWidgets('la nota se ofrece en el resultado', (tester) async {
    await pumpAt(
      tester,
      wrap(
        ResponseScreen(
          results: results,
          source: _blankImage(),
          imageHash: 'abc',
        ),
      ),
      const Size(320, 568),
    );

    expect(find.text('Agregar una nota'), findsOneWidget);
    expect(find.text('¿Por qué guardas esta búsqueda?'), findsOneWidget);
  });

  testWidgets('una búsqueda guardada muestra su nota', (tester) async {
    // Resultados sin URLs: así la pantalla no intenta bajar la escena.
    const sinUrls = [
      TraceResult(
        filename: 'x.mkv',
        imageUrl: '',
        videoUrl: '',
        similarity: 0.95,
      ),
    ];
    await pumpAt(
      tester,
      wrap(
        ResponseScreen(
          results: sinUrls,
          source: _blankImage(),
          imageHash: 'abc',
          saved: SavedSearch(
            id: 'x',
            searchedAt: DateTime(2026, 12, 10),
            imagePath: '/no/existe.jpg',
            imageHash: 'abc',
            results: sinUrls,
            note: 'La canción del ending, para recomendársela a alguien que '
                'no conoce la serie y le gusta el rock',
          ),
        ),
      ),
      const Size(320, 568),
    );

    expect(
      find.textContaining('La canción del ending'),
      findsOneWidget,
    );
    expect(find.text('Agregar una nota'), findsNothing);
  });

  testWidgets('el veredicto cambia con el porcentaje', (tester) async {
    for (final (similarity, verdict) in [
      (0.95, 'Coincidencia muy probable'),
      (0.85, 'Coincidencia dudosa'),
      (0.42, 'Coincidencia poco confiable'),
    ]) {
      await pumpAt(
        tester,
        wrap(
          ResponseScreen(
            results: [
              TraceResult(
                filename: 'x.mkv',
                imageUrl: '',
                videoUrl: '',
                similarity: similarity,
              ),
            ],
            source: _blankImage(),
            imageHash: 'abc',
          ),
        ),
        const Size(360, 640),
      );
      expect(find.text(verdict), findsOneWidget);
    }
  });

  testWidgets('el tema oscuro también renderiza', (tester) async {
    await pumpAt(
      tester,
      wrap(
        ResponseScreen(
          results: results,
          source: _blankImage(),
          imageHash: 'abc',
        ),
        brightness: Brightness.dark,
      ),
      const Size(360, 640),
    );

    expect(find.text('94.31%'), findsOneWidget);

    // Las otras dos pantallas que no tocan disco ni red, también en oscuro:
    // así ninguna queda sin pasar por el tema alternativo.
    await pumpAt(
      tester,
      wrap(const HomeScreen(), brightness: Brightness.dark),
      const Size(360, 640),
    );
    expect(find.text('Toca para elegir una imagen'), findsOneWidget);

    await pumpAt(
      tester,
      wrap(
        MoreResultsScreen(results: results.skip(1).toList()),
        brightness: Brightness.dark,
      ),
      const Size(360, 640),
    );
    expect(find.text('81.2%'), findsOneWidget);
  });
}

/// Una imagen mínima para las pantallas que muestran "tu imagen". No hace
/// falta que decodifique: `Image.memory` cae al `errorBuilder` y ahí se dibuja
/// el placeholder, que es justo lo que hay que poder renderizar sin romperse.
PickedImage _blankImage() =>
    PickedImage(bytes: Uint8List.fromList([0, 1, 2, 3]), name: 'prueba.jpg');
