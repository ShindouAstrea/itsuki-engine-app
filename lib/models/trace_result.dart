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
  });

  /// Nombre del archivo original del anime (lo que la app muestra como "nombre").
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
    );
  }
}
