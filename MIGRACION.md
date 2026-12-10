# Migración de Expo/React Native a Flutter

Proyecto original: `../itsuki-engine` (Expo SDK 46 + EAS Build). Se dejó intacto
como referencia; este proyecto es independiente.

## Estado

| Pieza | Estado |
|---|---|
| Pantallas portadas (Inicio, Resultado, Más resultados, Acerca de, Historial, Configuración) | Hecho |
| Drawer, tema y colores (`#280C3D` / `#E94057`) | Hecho |
| Modo claro / oscuro / automático, elegible en Configuración y guardado en el dispositivo | Hecho |
| Selección de imagen y búsqueda en trace.moe | Hecho |
| Historial local de búsquedas y pantalla de Configuración | Hecho |
| Título, portada y enlaces del anime (AniList vía `anilistInfo`) | Hecho |
| Reproducción del clip de la escena encontrada | Hecho |
| Recibir imágenes compartidas desde otras apps (Android) | Hecho — falta probarlo en un teléfono |
| Recibir imágenes compartidas (iOS) | Pendiente — necesita una Share Extension en Xcode |
| Cámara como origen, además de la galería | Hecho |
| Guardado automático y buscador en el historial | Hecho |
| Clip y miniaturas guardados con la búsqueda, notas, visor y compartir (2.2.0) | Hecho |
| Reglas de respaldo de Android (los clips quedan fuera) | Hecho |
| Cuota de trace.moe visible y clave de API opcional | Hecho |
| Ícono de launcher (legacy + adaptativo) y splash nativo | Hecho |
| `applicationId` idéntico al publicado | Hecho |
| Config de firma leyendo `android/key.properties` | Hecho |
| Keystore de EAS en su lugar y `.aab` firmado con él | Hecho |
| `targetSdk` 36 (Android 16), exigido por Play | Hecho |
| `version: 2.2.0+3` | Hecho (ver supuesto en Paso 2) |
| **Subir a pruebas internas y verificar** | **Pendiente — tú** |

## Paso 1 — Rescatar el keystore de EAS ✅

Hecho. `android/upload-keystore.jks` y `android/key.properties` están en su
lugar (ninguno de los dos se commitea), y el `.aab` de release sale firmado con
esa llave. Huella del certificado con que se firma:

```
SHA-1:   E2:03:B0:DB:41:FC:F2:57:D3:7E:56:B1:92:AA:AF:DC:19:62:4F:6B
SHA-256: 01:27:D6:4B:B6:66:24:AE:26:CF:76:87:B9:A2:CF:FF:6E:F5:5E:ED:7D:6C:29:5D:76:FC:6A:31:09:CD:7D:CD
```

Válido desde el 26/10/2022 hasta 2050, con el DN vacío que deja EAS al generar
keystores. **Antes de subir nada**, compara ese SHA-1 con el que muestra Play
Console en *Configuración > Integridad de la app > Certificado de la clave de
carga*. Si coinciden, Play va a aceptar el bundle como actualización.

Lo que sigue quedó documentado por si hay que rehacerlo en otra máquina.

```bash
cd ../itsuki-engine
npx eas-cli login
npx eas-cli credentials -p android
# > production
# > Keystore: Manage everything needed to build your project
# > Download existing keystore
```

Te deja un `.jks` en disco y te imprime **keystore password, key alias y key
password**. Guarda las cuatro cosas en tu gestor de contraseñas y respalda el
`.jks` fuera del repo.

Luego:

```bash
cp <ruta-del-jks> android/upload-keystore.jks
cp android/key.properties.example android/key.properties
# edita android/key.properties con los valores reales
```

`key.properties`, `*.jks` y `*.keystore` ya están en `.gitignore`.

> Si estás inscrito en **Play App Signing** (lo normal si publicaste con EAS),
> esta es sólo la *upload key*: si se perdiera, se puede pedir un reset desde
> Play Console. Sin Play App Signing, perderla significa no poder actualizar
> nunca más la app publicada.

## Ícono y splash nativos

Ya están generados y commiteados; esto queda documentado sólo por si hay que
regenerarlos después de cambiar los PNG de `assets/images/`.

La configuración vive en `pubspec.yaml`, en las secciones
`flutter_launcher_icons` y `flutter_native_splash`. Para regenerar:

```bash
dart run flutter_launcher_icons
dart run flutter_native_splash:create
```

Qué reproduce cada cosa del `app.json` original:

- **Ícono.** `icon.png` para iOS y para el ícono legacy de Android;
  `adaptive-icon.png` como capa frontal del ícono adaptativo.
- **Splash.** `splashF.png` como `background_image`, escalado a pantalla
  completa: es el equivalente del `resizeMode: "cover"` de Expo. Importante:
  **no** definir `color` en esa sección, porque si está, el paquete lo usa como
  fondo y descarta la imagen.
- **Splash en Android 12+.** El sistema ignora el splash propio de la app y
  dibuja sólo un ícono sobre un color, así que ahí el degradado no se puede
  reproducir. Se usa el personaje dentro de un círculo `#FA586F` sobre el
  morado `#280C3D`, con `assets/native/android12_splash_icon.png` como ícono.
  Esa carpeta no está en la lista de `assets` de `pubspec.yaml` — es sólo
  insumo de build, no se empaqueta.

Las dos secciones que siguen explican de dónde salen ese rojo y ese PNG, porque
las dos primeras versiones se veían mal y la razón no es evidente.

### El fondo del ícono: por qué #FA586F y no blanco

Los dos PNG no son lo mismo y conviene tenerlo claro antes de tocarlos:

| Archivo | Contenido | Fondo |
|---|---|---|
| `icon.png` (1024×1024) | personaje + engranaje | `#FA586F` **pintado en el archivo**, opaco |
| `adaptive-icon.png` (500×500) | sólo el personaje recortado | transparente (alfa 0) |

O sea: el rojo es parte del arte, no un relleno agregado. El **blanco sí era un
relleno**, y venía del `app.json` de Expo
(`adaptiveIcon.backgroundColor: "#FFFFFF"`). Como `adaptive-icon.png` es
transparente, ese blanco se veía en el launcher y, arrastrado al splash de
Android 12, dejaba un círculo blanco flotando sobre el morado sin relación con
el ícono que el usuario acababa de tocar.

Ahora los tres usan `#FA586F`, el rojo que ya traía `icon.png`: ícono
adaptativo, ícono legacy y círculo del splash muestran la misma imagen.

> Esto **cambia el ícono en la pantalla de inicio** de quien ya tenga la app
> instalada, en cuanto actualice. Es un cambio deliberado.

### El recorte circular

De un ícono adaptativo sólo se ve el círculo central (72 de 108 dp), y en el
splash de Android 12 pasa lo mismo (768 de 1152 px). Lo que tiene que caber en
ese diámetro es la **diagonal** del dibujo, no su ancho — un cuadrado inscrito
en el círculo es bastante más chico que el cuadrado que lo contiene.

La figura mide 296×494 dentro de su PNG: alta y angosta, con el engranaje en la
esquina superior izquierda. Las dos primeras versiones no consideraron esto y
se notaba:

- **Ícono adaptativo**: con `inset: 20` la diagonal daba 74.6 dp sobre 72
  disponibles, y se comían los pies y parte del engranaje. Con `inset: 24` son
  64.7 dp y queda aire.
- **Splash de Android 12**: `assets/native/android12_splash_icon.png` se
  generaba escalando el PNG completo a un cuadrado de 768, así que el
  engranaje quedaba fuera del círculo. Ahora se recorta la caja real del dibujo
  (296×494 en la posición 31,6) y se escala a 371×619 centrado — diagonal 722
  sobre 768 disponibles.

Ese PNG lo genera [tool/build_android12_splash_icon.ps1](tool/build_android12_splash_icon.ps1),
que mide la caja del dibujo por alfa y hace la cuenta solo. Si cambia
`adaptive-icon.png`:

```bash
powershell -File tool/build_android12_splash_icon.ps1
dart run flutter_native_splash:create
```

## Entorno de desarrollo (VSCode)

El proyecto traía sólo `.idea/` de Android Studio, así que VSCode no ofrecía
nada. Ahora hay `.vscode/` con:

- **`launch.json`** — Android (debug/profile/release), Edge, Chrome y servidor
  web en `localhost:8080`.
- **`tasks.json`** — levantar el emulador, analizar, tests, compilar AAB y APK,
  instalar, verificar la firma, regenerar ícono y splash, limpiar.
  (`Ctrl+Shift+P` > *Tasks: Run Task*.)
- **`settings.json`** — formato al guardar, 80 columnas, carpetas generadas
  fuera de la búsqueda.
- **`extensions.json`** — recomienda las extensiones Dart y Flutter.

> **Si VSCode "no detecta con qué compilar", casi siempre es que no hay
> dispositivo, no que falte el compilador.** Sin emulador levantado ni teléfono
> conectado no hay ningún destino Android. Levántalo con la tarea "Levantar
> emulador Android" (`flutter emulators --launch Pixel_4`) y espera a que
> aparezca en `flutter devices`: al arrancar figura unos segundos como
> *offline*.

El SDK de Flutter se toma del PATH. Si alguna vez no lo encuentra, en
`settings.json` está comentada la línea `dart.flutterSdkPath` lista para
apuntarla a mano.

## Nivel de API y actualizaciones

Play Console exige apuntar a **Android 16 (API 36)**. Ya se cumple: el binario
sale con `targetSdkVersion 36` y `compileSdkVersion 36`, verificado con
`aapt2 dump badging` sobre el APK de release.

Flutter 3.47 ya trae 36 por defecto, pero en
[android/app/build.gradle.kts](android/app/build.gradle.kts) queda como piso
explícito (`maxOf(flutter.targetSdkVersion, 36)`): si alguna vez se compila con
un Flutter más viejo, el target no puede caer por debajo de lo que Play acepta.
Cuando Google suba el requisito, se sube esa constante.

El `minSdk` es 24 (Android 7), el default de Flutter, desde que se sacó Firebase
— era él quien obligaba a 23 como mínimo.

Las dependencias directas están todas en su última versión. Quedan tres
transitivas atrás (`cli_util`, `material_color_utilities`, `test_api`): las fija
el SDK de Flutter, así que sólo se mueven al actualizar Flutter.

## Web: sólo para previsualizar

Se agregó la plataforma web (`web/`) para poder mirar la UI sin un dispositivo
Android a mano:

```bash
flutter run -d chrome                       # abre el navegador solo
flutter run -d web-server --web-port 8080 --web-hostname 0.0.0.0
```

El `--web-hostname 0.0.0.0` importa: atado sólo a `127.0.0.1`, en Windows
`localhost` puede resolver a `::1` y la conexión no entra.

**Ojo con un detalle que costó encontrar:** la primera versión abría en blanco.
`main()` hacía `await SystemChrome.setPreferredOrientations(...)` antes de
`runApp`, y en navegadores de escritorio `screen.orientation.lock()` se rechaza
fuera de pantalla completa. La promesa fallaba, `runApp` nunca corría y no había
nada que ver ni error visible. Ahora ese bloqueo se salta con `kIsWeb`.

**No es un objetivo de publicación**, pero **buscar sí funciona** en el
navegador. Lo que no está ahí:

| | En web | Por qué |
|---|---|---|
| Elegir imagen y buscar | Funciona | — |
| Historial | No | `path_provider` no tiene implementación web |
| Recortar | No | el recortador es una pantalla nativa |

Las dos cosas que faltan se detectan con `HistoryService.isAvailable` y
`ImagePrepService.isAvailable`: en web el marcador y el botón de recortar no se
dibujan, y el Historial explica por qué está vacío, en vez de ofrecer botones
que fallan al tocarlos.

### El crash de `Image.file`

La primera versión se caía apenas elegías una imagen:

```
Assertion failed: !kIsWeb
"Image.file is not supported on Flutter Web."
```

La app guardaba la imagen elegida como un `File` de `dart:io` y la dibujaba con
`Image.file`. En web eso es una aserción, no un error recuperable: la pantalla
entera se cae.

El arreglo no fue tapar el `Image.file` con un `if (kIsWeb)`, sino cambiar lo
que se guarda: ahora la imagen elegida es un
[PickedImage](lib/models/picked_image.dart) con **bytes** en vez de una ruta.
`Image.memory` funciona en las tres plataformas, el multipart se arma con
`MultipartFile.fromBytes`, y el hash del historial sale de esos mismos bytes.

De paso desapareció un parche feo: al quitar algo del historial había que
copiar su imagen a temporales antes de borrarla, porque si no, volver a
guardarla fallaba — el archivo de origen ya no existía. Con los bytes en
memoria ese problema no existe.

> **Ningún test de Dart podía cazar esto.** `kIsWeb` es una constante de
> compilación: en los tests de VM vale `false`, así que `Image.file` nunca
> lanza ahí. La única forma de verlo es compilar para web y abrir la página.

## Repaso visual

La app es de hace años y arrastraba cosas del port directo desde React Native.
Lo que se cambió:

- **El selector de imagen se desbordaba.** Era un `SizedBox` fijo de 350x350;
  con el padding de la pantalla pedía 382px, así que en teléfonos de 360dp
  Flutter pintaba la franja amarilla y negra de overflow. Ahora es un cuadrado
  que se adapta al ancho.
- **`picture.png` salía estirado.** Es un ícono de línea de 512x512 y se
  dibujaba con `BoxFit.cover` llenando los 350x350 de borde a borde. Ahora es
  un estado vacío con borde punteado, el ícono a tamaño normal y el texto
  dentro.
- **El aviso del 90% dejó de ser un cartel fijo.** Ese texto había nacido como
  `Alert.alert` en el original y se había convertido en una tarjeta ámbar
  permanente arriba del resultado. Ahora el porcentaje se muestra con color y
  barra (verde ≥90, ámbar ≥80, rojo bajo eso) y un veredicto en palabras. El
  criterio es el mismo; deja de haber un cartel que se lee una vez y estorba
  siempre.
- **El resultado muestra las dos imágenes.** La que buscaste y el fotograma
  encontrado, uno sobre otro y etiquetados. Comparar a ojo es la forma más
  rápida de saber si sirvió.
- **Las miniaturas de "Más resultados" eran de 80x45.** A ese tamaño no se
  reconoce una escena, que es justo para lo que sirve esa pantalla. Ahora son
  de 128x72 en tarjetas.
- **Tipografía del tema en vez de `fontSize` fijo.** "Acerca de" tenía todo en
  `fontSize: 20` escrito a mano, que ignora el tamaño de letra del sistema.
- **Modo oscuro.** El `app.json` forzaba `"userInterfaceStyle": "light"`. Ahora
  sigue al sistema, con las dos paletas definidas en
  [lib/theme.dart](lib/theme.dart). Los estados vacíos usaban `Colors.black26`
  y `Colors.black54` fijos, invisibles sobre fondo oscuro; ahora salen del tema.
- **El drawer abría con un hueco.** Tiene encabezado con ícono y nombre.

### Bugs que sólo aparecieron al ejecutar la app

Con el emulador andando y capturas por `adb`, salieron cuatro cosas que ni el
análisis estático ni los tests podían ver:

- **El ícono del estado vacío tenía un recuadro gris.** `picture.png` trae
  píxeles casi transparentes en el fondo; al tintarlo para que siguiera al tema,
  se hacían visibles. Se reemplazó por un ícono de Material.
- **"Acerca de" abría con un hueco enorme.** El GIF de imgur pesa casi 5 MB y
  `Image.network` no dibuja nada mientras carga. Ahora hay estado de carga y de
  error.
- **El diálogo de imagen repetida decía "Buscando en trace.moe…" detrás.** El
  indicador quedaba visible mientras se esperaba la respuesta del usuario, o
  sea justo cuando *no* hay ninguna consulta en curso.
- **La hora salía siempre en 24h.** Estaba armada a mano; el teléfono estaba en
  12h y no coincidía con su propio reloj. Ahora se pide con `TimeOfDay.format`,
  que respeta el ajuste del sistema.

Y en modo oscuro, el verde `#2E7D32` de la barra de confianza tenía poco
contraste sobre fondo negro, así que esa paleta tiene tonos aclarados aparte.

### Tests de renderizado

Como no hay dispositivo a mano, [test/screens_render_test.dart](test/screens_render_test.dart)
dibuja cada pantalla en 320x568, 360x640 y 412x915. Si algo se sale, el
"RenderFlex overflowed" de Flutter se convierte en un test que falla.

No es decorativo: al escribir el repaso visual, esos tests cazaron dos bugs
propios antes de que llegaran al teléfono. Uno era cosmético (una fila de datos
que se desbordaba con textos largos) y el otro no: un
`Row(crossAxisAlignment: stretch)` le pasaba altura infinita a la miniatura y
**"Más resultados" no llegaba a dibujarse**.

## Paso 2 — Confirmar el versionCode ✅ (con un supuesto)

`pubspec.yaml` quedó en `version: 2.2.0+3`, y el binario sale con
`versionName 2.2.0` / `versionCode 3`. La migración salió como `2.1.0+2`; la
2.2.0 suma el clip guardado, las notas y el visor. Si la 2.1.0+2 nunca llegó a
publicarse no pasa nada: Play sólo exige que el código suba, no que vaya de a
uno.

Son dos números distintos y sólo uno le importa a Play:

| | Qué es | Valor |
|---|---|---|
| `versionName` | El texto que se ve en Play y en "Acerca de". No lo compara nadie. | `2.2.0` |
| `versionCode` | Entero que Play usa para saber qué es más nuevo. **Debe subir siempre.** | `3` |

La última versión publicada fue la **1.1** — ese es un versionName, no puede ser
un versionCode porque los códigos son enteros. Su versionCode era **1**: el
`eas.json` del proyecto Expo no tiene `autoIncrement` y `app.json` no declara
`android.versionCode`, así que EAS lo dejó en el default.

Ese es el supuesto. Si en algún momento se subió a mano, Play va a rechazar el
bundle y **el mensaje de error dice el mínimo exacto**. En ese caso: sube el
número en `pubspec.yaml` y recompila, son 30 segundos. También puedes
adelantarte mirando *Play Console > Producción > Historial de versiones*: ahí
el código va entre paréntesis al lado del nombre.

## Paso 3 — Build y publicación

```bash
flutter build appbundle --release
# salida: build/app/outputs/bundle/release/app-release.aab
```

Verifica la firma antes de subir:

```bash
# En esta máquina el JDK es el de Android Studio y no está en el PATH:
export JAVA_HOME="D:/Program Files/android/jbr"

"$JAVA_HOME/bin/jarsigner" -verify -verbose:summary -certs \
  build/app/outputs/bundle/release/app-release.aab

# Huella, para comparar con Play Console. El -J-Duser.language=en no es
# opcional: en español este keytool revienta con MissingFormatArgumentException.
"$JAVA_HOME/bin/keytool" -J-Duser.language=en -printcert \
  -jarfile build/app/outputs/bundle/release/app-release.aab
```

Y el nivel de API con que salió el binario:

```bash
"$LOCALAPPDATA/Android/Sdk/build-tools/36.0.0/aapt2.exe" dump badging \
  build/app/outputs/flutter-apk/app-release.apk | head -2
```

Sube primero a un canal de **pruebas internas** en Play Console y confirma que
la reconoce como actualización de la app existente (mismo `applicationId`,
misma firma) y no como app nueva. Recién ahí promuévela a producción.

Ya no necesitas EAS Build: `flutter build appbundle` corre en local. Si quieres
CI, Codemagic o GitHub Actions cubren el mismo rol.

### R8: el aviso de "optimización del código DEX"

Play Console avisó *"La optimización del código DEX está por debajo de nuestro
umbral — Ofuscación (1%)"*, con la advertencia de que menos de 25% en cualquier
categoría puede afectar la visibilidad de la app. La causa era el
`build.gradle.kts` de la plantilla: `isMinifyEnabled = false` e
`isShrinkResources = false`, o sea R8 apagado. Nadie lo había apagado a
propósito; venía así desde el primer commit.

Desde la 2.2.0 el release pasa por R8, que achica, optimiza y ofusca el código
Java/Kotlin (plugins y embedding de Flutter). El código Dart no entra en esa
cuenta: va compilado a código nativo aparte.

- **Reglas.** Cada plugin trae las suyas (image_cropper para uCrop y OkHttp,
  `jni` para el puente de `path_provider`, media3 para `video_player`) y el
  plugin de Gradle de Flutter suma las del embedding.
  [`proguard-rules.pro`](android/app/proguard-rules.pro) queda casi vacío y dice
  qué va ahí si un plugin nuevo lo necesita.
- **`path_provider` usa JNI**, que busca clases por nombre: justo lo que R8 puede
  romper al renombrar. Se revisó que sólo llama a clases del sistema
  (`Context`, `Environment`, `File`), que no se renombran.
- **Hay que probar el release, no el debug.** R8 sólo corre en release, así que
  un bug de ofuscación no aparece con `flutter run`. Antes de subir:
  `flutter build apk --release` y recorrer buscar, recortar, compartir hacia la
  app, historial y el visor del clip.
- **Stack traces legibles.** Con el código ofuscado, los errores de Java en Play
  Console salen con nombres como `a.b.c`. El mapeo queda en
  `build/app/outputs/mapping/release/mapping.txt`; el `.aab` lo lleva adentro y
  Play Console lo toma de ahí. Si en *Explorador de App Bundle > Descargas* no
  aparece el archivo de desofuscación, se sube a mano.

## Equivalencias de dependencias

| Expo / RN | Flutter |
|---|---|
| `@react-navigation/drawer` | `Drawer` del `Scaffold` + rutas con nombre |
| `expo-image-picker` | `image_picker` |
| `allowsEditing` + `aspect` | `image_cropper` |
| `firebase` (SDK web) | *(eliminado — ver más abajo)* |
| — | `path_provider` + `crypto` (historial local) |
| — | `video_player` (el clip de la escena encontrada) |
| — | `receive_sharing_intent` (recibir imágenes de otras apps) |
| `nanoid` | `uuid` |
| `fetch` | `http` |
| `expo-clipboard` | `Clipboard` de `flutter/services.dart` |
| `Linking.openURL` | `url_launcher` |
| `Alert.alert` | `SnackBar` / `AlertDialog` |
| `ActivityIndicator` | `CircularProgressIndicator` |
| `VirtualizedList` | `ListView.separated` |
| `app.json` > `icon` / `adaptiveIcon` | `flutter_launcher_icons` |
| `app.json` > `splash` | `flutter_native_splash` |
| EAS Build | `flutter build appbundle` |

## Se eliminó Firebase

El original subía la imagen a Firebase Storage sólo para conseguir una URL
pública, y le pasaba esa URL a trace.moe, que después iba a descargarla. La API
acepta el archivo directo por POST multipart, así que ese rodeo sobraba entero.

Ahora [`TraceMoeApi.searchByFile`](lib/services/trace_moe_api.dart) manda la
imagen en un `MultipartRequest` y listo. Lo que se fue con eso:

- `firebase_core` y `firebase_storage` como dependencias.
- El paso de `flutterfire configure` y el `google-services.json` — ya no hay
  nada nativo de Firebase que configurar.
- El plugin `com.google.gms.google-services` en los dos `.gradle.kts`, y el
  `minSdk = 23` que Firebase forzaba (vuelve al de Flutter).
- Una subida completa de la imagen por búsqueda: antes se transfería dos veces
  (al bucket, y del bucket a trace.moe).
- El bucket dejando cada imagen buscada con una URL pública para siempre.

El APK casi no cambió de tamaño — 51.8 MB a 51.6 MB — porque el peso son los
~48 MB del motor de Flutter para las tres ABIs, no Firebase. El `.aab` entrega
sólo la ABI de cada dispositivo, así que la descarga real ronda un tercio.

Límite nuevo: trace.moe acepta hasta 25 MB por subida directa. La app avisa
antes de intentarlo.

## Preparar la imagen antes de buscar

Tres cosas salen de la [documentación de trace.moe](https://soruly.github.io/trace.moe-api/#/docs),
citadas para no perder de dónde vienen:

> *"The recommended resolution is 640 x 360px. Higher resolution doesn't yield
> better search results. The algorithm is also resistant to jpeg artifacts, so
> you don't have to use uncompressed formats like png."*

> *"trace.moe can detect black borders automatically and cut away unnecessary
> parts of the images that would affect search result accuracy. This is useful
> if your image is a screencap from a smartphone or iPad that contains black
> bars."*

Qué se hace con eso:

- **`cutBorders` activado.** Es un parámetro de query
  ([trace_moe_api.dart](lib/services/trace_moe_api.dart)) y sale gratis. Se
  verificó que también funciona con subida multipart, no sólo con `url=`.
- **Recorte opcional** con [image_cropper](https://pub.dev/packages/image_cropper),
  en [image_prep_service.dart](lib/services/image_prep_service.dart). La
  proporción **16:9 viene preseleccionada** porque es la de un fotograma, pero
  no está bloqueada — hay `Original`, `4x3` y `square`, y el marco se mueve
  libre. La idea es que el usuario decida qué enfocar, no imponerle un recorte.
- **Reescalado.** Al elegir, `image_picker` baja la imagen a 1280 px por lado
  (reescalado nativo, rápido). Si además se recorta, el recortador termina en
  **640 px por lado**: un 16:9 sale exactamente en 640×360, lo recomendado; un
  cuadrado en 640×640. Se usa tope por lado y no tamaño fijo para no achatar
  recortes de otra proporción.

  No se baja directo a 640 al elegir porque de esa imagen puede salir un
  recorte, y recortar un 640 deja muy poco. 1280 es el intermedio: liviano para
  subir tal cual, y con margen para recortar.

### Recortar es opcional, no un peaje

La primera versión abría el recortador apenas se elegía la imagen. Está mal: si
la imagen ya es un fotograma limpio — lo normal si la guardaste de Twitter o
del propio reproductor — no hay nada que recortar y el recorte sólo agrega un
paso entre tú y el resultado.

Ahora elegir la imagen lleva directo a **Realizar búsqueda**, y el recorte es un
botón sobre la imagen. Cancelar el recorte deja la imagen como estaba en vez de
descartarla.

Debajo de la imagen dice cuándo conviene recortar, para que no haya que
adivinarlo: *"Se envía tal cual. Recorta sólo si sobra algo que no es la escena:
barras, la interfaz del reproductor o el borde de una foto a la pantalla."*

`cutBorders` sólo quita franjas negras. El recorte manual cubre el resto: la
interfaz del reproductor, el marco del televisor en una foto, o dos personajes
cuando te interesa uno.

> Ojo con Android: `image_cropper` exige declarar `UCropActivity` en el
> `AndroidManifest.xml`. Sin eso la app crashea al abrir el recortador.

Como la imagen recortada es un archivo distinto, tiene otro hash y cuenta como
otra búsqueda para el historial. Es lo correcto: recortar distinto es preguntar
otra cosa.

## Historial local de búsquedas

`HistoryView.js` y `SettingsView.js` sólo mostraban "Función no disponible".
Ahora las dos pantallas hacen algo, y no hay backend detrás: todo vive en
`<datos de la app>/historial/` — un `index.json` con los resultados y una copia
de cada imagen buscada, y en `historial/escenas/` el clip y las miniaturas (ver
"El clip se guarda con la búsqueda"). La app no sube nada de esto; lo único que
lo saca del teléfono es el respaldo del sistema (ver "Respaldo de Android").

- **Guardar es automático** (se apaga en Configuración). Antes era opt-in: había
  que acordarse de tocar el marcador. El problema es que el historial es lo que
  permite reconocer una imagen ya buscada y devolver el resultado sin consultar,
  y eso sólo funciona si la búsqueda quedó guardada — dejarlo librado a la
  memoria del usuario significaba desperdiciar cuota (100 búsquedas diarias) en
  imágenes que la app ya había resuelto. El marcador sigue estando y ahora sirve
  para *quitar* del historial lo que no valía la pena.
- **No se repite una búsqueda ya hecha.** Al buscar se calcula el SHA-256 de la
  imagen y se compara con lo guardado. Si coincide, sale un diálogo con el
  resultado anterior y su fecha: *Ver guardado* (gratis e instantáneo) o
  *Buscar de nuevo*. Esto sólo pega con imágenes byte a byte idénticas — una
  recomprimida o recortada es otra imagen y se busca igual.
- **Configuración** muestra cuántas búsquedas hay, cuánto ocupan y permite
  borrar todo. El borrado uno por uno está en el Historial.
- **Se busca dentro del historial.** A partir de cinco entradas aparece un campo
  de texto que filtra por título del anime, por sus títulos alternativos (así
  "gochiusa" encuentra *Gochuumon wa Usagi desu ka??*) y por nombre de archivo.
  Ignora tildes y puntuación, así que "rezero" encuentra *Re:ZERO*. Mira todas
  las coincidencias de cada búsqueda, no sólo la principal: si la buena era la
  tercera de la lista, buscarla por su nombre encuentra igual la entrada. También
  busca en las notas.
- **Cada búsqueda guardada puede llevar una nota** ("la canción del ending",
  "para recomendársela a alguien"). El clip dice *qué* escena era; la nota dice
  *para qué* se guardó, que es lo que se olvida. Se escribe desde la pantalla
  del resultado, se ve en la lista del historial y sobrevive a "Buscar de
  nuevo". Anotar algo en una búsqueda sin guardar la guarda.
- **La lista muestra la escena**, con una marca de ▶ si su clip quedó guardado.
  Si no hay miniatura guardada (búsquedas viejas), muestra la imagen buscada.

Detalle no obvio: en disco se guarda **el nombre** del archivo de imagen, no su
ruta absoluta. En iOS el contenedor de la app cambia de UUID entre
instalaciones, así que una ruta absoluta persistida deja el historial sin
imágenes; la ruta se rearma al leer. Hay tests de eso en
[test/saved_search_test.dart](test/saved_search_test.dart).

## Identificar la serie, no el archivo

Hasta acá el resultado se encabezaba con `filename`, que es el nombre del
archivo del release —`[SubsPlease] Bocchi the Rock! - 03 (1080p) [A1B2C3].mkv`—
y el usuario tenía que deducir el anime leyendo un nombre de torrent.

La API ya sabía el resto; sólo había que pedírselo. La búsqueda ahora va a
`/search?cutBorders&anilistInfo`, y cada coincidencia trae un objeto `anilist`
con el id, los títulos (romaji, inglés, japonés), los títulos alternativos, la
portada, el formato, el año, la cantidad de episodios y la marca `isAdult`.

- **El título principal es el romaji** y el inglés queda debajo. Es el nombre
  con el que la serie circula en foros, en los sitios de seguimiento y en los
  propios nombres de archivo, así que es el que sirve para seguir buscando por
  fuera de la app. Tocarlo lo copia.
- **Botones a AniList y a MyAnimeList.** El segundo sólo si el título está allá
  (`idMal`); hay series que no.
- **El nombre del archivo sigue estando**, más abajo: dice el grupo que
  subtituló y la calidad, que es justo lo que hace falta para ir a buscar ese
  episodio en concreto.
- **Filtro de contenido para adultos** en Configuración, apagado de fábrica.
  Cuando está puesto, las coincidencias con `isAdult` se descartan antes de
  llegar a la pantalla. Si *todas* lo eran, el mensaje lo dice — decir "no se
  encontró nada" mandaría a buscar de nuevo, y a gastar otra búsqueda, por algo
  que decidió la propia app.
- **Las entradas viejas del historial no se rompen**: `anilist` es opcional y,
  cuando falta, el título vuelve a ser el nombre del archivo.

La documentación de trace.moe sugiere evitar `cutBorders` y `anilistInfo` para
no ocupar al servidor de más, pero eso apunta a bots que disparan búsquedas en
paralelo y chocan con el límite de concurrencia. Acá hay una persona buscando de
a una imagen.

### El clip de la escena

Cada coincidencia venía con un campo `video` que la app guardaba en el historial
y no usaba nunca. Es un clip de unos segundos del momento exacto del match, y
verlo es lo que termina de confirmar el resultado: un cuadro suelto se parece a
muchas escenas, el movimiento y el audio no.

`video_player` trae ExoPlayer, que agrega al manifest dos permisos normales
(`ACCESS_NETWORK_STATE` y `WAKE_LOCK`) y uno interno de androidx con nivel
`signature`. Ninguno pide confirmación al usuario ni hay que declararlo en Play,
pero conviene saber que están: hasta ahora la app sólo pedía `INTERNET`.

El clip arranca solo, en bucle y sin sonido, como un GIF; el botón del altavoz
lo enciende. Debajo queda siempre la miniatura, que es lo que se ve mientras carga
y lo que queda si el clip no llega (sin red, o en las plataformas sin
`video_player`: Windows y Linux, donde corren las pruebas).

### El clip se guarda con la búsqueda

Las URLs de la miniatura y del clip caducan: la API responde 410, *"Preview link
has expired"*, y no documenta cuánto duran. Sin una copia, abrir una búsqueda
guardada días después mostraba el título y nada más, justo cuando el clip es lo
que recuerda por qué se guardó.

Por eso, apenas una búsqueda queda guardada (autoguardado, marcador, o al abrir
una entrada vieja a la que le falte), `HistoryService.saveMedia` baja a
`historial/escenas/` el clip de la coincidencia principal (el mismo `size=l` con audio
que se reproduce) y la miniatura de cada coincidencia. Corre en segundo plano y
no demora la pantalla del resultado; si las URLs ya caducaron, falla callado y
la pantalla sigue usando las URLs como antes.

- **Dónde quedan.** En el índice, cada entrada lleva `media`: la URL tal como
  vino en el resultado → el nombre del archivo bajado. La clave es la URL y no
  la posición: al volver a buscar la misma imagen cambian los resultados, y una
  copia vieja no puede quedar pegada a una coincidencia que no es la suya; las
  que dejan de corresponder se borran.
- **Cuánto ocupa.** Un clip dura como mucho 5 s a 640px y una miniatura es de
  320px, así que es poco por búsqueda, pero con el autoguardado se suma en cada
  una. Lo que ocupa se ve en Configuración y se borra con el historial.
- **El índice pasa por una fila.** La descarga termina cuando termina, y si su
  escritura se cruzara con un borrado, uno de los dos se perdería. Todas las
  lecturas y escrituras de `index.json` van en orden, y lo que se baja para una
  entrada que ya no existe se borra en vez de quedar suelto.
- **El índice se escribe entero o no se escribe.** Primero a `index.json.tmp` y
  después se renombra encima: si la app se cerrara a mitad de una escritura, un
  índice cortado se descartaría con todo el historial adentro.
- **Copias que desaparecen.** Si el índice anota una copia cuyo archivo ya no
  está (lo que deja restaurar un respaldo de Android), al abrir la entrada se
  quita del índice y se intenta bajar de nuevo; si la URL caducó, la entrada
  queda sin la marca de ▶ en vez de prometer un clip que no hay.

### Respaldo de Android

Sin reglas propias, Android respalda en la cuenta de Google del usuario todo lo
que hay en los datos de la app (si el usuario tiene el respaldo activado, que es
lo habitual). El historial vive en `app_flutter/` —`path_provider` usa
`getDir("flutter")`—, que entra en ese respaldo. O sea que hasta la 2.1.0 el
historial **sí** volvía al reinstalar, aunque la pantalla de Configuración
dijera lo contrario.

El respaldo en la nube tiene un **tope de 25 MB por app**, y si se pasa, Android
no respalda *nada*: ni el historial ni `ajustes.json`. Con un clip por búsqueda
guardada, el tope se pasa rápido.

Por eso `historial/escenas/` queda fuera, con dos archivos porque Android cambió
el formato:

- [`res/xml/data_extraction_rules.xml`](android/app/src/main/res/xml/data_extraction_rules.xml)
  para Android 12 en adelante: excluye las escenas sólo del respaldo en la nube;
  el traspaso directo entre teléfonos no tiene tope y las lleva.
- [`res/xml/backup_rules.xml`](android/app/src/main/res/xml/backup_rules.xml)
  para Android 11 y anteriores, donde la regla vale para los dos casos.

El índice, las imágenes buscadas y los ajustes siguen respaldándose: pesan poco y
son lo que permite reconocer una imagen ya buscada sin gastar cuota. El texto de
Configuración ahora dice que el respaldo del sistema es lo único que lo saca del
teléfono.

Para probarlo: `adb shell bmgr backupnow com.shindou_astrea.itsukiengine` y
mirar en el logcat que no aparezca `Quota exceeded`.

### El clip a pantalla completa

Tocar el clip, o el botón ⛶ al lado del altavoz, lo abre a pantalla completa
con pausa, barra para adelantar y volver, sonido y **compartir**. La app vive en
vertical, pero el visor deja girar el teléfono mientras está abierto y vuelve a
vertical al cerrarse.

- **Usa el mismo reproductor que la vista previa.** El clip sigue desde donde
  iba, con el sonido como estaba, y no se vuelve a pedir a trace.moe. Por lo
  mismo, el visor no lo libera al cerrarse.
- **Compartir** (`share_plus`) manda el clip con un nombre legible ("Bocchi the
  Rock - ep 3 - 03m04.mp4", no el UUID de la copia) y un texto con serie,
  episodio y minuto, que WhatsApp y Telegram ponen como mensaje. Sale de la copia
  guardada; si no la hay, lo baja en el momento, y si la URL ya caducó, lo
  dice. Para guardarlo en la galería se elige Google Fotos o Archivos en la hoja
  de compartir: no hay botón propio, porque escribir en la galería pide permisos
  de almacenamiento en Android 9 y anteriores.

### De dónde sale la imagen

El camino real por el que se llega a buscar un fotograma es verlo en otra app.
Antes había que guardarlo en la galería, entrar a Itsuki y volver a elegirlo.

- **Compartir desde otra app.** Con los `intent-filter` de `SEND` y
  `SEND_MULTIPLE` para `image/*`, Itsuki aparece en la hoja de compartir del
  sistema y la imagen llega directo al selector.  De un envío de varias se toma
  la primera. No hace falta permiso de almacenamiento: el sistema entrega la
  imagen con un permiso temporal sobre su `content://` y el plugin la copia a la
  caché de la app.
- **`compileSdk` subió a 37.** `receive_sharing_intent` se compila contra la API
  37 y exige lo mismo de quien dependa de él, así que sin esto el build falla
  con *"requires libraries and applications that depend on it to compile against
  version 37 or later"*. **`targetSdk` se queda en 36**, que es lo que pide Play
  y lo que fija el comportamiento en tiempo de ejecución; compilar contra una
  API más nueva que el target es la combinación normal. El AGP 9.1 avisa que su
  máximo recomendado es 36: el aviso se silencia con
  `android.suppressUnsupportedCompileSdk=37` en `android/gradle.properties`.
- **`launchMode` pasó de `singleTop` a `singleTask`**, que es lo que pide
  `receive_sharing_intent` para que compartir con la app ya abierta reuse la
  instancia en vez de apilar una segunda. Es el único cambio de este lote que no
  se puede verificar sin un teléfono: conviene mirar, en las pruebas internas,
  que compartir dos imágenes seguidas no deje dos Itsuki en la lista de apps
  recientes.
- **Cámara.** Tocar el cuadro ahora pregunta galería o cámara. La cámara sirve
  para la tele o el monitor de al lado; después se recorta para dejar sólo la
  escena. No se declara el permiso `CAMERA`: `image_picker` lanza la cámara del
  sistema por intent y, si el permiso estuviera declarado, Android lo exigiría
  en tiempo de ejecución sin necesidad.

En iOS falta la mitad nativa: recibir imágenes compartidas necesita una *Share
Extension* creada desde Xcode, que no se puede escribir desde acá. El código
Dart ya la contempla; en cuanto exista el target, funciona sin tocar nada más.

## Cuota de trace.moe

Sí hay límite, y está documentado en
[soruly.github.io/trace.moe-api/#/limits](https://soruly.github.io/trace.moe-api/#/limits):
**100 búsquedas diarias por dirección IP** para quien no patrocina, contadas en
una ventana móvil de 24 horas. Aparte hay un límite de 100 peticiones por minuto
y una concurrencia de 1. Las búsquedas que fallan no gastan cuota.

Antes eso sólo se notaba al agotarlo, cuando la búsqueda fallaba con un 402.
Ahora:

- **Inicio muestra cuántas quedan**, en gris, y en rojo cuando quedan diez o
  menos. El dato sale de `/me`, que no consume cuota, y se actualiza con lo que
  informa cada búsqueda (la respuesta trae `quota` y `quotaUsed`).
- **Configuración tiene la misma cuota con un botón de refrescar**, y explica
  que se va liberando sola.
- **Los errores dicen qué pasó**: 402 es la cuota diaria, 403 es la clave
  rechazada, 429 es haber ido demasiado rápido y 503 es el servidor saturado
  (este último antes caía en el "respondió con un error (503)" genérico).
- **Clave de API opcional**, en Configuración. Es para quien patrocina
  trace.moe. Vacía es lo normal y lo que la propia documentación recomienda para
  una app distribuida: *"If your program is a distributed app like a mobile app,
  send the API request directly from your clients without using an API Key"* —
  así cada usuario gasta la cuota de su propia IP en vez de que todos compartan
  la de una sola clave. Va en la cabecera `x-trace-key`; el `?key=` que también
  aparece por ahí la API lo ignora en silencio, y al guardarla se comprueba
  contra `/me` para no descubrir una clave mal pegada recién al buscar.

## Diferencias deliberadas respecto al original

- **"Ver más resultados" ahora funciona.** En Expo el botón existía pero sólo
  mostraba "seguimos trabajando", aunque `MoreResponseView.js` ya estaba escrito.
  Como la pantalla se portó igual, se conectó de verdad.
- **Se eliminó el botón "Ver Resultados".** El original navegaba con un botón
  aparte y a veces había que tocarlo dos veces porque el `fetch` no había
  resuelto (de ahí el aviso "si el botón no carga, toca nuevamente"). Ahora se
  navega cuando el resultado ya llegó.
- **Los `Alert.alert` ya no se disparan dentro del render.** En el original se
  llamaban desde el cuerpo del componente, así que se re-disparaban en cada
  rebuild. El aviso del 90% pasó a ser color y veredicto sobre el propio
  porcentaje (ver "Repaso visual").
- **La versión en "Acerca de" se lee del binario** con `package_info_plus`, en
  vez de estar escrita a mano.
- **Permisos de almacenamiento eliminados.** El `app.json` pedía `CAMERA_ROLL`,
  `READ_EXTERNAL_STORAGE` y `WRITE_EXTERNAL_STORAGE`; `image_picker` usa el
  selector del sistema y no necesita ninguno. Menos fricción en la review de Play.
- **Se añadió `INTERNET` al manifest principal.** `flutter create` sólo lo pone
  en los manifests de debug y profile: sin esto el APK de release se queda sin red.
- **El recorte ya no es 1:1.** El original usaba `allowsEditing` con
  `aspect: [1,1]`, que para un fotograma de anime es la proporción equivocada.
  Ahora hay recorte con 16:9 sugerido — ver "Preparar la imagen" más abajo.

## Pendientes conocidos

- **El bucket viejo sigue ahí.** La app ya no lo usa, pero el proyecto Firebase
  `itsuki-engine` conserva todo lo que se subió mientras la versión Expo estuvo
  publicada, con URLs públicas. Conviene entrar a la consola, revisar que las
  reglas no estén en modo test y borrar lo acumulado. El `apiKey` estaba
  commiteado en el repo original
  ([firebaseConfig.tsx](../itsuki-engine/src/database/firebaseConfig.tsx));
  para Firebase web eso no es un secreto en sí, pero si las reglas están
  abiertas, cualquiera puede escribir en el bucket.
- **Compartir a la app está sin probar en un dispositivo.** Los `intent-filter`
  y el cambio de `launchMode` a `singleTask` están puestos y el APK compila, pero
  que Itsuki aparezca en la hoja de compartir y que no se apilen dos instancias
  sólo se ve en un teléfono. Es lo primero que conviene mirar en las pruebas
  internas.
- **iOS no recibe imágenes compartidas.** Falta la *Share Extension*, que se
  crea desde Xcode (target nuevo + app group) y no se puede escribir desde el
  proyecto Flutter. El lado Dart ya está.
- **El historial no se sincroniza.** No hay backend, y agregarlo traería de
  vuelta lo que se acaba de sacar. Lo que sí hay es el respaldo del propio
  Android (ver "Respaldo de Android"): al reinstalar vuelven las búsquedas, sin
  sus clips.
- **iCloud respalda las escenas.** En iOS no hay tope como el de Android, así
  que no se excluyen; dejarlas fuera exige marcar la carpeta con
  `NSURLIsExcludedFromBackupKey` desde código nativo.
