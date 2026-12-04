# Tests de la Communauté (v2.0) : publier un pack composé, le retirer, liker, compter les installations.
# Lancement : powershell -ExecutionPolicy Bypass -File tests\Communaute.Tests.ps1
# Démarre le vrai Worker en local (node serveur/tests/serveur_local.mjs, port 8787, Discord simulé).
# Rien n'est envoyé sur le vrai serveur ; %APPDATA% n'est pas touché.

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

$base = Join-Path $env:TEMP ('7734-tests-commu-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
$Script:DossierParam = Join-Path $base 'appdata'
$Script:FichierParam = Join-Path $Script:DossierParam 'parametres.json'
$Script:FichierRecettes = Join-Path $Script:DossierParam 'packs-composes.json'
[IO.Directory]::CreateDirectory($Script:DossierParam) | Out-Null

$srv = 'http://127.0.0.1:8787'
$node = Start-Process node -ArgumentList "`"$racineProjet\serveur\tests\serveur_local.mjs`"", "`"$racineProjet\serveur\worker.js`"" -PassThru -WindowStyle Hidden
try {
    for ($i = 0; $i -lt 40; $i++) { try { $null = Invoke-WebRequest "$srv/" -UseBasicParsing -TimeoutSec 1; break } catch { if ($_.Exception.Response) { break }; Start-Sleep -Milliseconds 150 } }

    function Get-Redirection([string]$Url) {
        $r = [Net.HttpWebRequest]::Create($Url); $r.AllowAutoRedirect = $false
        $rep = $r.GetResponse(); try { return $rep.Headers['Location'] } finally { $rep.Close() }
    }
    function Get-JetonTest([string]$Code) {
        # Connexion Discord simulée : BON = membre (Esteban, id 42), AUTRE = non membre
        $v = Get-Redirection "$srv/connexion?port=5000&etat=etat0123456789"
        $state = [Uri]::UnescapeDataString(([regex]::Match($v, 'state=([^&]+)')).Groups[1].Value)
        $v2 = Get-Redirection ("$srv/retour?code=$Code&state=" + [Uri]::EscapeDataString($state))
        return [Uri]::UnescapeDataString(([regex]::Match($v2, 'jeton=([^&]+)')).Groups[1].Value)
    }

    $Script:Config = [pscustomobject]@{
        serveur   = $srv
        catalogue = @(
            [pscustomobject]@{ id = 'el-routes-hd'; nom = 'Routes HD'; categorie = 'Routes'; taille = '1,8 Go'; impact = 'moyen'; incompatibles = @('el-routes-lite') },
            [pscustomobject]@{ id = 'el-routes-lite'; nom = 'Routes légères'; categorie = 'Routes'; taille = '650 Mo'; impact = 'leger' },
            [pscustomobject]@{ id = 'el-arbres'; nom = 'Arbres'; categorie = 'Arbres et végétation'; taille = '900 Mo'; impact = 'leger' }
        )
    }

    Write-Host 'Sans connexion'
    $r1 = Save-Recette (New-Recette 'Nuit à Vinewood' @('el-routes-hd', 'el-arbres'))
    Test-Que 'publier sans session : refusé, rien n''est envoyé' {
        (Get-Erreur { Publish-Recette $r1 }) -like '*Discord*' -and -not (Get-Recette $r1.id).publiee
    }

    Write-Host 'Publication'
    Set-Parametre 'discord_jeton' (Get-JetonTest 'BON')
    Set-Parametre 'discord_id' '42'
    $pub = $null
    Test-Que 'publier : pack créé sur le serveur, marqué publié sur ce PC' {
        $Script:pub = Publish-Recette $r1
        $Script:pub.serveur_id -like 'jp-*' -and $Script:pub.publiee -and (Get-Recette $r1.id).serveur_id -eq $Script:pub.serveur_id
    }
    Test-Que 'Communauté : le pack apparaît avec l''auteur Discord et ses mods' {
        $l = @(Get-PacksCommunaute)
        $l.Count -eq 1 -and $l[0].nom -eq 'Nuit à Vinewood' -and $l[0].auteur.pseudo -eq 'Esteban' -and @($l[0].elements).Count -eq 2 -and (Get-PackCommuMien $l[0])
    }
    Test-Que 'modifier puis republier : même pack sur le serveur (pas de doublon)' {
        $r = Get-Recette $r1.id; $r.elements = @('el-routes-hd'); $r.nom = 'Nuit à Vinewood v2'
        $r = Save-Recette $r
        $p2 = Publish-Recette $r
        $l = @(Get-PacksCommunaute)
        $p2.serveur_id -eq $Script:pub.serveur_id -and $l.Count -eq 1 -and $l[0].nom -eq 'Nuit à Vinewood v2' -and @($l[0].elements).Count -eq 1
    }
    Test-Que 'mods inconnus du catalogue : pas envoyés' {
        $c = Get-CorpsPublication ([pscustomobject]@{ nom = ' X '; elements = @('el-arbres', 'el-inconnu', 'el-arbres') })
        $c.nom -eq 'X' -and @($c.elements).Count -eq 1 -and $c.elements[0] -eq 'el-arbres'
    }
    Test-Que 'nom trop long pour la Communauté : message clair' {
        $long = Save-Recette (New-Recette ('A' * 45) @('el-arbres'))
        (Get-Erreur { Publish-Recette $long }) -like '*40 caractères*'
    }
    Test-Que 'mods incompatibles : refusé avant l''envoi' {
        $bug = [pscustomobject]@{ id = 'rc-bug'; nom = 'Bug'; elements = @('el-routes-hd', 'el-routes-lite') }
        (Get-Erreur { Publish-Recette $bug }) -like '*incompatibles*'
    }

    Write-Host 'J''aime et installations'
    $idSrv = $Script:pub.serveur_id
    Test-Que 'liker puis retirer son j''aime' {
        $a = Set-LikeCommu $idSrv $true
        $b = Set-LikeCommu $idSrv $true   # deux fois : toujours 1
        $c = Set-LikeCommu $idSrv $false
        $a.likes -eq 1 -and $a.aime -and $b.likes -eq 1 -and $c.likes -eq 0 -and -not $c.aime
    }
    Test-Que 'installation comptée une seule fois par membre' {
        $a = Send-InstallationCommu $idSrv
        $b = Send-InstallationCommu $idSrv
        $a.installations -eq 1 -and $b.installations -eq 1 -and $a.installe
    }
    Test-Que 'pack inconnu : pas de plantage, message clair' {
        (Get-Erreur { Set-LikeCommu 'jp-inexistant00' $true }) -like '*existe plus*' -and $null -eq (Send-InstallationCommu 'jp-inexistant00')
    }

    Write-Host 'Pack d''un autre joueur'
    $packAutre = [pscustomobject]@{ id = 'jp-autre000001'; nom = 'Pack de Lucas'; elements = @('el-arbres', 'el-pas-encore-la') }
    Test-Que 'copie locale pour l''installer : mods connus seulement, source gardée' {
        $c1 = Save-RecetteDepuisCommu $packAutre
        $c2 = Save-RecetteDepuisCommu $packAutre   # deuxième installation : même copie
        $c1.source -eq 'jp-autre000001' -and $c2.id -eq $c1.id -and @($c1.elements).Count -eq 1 -and
        @(Get-MesRecettes | Where-Object source -eq 'jp-autre000001').Count -eq 1
    }
    Test-Que 'copie d''un pack d''un autre : ne peut pas être publiée' {
        (Get-Erreur { Publish-Recette (Get-RecetteDepuisSource 'jp-autre000001') }) -like '*auteur*'
    }

    Write-Host 'Retirer et supprimer'
    Test-Que 'retirer de la Communauté : privé, mais gardé sur le serveur' {
        $r = Publish-Recette (Get-Recette $r1.id) $false
        $mes = Invoke-ServeurRequete 'GET' '/mes-packs'
        -not $r.publiee -and $r.serveur_id -eq $idSrv -and @(Get-PacksCommunaute).Count -eq 0 -and @($mes.Donnees.packs).Count -eq 1
    }
    Test-Que 'republier : même pack, installations gardées' {
        $r = Publish-Recette (Get-Recette $r1.id) $true
        $l = @(Get-PacksCommunaute)
        $r.serveur_id -eq $idSrv -and $l.Count -eq 1 -and [int]$l[0].installations -eq 1
    }
    Test-Que 'pack jamais envoyé : retirer ne contacte pas le serveur' {
        $p = Save-Recette (New-Recette 'Privé' @('el-arbres'))
        $q = Publish-Recette $p $false
        -not $q.publiee -and -not $q.serveur_id
    }
    Test-Que 'supprimé du serveur entre-temps : republier le recrée' {
        $null = Invoke-ServeurRequete 'DELETE' ('/mes-packs?id=' + $idSrv)
        $r = Publish-Recette (Get-Recette $r1.id) $true
        $r.serveur_id -like 'jp-*' -and $r.serveur_id -ne $idSrv -and @(Get-PacksCommunaute).Count -eq 1
    }
    Test-Que 'supprimer : retiré du serveur' {
        (Remove-RecetteServeur (Get-Recette $r1.id)) -and @(Get-PacksCommunaute).Count -eq 0 -and
        (Remove-RecetteServeur ([pscustomobject]@{ serveur_id = '' }))
    }

    Write-Host 'Session et membres'
    Test-Que 'non membre : message réservé aux membres' {
        Set-Parametre 'discord_jeton' (Get-JetonTest 'AUTRE')
        (Get-Erreur { Publish-Recette (Save-Recette (New-Recette 'Test' @('el-arbres'))) }) -like '*membres*'
    }
    Test-Que 'session expirée : message de reconnexion' {
        Set-Parametre 'discord_jeton' 'jeton-faux'
        (Get-Erreur { Get-PacksCommunaute }) -like '*reconnecte*'
    }
} finally {
    if (-not $node.HasExited) { Stop-Process $node.Id }
    Remove-Item $base -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($Script:Echecs.Count) { Write-Host "$($Script:Echecs.Count) échec(s) sur $($Script:Reussis + $Script:Echecs.Count) :" -ForegroundColor Red; $Script:Echecs | ForEach-Object { Write-Host "  - $_" }; exit 1 }
Write-Host "Tous les tests passent ($Script:Reussis)." -ForegroundColor Green
