# Reglas propias de R8 para el build de release (ver build.gradle.kts).
#
# Está casi vacío a propósito: cada plugin trae las suyas (image_cropper para
# uCrop y OkHttp, jni para el puente que usa path_provider, media3 para
# video_player) y el plugin de Gradle de Flutter agrega las del embedding.
#
# path_provider_android llama por JNI, por nombre, sólo a clases del sistema
# (android.content.Context, android.os.Environment, java.io.File), que R8 no
# renombra. Si un plugin nuevo busca clases propias por nombre, su regla -keep
# va acá, con una línea que diga cuál y por qué.
