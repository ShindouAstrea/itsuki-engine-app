import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/saved_search.dart';
import '../models/trace_result.dart';

/// Historial de búsquedas guardado en el dispositivo.
///
/// Todo vive en `<datos de la app>/historial/`: un `index.json` con los datos
/// de cada búsqueda y una copia de la imagen buscada por entrada. Es poco
/// volumen y se lee entero de una vez, así que no hace falta una base de datos.
///
/// Nada de esto sale del teléfono: la app ya no sube la imagen a ningún lado
/// más que a trace.moe al momento de buscar.
class HistoryService {
  HistoryService();

  static const _uuid = Uuid();
  static const _folder = 'historial';
  static const _indexFile = 'index.json';

  Directory? _cachedDir;

  Future<Directory> _dir() async {
    final cached = _cachedDir;
    if (cached != null) return cached;

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}$_folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _cachedDir = dir;
  }

  Future<File> _index() async =>
      File('${(await _dir()).path}${Platform.pathSeparator}$_indexFile');

  /// SHA-256 del contenido del archivo. Dos imágenes byte a byte idénticas dan
  /// el mismo hash; una recomprimida o recortada, no.
  static Future<String> hashOf(File image) async =>
      sha256.convert(await image.readAsBytes()).toString();

  /// Todas las búsquedas guardadas, de la más reciente a la más antigua.
  Future<List<SavedSearch>> all() async {
    final index = await _index();
    if (!await index.exists()) return const [];

    final dir = await _dir();
    try {
      final raw = jsonDecode(await index.readAsString()) as List<dynamic>;
      final entries = raw
          .cast<Map<String, dynamic>>()
          .map((e) => SavedSearch.fromJson(e, directory: dir.path))
          .toList()
        ..sort((a, b) => b.searchedAt.compareTo(a.searchedAt));
      return entries;
    } on FormatException {
      // Índice corrupto: es caché, no datos que el usuario pueda recuperar de
      // otro lado, así que se descarta en vez de dejar la pantalla rota.
      await index.delete();
      return const [];
    }
  }

  /// La búsqueda guardada para esa imagen, o null si nunca se buscó.
  Future<SavedSearch?> findByHash(String hash) async {
    for (final entry in await all()) {
      if (entry.imageHash == hash) return entry;
    }
    return null;
  }

  /// Copia la imagen al historial y guarda los resultados.
  Future<SavedSearch> save({
    required File image,
    required String hash,
    required List<TraceResult> results,
    DateTime? searchedAt,
  }) async {
    final dir = await _dir();
    final id = _uuid.v4();
    final copy = await image.copy(
      '${dir.path}${Platform.pathSeparator}$id${_extensionOf(image.path)}',
    );

    final entry = SavedSearch(
      id: id,
      searchedAt: searchedAt ?? DateTime.now(),
      imagePath: copy.path,
      imageHash: hash,
      results: results,
    );

    await _write([entry, ...await all()]);
    return entry;
  }

  /// Borra una entrada y la imagen que tenía asociada.
  Future<void> delete(String id) async {
    final entries = await all();
    final remaining = <SavedSearch>[];
    for (final entry in entries) {
      if (entry.id == id) {
        if (await entry.imageFile.exists()) await entry.imageFile.delete();
      } else {
        remaining.add(entry);
      }
    }
    await _write(remaining);
  }

  /// Borra el historial completo, imágenes incluidas.
  Future<void> clear() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
    _cachedDir = null;
  }

  /// Cuánto ocupa el historial en disco, en bytes.
  Future<int> sizeInBytes() async {
    final dir = await _dir();
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  Future<void> _write(List<SavedSearch> entries) async {
    final index = await _index();
    await index.writeAsString(
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  String _extensionOf(String path) {
    final name = path.split(RegExp(r'[/\\]')).last;
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? '.jpg' : name.substring(dot);
  }
}
