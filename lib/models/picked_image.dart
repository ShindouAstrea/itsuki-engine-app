import 'dart:typed_data';

/// La imagen que el usuario eligió, lista para enviar y para mostrar.
///
/// Guarda los **bytes** y no un `File` a propósito: `dart:io` no existe en web
/// y `Image.file` lanza una aserción ahí (*"Image.file is not supported on
/// Flutter Web"*), que era exactamente lo que tiraba la app al elegir una
/// imagen en el navegador. Con los bytes, `Image.memory` funciona en las tres
/// plataformas y el multipart se arma igual.
///
/// De paso simplifica el guardado: el historial escribe estos bytes en su
/// carpeta y no necesita copiar ningún archivo de origen.
class PickedImage {
  const PickedImage({required this.bytes, required this.name});

  final Uint8List bytes;

  /// Nombre del archivo original. Sirve para el multipart y para conservar la
  /// extensión al guardarlo en el historial.
  final String name;

  /// Extensión con el punto (`.jpg` si no se puede deducir).
  String get extension {
    final base = name.split(RegExp(r'[/\\]')).last;
    final dot = base.lastIndexOf('.');
    return dot <= 0 ? '.jpg' : base.substring(dot);
  }
}
