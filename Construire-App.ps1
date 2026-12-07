# Construit, dans le dossier "sortie" :
#   - 7734.exe        : l'application compilée (projet C# app\7734.csproj, avec packs.json + logo + images + version)
#   - 7734 Setup.exe  : le programme d'installation à distribuer (il contient 7734.exe)
# La version vient de version.txt (ex. 1.0.0). Relancez ce script après chaque modification.

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

$csc = 'C:\Windows\Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { $csc = 'C:\Windows\Microsoft.NET\Framework\v4.0.30319\csc.exe' }
if (-not (Test-Path $csc)) { throw 'Compilateur .NET Framework (csc.exe) introuvable.' }

$version = (Get-Content 'version.txt' -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw "version.txt doit contenir une version du type 1.0.0 (actuellement : '$version')." }
$config = Get-Content 'packs.json' -Raw -Encoding UTF8 | ConvertFrom-Json
if (-not (Test-Path 'logo.png')) { throw 'logo.png manquant.' }
foreach ($p in $config.packs) {
    if ($p.image -and $p.image -notmatch '://' -and -not (Test-Path $p.image)) {
        Write-Warning "Image manquante pour '$($p.nom)' : $($p.image) (le logo sera affiché à la place)"
    }
}

# Scripts en UTF-8 avec BOM pour que Windows PowerShell lise les accents
$utf8Bom = New-Object Text.UTF8Encoding $true
foreach ($s in 'Installateur.ps1', 'source\Setup.ps1', 'Studio.ps1') {
    $chemin = Join-Path $PSScriptRoot $s
    [IO.File]::WriteAllText($chemin, [IO.File]::ReadAllText($chemin, [Text.Encoding]::UTF8), $utf8Bom)
}

# Numéro de version inscrit dans les deux .exe (visible dans Propriétés > Détails)
$v4 = "$version.0"
@"
using System.Reflection;
[assembly: AssemblyVersion("$v4")]
[assembly: AssemblyFileVersion("$v4")]
[assembly: AssemblyInformationalVersion("$version")]
[assembly: AssemblyCopyright("7734")]
"@ | Set-Content 'source\Version.g.cs' -Encoding UTF8

$sortie = Join-Path $PSScriptRoot 'sortie'
[IO.Directory]::CreateDirectory($sortie) | Out-Null
$app = Join-Path $sortie '7734.exe'
$setup = Join-Path $sortie '7734 Setup.exe'

function Invoke-Csc([string[]]$Arguments) {
    & $csc @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Échec de la compilation (code $LASTEXITCODE). Si l'erreur parle d'un fichier utilisé, fermez 7734 et relancez." }
}

# 0. Petite bibliothèque pour l'icône dans la barre des tâches (chargée par l'app et le setup)
# Construite dans un dossier temporaire : la copie de sortie\ peut être utilisée par 7734 Studio ouvert
$dll = Join-Path $env:TEMP ('BarreDesTaches_' + [Guid]::NewGuid().ToString('N') + '.dll')
Invoke-Csc @('/nologo', '/target:library', '/optimize+', "/out:$dll", 'source\BarreDesTaches.cs')
try { Copy-Item -LiteralPath $dll -Destination (Join-Path $sortie 'BarreDesTaches.dll') -Force } catch { }

# 1. L'application : programme C# compilé (dossier app\, .NET Framework 4.8)
$dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
if (-not $dotnet) { throw 'dotnet introuvable : installez le SDK .NET (https://dotnet.microsoft.com/download) pour compiler l''application.' }
if (Test-Path 'images') {
    # Images allégées pour l'appli (lancement bien plus rapide, setup bien plus léger) :
    # JPEG de 2560 px de large au plus, embarqué sous images\<nom>.jpg (l'appli le trouve à la place de l'original).
    # Les originaux restent intacts dans images\ ; les versions allégées sont gardées dans sortie\images-app.
    Add-Type -AssemblyName System.Drawing
    $dossierAllege = Join-Path $sortie 'images-app'
    [IO.Directory]::CreateDirectory($dossierAllege) | Out-Null
    $jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
    $qualite = New-Object Drawing.Imaging.EncoderParameters 1
    $qualite.Param[0] = New-Object Drawing.Imaging.EncoderParameter([Drawing.Imaging.Encoder]::Quality, [long]85)
    $avant = 0L; $apres = 0L
    foreach ($img in Get-ChildItem 'images' -File) {
        $avant += $img.Length
        $cible = Join-Path $dossierAllege "$($img.Name).jpg"
        $original = $true
        if ((Test-Path -LiteralPath $cible) -and (Get-Item -LiteralPath $cible).LastWriteTimeUtc -ge $img.LastWriteTimeUtc) { $original = $false }
        else {
            $src = [Drawing.Image]::FromFile($img.FullName)
            try {
                # Transparence réelle : on garde l'original (un JPEG la remplirait de noir)
                $transparent = $false
                if ([Drawing.Image]::IsAlphaPixelFormat($src.PixelFormat)) {
                    $mini = New-Object Drawing.Bitmap($src, 48, 48)
                    for ($x = 0; $x -lt 48 -and -not $transparent; $x++) { for ($y = 0; $y -lt 48; $y++) { if ($mini.GetPixel($x, $y).A -lt 250) { $transparent = $true; break } } }
                    $mini.Dispose()
                }
                $dejaLeger = $img.Extension -eq '.jpg' -and $src.Width -le 2560
                if (-not $transparent -and -not $dejaLeger) {
                    $l = [Math]::Min(2560, $src.Width); $h = [int][Math]::Round($src.Height * $l / $src.Width)
                    $bmp = New-Object Drawing.Bitmap($l, $h)
                    $g = [Drawing.Graphics]::FromImage($bmp)
                    $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'HighQuality'; $g.PixelOffsetMode = 'HighQuality'
                    $g.DrawImage($src, 0, 0, $l, $h)
                    $g.Dispose()
                    $bmp.Save($cible, $jpeg, $qualite)
                    $bmp.Dispose()
                    $original = $false
                }
            } finally { $src.Dispose() }
        }
        # Le projet app\7734.csproj embarque sortie\images-app\*.jpg, et l'original quand il n'y a pas de version allégée
        if ($original) {
            if (Test-Path -LiteralPath $cible) { Remove-Item -LiteralPath $cible -Force }
            $apres += $img.Length
        }
        else { $apres += (Get-Item -LiteralPath $cible).Length }
    }
    # Versions allégées d'images retirées du dossier images\ : on ne les embarque plus
    foreach ($j in Get-ChildItem $dossierAllege -Filter '*.jpg' -File) {
        if (-not (Test-Path -LiteralPath (Join-Path 'images' $j.BaseName))) { Remove-Item -LiteralPath $j.FullName -Force }
    }
    Write-Host ("Images : {0:N0} Mo -> {1:N0} Mo dans l'appli" -f ($avant / 1MB), ($apres / 1MB))
}
& powershell -NoProfile -ExecutionPolicy Bypass -File 'app\Generer-Controles.ps1'
if ($LASTEXITCODE -ne 0) { throw 'Échec de la génération des contrôles (app\Generer-Controles.ps1).' }
$construction = Join-Path $env:TEMP ('7734_build_' + [Guid]::NewGuid().ToString('N'))
& $dotnet.Source build 'app\7734.csproj' -c Release --no-incremental -nologo -v:minimal `
    "-p:Version=$version" "-p:FileVersion=$v4" "-p:AssemblyVersion=$v4" "-p:OutDir=$construction\"
if ($LASTEXITCODE -ne 0) { throw "Échec de la compilation de l'application (code $LASTEXITCODE)." }
try { Copy-Item -LiteralPath (Join-Path $construction '7734.exe') -Destination $app -Force }
catch { throw 'Impossible de remplacer sortie\7734.exe : fermez 7734 (icône près de l''horloge > Quitter) et relancez.' }
Remove-Item -LiteralPath $construction -Recurse -Force -ErrorAction SilentlyContinue

# 2. Le programme d'installation (contient l'application)
$a = @('/nologo', '/target:winexe', '/optimize+', "/out:$setup", '/reference:System.Windows.Forms.dll', '/reference:System.Core.dll',
       '/resource:source\Setup.ps1,Setup.ps1', '/resource:logo.png,logo.png', '/resource:version.txt,version.txt',
       "/resource:$app,7734.exe", "/resource:$dll,BarreDesTaches.dll")
if (Test-Path 'icone.ico') { $a += '/win32icon:icone.ico' }
$a += 'source\SetupLanceur.cs', 'source\Version.g.cs'
Invoke-Csc $a

Write-Host "Version $version construite :"
Write-Host "  $app"
Write-Host "  $setup   <- le fichier à distribuer"
