# Tests de « Créer votre pack » : une étape par catégorie, un seul mod par catégorie, ReShade et ENB du joueur.
# Lancement : powershell -ExecutionPolicy Bypass -File tests\Createur.Tests.ps1
# Tout se passe dans un dossier temporaire : ni le vrai FiveM, ni GTA V, ni %APPDATA% ne sont touchés.

$ErrorActionPreference = 'Stop'
$racineProjet = Split-Path -Parent $PSScriptRoot
. (Join-Path $racineProjet 'Installateur.ps1') -ChargerSeulement

$Script:Reussis = 0
$Script:Echecs = New-Object Collections.Generic.List[string]
function Test-Que([string]$Nom, [scriptblock]$Verif) {
    try {
        $ok = & $Verif
        if ($ok) { $Script:Reussis++; Write-Host "  ok    $Nom" -ForegroundColor DarkGreen }
        else { $Script:Echecs.Add($Nom); Write-Host "  ECHEC $Nom" -ForegroundColor Red }
    } catch { $Script:Echecs.Add("$Nom ($($_.Exception.Message))"); Write-Host "  ECHEC $Nom : $($_.Exception.Message)" -ForegroundColor Red }
}
function Get-Erreur([scriptblock]$Bloc) { try { & $Bloc; return $null } catch { return $_.Exception.Message } }

# ---- Dossier de test
$base = Join-Path $env:TEMP ('7734-tests-createur-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$Script:DossierParam = Join-Path $base 'appdata'
$Script:FichierParam = Join-Path $Script:DossierParam 'parametres.json'
$Script:FichierRecettes = Join-Path $Script:DossierParam 'packs-composes.json'
$Script:DossierImports = Join-Path $Script:DossierParam 'imports'
$Script:DossierTelechargements = Join-Path $base 'telechargements'
$Script:DossierArchives = Join-Path $base 'packs-gardes'
$fivem = Join-Path $base 'FiveM.app'
$gta = Join-Path $base 'GTA V'
$sources = Join-Path $base 'sources'
foreach ($d in "$fivem\citizen\common\data", "$fivem\plugins", $gta, $Script:DossierParam, $sources) { [IO.Directory]::CreateDirectory($d) | Out-Null }
[IO.File]::WriteAllText("$fivem\citizen\common\data\origine.dat", 'citizen d''origine')
[IO.File]::WriteAllText("$gta\GTA5.exe", 'exe')
Set-Parametre 'chemin_gta' $gta

function New-ZipTest([string]$Chemin, [hashtable]$Fichiers) {
    $z = [IO.Compression.ZipFile]::Open($Chemin, 'Create')
    try {
        foreach ($k in $Fichiers.Keys) {
            $e = $z.CreateEntry($k)
            $w = New-Object IO.StreamWriter($e.Open()); $w.Write([string]$Fichiers[$k]); $w.Close()
        }
    } finally { $z.Dispose() }
}

$Script:Config = [pscustomobject]@{
    serveur   = ''
    catalogue = @(
        [pscustomobject]@{ id = 'el-ciel-a'; nom = 'Ciel orange'; categorie = 'Ciel'; taille = '200 Mo'; version = '1.0'; impact = 'leger' },
        [pscustomobject]@{ id = 'el-ciel-b'; nom = 'Ciel bleu'; categorie = ' ciel '; taille = '300 Mo'; version = '1.0'; impact = 'leger' },
        [pscustomobject]@{ id = 'el-route'; nom = 'Route HD'; categorie = 'Route'; taille = '1 Go'; version = '1.0'; impact = 'moyen'; incompatibles = @('el-eau') },
        [pscustomobject]@{ id = 'el-eau'; nom = 'Eau claire'; categorie = 'Eau'; taille = '100 Mo'; version = '1.0'; impact = 'leger' },
        [pscustomobject]@{ id = 'el-vieux'; nom = 'Vieux mod'; categorie = 'Stations essence'; taille = '10 Mo'; version = '1.0' }
    )
}
$etCiel = $Script:EtapesCreateur | Where-Object { $_.Nom -eq 'Ciel' }
$etRoute = $Script:EtapesCreateur | Where-Object { $_.Nom -eq 'Route' }
$etEau = $Script:EtapesCreateur | Where-Object { $_.Nom -eq 'Eau' }

Write-Host 'Étapes'
Test-Que '10 étapes dans l''ordre, ReShade et ENB acceptent un import' {
    ($Script:EtapesCreateur.Nom -join '|') -eq 'Arbres|Végétation|Route|Lampadaires|Ciel|Plage|Eau|Sang (BloodFX)|ReShade|ENB' -and
    (@($Script:EtapesCreateur | Where-Object { $_.Import }).Nom -join '|') -eq 'ReShade|ENB'
}
Test-Que 'mods d''une étape : catégorie sans tenir compte des majuscules ni des espaces' {
    (@(Get-ModsEtape $etCiel).id -join '|') -eq 'el-ciel-b|el-ciel-a' -and @(Get-ModsEtape ($Script:EtapesCreateur | Where-Object { $_.Nom -eq 'Plage' })).Count -eq 0
}

Write-Host 'Un seul mod par étape'
Test-Que 'choisir un ciel puis un autre : le premier est remplacé' {
    $r1 = Set-ChoixEtape @() $etCiel 'el-ciel-a'
    $r2 = Set-ChoixEtape $r1.Selection $etCiel 'el-ciel-b'
    $r1.Ok -and $r2.Ok -and ($r2.Selection -join '|') -eq 'el-ciel-b' -and (Get-ChoixEtape $r2.Selection $etCiel) -eq 'el-ciel-b'
}
Test-Que 'jeu de base : le choix de l''étape est retiré, les autres restent' {
    $r = Set-ChoixEtape @('el-ciel-a', 'el-route') $etCiel ''
    $r.Ok -and ($r.Selection -join '|') -eq 'el-route' -and (Get-ChoixEtape $r.Selection $etCiel) -eq ''
}
Test-Que 'mod d''une autre catégorie refusé, sélection inchangée' {
    $r = Set-ChoixEtape @('el-ciel-a') $etCiel 'el-route'
    -not $r.Ok -and ($r.Selection -join '|') -eq 'el-ciel-a' -and $r.Message -like '*ne fait pas partie*'
}
Test-Que 'incompatibilité entre étapes : refus clair, sélection inchangée' {
    $r = Set-ChoixEtape @('el-route', 'el-ciel-a') $etEau 'el-eau'
    -not $r.Ok -and ($r.Selection -join '|') -eq 'el-route|el-ciel-a' -and $r.Message -like '*ne peut pas aller avec*'
}

Write-Host 'ReShade et ENB du joueur'
[IO.File]::WriteAllText("$sources\MonPreset.ini", '[preset]')
New-ZipTest "$sources\MonEnb.zip" @{ 'Mon ENB v2/enbseries.ini' = 'enb du joueur'; 'Mon ENB v2/d3d11.dll' = 'dll'; 'Mon ENB v2/enbseries/effect.fx' = 'fx'; 'LISEZ-MOI.txt' = 'notes' }
New-ZipTest "$sources\ReshadeComplet.zip" @{ 'ReShade/dxgi.dll' = 'dxgi'; 'ReShade/ReShade.ini' = 'ini'; 'ReShade/reshade-shaders/Shaders/a.fx' = 'fx' }
New-ZipTest "$sources\PasUnEnb.zip" @{ 'photo.png' = 'x' }
[IO.File]::WriteAllText("$sources\texte.txt", 'x')

Test-Que 'plan : ENB à la racine de l''archive -> dossier de GTA V' {
    $p = Get-PlanImport 'enb' @('Mon ENB v2/enbseries.ini', 'Mon ENB v2/d3d11.dll', 'Mon ENB v2/enbseries/effect.fx', 'LISEZ-MOI.txt')
    $p.Fichiers.Count -eq 3 -and @($p.Fichiers | Where-Object { $_.Cible -ne 'gta' }).Count -eq 0 -and
    (@($p.Fichiers.Rel | Sort-Object) -join '|') -eq 'd3d11.dll|enbseries.ini|enbseries\effect.fx'
}
Test-Que 'plan : ReShade complet -> FiveM.app\plugins ; preset seul -> ReShadePreset.ini' {
    $p = Get-PlanImport 'reshade' @('ReShade/dxgi.dll', 'ReShade/ReShade.ini', 'ReShade/reshade-shaders/Shaders/a.fx')
    $q = Get-PlanImport 'reshade' @('MonPreset.ini')
    (@($p.Fichiers.Rel | Sort-Object) -join '|') -eq 'plugins\dxgi.dll|plugins\ReShade.ini|plugins\reshade-shaders\Shaders\a.fx' -and
    $q.Fichiers.Count -eq 1 -and $q.Fichiers[0].Rel -eq 'plugins\ReShadePreset.ini' -and $q.Fichiers[0].Cible -eq 'fivem'
}
Test-Que 'plan : archive déjà rangée comme un mod (dossier GTA V) gardée telle quelle' {
    $p = Get-PlanImport 'enb' @('GTA V/enbseries.ini')
    $p.Fichiers.Count -eq 1 -and $p.Fichiers[0].Cible -eq 'gta' -and $p.Fichiers[0].Rel -eq 'enbseries.ini'
}
Test-Que 'import refusé : mauvais format, archive sans ENB' {
    $a = Get-Erreur { Import-FichierPerso 'enb' "$sources\texte.txt" }
    $b = Get-Erreur { Import-FichierPerso 'enb' "$sources\PasUnEnb.zip" }
    $c = Get-Erreur { Import-FichierPerso 'enb' "$sources\MonPreset.ini" }
    $a -like '*archive de ton ENB*' -and $b -like '*Aucun ENB reconnu*' -and $c -like '*archive de ton ENB*'
}
Test-Que 'import accepté : copié dans les données de l''appli, nom d''origine affiché' {
    $Script:ImpEnb = Import-FichierPerso 'enb' "$sources\MonEnb.zip"
    $Script:ImpRs = Import-FichierPerso 'reshade' "$sources\MonPreset.ini"
    (Test-Path (Get-CheminImport $Script:ImpEnb)) -and (Get-NomImport $Script:ImpEnb) -eq 'MonEnb.zip' -and (Get-NomImport $Script:ImpRs) -eq 'MonPreset.ini'
}
Test-Que 'chemin d''import : pas de sortie du dossier' { $null -eq (Get-CheminImport '..\x') -and $null -eq (Get-CheminImport 'C:\x') }

Write-Host 'Enregistrement et installation'
Test-Que 'pack avec seulement un import : enregistré ; pack vide refusé' {
    $vide = Get-Erreur { Save-Recette (New-Recette 'Vide' @()) }
    $r = New-Recette 'Juste mon ENB' @(); $r.enb_import = $Script:ImpEnb
    $s = Save-Recette $r
    $vide -like '*au moins un élément*' -and (Get-Recette $s.id).enb_import -eq $Script:ImpEnb
}
Test-Que 'publication : les fichiers importés ne partent pas' {
    $r = New-Recette 'X' @('el-ciel-a'); $r.enb_import = $Script:ImpEnb
    $c = Get-CorpsPublication $r
    -not $c.Contains('enb_import') -and -not $c.Contains('reshade_import')
}

$Script:DerniersLiens = [pscustomobject]@{ 'el-ciel-a' = 'https://drive.google.com/file/d/AAAAAAAAAAAAciel/view' }
New-ZipTest "$sources\AAAAAAAAAAAAciel.zip" @{ 'mods/ciel.rpf' = 'ciel' }
function Receive-FichierDrive([string]$Lien, [string]$Destination) { [IO.File]::Copy((Join-Path $sources ((Get-DriveId $Lien) + '.zip')), $Destination, $true) }
function Write-Journal([string]$Message) { }

$Script:R = New-Recette 'Mon pack' @('el-ciel-a'); $Script:R.enb_import = $Script:ImpEnb; $Script:R.reshade_import = $Script:ImpRs
$Script:R = Save-Recette $Script:R
Test-Que 'installation : mod du catalogue, ENB et preset du joueur dans la même couche' {
    Install-Recette $Script:R $fivem
    $c = @(Get-Couches $fivem)
    (Get-Content "$fivem\mods\ciel.rpf" -Raw) -eq 'ciel' -and (Get-Content "$gta\enbseries.ini" -Raw) -eq 'enb du joueur' -and
    (Test-Path "$gta\enbseries\effect.fx") -and -not (Test-Path "$gta\LISEZ-MOI.txt") -and
    (Get-Content "$fivem\plugins\ReShadePreset.ini" -Raw) -eq '[preset]' -and $c[-1].Etat.type -eq 'recette'
}
Test-Que 'fichiers importés gardés après l''installation' { (Test-Path (Get-CheminImport $Script:ImpEnb)) -and (Test-Path (Get-CheminImport $Script:ImpRs)) }
Test-Que 'état : à jour, puis modifié si l''ENB importé change' {
    $a = Get-EtatRecette $Script:R @(Get-Couches $fivem)
    $r2 = ConvertTo-Recette $Script:R; $r2.enb_import = ''
    $a -eq 'ajour' -and (Get-EtatRecette $r2 @(Get-Couches $fivem)) -eq 'modifie'
}
Test-Que 'import supprimé du PC : message clair avant l''installation' {
    $r = ConvertTo-Recette $Script:R; $r.reshade_import = 'reshade-00000000-absent.ini'
    (Test-ModsInstallables $r) -like '*n''est plus sur ce PC*'
}
Test-Que 'désinstaller : retour à l''état d''avant' {
    $null = Uninstall-Recette $Script:R $fivem
    -not (Test-Path "$gta\enbseries.ini") -and -not (Test-Path "$fivem\plugins\ReShadePreset.ini") -and -not (Test-Path "$fivem\mods\ciel.rpf")
}

try { [IO.Directory]::Delete($base, $true) } catch { }
Write-Host ''
if ($Script:Echecs.Count) {
    Write-Host "$($Script:Echecs.Count) échec(s), $($Script:Reussis) réussi(s) :" -ForegroundColor Red
    $Script:Echecs | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "Tous les tests passent ($($Script:Reussis))." -ForegroundColor Green
