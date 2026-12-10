import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../models/picked_image.dart';
import '../models/saved_search.dart';
import '../models/trace_result.dart';

/// Historial de búsquedas guardado en el dispositivo.
///
/// Todo vive en `<datos de la app>/historial/`: un `index.json` con los datos
/// de cada búsqueda y una copia de la imagen buscada por entrada, y en
/// `historial/escenas/` las miniaturas y el clip de la escena (ver
/// [saveMedia]). Es poco volumen y se lee entero de una vez, así que no hace
/// falta una base de datos.
///
/// La app no sube nada de esto a ningún lado: la imagen sólo viaja a trace.moe
/// al momento de buscar. Lo único que lo saca del teléfono es el respaldo del
/// propio Android, si el usuario lo tiene activado, y de ese respaldo quedan
/// fuera las escenas (ver `android/app/src/main/res/xml/`).
class HistoryService {
  /// [client] es para las pruebas; la app usa el de siempre.
  HistoryService({this._client});

  static const _uuid = Uuid();
  static const _folder = 'historial';
  static const _indexFile = 'index.json';

  /// Un clip de trace.moe dura como mucho 5 segundos a 640px. Algo de este
  /// tamaño no es lo que se pidió.
  static const _maxMediaBytes = 20 * 1024 * 1024;
  static const _downloadTimeout = Duration(seconds: 30);

  http.Client? _client;
  http.Client get _http => _client ??= http.Client();

  Directory? _cachedDir;

  /// Fila por la que pasa todo lo que lee o reescribe el índice.
  ///
  /// Hace falta desde que las miniaturas y el clip se bajan en segundo plano:
  /// esa descarga termina cuando termina, y si su escritura del índice se
  /// cruzara con un borrado, uno de los dos se perdería. Es `static` porque
  /// cada pantalla crea su propio [HistoryService] y todas tocan el mismo
  /// archivo.
  static Future<void> _queue = Future.value();

  static Future<T> _locked<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    // La fila sigue aunque una operación falle; el error le llega igual a
    // quien la pidió, por `result`.
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<Directory> _dir() async {
    // Se comprueba que siga existiendo: cada pantalla tiene su instancia, y si
    // Configuración borró todo el historial, la carpeta recordada acá ya no
    // está y escribir en ella fallaría.
    final cached = _cachedDir;
    if (cached != null && await cached.exists()) return cached;

    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}$_folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    return _cachedDir = dir;
  }

  Future<File> _index() async =>
      File('${(await _dir()).path}${Platform.pathSeparator}$_indexFile');

  /// Donde van las miniaturas y los clips. Se crea recién cuando hay algo que
  /// bajar.
  Future<Directory> _mediaDir() async {
    final dir = Directory(
      '${(await _dir()).path}${Platform.pathSeparator}${SavedSearch.mediaFolder}',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// El historial necesita una carpeta de datos, y en web `path_provider` no
  /// tiene implementación. Ahí queda desactivado en vez de reventar.
  static bool get isAvailable => !kIsWeb;

  /// SHA-256 del contenido. Dos imágenes byte a byte idénticas dan el mismo
  /// hash; una recomprimida o recortada, no.
  static String hashOf(Uint8List bytes) => sha256.convert(bytes).toString();

  /// Todas las búsquedas guardadas, de la más reciente a la más antigua.
  Future<List<SavedSearch>> all() async {
    if (!isAvailable) return const [];
    return _locked(_readAll);
  }

  /// [all] sin pasar por la fila, para usar desde dentro de ella.
  Future<List<SavedSearch>> _readAll() async {
    final index = await _index();
    if (!await index.exists()) return [];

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
      return [];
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
  ///
  /// No baja las miniaturas ni el clip: eso tarda, y no tiene por qué demorar
  /// la pantalla del resultado. Va aparte, en [saveMedia].
  Future<SavedSearch> save({
    required PickedImage image,
    required String hash,
    required List<TraceResult> results,
    DateTime? searchedAt,
  }) {
    return _locked(() async {
      // Una sola lectura del índice para las dos cosas que hacen falta: mirar
      // si ya estaba y reescribirlo con la entrada adelante.
      final entries = await _readAll();

      final previous = entries.where((e) => e.imageHash == hash).firstOrNull;
      if (previous != null) {
        final refreshed = previous.copyWith(
          searchedAt: searchedAt ?? DateTime.now(),
          results: results,
        );
        // Las copias de los resultados viejos ya no corresponden a nada. Las
        // URLs nuevas llevan otro token, así que en la práctica se van todas
        // y [saveMedia] baja las de este resultado.
        final kept = <String, String>{};
        for (final MapEntry(key: url, value: path) in previous.media.entries) {
          if (refreshed.references(url)) {
            kept[url] = path;
          } else {
            await _deleteQuietly(File(path));
          }
        }
        final updated = refreshed.copyWith(media: kept);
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
      final copy =
          File('${dir.path}${Platform.pathSeparator}$id${image.extension}');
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
    });
  }

  /// Baja al historial la miniatura de cada coincidencia y el clip de la
  /// principal, para que la búsqueda se pueda volver a ver cuando las URLs de
  /// trace.moe ya caducaron.
  ///
  /// Hay que llamarlo apenas se guarda la búsqueda: la API no dice cuánto
  /// duran esas URLs, sólo que caducan, así que bajarlas en el momento es la
  /// única forma de llegar a tiempo. Llamarlo otra vez sobre la misma entrada
  /// sólo intenta lo que falta.
  ///
  /// También quita del índice las copias cuyo archivo ya no está. Es lo que
  /// queda después de restaurar un respaldo de Android, que trae el índice
  /// pero no `escenas/`: sin esto, la entrada seguiría diciendo que tiene clip.
  ///
  /// Devuelve la entrada actualizada, o null si no cambió nada o la entrada se
  /// borró mientras tanto (en ese caso lo bajado se borra también). No lanza:
  /// corre en segundo plano y quedarse sin el clip no es motivo para mostrarle
  /// un error a nadie; la pantalla sigue usando las URLs mientras sirvan.
  Future<SavedSearch?> saveMedia(SavedSearch entry) async {
    if (!isAvailable) return null;

    final downloaded = <String, String>{};
    try {
      final gone = <String>{};
      for (final MapEntry(key: url, value: path) in entry.media.entries) {
        if (!await File(path).exists()) gone.add(url);
      }
      final missing = entry
          .copyWith(
            media: {...entry.media}..removeWhere((url, _) => gone.contains(url)),
          )
          .missingMedia;
      if (missing.isEmpty && gone.isEmpty) return null;

      if (missing.isNotEmpty) {
        // Por la fila: si "borrar todo" estuviera borrando la carpeta justo
        // cuando esto la crea, el borrado fallaría con "directorio no vacío".
        final dir = await _locked(_mediaDir);
        await Future.wait(missing.entries.map((target) async {
          final path = await _download(
            target.value,
            dir: dir,
            entryId: entry.id,
            isVideo: target.key == entry.best.videoUrl,
          );
          if (path != null) downloaded[target.key] = path;
        }));
      }
      if (downloaded.isEmpty && gone.isEmpty) return null;

      return await _locked(() async {
        // Se relee: mientras se bajaba, la entrada pudo borrarse o volver a
        // buscarse con otros resultados.
        final entries = await _readAll();
        final index = entries.indexWhere((e) => e.id == entry.id);
        final current = index < 0 ? null : entries[index];

        final media = {...?current?.media};
        for (final url in gone) {
          final path = media[url];
          if (path != null && !await File(path).exists()) media.remove(url);
        }

        final adopted = <String, String>{};
        for (final MapEntry(key: url, value: path) in downloaded.entries) {
          final stillWanted = current != null &&
              current.references(url) &&
              !media.containsKey(url);
          if (stillWanted) {
            adopted[url] = path;
          } else {
            await _deleteQuietly(File(path));
          }
        }
        if (current == null) return null;
        if (adopted.isEmpty && media.length == current.media.length) {
          return null;
        }

        final updated = current.copyWith(media: {...media, ...adopted});
        entries[index] = updated;
        await _write(entries);
        return updated;
      });
    } catch (_) {
      // Lo que se haya bajado quedó sin anotar en el índice: sin esto serían
      // archivos que nadie borra nunca.
      for (final path in downloaded.values) {
        await _deleteQuietly(File(path));
      }
      return null;
    }
  }

  /// El archivo bajado, o null si la URL caducó, no respondió o devolvió algo
  /// que no es lo que se pidió.
  Future<String?> _download(
    Uri uri, {
    required Directory dir,
    required String entryId,
    required bool isVideo,
  }) async {
    try {
      final response = await _http.get(uri).timeout(_downloadTimeout);
      // 410 es "Preview link has expired": llegamos tarde.
      if (response.statusCode != 200) return null;

      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > _maxMediaBytes) return null;

      final extension =
          _extensionFor(response.headers['content-type'], isVideo: isVideo);
      if (extension == null) return null;

      final file = File(
        '${dir.path}${Platform.pathSeparator}'
        '$entryId-${_uuid.v4()}$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Con qué extensión guardar lo bajado, o null si no es algo que la app
  /// sepa mostrar. Un error de la API llega como `text/plain`, y trace.moe
  /// también puede servir imágenes JPEG XL, que Flutter no dibuja.
  static String? _extensionFor(String? contentType, {required bool isVideo}) {
    final type = (contentType ?? '').split(';').first.trim().toLowerCase();
    if (type.isEmpty) return isVideo ? '.mp4' : '.jpg';
    if (isVideo) {
      if (type == 'video/webm') return '.webm';
      return type.startsWith('video/') ? '.mp4' : null;
    }
    return switch (type) {
      'image/jpeg' || 'image/jpg' => '.jpg',
      'image/webp' => '.webp',
      'image/png' => '.png',
      _ => null,
    };
  }

  /// Cambia la nota de una entrada. Devuelve la entrada actualizada, o null si
  /// ya no está en el historial.
  Future<SavedSearch?> setNote(String id, String note) {
    return _locked(() async {
      final entries = await _readAll();
      final index = entries.indexWhere((e) => e.id == id);
      if (index < 0) return null;

      final updated = entries[index].copyWith(note: note.trim());
      entries[index] = updated;
      await _write(entries);
      return updated;
    });
  }

  /// Borra una entrada, la imagen que tenía asociada y sus copias de la
  /// escena.
  Future<void> delete(String id) {
    return _locked(() async {
      final entries = await _readAll();
      final remaining = <SavedSearch>[];
      for (final entry in entries) {
        if (entry.id == id) {
          await _deleteQuietly(entry.imageFile);
          for (final path in entry.media.values) {
            await _deleteQuietly(File(path));
          }
        } else {
          remaining.add(entry);
        }
      }
      await _write(remaining);
    });
  }

  /// Borra el historial completo, imágenes y clips incluidos.
  ///
  /// Reintenta un par de veces porque una descarga en segundo plano puede
  /// estar escribiendo un clip justo en ese momento, y en Windows un archivo
  /// abierto impide borrar su carpeta. Lo que esa descarga termine después ya
  /// no tiene dónde escribirse.
  Future<void> clear() {
    return _locked(() async {
      final dir = await _dir();
      for (var attempt = 1;; attempt++) {
        try {
          if (await dir.exists()) await dir.delete(recursive: true);
          break;
        } on FileSystemException {
          if (attempt >= 3) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 150));
        }
      }
      _cachedDir = null;
    });
  }

  /// Cuánto ocupa el historial en disco, en bytes.
  Future<int> sizeInBytes() async {
    if (!isAvailable) return 0;
    final dir = await _dir();
    var total = 0;
    // Recursivo: las escenas van en una subcarpeta y son lo que más pesa.
    await for (final entity in dir.list(recursive: true)) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  /// Se escribe a un archivo aparte y se renombra encima: si la app se cierra
  /// a mitad de la escritura, el índice que queda es el anterior entero y no
  /// uno cortado, que [_readAll] descartaría con todo el historial adentro.
  Future<void> _write(List<SavedSearch> entries) async {
    final index = await _index();
    final temp = File('${index.path}.tmp');
    await temp.writeAsString(
      jsonEncode(entries.map((e) => e.toJson()).toList()),
      flush: true,
    );
    await temp.rename(index.path);
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Ya no estaba, o el sistema no dejó: no hay nada que hacer.
    }
  }
}
