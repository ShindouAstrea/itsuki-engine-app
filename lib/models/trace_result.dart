import 'anilist_info.dart';

/// Un resultado devuelto por la API de trace.moe.
///
/// Referencia: https://soruly.github.io/trace.moe-api/#/docs
class TraceResult {
  const TraceResult({
    required this.filename,
    required this.imageUrl,
    required this.videoUrl,
    required this.similarity,
    this.episode,
    this.from,
    this.to,
    this.anilist,
  });

  /// Nombre del archivo original del anime. Es el nombre del release, no un
  /// título: cuando hay [anilist] pasa a ser un dato secundario.
  final String filename;

  /// Miniatura del frame que hizo match.
  final String imageUrl;

  /// Preview en video del frame que hizo match.
  final String videoUrl;

  /// Similitud en rango 0..1.
  final double similarity;

  /// La API devuelve esto como número, string o null segun el título.
  final String? episode;

  /// Segundo de inicio/fin del match dentro del episodio.
  final double? from;
  final double? to;

  /// El anime al que pertenece el fotograma. Es null en las entradas del
  /// historial guardadas antes de que la app pidiera `anilistInfo`, y en
  /// cualquier respuesta donde trace.moe no supo a qué serie corresponde.
  final AnilistInfo? anilist;

  /// Con qué encabezar el resultado: el título de la serie si se conoce y, si
  /// no, lo único que hay, que es el nombre del archivo.
  String get title => anilist?.displayTitle ?? filename;

  /// Si el título está marcado como +18 en AniList. Lo desconocido no se marca:
  /// sin metadatos no hay con qué decidir.
  bool get isAdult => anilist?.isAdult ?? false;

  /// Similitud lista para mostrar, ej. "94.31".
  String get similarityPercent => (similarity * 100).toStringAsFixed(2);

  /// Marca de tiempo del match en formato mm:ss, o null si la API no la dio.
  String? get timestamp {
    if (from == null) return null;
    final total = from!.round();
    final minutes = (total ~/ 60).toString().padLeft(2, '0');
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  /// El clip de la escena, en el tamaño grande.
  ///
  /// Sin `mute`: el audio es la otra mitad de la confirmación (reconocer la
  /// voz o la música dice tanto como ver el cuadro), así que el clip se pide
  /// completo y quien decide si suena es el reproductor.
  ///
  /// Null cuando la API no dio video, que es lo que pasa con las entradas de
  /// historial viejas y con las coincidencias sin preview.
  Uri? get previewVideoUri {
    if (videoUrl.isEmpty) return null;
    final base = Uri.tryParse(videoUrl);
    if (base == null || !base.hasScheme) return null;
    return base.replace(queryParameters: {...base.queryParameters, 'size': 'l'});
  }

  /// Todo el texto por el que esta coincidencia se puede encontrar en el
  /// buscador del historial.
  Iterable<String> get searchableText => [
        filename,
        ...?anilist?.searchableText,
      ];

  /// Lo que se persiste en el historial. Usa las mismas claves que la
  /// API para que `fromJson` sirva igual para la respuesta y para el
  /// archivo guardado.
  Map<String, dynamic> toJson() => {
        'filename': filename,
        'image': imageUrl,
        'video': videoUrl,
        'similarity': similarity,
        'episode': episode,
        'from': from,
        'to': to,
        'anilist': anilist?.toJson(),
      };

  factory TraceResult.fromJson(Map<String, dynamic> json) {
    final episode = json['episode'];
    return TraceResult(
      filename: (json['filename'] as String?) ?? 'Desconocido',
      imageUrl: (json['image'] as String?) ?? '',
      videoUrl: (json['video'] as String?) ?? '',
      similarity: (json['similarity'] as num?)?.toDouble() ?? 0,
      episode: episode?.toString(),
      from: (json['from'] as num?)?.toDouble(),
      to: (json['to'] as num?)?.toDouble(),
      anilist: AnilistInfo.fromJson(json['anilist']),
    );
  }
}
