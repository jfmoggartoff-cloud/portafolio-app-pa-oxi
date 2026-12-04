<#
  PROINVERSIÓN · Acceso directo «como aplicación» a una presentación interactiva
  ---------------------------------------------------------------------------------
  Crea un ícono en el Escritorio y en el menú Inicio que abre la presentación en Microsoft Edge
  en MODO APLICACIÓN: ventana propia, sin barra de direcciones ni pestañas, con ícono de PROINVERSIÓN
  en la barra de tareas. No instala nada: solo crea el acceso directo y su ícono (.ico).

  USO (TI, en cada pantalla de sala) — con la URL publicada en el servidor institucional:
    powershell -ExecutionPolicy Bypass -File crear_acceso_directo.ps1 -Url "https://SERVIDOR/RUTA/cartera-app-pa-html/"

  Otras opciones:
    -Vista presentador | audiencia | index   Qué abre el ícono (por defecto: index, para elegir la vista).
    -Nombre "…"                              Nombre del ícono.
    -Carpeta "C:\…\cartera-app-pa-html"      Copia LOCAL (sin servidor ni internet) en lugar de -Url.
    -TodosLosUsuarios                        Escritorio público y menú Inicio de todos (requiere administrador).
    -Eliminar                                Quita los accesos directos creados con ese nombre.

  Si el antivirus bloquea el script, guárdelo con otro nombre y vuelva a ejecutarlo.
#>
param(
  [string]$Url,
  [string]$Carpeta,
  [ValidateSet('index', 'presentador', 'audiencia')][string]$Vista = 'index',
  [string]$Nombre = 'Portafolio de Inversiones · PROINVERSIÓN',
  [switch]$TodosLosUsuarios,
  [switch]$Eliminar
)
$ErrorActionPreference = 'Stop'

# ---------- Dónde se crean los accesos directos ----------
if ($TodosLosUsuarios) {
  $escritorio = [Environment]::GetFolderPath('CommonDesktopDirectory')
  $inicio     = Join-Path ([Environment]::GetFolderPath('CommonStartMenu')) 'Programs'
  $dirIcono   = Join-Path $env:ProgramData 'PROINVERSION\Presentaciones'
} else {
  $escritorio = [Environment]::GetFolderPath('Desktop')
  $inicio     = Join-Path ([Environment]::GetFolderPath('StartMenu')) 'Programs'
  $dirIcono   = Join-Path $env:LOCALAPPDATA 'PROINVERSION\Presentaciones'
}
$archivoLnk = ($Nombre -replace '[\\/:*?"<>|]', '-') + '.lnk'
$destinos = @((Join-Path $escritorio $archivoLnk), (Join-Path $inicio $archivoLnk))

if ($Eliminar) {
  foreach ($d in $destinos) { if (Test-Path $d) { Remove-Item $d -Force; Write-Host "Eliminado: $d" } }
  return
}

# ---------- Dirección que se abrirá ----------
$pagina = @{ index = 'index.html'; presentador = 'presentador.html'; audiencia = 'audiencia.html' }[$Vista]
if ($Url) {
  if ($Url -notmatch '^https?://') { throw 'La URL debe empezar con http:// o https://' }
  $base = $Url -replace '(index|presentador|audiencia)\.html.*$', ''
  if (-not $base.EndsWith('/')) { $base += '/' }
  $destino = if ($Vista -eq 'index') { $base } else { $base + $pagina }
} elseif ($Carpeta) {
  $ruta = Join-Path (Resolve-Path $Carpeta).Path $pagina
  if (-not (Test-Path $ruta)) { throw "No se encontró $ruta. Indique la carpeta de la presentación (la que contiene index.html)." }
  $destino = ([Uri]$ruta).AbsoluteUri
} else { throw 'Indique -Url (servidor) o -Carpeta (copia local).' }

# ---------- Navegador: Edge (o Chrome si no hubiera Edge) ----------
$navegador = @(
  "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
  "$env:LOCALAPPDATA\Microsoft\Edge\Application\msedge.exe",
  "$env:ProgramFiles\Google\Chrome\Application\chrome.exe",
  "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
  "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe"
) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $navegador) { throw 'No se encontró Microsoft Edge ni Google Chrome en este equipo.' }

# ---------- Ícono: accent de PROINVERSIÓN (paralelogramo rojo), en varios tamaños ----------
New-Item -ItemType Directory -Force -Path $dirIcono | Out-Null
$ico = Join-Path $dirIcono 'proinversion-presentacion.ico'
Add-Type -AssemblyName System.Drawing
function New-PngAccent([int]$t) {
  $bmp = New-Object Drawing.Bitmap $t, $t
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'; $g.Clear([Drawing.Color]::Transparent)
  $k = $t / 64.0                                            # misma forma que favicon.png (64 px)
  $pts = [Drawing.PointF[]]@(
    (New-Object Drawing.PointF (26 * $k), (5 * $k)), (New-Object Drawing.PointF (60 * $k), (5 * $k)),
    (New-Object Drawing.PointF (39 * $k), (60 * $k)), (New-Object Drawing.PointF (5 * $k), (60 * $k)))
  $pincel = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 0xE1, 0x26, 0x1D))
  $g.FillPolygon($pincel, $pts); $g.Dispose(); $pincel.Dispose()
  $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
  return , $ms.ToArray()
}
$tamanos = 256, 48, 32, 16
$imgs = foreach ($t in $tamanos) { , (New-PngAccent $t) }
$fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter $fs
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$tamanos.Count)
$offset = 6 + 16 * $tamanos.Count
for ($i = 0; $i -lt $tamanos.Count; $i++) {
  $t = $tamanos[$i]; $dim = if ($t -ge 256) { 0 } else { $t }
  $w.Write([byte]$dim); $w.Write([byte]$dim); $w.Write([byte]0); $w.Write([byte]0)
  $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$imgs[$i].Length); $w.Write([uint32]$offset)
  $offset += $imgs[$i].Length
}
foreach ($b in $imgs) { $w.Write([byte[]]$b) }
$w.Close(); $fs.Close()

# ---------- Accesos directos ----------
$sh = New-Object -ComObject WScript.Shell
foreach ($d in $destinos) {
  New-Item -ItemType Directory -Force -Path (Split-Path $d) | Out-Null
  $lnk = $sh.CreateShortcut($d)
  $lnk.TargetPath = $navegador
  $lnk.Arguments = "--app=`"$destino`""
  $lnk.WorkingDirectory = Split-Path $navegador
  $lnk.IconLocation = "$ico,0"
  $lnk.Description = "Presentación interactiva PROINVERSIÓN · $destino"
  $lnk.Save()
  Write-Host "Creado: $d"
}
Write-Host ''
Write-Host "Abre: $destino"
Write-Host 'Para proyectar: Win + P → Extender; en el presentador pulse «Abrir vista de audiencia» y, en esa ventana, F (pantalla completa).'
