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
    this.media = const {},
    this.note = '',
  });

  /// Subcarpeta del historial donde van las copias de [media].
  ///
  /// Van aparte de la imagen buscada y del índice para poder dejarlas fuera
  /// del respaldo en la nube de Android, que tiene un tope de 25 MB por app y
  /// que, si se pasa, no respalda nada (ver `res/xml/data_extraction_rules.xml`).
  static const mediaFolder = 'escenas';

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

  /// Copias locales de lo que trace.moe sirve sólo por un tiempo: la URL tal
  /// como viene en el resultado (`imageUrl` o `videoUrl`) apunta a la ruta
  /// absoluta del archivo descargado.
  ///
  /// Las URLs de las miniaturas y del clip caducan (la API responde 410,
  /// "Preview link has expired"), así que una búsqueda que se abre días
  /// después sólo conserva la escena si se bajó al guardarla.
  ///
  /// La clave es la URL y no la posición del resultado: si la entrada se
  /// vuelve a buscar y cambian los resultados, una copia vieja no puede quedar
  /// pegada a una coincidencia que no es la suya. En disco va sólo el nombre
  /// del archivo, por lo mismo que [imagePath], y se rearma contra
  /// [mediaFolder].
  final Map<String, String> media;

  /// Lo que el usuario anotó sobre por qué guardó la búsqueda. Vacío si no
  /// anotó nada. El clip dice qué escena era; esto dice para qué la quería.
  final String note;

  /// La coincidencia más alta, que es la que se muestra como resultado.
  TraceResult get best => results.first;

  /// Si el clip de la escena principal quedó guardado.
  bool get hasClip => localVideoOf(best) != null;

  /// La miniatura guardada de [result], o null si no se bajó.
  File? localImageOf(TraceResult result) => _local(result.imageUrl);

  /// El clip guardado de [result], o null si no se bajó. Sólo se baja el de la
  /// coincidencia principal, que es la única que muestra video.
  File? localVideoOf(TraceResult result) => _local(result.videoUrl);

  File? _local(String url) {
    if (url.isEmpty) return null;
    final path = media[url];
    return path == null ? null : File(path);
  }

  /// Lo que falta bajar para que la entrada no dependa de trace.moe: el clip
  /// de la coincidencia principal y la miniatura de cada una, que es lo mismo
  /// que muestran la pantalla de resultado y la de otras coincidencias.
  ///
  /// La clave es la URL del resultado (con la que se guarda en [media]) y el
  /// valor, lo que hay que pedir: para el clip es [TraceResult.previewVideoUri],
  /// el mismo tamaño y con el mismo audio que se reproduce en pantalla.
  Map<String, Uri> get missingMedia {
    final missing = <String, Uri>{};

    final clip = best.previewVideoUri;
    if (clip != null && !media.containsKey(best.videoUrl)) {
      missing[best.videoUrl] = clip;
    }

    for (final result in results) {
      final url = result.imageUrl;
      if (url.isEmpty || media.containsKey(url)) continue;
      final uri = Uri.tryParse(url);
      if (uri != null && uri.hasScheme) missing[url] = uri;
    }
    return missing;
  }

  /// Si [url] es la miniatura o el clip de alguno de los resultados.
  bool references(String url) => results.any(
        (r) => url.isNotEmpty && (r.imageUrl == url || r.videoUrl == url),
      );

  SavedSearch copyWith({
    DateTime? searchedAt,
    List<TraceResult>? results,
    Map<String, String>? media,
    String? note,
  }) {
    return SavedSearch(
      id: id,
      searchedAt: searchedAt ?? this.searchedAt,
      imagePath: imagePath,
      imageHash: imageHash,
      results: results ?? this.results,
      media: media ?? this.media,
      note: note ?? this.note,
    );
  }

  /// Con qué se lista esta entrada: el título del anime, o el nombre del
  /// archivo si la búsqueda es anterior a que la app pidiera los datos de
  /// AniList.
  String get title => best.title;

  File get imageFile => File(imagePath);

  /// Se parte por ambos separadores: la ruta se arma en Android/iOS (`/`) pero
  /// los tests corren en el escritorio, donde Platform.pathSeparator es otro.
  String get imageFileName => _fileName(imagePath);

  /// Si esta entrada responde a lo que se escribió en el buscador del
  /// historial.
  ///
  /// Se mira la coincidencia principal y también las otras: si el resultado
  /// bueno era el tercero de la lista, buscarlo por su título tiene que
  /// encontrar igual la entrada donde está. Y la nota: "ending" tiene que
  /// encontrar la búsqueda que se guardó por la canción del final.
  bool matches(String query) {
    final needle = _fold(query);
    if (needle.isEmpty) return true;
    return [note, ...results.expand((r) => r.searchableText)]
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
        'media': media.map((url, path) => MapEntry(url, _fileName(path))),
        if (note.isNotEmpty) 'note': note,
      };

  /// [directory] es la carpeta donde viven las imágenes del historial; con ella
  /// se rearma la ruta absoluta que se guardó sólo como nombre de archivo.
  ///
  /// Las entradas anteriores a que se guardaran los clips no traen `media`, y
  /// las anteriores a las notas no traen `note`: quedan sin copias locales y
  /// sin nota, y la pantalla usa las URLs, como antes.
  factory SavedSearch.fromJson(
    Map<String, dynamic> json, {
    required String directory,
  }) {
    final sep = Platform.pathSeparator;
    final media = json['media'];
    final note = json['note'];
    return SavedSearch(
      id: json['id'] as String,
      searchedAt: DateTime.parse(json['searchedAt'] as String),
      imagePath: '$directory$sep${json['imageFileName'] as String}',
      imageHash: json['imageHash'] as String,
      results: (json['results'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .map(TraceResult.fromJson)
          .toList(),
      media: media is Map<String, dynamic>
          ? {
              for (final MapEntry(:key, :value) in media.entries)
                if (value is String) key: '$directory$sep$mediaFolder$sep$value',
            }
          : const {},
      note: note is String ? note : '',
    );
  }

  static String _fileName(String path) => path.split(RegExp(r'[/\\]')).last;
}
