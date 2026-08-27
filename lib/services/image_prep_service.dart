import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:image_cropper/image_cropper.dart';

import '../models/picked_image.dart';
import '../theme.dart';

/// Deja la imagen lista para trace.moe: el usuario elige qué parte enviar y el
/// resultado sale al tamaño que recomienda la API.
///
/// Las tres reglas salen de la documentación de trace.moe
/// (https://soruly.github.io/trace.moe-api/#/docs):
///
/// - *"The recommended resolution is 640 x 360px. Higher resolution doesn't
///   yield better search results."* — de ahí [_maxSide]. Una foto de teléfono
///   son varios miles de píxeles: recortarla y bajarla a esto no pierde
///   precisión y hace la subida mucho más liviana.
/// - *"The algorithm is also resistant to jpeg artifacts"* — por eso se
///   comprime a JPEG sin culpa.
/// - Las franjas negras *"would affect search result accuracy"*. La API las
///   recorta sola con `cutBorders` (ver TraceMoeApi), pero eso no cubre el
///   resto: barras de la interfaz del reproductor, el marco del televisor en
///   una foto, dos personajes cuando te interesa uno. Para eso está el recorte
///   manual.
class ImagePrepService {
  const ImagePrepService();

  /// 640x360 es lo recomendado para un fotograma 16:9. Se usa como límite por
  /// lado y no como tamaño fijo, para no achatar recortes de otra forma: un
  /// 16:9 sale exactamente en 640x360, un cuadrado en 640x640.
  static const _maxSide = 640;

  /// El recortador nativo trabaja sobre archivos, y en web no hay `dart:io`.
  /// Allá el botón de recortar no se ofrece en vez de fallar al tocarlo.
  static bool get isAvailable => !kIsWeb;

  /// Abre el recortador sobre [source].
  ///
  /// Devuelve la imagen recortada, o null si el usuario cancela — cancelar
  /// deja la que ya estaba elegida.
  Future<PickedImage?> crop(BuildContext context, PickedImage source) async {
    // El tema se lee antes de cualquier await: después el context puede estar
    // desmontado.
    final dark = Theme.of(context).brightness == Brightness.dark;

    // uCrop necesita un archivo de entrada, así que los bytes se vuelcan a uno
    // temporal.
    final temp = await getTemporaryDirectory();
    final sourceFile = File(
      '${temp.path}${Platform.pathSeparator}recorte_origen${source.extension}',
    );
    await sourceFile.writeAsBytes(source.bytes);

    final cropped = await ImageCropper().cropImage(
      sourcePath: sourceFile.path,
      maxWidth: _maxSide,
      maxHeight: _maxSide,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: 90,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: 'Recorta la escena',
          toolbarColor: AppColors.primary,
          toolbarWidgetColor: Colors.white,
          statusBarLight: false, // barra de estado clara sobre el morado
          backgroundColor: dark ? Colors.black : Colors.white,
          activeControlsWidgetColor: AppColors.accent,
          cropGridColumnCount: 3,
          cropGridRowCount: 3,
          // Sin bloquear: el 16:9 es una sugerencia, no una imposición. Si la
          // captura es vertical o el detalle está en una esquina, el usuario
          // cambia de proporción desde la barra de abajo.
          lockAspectRatio: false,
          hideBottomControls: false,
          initAspectRatio: CropAspectRatioPreset.ratio16x9,
          aspectRatioPresets: const [
            CropAspectRatioPreset.ratio16x9, // el formato de un fotograma
            CropAspectRatioPreset.original,
            CropAspectRatioPreset.ratio4x3,
            CropAspectRatioPreset.square,
          ],
        ),
        IOSUiSettings(
          title: 'Recorta la escena',
          aspectRatioLockEnabled: false,
          resetAspectRatioEnabled: true,
          aspectRatioPickerButtonHidden: false,
          doneButtonTitle: 'Buscar con esto',
          cancelButtonTitle: 'Cancelar',
        ),
      ],
    );

    if (cropped == null) return null;
    return PickedImage(
      bytes: await cropped.readAsBytes(),
      // El recortador siempre devuelve JPEG (compressFormat), así que el
      // nombre lleva esa extensión y no la del original.
      name: 'recorte.jpg',
    );
  }
}
