# Tests de « Composer mon pack » (v2.0) : catalogue de mods, conflits, packs composés, installation.
# Lancement : powershell -ExecutionPolicy Bypass -File tests\Composer.Tests.ps1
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

# ---- Dossier de test : paramètres, téléchargements, FiveM.app et GTA V factices
$base = Join-Path $env:TEMP ('7734-tests-composer-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$Script:DossierParam = Join-Path $base 'appdata'
$Script:FichierParam = Join-Path $Script:DossierParam 'parametres.json'
$Script:FichierRecettes = Join-Path $Script:DossierParam 'packs-composes.json'
$Script:DossierTelechargements = Join-Path $base 'telechargements'
$Script:DossierArchives = Join-Path $base 'packs-gardes'
$fivem = Join-Path $base 'FiveM.app'
$gta = Join-Path $base 'GTA V'
foreach ($d in "$fivem\citizen\common\data", "$fivem\mods", $gta, $Script:DossierParam) { [IO.Directory]::CreateDirectory($d) | Out-Null }
[IO.File]::WriteAllText("$fivem\citizen\common\data\origine.dat", 'citizen d''origine')
[IO.File]::WriteAllText("$fivem\citizen\common\data\visualsettings.dat", 'visual d''origine')
[IO.File]::WriteAllText("$fivem\mods\ancien.rpf", 'ancien mod du joueur')
[IO.File]::WriteAllText("$gta\GTA5.exe", 'exe')
Set-Parametre 'chemin_gta' $gta   # sinon Find-CheminGta irait lire le vrai dossier dans le registre

function New-ZipTest([string]$Chemin, [hashtable]$Fichiers) {
    $z = [IO.Compression.ZipFile]::Open($Chemin, 'Create')
    try {
        foreach ($k in $Fichiers.Keys) {
            $e = $z.CreateEntry($k)
            $w = New-Object IO.StreamWriter($e.Open()); $w.Write([string]$Fichiers[$k]); $w.Close()
        }
    } finally { $z.Dispose() }
}

# ---- Catalogue de démonstration
$Script:Config = [pscustomobject]@{
    serveur   = ''
    catalogue = @(
        [pscustomobject]@{ id = 'el-routes-hd'; nom = 'Routes HD'; categorie = 'Routes'; description = 'Asphalte 4K'; taille = '1,8 Go'; version = '1.0'; impact = 'moyen'; incompatibles = @('el-routes-lite') },
        [pscustomobject]@{ id = 'el-routes-lite'; nom = 'Routes légères'; categorie = 'Routes'; taille = '650 Mo'; version = '1.0'; impact = 'leger' },
        [pscustomobject]@{ id = 'el-arbres'; nom = 'Arbres de Californie'; categorie = 'Arbres et végétation'; taille = '900 Mo'; version = '2.1'; impact = 'leger' },
        [pscustomobject]@{ id = 'el-meteo'; nom = 'Ciel dramatique'; categorie = 'Météo et ciel'; taille = '1,2 Go'; version = '1.0'; impact = 'lourd'; incompatibles = @('el-enb') },
        [pscustomobject]@{ id = 'el-enb'; nom = 'ENB Soleil'; categorie = 'ENB'; taille = '300 Mo'; version = '1.0'; impact = 'moyen' },
        [pscustomobject]@{ id = 'el-sans-taille'; nom = 'Panneaux FR'; categorie = ''; impact = '' }
    )
}
$Script:PacksPublics = @(
    [pscustomobject]@{ id = 'california'; nom = 'California'; version = '1.0'; elements = @('el-routes-hd', 'el-arbres', 'el-inconnu') },
    [pscustomobject]@{ id = 'miami'; nom = 'Miami'; version = '1.0' }
)
$Script:PacksPerso = @()

Write-Host 'Catalogue'
Test-Que 'tailles lues en octets' {
    (ConvertFrom-TailleTexte '1,8 Go') -eq 1.8 * 1GB -and (ConvertFrom-TailleTexte '650 Mo') -eq 650MB -and
    (ConvertFrom-TailleTexte '1.2 GB') -eq 1.2 * 1GB -and (ConvertFrom-TailleTexte '900 Ko') -eq 900KB -and
    (ConvertFrom-TailleTexte '') -eq 0 -and (ConvertFrom-TailleTexte 'beaucoup') -eq 0
}
Test-Que 'mods groupés par catégorie, dans l''ordre du catalogue' {
    $g = @(Get-CategoriesMods)
    ($g.Nom -join '|') -eq 'Routes|Arbres et végétation|Météo et ciel|ENB|Autres' -and
    (@($g[0].Mods).nom -join '|') -eq 'Routes HD|Routes légères'
}
Test-Que 'catalogue absent : aucune catégorie, pas d''erreur' {
    $c = $Script:Config; $Script:Config = [pscustomobject]@{ packs = @() }
    try { @(Get-CategoriesMods).Count -eq 0 -and (Get-ResumeSelection @('el-arbres')).Mods.Count -eq 0 } finally { $Script:Config = $c }
}

Write-Host 'Conflits'
Test-Que 'incompatibilité dans les deux sens' {
    (Test-ModsIncompatibles 'el-routes-hd' 'el-routes-lite') -and (Test-ModsIncompatibles 'el-routes-lite' 'el-routes-hd') -and
    -not (Test-ModsIncompatibles 'el-routes-hd' 'el-arbres')
}
Test-Que 'cocher un mod compatible' {
    $r = Add-ModSelection @('el-routes-hd') 'el-arbres'
    $r.Ok -and ($r.Selection -join ',') -eq 'el-routes-hd,el-arbres'
}
Test-Que 'impossible de cocher deux mods incompatibles, message clair' {
    $r = Add-ModSelection @('el-routes-hd', 'el-arbres') 'el-routes-lite'
    -not $r.Ok -and ($r.Selection -join ',') -eq 'el-routes-hd,el-arbres' -and
    $r.Message -like '*« Routes légères » ne peut pas aller avec « Routes HD »*' -and $r.Message -like '*Décoche d''abord ce mod*'
}
Test-Que 'refus aussi quand c''est le mod coché qui liste l''autre' {
    $r = Add-ModSelection @('el-enb') 'el-meteo'
    -not $r.Ok -and @($r.Conflits) -contains 'el-enb'
}
Test-Que 'décocher puis recocher le mod refusé' {
    $s = Remove-ModSelection @('el-routes-hd', 'el-arbres') 'el-routes-hd'
    (Add-ModSelection $s 'el-routes-lite').Ok
}
Test-Que 'mod hors catalogue refusé' { -not (Add-ModSelection @() 'el-nimporte').Ok }

Write-Host 'Résumé en direct'
Test-Que 'taille totale et estimation FPS' {
    $r = Get-ResumeSelection @('el-routes-hd', 'el-arbres', 'el-meteo')
    # 1 - 0,95 x 0,98 x 0,90 = 16,2 % -> « lourd »
    $r.Mods.Count -eq 3 -and $r.Octets -eq (1.8 * 1GB + 900MB + 1.2 * 1GB) -and $r.PerteFps -eq 16 -and $r.Niveau -eq 'lourd' -and $r.TexteFps -like '*-16 %*'
}
Test-Que 'niveaux léger et moyen' {
    (Get-ResumeSelection @('el-arbres')).Niveau -eq 'leger' -and (Get-ResumeSelection @('el-routes-hd', 'el-arbres')).Niveau -eq 'moyen'
}
Test-Que 'sélection vide' { $r = Get-ResumeSelection @(); $r.Mods.Count -eq 0 -and $r.Niveau -eq '' -and $r.Taille -eq '' }
Test-Que 'mods inconnus et conflits signalés' {
    $r = Get-ResumeSelection @('el-routes-hd', 'el-routes-lite', 'el-disparu')
    @($r.Manquants) -contains 'el-disparu' -and $r.Conflits.Count -eq 1
}
Test-Que 'mod sans taille ni impact : compté, sans erreur' {
    $r = Get-ResumeSelection @('el-sans-taille'); $r.Mods.Count -eq 1 -and $r.Octets -eq 0 -and $r.PerteFps -eq 0
}

Write-Host 'Partir d''un de mes packs'
Test-Que 'pack sans « elements » : rien à retirer, il s''installe en entier comme avant' {
    @(Get-ElementsPack $Script:PacksPublics[1]).Count -eq 0 -and (Get-Erreur { New-RecetteDepuisPack $Script:PacksPublics[1] }) -like '*pas encore découpé en mods*'
}
Test-Que 'pack avec « elements » : mods connus seulement' {
    (@(Get-ElementsPack $Script:PacksPublics[0]) -join ',') -eq 'el-routes-hd,el-arbres' -and @(Get-PacksAvecMods).Count -eq 1
}
Test-Que 'recette créée depuis un pack, puis un mod retiré' {
    $r = New-RecetteDepuisPack $Script:PacksPublics[0]
    $r.base -eq 'california' -and $r.nom -eq 'California perso' -and $r.id -like 'rc-*' -and
    ((Remove-ModSelection $r.elements 'el-routes-hd') -join ',') -eq 'el-arbres'
}

Write-Host 'Packs composés enregistrés (%APPDATA%)'
Test-Que 'aucun pack au départ' { @(Get-MesRecettes).Count -eq 0 }
$Script:R1 = $null
Test-Que 'enregistrer un pack d''un seul mod (reste une liste)' {
    $Script:R1 = Save-Recette (New-Recette '  Mon pack  ' @('el-arbres'))
    $lu = @(Get-MesRecettes)
    $lu.Count -eq 1 -and $lu[0].nom -eq 'Mon pack' -and $lu[0].elements -is [array] -and ($lu[0].elements -join ',') -eq 'el-arbres' -and
    [IO.File]::ReadAllText($Script:FichierRecettes) -match '"elements":\s*\['
}
Test-Que 'modifier le même pack (même id)' {
    $Script:R1.elements = @('el-arbres', 'el-routes-hd')
    $null = Save-Recette $Script:R1
    $lu = @(Get-MesRecettes); $lu.Count -eq 1 -and $lu[0].elements.Count -eq 2
}
Test-Que 'refus : sans nom, vide, mods incompatibles' {
    (Get-Erreur { Save-Recette (New-Recette ' ' @('el-arbres')) }) -like '*nom*' -and
    (Get-Erreur { Save-Recette (New-Recette 'Vide' @()) }) -like '*au moins un élément*' -and
    (Get-Erreur { Save-Recette (New-Recette 'Bug' @('el-routes-hd', 'el-routes-lite')) }) -like '*ne peut pas aller avec*' -and
    @(Get-MesRecettes).Count -eq 1
}
Test-Que 'fichier abîmé : liste vide, pas de plantage' {
    $sauv = [IO.File]::ReadAllText($Script:FichierRecettes)
    [IO.File]::WriteAllText($Script:FichierRecettes, '{ pas du json')
    try { @(Get-MesRecettes).Count -eq 0 } finally { [IO.File]::WriteAllText($Script:FichierRecettes, $sauv) }
}
Test-Que 'publication : corps sans lien ni chemin, et refus sans serveur' {
    $c = Get-CorpsPublication $Script:R1
    (@($c.Keys) -join ',') -eq 'nom,elements,public' -and $c.elements.Count -eq 2 -and $c.public -eq $true -and
    (Get-Erreur { Publish-Recette $Script:R1 }) -like '*serveur*'
}

Write-Host 'Installation d''un pack composé'
# Liens donnés par le serveur aux membres, comme pour mes packs
$Script:DerniersLiens = [pscustomobject]@{ 'el-arbres' = 'https://drive.google.com/file/d/AAAAAAAAAAAAarbres/view'; 'el-routes-hd' = 'https://drive.google.com/file/d/BBBBBBBBBBBBroutes/view'; 'el-enb' = 'https://drive.google.com/file/d/CCCCCCCCCCCCenb/view' }
$sourcesZip = Join-Path $base 'zips'
[IO.Directory]::CreateDirectory($sourcesZip) | Out-Null
New-ZipTest "$sourcesZip\AAAAAAAAAAAAarbres.zip" @{ 'Arbres/mods/arbres.rpf' = 'arbres'; 'Arbres/citizen/common/data/visualsettings.dat' = 'visual des arbres'; 'Arbres/LISEZMOI.txt' = 'notes' }
New-ZipTest "$sourcesZip\BBBBBBBBBBBBroutes.zip" @{ 'mods/routes.rpf' = 'routes' }
New-ZipTest "$sourcesZip\CCCCCCCCCCCCenb.zip" @{ 'GTA V/enbseries.ini' = 'enb'; 'GTA V/d3d11.dll' = 'dll' }
# Téléchargement simulé : copie de l'archive locale (la reprise réelle est dans Receive-MorceauDrive, inchangée)
$Script:Telecharges = New-Object Collections.Generic.List[string]
function Receive-FichierDrive([string]$Lien, [string]$Destination) {
    $id = Get-DriveId $Lien
    $Script:Telecharges.Add($id)
    [IO.File]::Copy((Join-Path $sourcesZip "$id.zip"), $Destination, $true)
}
function Write-Journal([string]$Message) { }

Test-Que 'mod sans lien : refus clair, rien n''est touché' {
    $r = New-Recette 'Sans lien' @('el-meteo')
    $e = Get-Erreur { Install-Recette $r $fivem }
    $e -like '*Lien pas encore disponible pour : Ciel dramatique*' -and @(Get-Couches $fivem).Count -eq 0
}
Test-Que 'pack avec conflit : refusé avant tout téléchargement' {
    $r = New-Recette 'Conflit' @('el-routes-hd', 'el-routes-lite')
    $e = Get-Erreur { Install-Recette $r $fivem }
    $e -like '*ne peut pas aller avec*' -and $Script:Telecharges.Count -eq 0
}

$Script:R2 = Save-Recette (New-Recette 'Mon California' @('el-arbres', 'el-routes-hd', 'el-enb'))
Test-Que 'installation : chaque mod téléchargé, même plan que les packs' {
    Install-Recette $Script:R2 $fivem
    $couches = @(Get-Couches $fivem)
    $Script:Telecharges.Count -eq 3 -and
    (Get-Content "$fivem\mods\arbres.rpf" -Raw) -eq 'arbres' -and (Get-Content "$fivem\mods\routes.rpf" -Raw) -eq 'routes' -and
    (Get-Content "$gta\enbseries.ini" -Raw) -eq 'enb' -and -not (Test-Path "$fivem\LISEZMOI.txt") -and -not (Test-Path "$fivem\Arbres") -and
    $couches.Count -eq 2 -and $couches[0].Etat.type -eq 'nettoyage' -and $couches[1].Etat.type -eq 'recette' -and $couches[1].Etat.nom -eq 'Mon California'
}
Test-Que 'installation propre : l''ancien mod du joueur est mis de côté' { -not (Test-Path "$fivem\mods\ancien.rpf") }
Test-Que 'un mod qui touche citizen ne remplace pas tout le dossier' {
    (Get-Content "$fivem\citizen\common\data\visualsettings.dat" -Raw) -eq 'visual des arbres' -and (Get-Content "$fivem\citizen\common\data\origine.dat" -Raw) -eq 'citizen d''origine'
}
Test-Que 'archives des mods supprimées après installation' { @(Get-ChildItem $Script:DossierTelechargements -File).Count -eq 0 }
Test-Que 'état : installé et à jour' { (Get-EtatRecette $Script:R2 @(Get-Couches $fivem)) -eq 'ajour' }
Test-Que 'état : mise à jour quand un mod change de version' {
    $m = Get-ModCatalogue 'el-arbres'; $m.version = '2.2'
    try { (Get-EtatRecette $Script:R2 @(Get-Couches $fivem)) -eq 'maj' } finally { $m.version = '2.1' }
}
Test-Que 'état : modifié quand des mods sont retirés' {
    $r = ConvertTo-Recette $Script:R2; $r.elements = @('el-arbres')
    (Get-EtatRecette $r @(Get-Couches $fivem)) -eq 'modifie'
}
Test-Que 'Jouer : le pack composé est le pack actif' { $Script:Packs = @(); $Script:CheminFiveM = $fivem; (Get-PackActif).Pack.nom -eq 'Mon California' }

Test-Que 'désinstallation propre : fichiers retirés, sauvegardes remises' {
    $ok = Uninstall-Recette $Script:R2 $fivem
    $couches = @(Get-Couches $fivem)
    $ok -and -not (Test-Path "$fivem\mods\arbres.rpf") -and -not (Test-Path "$fivem\mods\routes.rpf") -and -not (Test-Path "$gta\enbseries.ini") -and
    (Get-Content "$fivem\citizen\common\data\visualsettings.dat" -Raw) -eq 'visual d''origine' -and
    $couches.Count -eq 1 -and $couches[0].Etat.type -eq 'nettoyage' -and (Get-EtatRecette $Script:R2 $couches) -eq 'absent'
}
Test-Que 'désinstaller un pack absent : rien ne bouge' { -not (Uninstall-Recette $Script:R2 $fivem) -and @(Get-Couches $fivem).Count -eq 1 }

Test-Que 'reprise : un mod déjà téléchargé en entier n''est pas retéléchargé' {
    $Script:Telecharges.Clear()
    $m = Get-ModCatalogue 'el-arbres'
    [IO.Directory]::CreateDirectory($Script:DossierTelechargements) | Out-Null
    [IO.File]::Copy("$sourcesZip\AAAAAAAAAAAAarbres.zip", (Join-Path $Script:DossierTelechargements (Get-NomTelechargementMod $m)), $true)
    Install-Recette $Script:R2 $fivem
    ($Script:Telecharges -join ',') -eq 'BBBBBBBBBBBBroutes,CCCCCCCCCCCCenb' -and (Get-EtatRecette $Script:R2 @(Get-Couches $fivem)) -eq 'ajour'
}
Test-Que 'désinstaller avec une mise à jour par-dessus : tout est retiré dans l''ordre' {
    $maj = Join-Path $base 'maj.zip'; New-ZipTest $maj @{ 'mods/patch.rpf' = 'patch' }
    Install-MiseAJour $maj $fivem
    (Get-NombreCouchesAuDessus $Script:R2 @(Get-Couches $fivem)) -eq 1 -and (Uninstall-Recette $Script:R2 $fivem) -and
    -not (Test-Path "$fivem\mods\patch.rpf") -and @(Get-Couches $fivem).Count -eq 1
}

Write-Host 'Comportements actuels (packs entiers)'
$packZip = Join-Path $base 'pack.zip'
New-ZipTest $packZip @{ 'Pack/mods/pack.rpf' = 'pack'; 'Pack/citizen/common/data/visualsettings.dat' = 'visual du pack'; 'Pack/GTA V/enbseries.ini' = 'enb du pack' }
$pack = [pscustomobject]@{ id = 'miami'; nom = 'Miami'; version = '1.0' }
Test-Que 'un pack entier remplace toujours tout le dossier citizen' {
    Install-PackDepuisArchive $pack $packZip $fivem (Join-Path $base 'tmp-pack') $true
    $c = @(Get-Couches $fivem)
    (Get-Content "$fivem\mods\pack.rpf" -Raw) -eq 'pack' -and -not (Test-Path "$fivem\citizen\common\data\origine.dat") -and
    $c[-1].Etat.type -eq 'pack' -and -not $c[-1].Etat.PSObject.Properties['elements'] -and (Get-EtatPack $pack $c) -eq 'ajour'
}
Test-Que 'installer un pack composé retire le pack entier (un seul look actif)' {
    Install-Recette $Script:R2 $fivem
    $c = @(Get-Couches $fivem)
    (Get-EtatPack $pack $c) -eq 'absent' -and -not (Test-Path "$fivem\mods\pack.rpf") -and (Test-Path "$fivem\citizen\common\data\origine.dat") -and
    (Get-EtatRecette $Script:R2 $c) -eq 'ajour'
}
Test-Que 'Tout restaurer : retour exact à l''état d''origine' {
    Remove-ToutesCouches $fivem
    (Get-Content "$fivem\mods\ancien.rpf" -Raw) -eq 'ancien mod du joueur' -and -not (Test-Path "$fivem\mods\arbres.rpf") -and
    (Get-Content "$fivem\citizen\common\data\visualsettings.dat" -Raw) -eq 'visual d''origine' -and -not (Test-Path "$gta\enbseries.ini") -and
    -not (Test-Path (Join-Path $fivem $Script:NomEtat))
}
Test-Que 'supprimer un pack composé enregistré' { (Remove-Recette $Script:R2.id) -and -not (Remove-Recette 'rc-absent') -and @(Get-MesRecettes).Count -eq 1 }

try { [IO.Directory]::Delete($base, $true) } catch { }
Write-Host ''
if ($Script:Echecs.Count) {
    Write-Host "$($Script:Echecs.Count) échec(s), $($Script:Reussis) réussi(s) :" -ForegroundColor Red
    $Script:Echecs | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "Tous les tests passent ($($Script:Reussis))." -ForegroundColor Green
