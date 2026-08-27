import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';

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

  /// Abre el recortador sobre [source].
  ///
  /// Devuelve el archivo recortado, o null si el usuario cancela — cancelar
  /// tiene que dejar todo como estaba, no mandar la foto entera igual.
  Future<File?> crop(BuildContext context, File source) async {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;

    final cropped = await ImageCropper().cropImage(
      sourcePath: source.path,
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
    return File(cropped.path);
  }
}
