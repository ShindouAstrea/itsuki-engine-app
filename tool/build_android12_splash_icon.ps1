# Genera assets/native/android12_splash_icon.png a partir de
# assets/images/adaptive-icon.png.
#
# Por que hace falta un PNG aparte: en Android 12+ el sistema dibuja el icono
# del splash dentro de un CIRCULO de 2/3 del lienzo (768 de 1152 px). Lo que
# tiene que caber en ese diametro es la DIAGONAL del dibujo, no su ancho: un
# cuadrado inscrito en un circulo es bastante mas chico que el cuadrado que lo
# contiene. Escalando el PNG completo a un cuadrado de 768 el engranaje quedaba
# fuera del circulo.
#
# Uso (desde la raiz del proyecto):
#   powershell -File tool/build_android12_splash_icon.ps1
#   dart run flutter_native_splash:create
#
# Windows: usa System.Drawing. Si alguna vez hay que correrlo en otra
# plataforma, la misma cuenta se puede hacer con el paquete `image` de Dart.

Add-Type -AssemblyName System.Drawing

$projectDir = Split-Path -Parent $PSScriptRoot
$sourcePath = Join-Path $projectDir 'assets\images\adaptive-icon.png'
$outPath = Join-Path $projectDir 'assets\native\android12_splash_icon.png'

$src = [System.Drawing.Image]::FromFile($sourcePath)

# Caja real del dibujo dentro del PNG (pixeles con alfa > 8). Se mide en vez de
# asumir, porque adaptive-icon.png tiene bastante espacio vacio a la derecha.
$probe = New-Object System.Drawing.Bitmap $src
$minX = $probe.Width; $minY = $probe.Height; $maxX = -1; $maxY = -1
for ($y = 0; $y -lt $probe.Height; $y++) {
  for ($x = 0; $x -lt $probe.Width; $x++) {
    if ($probe.GetPixel($x, $y).A -gt 8) {
      if ($x -lt $minX) { $minX = $x }
      if ($x -gt $maxX) { $maxX = $x }
      if ($y -lt $minY) { $minY = $y }
      if ($y -gt $maxY) { $maxY = $y }
    }
  }
}
$probe.Dispose()

$cw = $maxX - $minX + 1
$ch = $maxY - $minY + 1
$crop = New-Object System.Drawing.Rectangle $minX, $minY, $cw, $ch

# Se deja un 6% de aire respecto del circulo de 768.
$diag = [Math]::Sqrt($cw * $cw + $ch * $ch)
$scale = (768 * 0.94) / $diag
$w = [int][Math]::Round($cw * $scale)
$h = [int][Math]::Round($ch * $scale)

$canvas = New-Object System.Drawing.Bitmap 1152, 1152
$g = [System.Drawing.Graphics]::FromImage($canvas)
$g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality

$dest = New-Object System.Drawing.Rectangle ([int](( 1152 - $w ) / 2)), ([int](( 1152 - $h ) / 2)), $w, $h
$g.DrawImage($src, $dest, $crop, [System.Drawing.GraphicsUnit]::Pixel)
$g.Dispose()

$canvas.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)
$canvas.Dispose()
$src.Dispose()

Write-Output ("caja del dibujo: {0}x{1} en ({2},{3})" -f $cw, $ch, $minX, $minY)
Write-Output ("escalado a {0}x{1} centrado en 1152x1152 (diagonal {2:N0}, disponible 768)" -f $w, $h, [Math]::Sqrt($w * $w + $h * $h))
Write-Output ("escrito: {0}" -f $outPath)
