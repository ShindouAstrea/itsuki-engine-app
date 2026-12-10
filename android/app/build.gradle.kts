import java.io.FileInputStream
import java.util.Properties

// Credenciales de firma. `android/key.properties` NO se commitea (ver .gitignore).
// Si el archivo no existe, el build de release cae a la debug key para que
// `flutter run --release` siga funcionando en local.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Play Console exige apuntar a Android 16 (API 36). El valor por defecto de
// Flutter ya es 36, pero se deja como piso explicito: si en algun momento se
// compila con un Flutter mas viejo, el target no puede caer por debajo de lo
// que Play acepta sin que el build lo avise.
val playRequiredSdk = 36

// receive_sharing_intent se compila contra la API 37 y exige lo mismo de quien
// dependa de el, asi que el build falla con "requires libraries and
// applications that depend on it to compile against version 37 or later".
//
// compileSdk no es targetSdk: subirlo solo dice contra que APIs se compila. El
// comportamiento en tiempo de ejecucion lo sigue fijando targetSdk, que se
// queda en 36 porque es lo que pide Play. Es la combinacion normal.
val pluginRequiredSdk = 37

android {
    namespace = "com.shindou_astrea.itsukiengine"
    compileSdk = maxOf(flutter.compileSdkVersion, playRequiredSdk, pluginRequiredSdk)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Mismo applicationId que la app publicada en Play Console. NO CAMBIAR:
        // es lo que identifica la app como una actualizacion y no como una app nueva.
        applicationId = "com.shindou_astrea.itsukiengine"
        minSdk = flutter.minSdkVersion
        targetSdk = maxOf(flutter.targetSdkVersion, playRequiredSdk)
        // Toma version y versionCode de pubspec.yaml (`version: 2.2.0+N`).
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            // R8: achica, optimiza y ofusca el código Java/Kotlin (el de los
            // plugins y el embedding de Flutter; el Dart va compilado aparte y
            // no pasa por acá). Play Console mide la ofuscación del DEX y con
            // esto apagado marcaba 1%, por debajo del 25% que pide para no
            // afectar la visibilidad de la app.
            //
            // Los plugins traen sus propias reglas (uCrop, jni, media3) y el
            // plugin de Flutter agrega las del embedding. Lo que haga falta
            // además va en proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
