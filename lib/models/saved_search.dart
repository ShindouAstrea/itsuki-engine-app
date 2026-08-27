import 'dart:io';

import 'trace_result.dart';

/// Una búsqueda guardada en el historial local.
///
/// Guarda la imagen que se buscó (una copia dentro de la carpeta de datos de
/// la app, porque la que devuelve image_picker vive en un temporal que el
/// sistema borra) junto con la respuesta completa de trace.moe, para poder
/// volver a abrirla sin gastar otra consulta.
class SavedSearch {
  const SavedSearch({
    required this.id,
    required this.searchedAt,
    required this.imagePath,
    required this.imageHash,
    required this.results,
  });

  final String id;
  final DateTime searchedAt;

  /// Ruta absoluta de la copia local de la imagen buscada. No se persiste tal
  /// cual: en iOS el contenedor de la app cambia de UUID entre instalaciones,
  /// así que en disco sólo va el nombre del archivo y la ruta se rearma al
  /// leer (ver [fromJson]).
  final String imagePath;

  /// SHA-256 del contenido de la imagen. Es lo que permite reconocer que una
  /// imagen ya se buscó antes.
  final String imageHash;

  final List<TraceResult> results;

  /// La coincidencia más alta, que es la que se muestra como resultado.
  TraceResult get best => results.first;

  /// Con qué se lista esta entrada: el título del anime, o el nombre del
  /// archivo si la búsqueda es anterior a que la app pidiera los datos de
  /// AniList.
  String get title => best.title;

  File get imageFile => File(imagePath);

  /// Se parte por ambos separadores: la ruta se arma en Android/iOS (`/`) pero
  /// los tests corren en el escritorio, donde Platform.pathSeparator es otro.
  String get imageFileName => imagePath.split(RegExp(r'[/\\]')).last;

  /// Si esta entrada responde a lo que se escribió en el buscador del
  /// historial.
  ///
  /// Se mira la coincidencia principal y también las otras: si el resultado
  /// bueno era el tercero de la lista, buscarlo por su título tiene que
  /// encontrar igual la entrada donde está.
  bool matches(String query) {
    final needle = _fold(query);
    if (needle.isEmpty) return true;
    return results
        .expand((r) => r.searchableText)
        .any((text) => _fold(text).contains(needle));
  }

  /// Minúsculas y sin tildes, para que "pokemon" encuentre "Pokémon" y
  /// "Re:ZERO" se encuentre escribiendo "rezero".
  static String _fold(String text) {
    const acentos = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
    const planas = 'aaaaaeeeeiiiiooooouuuuncAAAAAEEEEIIIIOOOOOUUUUNC';

    final buffer = StringBuffer();
    for (final rune in text.toLowerCase().runes) {
      final char = String.fromCharCode(rune);
      final index = acentos.indexOf(char);
      if (index >= 0) {
        buffer.write(planas[index]);
      } else if (RegExp(r'[a-z0-9぀-ヿ一-鿿]').hasMatch(char)) {
        // Se conservan letras, números y kana/kanji; el resto (espacios,
        // guiones, dos puntos, corchetes del nombre del release) se descarta
        // para que la puntuación no haga fallar la coincidencia.
        buffer.write(char);
      }
    }
    return buffer.toString();
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'searchedAt': searchedAt.toIso8601String(),
        'imageFileName': imageFileName,
        'imageHash': imageHash,
        'results': results.map((r) => r.toJson()).toList(),
      };

  /// [directory] es la carpeta donde viven las imágenes del historial; con ella
  /// se rearma la ruta absoluta que se guardó sólo como nombre de archivo.
  factory SavedSearch.fromJson(
    Map<String, dynamic> json, {
    required String directory,
  }) {
    final fileName = json['imageFileName'] as String;
    return SavedSearch(
      id: json['id'] as String,
      searchedAt: DateTime.parse(json['searchedAt'] as String),
      imagePath: '$directory${Platform.pathSeparator}$fileName',
      imageHash: json['imageHash'] as String,
      results: (json['results'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(TraceResult.fromJson)
          .toList(),
    );
  }
}
