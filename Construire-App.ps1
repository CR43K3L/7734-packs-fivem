# Construit, dans le dossier "sortie" :
#   - 7734.exe        : l'application (Installateur.ps1 + packs.json + logo + images + version)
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

# 1. L'application
$a = @('/nologo', '/target:winexe', '/optimize+', "/out:$app", '/reference:System.Windows.Forms.dll',
       '/win32manifest:source\app.manifest',   # toujours lancé en administrateur
       '/resource:Installateur.ps1,Installateur.ps1', '/resource:packs.json,packs.json',
       '/resource:logo.png,logo.png', '/resource:version.txt,version.txt', "/resource:$dll,BarreDesTaches.dll")
if (Test-Path 'icone.ico') { $a += '/win32icon:icone.ico' }
if (Test-Path 'images') { foreach ($img in Get-ChildItem 'images' -File) { $a += "/resource:images\$($img.Name),images\$($img.Name)" } }
$a += 'source\Lanceur.cs', 'source\Version.g.cs'
Invoke-Csc $a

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
