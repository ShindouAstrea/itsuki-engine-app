/// Datos del anime al que pertenece el fotograma, tal como los publica AniList.
///
/// trace.moe los adjunta a cada coincidencia si la búsqueda lleva el parámetro
/// `anilistInfo` (ver [TraceMoeApi]). Sin ellos lo único que identifica al
/// anime es `filename`, que es el nombre del archivo del release
/// (`Gochuumon wa Usagi Desuka 2 - 01 (BD 1280x720 x264 AAC).mp4`) y no un
/// título: el usuario tenía que deducir el anime leyendo un nombre de torrent.
///
/// La API devuelve bastante más de lo que hay acá — estudios, relaciones,
/// enlaces externos, banner, popularidad. Se guarda sólo lo que la app muestra,
/// porque esto termina escrito en el `index.json` del historial y no tiene
/// sentido engordarlo con campos que nadie lee.
class AnilistInfo {
  const AnilistInfo({
    required this.id,
    this.idMal,
    this.romajiTitle,
    this.englishTitle,
    this.nativeTitle,
    this.synonyms = const [],
    this.isAdult = false,
    this.format,
    this.seasonYear,
    this.episodes,
    this.genres = const [],
    this.coverImageUrl,
  });

  /// Id en AniList. Es lo que arma [anilistUrl].
  final int id;

  /// Id en MyAnimeList, si el título está allá. Arma [malUrl].
  final int? idMal;

  final String? romajiTitle;
  final String? englishTitle;
  final String? nativeTitle;

  /// Títulos alternativos con los que se conoce la serie (`Gochiusa 2`).
  /// No se muestran, pero sí se buscan desde el historial.
  final List<String> synonyms;

  /// Marca de contenido para adultos. La usa el filtro de Configuración.
  final bool isAdult;

  /// `TV`, `MOVIE`, `OVA`, `ONA`, `SPECIAL`…
  final String? format;
  final int? seasonYear;

  /// Cantidad de episodios de la serie completa (no el episodio del match).
  final int? episodes;
  final List<String> genres;

  /// Portada de AniList, en el tamaño mediano: se muestra a 64px de ancho, así
  /// que el `extraLarge` sería descargar de más.
  final String? coverImageUrl;

  /// El título principal, el que encabeza el resultado.
  ///
  /// Romaji primero y no inglés: es el nombre con el que la serie circula en
  /// foros, en los sitios de seguimiento y en los propios nombres de archivo,
  /// así que es el que sirve para seguir buscando por fuera de la app. El
  /// inglés queda de [secondaryTitle], que es donde ayuda a reconocerla.
  String? get displayTitle =>
      _firstUseful([romajiTitle, englishTitle, nativeTitle]);

  /// El otro título que vale la pena mostrar, o null si no aporta nada nuevo.
  String? get secondaryTitle {
    final main = displayTitle;
    return _firstUseful([englishTitle, nativeTitle].where((t) => t != main));
  }

  /// Línea de contexto bajo el título: `TV · 2015 · 12 episodios`.
  String? get subtitle {
    final parts = <String>[
      if (format != null && format!.isNotEmpty) _formatLabel(format!),
      if (seasonYear != null) '$seasonYear',
      if (episodes != null && episodes! > 0)
        '$episodes ${episodes == 1 ? 'episodio' : 'episodios'}',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  Uri get anilistUrl => Uri.parse('https://anilist.co/anime/$id');

  Uri? get malUrl => idMal == null
      ? null
      : Uri.parse('https://myanimelist.net/anime/$idMal');

  /// Todo el texto por el que se puede encontrar esta entrada en el historial.
  Iterable<String> get searchableText => [
        ?romajiTitle,
        ?englishTitle,
        ?nativeTitle,
        ...synonyms,
      ];

  /// Se conservan las claves de la API para que [fromJson] sirva igual para la
  /// respuesta de trace.moe y para lo que quedó guardado en el historial.
  Map<String, dynamic> toJson() => {
        'id': id,
        'idMal': idMal,
        'title': {
          'romaji': romajiTitle,
          'english': englishTitle,
          'native': nativeTitle,
        },
        'synonyms': synonyms,
        'isAdult': isAdult,
        'format': format,
        'seasonYear': seasonYear,
        'episodes': episodes,
        'genres': genres,
        'coverImage': {'medium': coverImageUrl},
      };

  /// Devuelve null si el objeto no trae al menos un id: sin él no hay a qué
  /// enlazar y el resto de los campos no alcanzan para identificar la serie.
  static AnilistInfo? fromJson(Object? raw) {
    if (raw is! Map<String, dynamic>) return null;

    final id = (raw['id'] as num?)?.toInt();
    if (id == null) return null;

    final title = raw['title'];
    String? titleField(String key) =>
        title is Map<String, dynamic> ? title[key] as String? : null;

    final cover = raw['coverImage'];
    return AnilistInfo(
      id: id,
      idMal: (raw['idMal'] as num?)?.toInt(),
      romajiTitle: titleField('romaji'),
      englishTitle: titleField('english'),
      nativeTitle: titleField('native'),
      synonyms: _stringList(raw['synonyms']),
      isAdult: raw['isAdult'] == true,
      format: raw['format'] as String?,
      seasonYear: (raw['seasonYear'] as num?)?.toInt(),
      episodes: (raw['episodes'] as num?)?.toInt(),
      genres: _stringList(raw['genres']),
      coverImageUrl: cover is Map<String, dynamic>
          ? (cover['medium'] ?? cover['large']) as String?
          : null,
    );
  }

  static List<String> _stringList(Object? raw) => raw is List
      ? raw.whereType<String>().where((s) => s.isNotEmpty).toList()
      : const [];

  static String? _firstUseful(Iterable<String?> candidates) {
    for (final value in candidates) {
      if (value != null && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  /// La API devuelve el formato en mayúsculas y en inglés (`TV_SHORT`).
  static String _formatLabel(String format) {
    const labels = {
      'TV': 'TV',
      'TV_SHORT': 'TV corta',
      'MOVIE': 'Película',
      'SPECIAL': 'Especial',
      'OVA': 'OVA',
      'ONA': 'ONA',
      'MUSIC': 'Video musical',
    };
    return labels[format] ?? format;
  }
}
