import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/picked_image.dart';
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

  /// El historial necesita una carpeta de datos, y en web `path_provider` no
  /// tiene implementación. Ahí queda desactivado en vez de reventar.
  static bool get isAvailable => !kIsWeb;

  /// SHA-256 del contenido. Dos imágenes byte a byte idénticas dan el mismo
  /// hash; una recomprimida o recortada, no.
  static String hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

  /// Todas las búsquedas guardadas, de la más reciente a la más antigua.
  Future<List<SavedSearch>> all() async {
    if (!isAvailable) return const [];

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

  /// Las entradas que responden a [query], en el mismo orden que [all].
  Future<List<SavedSearch>> search(String query) async {
    final entries = await all();
    if (query.trim().isEmpty) return entries;
    return entries.where((entry) => entry.matches(query)).toList();
  }

  /// La búsqueda guardada para esa imagen, o null si nunca se buscó.
  Future<SavedSearch?> findByHash(String hash) async {
    for (final entry in await all()) {
      if (entry.imageHash == hash) return entry;
    }
    return null;
  }

  /// Escribe la imagen en el historial y guarda los resultados.
  ///
  /// Si esa imagen ya estaba guardada no se duplica: se conservan la misma
  /// entrada y la misma copia de la imagen, y se les pone el resultado nuevo.
  /// Con el autoguardado, repetir una búsqueda pasa por acá cada vez, y quien
  /// eligió "buscar de nuevo" sobre una imagen que ya estaba en el historial
  /// espera quedarse con lo que acaba de responder la API.
  Future<SavedSearch> save({
    required PickedImage image,
    required String hash,
    required List<TraceResult> results,
    DateTime? searchedAt,
  }) async {
    // Una sola lectura del índice para las dos cosas que hacen falta: mirar si
    // ya estaba y reescribirlo con la entrada adelante.
    final entries = await all();

    final previous = entries.where((e) => e.imageHash == hash).firstOrNull;
    if (previous != null) {
      final updated = SavedSearch(
        id: previous.id,
        searchedAt: searchedAt ?? DateTime.now(),
        imagePath: previous.imagePath,
        imageHash: hash,
        results: results,
      );
      await _write([
        updated,
        ...entries.where((e) => e.id != previous.id),
      ]);
      return updated;
    }

    final dir = await _dir();
    final id = _uuid.v4();

    // Se escriben los bytes que ya se tienen en memoria en vez de copiar un
    // archivo de origen: así no importa de dónde vino la imagen ni si ese
    // archivo sigue existiendo.
    final copy = File('${dir.path}${Platform.pathSeparator}$id${image.extension}');
    await copy.writeAsBytes(image.bytes);

    final entry = SavedSearch(
      id: id,
      searchedAt: searchedAt ?? DateTime.now(),
      imagePath: copy.path,
      imageHash: hash,
      results: results,
    );

    await _write([entry, ...entries]);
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
    if (!isAvailable) return 0;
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
}
