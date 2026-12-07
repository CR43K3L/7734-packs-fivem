# Installateur automatique de packs graphiques FiveM
# Packs définis dans packs.json. Interface WPF style Apple.

param(
    [switch]$ChargerSeulement,
    [string]$Capture,
    [string]$CapturePage,
    [int]$CapturePack = -1,
    [int]$CaptureTuto = -1,
    [string]$CaptureFichier,
    [switch]$CaptureProgression,
    [switch]$CaptureAlerte,
    [string]$CaptureTaille,
    [string]$CaptureEcran,
    [string]$CaptureAccueil,
    [string]$CaptureMods
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$Script:FichierConfig    = Join-Path $PSScriptRoot 'packs.json'
$Script:FichierLogo      = Join-Path $PSScriptRoot 'logo.png'
$Script:DossierParam     = Join-Path $env:APPDATA 'InstallateurPacksGFX'
$Script:FichierConfigCache = Join-Path $Script:DossierParam 'config-distante.json'
$Script:FichierParam     = Join-Path $Script:DossierParam 'parametres.json'
$Script:FichierReglages  = Join-Path $env:APPDATA 'CitizenFX\gta5_settings.xml'
$Script:DossierSauvRegl  = Join-Path $Script:DossierParam 'sauvegardes-reglages'
$Script:DossierTelechargements = Join-Path $env:LOCALAPPDATA '7734\telechargements'
$Script:NomEtat          = '_packs_graphiques'
$Script:DossiersCache    = @(
    @{ Nom = 'cache';             Libelle = 'Cache général';            Desc = 'Fichiers temporaires de FiveM' },
    @{ Nom = 'server-cache';      Libelle = 'Cache des serveurs';       Desc = 'Ressources téléchargées des serveurs' },
    @{ Nom = 'server-cache-priv'; Libelle = 'Cache serveurs (privé)';   Desc = 'Textures, véhicules et maps des serveurs' }
)
$Script:UI      = $null
$Script:Fenetre = $null
$Script:Occupe  = $false

# Paramètres graphiques modifiables (fichier %APPDATA%\CitizenFX\gta5_settings.xml)
$Script:DefReglages = @(
    @{ Section = 'graphics'; Cle = 'TextureQuality';       Nom = 'Textures';              Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2')) },
    @{ Section = 'graphics'; Cle = 'ShaderQuality';        Nom = 'Shaders';               Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2')) },
    @{ Section = 'graphics'; Cle = 'ShadowQuality';        Nom = 'Ombres';                Options = @(@('Normale', '1'), @('Élevée', '2'), @('Très élevée', '3')) },
    @{ Section = 'graphics'; Cle = 'ReflectionQuality';    Nom = 'Réflexions';            Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2'), @('Ultra', '3')) },
    @{ Section = 'graphics'; Cle = 'WaterQuality';         Nom = 'Eau';                   Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2')) },
    @{ Section = 'graphics'; Cle = 'ParticleQuality';      Nom = 'Particules';            Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2')) },
    @{ Section = 'graphics'; Cle = 'GrassQuality';         Nom = 'Herbe';                 Options = @(@('Normale', '0'), @('Élevée', '1'), @('Très élevée', '2'), @('Ultra', '3')) },
    @{ Section = 'graphics'; Cle = 'PostFX';               Nom = 'Effets post-FX';        Options = @(@('Normal', '0'), @('Élevé', '1'), @('Très élevé', '2'), @('Ultra', '3')) },
    @{ Section = 'graphics'; Cle = 'SSAO';                 Nom = 'Occlusion ambiante';    Options = @(@('Non', '0'), @('Normale', '1'), @('Élevée', '2')) },
    @{ Section = 'graphics'; Cle = 'Tessellation';         Nom = 'Tessellation';          Options = @(@('Non', '0'), @('Normale', '1'), @('Élevée', '2'), @('Très élevée', '3')) },
    @{ Section = 'graphics'; Cle = 'AnisotropicFiltering'; Nom = 'Filtrage anisotrope';   Options = @(@('Non', '0'), @('2x', '2'), @('4x', '4'), @('8x', '8'), @('16x', '16')) },
    @{ Section = 'graphics'; Cle = 'MSAA';                 Nom = 'MSAA';                  Options = @(@('Non', '0'), @('2x', '2'), @('4x', '4'), @('8x', '8')) },
    @{ Section = 'graphics'; Cle = 'FXAA_Enabled';         Nom = 'FXAA';                  Options = @(@('Non', 'false'), @('Oui', 'true')) },
    @{ Section = 'graphics'; Cle = 'LodScale';             Nom = 'Distance d''affichage'; Options = @(@('Courte', '0.000000'), @('Moyenne', '0.500000'), @('Maximale', '1.000000')) },
    @{ Section = 'graphics'; Cle = 'CityDensity';          Nom = 'Densité de population'; Options = @(@('Faible', '0.000000'), @('Moyenne', '0.500000'), @('Maximale', '1.000000')) },
    @{ Section = 'graphics'; Cle = 'MotionBlurStrength';   Nom = 'Flou de mouvement';     Options = @(@('Non', '0.000000'), @('Léger', '0.500000'), @('Fort', '1.000000')) },
    @{ Section = 'video';    Cle = 'Windowed';             Nom = 'Mode d''affichage';     Options = @(@('Plein écran', '0'), @('Fenêtré', '1'), @('Sans bordure', '2')) },
    @{ Section = 'video';    Cle = 'VSync';                Nom = 'Synchro verticale';     Options = @(@('Non', '0'), @('Oui', '1')) }
)

$Script:Prereglages = [ordered]@{
    'Performance' = @{ TextureQuality = '1'; ShaderQuality = '0'; ShadowQuality = '1'; ReflectionQuality = '0'; WaterQuality = '0'; ParticleQuality = '0'; GrassQuality = '0'; PostFX = '0'; SSAO = '0'; Tessellation = '0'; AnisotropicFiltering = '4'; MSAA = '0'; FXAA_Enabled = 'true'; LodScale = '0.000000'; CityDensity = '0.000000'; MotionBlurStrength = '0.000000' }
    'Équilibré'   = @{ TextureQuality = '2'; ShaderQuality = '1'; ShadowQuality = '2'; ReflectionQuality = '1'; WaterQuality = '1'; ParticleQuality = '1'; GrassQuality = '1'; PostFX = '1'; SSAO = '1'; Tessellation = '1'; AnisotropicFiltering = '8'; MSAA = '0'; FXAA_Enabled = 'true'; LodScale = '0.500000'; CityDensity = '0.500000'; MotionBlurStrength = '0.000000' }
    'Qualité'     = @{ TextureQuality = '2'; ShaderQuality = '2'; ShadowQuality = '3'; ReflectionQuality = '2'; WaterQuality = '2'; ParticleQuality = '2'; GrassQuality = '2'; PostFX = '2'; SSAO = '2'; Tessellation = '2'; AnisotropicFiltering = '16'; MSAA = '0'; FXAA_Enabled = 'true'; LodScale = '1.000000'; CityDensity = '0.500000'; MotionBlurStrength = '0.000000' }
    'Ultra'       = @{ TextureQuality = '2'; ShaderQuality = '2'; ShadowQuality = '3'; ReflectionQuality = '3'; WaterQuality = '2'; ParticleQuality = '2'; GrassQuality = '3'; PostFX = '3'; SSAO = '2'; Tessellation = '3'; AnisotropicFiltering = '16'; MSAA = '4'; FXAA_Enabled = 'false'; LodScale = '1.000000'; CityDensity = '1.000000'; MotionBlurStrength = '0.000000' }
}

# ---------------------------------------------------------------- Utilitaires

function Invoke-Rafraichir {
    if ($Script:Fenetre) {
        $Script:Fenetre.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Background)
    }
}

function Write-Journal([string]$Message) {
    $ligne = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $Message
    if ($Script:UI) {
        $Script:UI.Log.AppendText($ligne + "`r`n")
        $Script:UI.Log.ScrollToEnd()
        Invoke-Rafraichir
    } else {
        Write-Host $ligne
    }
}

function Set-Progression([double]$Pourcent, [string]$Texte, [string]$Eta = '') {
    if ($Script:UI) {
        $Script:UI.Barre.Value = [Math]::Max(0, [Math]::Min(100, $Pourcent))
        if ($Texte) { $Script:UI.Statut.Text = $Texte }
        if ($Script:UI.Eta) { $Script:UI.Eta.Text = $Eta }
        if ($Script:C -and $Script:C.BtnArreter) { $Script:C.BtnArreter.Visibility = if ($Script:ArretPossible) { 'Visible' } else { 'Collapsed' } }
        Invoke-Rafraichir
    }
}

function Format-Duree([double]$Secondes) {
    # Temps restant lisible : « Environ 3 min restantes »
    if ($Secondes -lt 0 -or [double]::IsInfinity($Secondes) -or [double]::IsNaN($Secondes)) { return '' }
    if ($Secondes -lt 45) { return 'Moins d''une minute restante' }
    if ($Secondes -lt 3600) { return 'Environ {0} min restantes' -f [Math]::Max(1, [Math]::Round($Secondes / 60)) }
    $h = [Math]::Floor($Secondes / 3600); $m = [Math]::Round(($Secondes % 3600) / 60)
    return 'Environ {0} h {1:00} restantes' -f $h, $m
}

function Format-Taille([double]$Octets) {
    if ($Octets -ge 1GB) { return '{0:N2} Go' -f ($Octets / 1GB) }
    if ($Octets -ge 1MB) { return '{0:N1} Mo' -f ($Octets / 1MB) }
    return '{0:N0} Ko' -f ($Octets / 1KB)
}

function Test-ValeurEgale([string]$A, [string]$B) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $da = 0.0; $db = 0.0
    if ([double]::TryParse($A, [Globalization.NumberStyles]::Float, $inv, [ref]$da) -and
        [double]::TryParse($B, [Globalization.NumberStyles]::Float, $inv, [ref]$db)) {
        return [Math]::Abs($da - $db) -lt 0.001
    }
    return $A -ieq $B
}

function Get-DriveId([string]$Lien) {
    if (-not $Lien) { return $null }
    if ($Lien -match '/folders/') {
        throw "Le lien est un DOSSIER Google Drive. Il faut le lien d'un FICHIER (.zip) partagé."
    }
    if ($Lien -match '/d/([a-zA-Z0-9_-]{10,})') { return $Matches[1] }
    if ($Lien -match '[?&]id=([a-zA-Z0-9_-]{10,})') { return $Matches[1] }
    if ($Lien -match '^[a-zA-Z0-9_-]{10,}$') { return $Lien }
    return $null
}

function Get-Parametres {
    if (Test-Path -LiteralPath $Script:FichierParam) {
        try { return Get-Content -LiteralPath $Script:FichierParam -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
    }
    return $null
}

function Set-Parametre([string]$Nom, $Valeur) {
    # Enregistre un réglage de l'application sans écraser les autres
    [IO.Directory]::CreateDirectory($Script:DossierParam) | Out-Null
    $p = @{}
    $actuels = Get-Parametres
    if ($actuels) { foreach ($prop in $actuels.PSObject.Properties) { $p[$prop.Name] = $prop.Value } }
    $p[$Nom] = $Valeur
    $p | ConvertTo-Json | Set-Content -LiteralPath $Script:FichierParam -Encoding UTF8
}

function Save-Parametres([string]$CheminFiveM) {
    Set-Parametre 'chemin_fivem' $CheminFiveM
}

function Get-TexteWeb([string]$Url, [int]$DelaiMs = 5000) {
    # Lecture web avec délai court : l'application ne doit jamais rester bloquée sans Internet
    $req = [Net.HttpWebRequest]::Create($Url)
    $req.UserAgent = '7734-PacksGFX'
    $req.Accept = 'application/vnd.github+json, application/json, */*'
    $req.Timeout = $DelaiMs
    $req.ReadWriteTimeout = $DelaiMs
    $resp = $req.GetResponse()
    try {
        $lecteur = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
        return $lecteur.ReadToEnd()
    } finally { $resp.Close() }
}

function Get-MiseAJourDisponible([string]$Depot, [string]$VersionActuelle) {
    # Compare la version installée avec la dernière "Release" du dépôt GitHub
    if (-not $Depot -or -not $VersionActuelle) { return $null }
    try { $r = Get-TexteWeb "https://api.github.com/repos/$Depot/releases/latest" 5000 | ConvertFrom-Json } catch { return $null }
    $v = ([string]$r.tag_name).TrimStart('v', 'V')
    try { if ([version]$v -le [version]$VersionActuelle) { return $null } } catch { return $null }
    $asset = @($r.assets | Where-Object { $_.name -like '*Setup*.exe' })[0]
    if (-not $asset) { return $null }
    return [pscustomobject]@{ Version = $v; Url = [string]$asset.browser_download_url; Taille = [long]$asset.size; Notes = [string]$r.body }
}

function Receive-Fichier([string]$Url, [string]$Destination, [string]$Libelle) {
    $req = [Net.HttpWebRequest]::Create($Url)
    $req.UserAgent = '7734-PacksGFX'
    $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
    $resp = $req.GetResponse()
    $total = $resp.ContentLength
    $entree = $resp.GetResponseStream()
    $sortie = [IO.File]::Create($Destination)
    $tampon = New-Object byte[] 131072; $recu = 0L
    try {
        while (($n = $entree.Read($tampon, 0, $tampon.Length)) -gt 0) {
            $sortie.Write($tampon, 0, $n); $recu += $n
            if ($total -gt 0) { Set-Progression (($recu / $total) * 100) ('{0}  ·  {1} sur {2}' -f $Libelle, (Format-Taille $recu), (Format-Taille $total)) }
        }
    } finally { $sortie.Close(); $entree.Close(); $resp.Close() }
    if ($total -gt 0 -and $recu -ne $total) { throw 'Téléchargement incomplet, réessayez.' }
}

function Get-Config {
    if (-not (Test-Path -LiteralPath $Script:FichierConfig)) { throw "Fichier packs.json introuvable." }
    $config = Get-Content -LiteralPath $Script:FichierConfig -Raw -Encoding UTF8 | ConvertFrom-Json

    # Config distante optionnelle : permet d'ajouter des packs sans redistribuer l'application
    if ($config.config_distante) {
        # Dernière config reçue : ouverture immédiate, rafraîchie en arrière-plan une fois la fenêtre affichée
        try {
            if ([IO.File]::Exists($Script:FichierConfigCache)) {
                $texte = [IO.File]::ReadAllText($Script:FichierConfigCache, [Text.Encoding]::UTF8)
                $distante = ConvertFrom-ConfigDistante $texte $config
                if ($distante) { $Script:TexteConfig = $texte; $Script:ConfigDuCache = $true; return $distante }
            }
        } catch { }
        try {
            $texte = Get-TexteWeb (Get-UrlConfigDistante $config) 4000
            $distante = ConvertFrom-ConfigDistante $texte $config
            if ($distante) { $Script:TexteConfig = $texte; Save-ConfigCache $texte; return $distante }
        } catch { }
    }
    return $config
}

function Save-ConfigCache([string]$Texte) {
    try {
        if (-not [IO.Directory]::Exists($Script:DossierParam)) { $null = [IO.Directory]::CreateDirectory($Script:DossierParam) }
        [IO.File]::WriteAllText($Script:FichierConfigCache, $Texte, (New-Object Text.UTF8Encoding $false))
    } catch { }
}

function Get-UrlConfigDistante($Config) {
    $url = [string]$Config.config_distante
    if (-not $url) { return $null }
    $id = Get-DriveId $url
    if ($id -and $url -match 'google\.com') { $url = "https://drive.usercontent.google.com/download?id=$id&export=download" }
    # Ajout d'un paramètre pour contourner le cache de GitHub (raw.githubusercontent.com garde ~5 min)
    $sep = if ($url.Contains('?')) { '&' } else { '?' }
    return $url + $sep + 't=' + [DateTime]::UtcNow.Ticks
}

function ConvertFrom-ConfigDistante([string]$Texte, $Locale) {
    $distante = $Texte | ConvertFrom-Json
    if (-not $distante.packs) { return $null }
    # Les réglages propres à l'application restent ceux embarqués
    foreach ($k in 'depot_github', 'config_distante') {
        if ($Locale.$k -and -not $distante.$k) { $distante | Add-Member -NotePropertyName $k -NotePropertyValue $Locale.$k -Force }
    }
    return $distante
}

# ---------------------------------------------------------------- FiveM

function Resolve-CheminFiveM([string]$Chemin) {
    if (-not $Chemin) { return $null }
    $Chemin = $Chemin.TrimEnd('\')
    if (Test-Path -LiteralPath (Join-Path $Chemin 'citizen')) { return $Chemin }
    $sous = Join-Path $Chemin 'FiveM.app'
    if (Test-Path -LiteralPath (Join-Path $sous 'citizen')) { return $sous }
    return $null
}

function Find-CheminFiveM {
    $param = Get-Parametres
    if ($param -and $param.chemin_fivem) {
        $p = Resolve-CheminFiveM $param.chemin_fivem
        if ($p) { return $p }
    }
    return Resolve-CheminFiveM (Join-Path $env:LOCALAPPDATA 'FiveM\FiveM.app')
}

function Test-FiveMLance {
    return [bool](Get-Process -Name 'FiveM*' -ErrorAction SilentlyContinue)
}

function Assert-FiveMFerme {
    if (Test-FiveMLance) { throw 'FiveM est ouvert. Fermez complètement FiveM puis réessayez.' }
}

function Resolve-CheminGta([string]$Chemin) {
    # Dossier de GTA V valide : il contient l'exécutable du jeu
    if (-not $Chemin) { return $null }
    $Chemin = $Chemin.TrimEnd('\')
    foreach ($exe in 'GTA5.exe', 'PlayGTAV.exe') { if (Test-Path -LiteralPath (Join-Path $Chemin $exe)) { return $Chemin } }
    return $null
}

function Find-CheminGta([string]$FiveM) {
    # Dossier choisi par le joueur (écran d'accueil ou page d'un pack) en priorité
    $param = Get-Parametres
    if ($param -and $param.chemin_gta) {
        $p = Resolve-CheminGta ([string]$param.chemin_gta)
        if ($p) { return $p }
    }
    # FiveM enregistre le dossier de GTA V dans FiveM.app\CitizenFX.ini (IVPath=...)
    if ($FiveM) {
        $ini = Join-Path $FiveM 'CitizenFX.ini'
        if (Test-Path -LiteralPath $ini) {
            foreach ($l in (Get-Content -LiteralPath $ini -Encoding UTF8)) {
                if ($l -match '^\s*IVPath\s*=\s*(.+?)\s*$') {
                    $p = $Matches[1]
                    if (Test-Path -LiteralPath $p) { return $p.TrimEnd('\') }
                }
            }
        }
    }
    try {
        $p = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\WOW6432Node\Rockstar Games\Grand Theft Auto V' -ErrorAction Stop).InstallFolder
        if ($p -and (Test-Path -LiteralPath $p)) { return $p.TrimEnd('\') }
    } catch { }
    return $null
}

function Test-Ecriture([string]$Dossier) {
    try {
        $f = Join-Path $Dossier ('.packgfx_test_' + [Guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllText($f, 'x')
        [IO.File]::Delete($f)
        return $true
    } catch { return $false }
}

function Assert-Ecriture([string]$Dossier) {
    # Le dossier de GTA V est souvent dans Program Files : il faut alors les droits administrateur
    if ($Dossier -and (Test-Path -LiteralPath $Dossier) -and -not (Test-Ecriture $Dossier)) { throw 'ADMIN_REQUIS' }
}

function Assert-EspaceLibre([string]$Dossier, [double]$Octets, [string]$Usage) {
    $lecteur = New-Object IO.DriveInfo([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Dossier)))
    if ($lecteur.AvailableFreeSpace -lt $Octets) {
        throw ("Espace disque insuffisant sur {0} pour {1} : il faut {2}, il reste {3}. Libérez de la place (le nettoyage du cache peut aider) puis réessayez." -f $lecteur.Name, $Usage, (Format-Taille $Octets), (Format-Taille $lecteur.AvailableFreeSpace))
    }
}

# ---------------------------------------------------------------- Couches d'installation (sauvegardes)
# Chaque installation (pack ou mise à jour) est une "couche" avec sa propre sauvegarde des fichiers remplacés.
# On les annule dans l'ordre inverse pour revenir exactement à l'état précédent.

function Get-Couches([string]$FiveM) {
    if (-not $FiveM) { return @() }
    $dEtat = Join-Path $FiveM $Script:NomEtat

    # Migration de l'ancien format (une seule installation)
    $ancien = Join-Path $dEtat 'installe.json'
    if (Test-Path -LiteralPath $ancien) {
        $d = Join-Path $dEtat 'couches\0001'
        [IO.Directory]::CreateDirectory($d) | Out-Null
        Move-Item -LiteralPath $ancien -Destination (Join-Path $d 'installe.json')
        $s = Join-Path $dEtat 'sauvegarde'
        if (Test-Path -LiteralPath $s) { Move-Item -LiteralPath $s -Destination (Join-Path $d 'sauvegarde') }
    }

    $dc = Join-Path $dEtat 'couches'
    if (-not (Test-Path -LiteralPath $dc)) { return @() }
    $res = @()
    foreach ($d in (Get-ChildItem -LiteralPath $dc -Directory | Sort-Object Name)) {
        $f = Join-Path $d.FullName 'installe.json'
        if (Test-Path -LiteralPath $f) {
            $e = Get-Content -LiteralPath $f -Raw -Encoding UTF8 | ConvertFrom-Json
            $res += [pscustomobject]@{ Dossier = $d.FullName; Etat = $e }
        }
    }
    return $res
}

function Resolve-CheminCouche([string]$FiveM, $Etat, [string]$Rel) {
    # Les fichiers destinés au dossier de GTA V sont notés "@gta\..." dans la sauvegarde
    if ($Rel.StartsWith('@gta\')) { return [IO.Path]::Combine([string]$Etat.chemin_gta, $Rel.Substring(5)) }
    return [IO.Path]::Combine($FiveM, $Rel)
}

function Restore-Couche([string]$FiveM, [string]$DossierCouche, $Etat) {
    if ($Etat.chemin_gta) { Assert-Ecriture ([string]$Etat.chemin_gta) }
    $dSauv = Join-Path $DossierCouche 'sauvegarde'
    $dossiers = New-Object Collections.Generic.HashSet[string]

    foreach ($rel in @($Etat.ajoutes)) {
        if (-not $rel) { continue }
        $p = Resolve-CheminCouche $FiveM $Etat $rel
        if ([IO.File]::Exists($p)) {
            [IO.File]::SetAttributes($p, [IO.FileAttributes]::Normal)
            [IO.File]::Delete($p)
        }
        $null = $dossiers.Add([IO.Path]::GetDirectoryName($p))
    }
    foreach ($rel in @($Etat.remplaces)) {
        if (-not $rel) { continue }
        $src = [IO.Path]::Combine($dSauv, $rel)
        $dst = Resolve-CheminCouche $FiveM $Etat $rel
        if ([IO.File]::Exists($src)) {
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst)) | Out-Null
            if ([IO.File]::Exists($dst)) {
                [IO.File]::SetAttributes($dst, [IO.FileAttributes]::Normal)
                [IO.File]::Delete($dst)
            }
            # Déplacement (instantané sur le même disque) : la sauvegarde est supprimée juste après
            [IO.File]::Move($src, $dst)
        }
    }
    # Supprime les dossiers devenus vides créés par l'installation
    $racineF = [IO.Path]::GetFullPath($FiveM).TrimEnd('\')
    $racineG = if ($Etat.chemin_gta) { [IO.Path]::GetFullPath([string]$Etat.chemin_gta).TrimEnd('\') } else { $null }
    foreach ($d in ($dossiers | Sort-Object Length -Descending)) {
        $racine = if ($racineG -and $d.StartsWith($racineG + '\', [StringComparison]::OrdinalIgnoreCase)) { $racineG } else { $racineF }
        $cur = $d
        while ($cur -and $cur.Length -gt $racine.Length -and [IO.Directory]::Exists($cur) -and
               [IO.Directory]::GetFileSystemEntries($cur).Count -eq 0) {
            [IO.Directory]::Delete($cur)
            $cur = [IO.Path]::GetDirectoryName($cur)
        }
    }
    [IO.Directory]::Delete($DossierCouche, $true)
}

function Assert-CouchesModifiables([string]$FiveM) {
    foreach ($c in @(Get-Couches $FiveM)) { if ($c.Etat.chemin_gta) { Assert-Ecriture ([string]$c.Etat.chemin_gta) } }
}

function Remove-DerniereCouche([string]$FiveM) {
    $couches = @(Get-Couches $FiveM)
    if ($couches.Count -eq 0) { return $false }
    $c = $couches[-1]
    Write-Journal "Annulation de « $($c.Etat.nom) »…"
    Restore-Couche $FiveM $c.Dossier $c.Etat
    if (@(Get-Couches $FiveM).Count -eq 0) {
        $dEtat = Join-Path $FiveM $Script:NomEtat
        if ([IO.Directory]::Exists($dEtat)) { [IO.Directory]::Delete($dEtat, $true) }
    }
    Write-Journal "« $($c.Etat.nom) » annulé, fichiers précédents restaurés."
    return $true
}

function Remove-ToutesCouches([string]$FiveM) {
    Assert-CouchesModifiables $FiveM
    while (Remove-DerniereCouche $FiveM) { }
}

# ---------------------------------------------------------------- Téléchargement

function Assert-PasArret {
    if ($Script:DemandeArret) { throw (New-Object OperationCanceledException('ARRET_DEMANDE')) }
}

function Receive-FichierDrive([string]$Lien, [string]$Destination) {
    # Téléchargement avec reprise : les octets reçus sont gardés dans "<Destination>.part".
    # Coupure réseau : nouvelle tentative automatique ; appli fermée : la prochaine installation reprend.
    $id = Get-DriveId $Lien
    if (-not $id) { throw "Lien Google Drive invalide : $Lien" }
    $partiel = "$Destination.part"
    $coupures = 0
    while ($true) {
        try {
            Receive-MorceauDrive $id $partiel
            break
        } catch [Net.WebException], [IO.IOException] {
            $coupures++
            if ($coupures -gt 5) {
                throw "La connexion a coupé plusieurs fois. Relancez l'installation : le téléchargement reprendra là où il s'est arrêté."
            }
            Write-Journal "Connexion interrompue ($($_.Exception.Message)). Reprise dans 3 s ($coupures/5)…"
            Set-Progression 0 "Connexion interrompue, reprise automatique…"
            $fin = (Get-Date).AddSeconds(3)
            while ((Get-Date) -lt $fin) { Invoke-Rafraichir; Assert-PasArret; Start-Sleep -Milliseconds 100 }
        }
    }
    if ([IO.File]::Exists($Destination)) { [IO.File]::Delete($Destination) }
    [IO.File]::Move($partiel, $Destination)
}

function Receive-MorceauDrive([string]$Id, [string]$Partiel) {
    $deja = if ([IO.File]::Exists($Partiel)) { (New-Object IO.FileInfo($Partiel)).Length } else { 0L }
    $cookies = New-Object Net.CookieContainer
    $url = "https://drive.usercontent.google.com/download?id=$Id&export=download&confirm=t"

    for ($essai = 0; $essai -lt 3; $essai++) {
        $req = [Net.HttpWebRequest]::Create($url)
        $req.CookieContainer = $cookies
        $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
        $req.Timeout = 60000
        $req.ReadWriteTimeout = 120000
        if ($deja -gt 0) { $req.AddRange([long]$deja) }   # reprise : seulement la suite du fichier
        try {
            $resp = $req.GetResponse()
        } catch [Net.WebException] {
            $ex = $_.Exception
            while ($ex -and -not ($ex -is [Net.WebException])) { $ex = $ex.InnerException }
            $r = if ($ex) { $ex.Response } else { $null }
            if ($r) {
                $code = [int]$r.StatusCode; $r.Close()
                if ($code -eq 416) { return }   # rien à reprendre : le fichier est déjà complet
                # Refus de Google (fichier introuvable, non partagé...) : inutile de réessayer
                throw (New-Object Exception("Google Drive a refusé le téléchargement (code $code). Fichier introuvable ou non partagé ?"))
            }
            throw   # pas de réponse (réseau) : nouvelle tentative par l'appelant
        }

        if ($resp.ContentType -like 'text/html*') {
            # Page d'avertissement Google Drive (gros fichier / analyse antivirus) : on soumet le formulaire
            $lecteur = New-Object IO.StreamReader($resp.GetResponseStream())
            $html = $lecteur.ReadToEnd()
            $lecteur.Close(); $resp.Close()

            $form = [regex]::Match($html, '<form[^>]*id="download-form"[^>]*action="([^"]+)"', 'IgnoreCase')
            if (-not $form.Success) { $form = [regex]::Match($html, '<form[^>]*action="([^"]+)"', 'IgnoreCase') }
            if (-not $form.Success) {
                throw "Google Drive n'a pas fourni le fichier. Vérifiez que le partage est « Tous les utilisateurs disposant du lien ». Le quota de téléchargement du fichier est peut-être dépassé : réessayez plus tard."
            }
            $action = [Net.WebUtility]::HtmlDecode($form.Groups[1].Value)
            if ($action.StartsWith('/')) { $action = 'https://drive.usercontent.google.com' + $action }

            $params = New-Object Collections.Generic.List[string]
            foreach ($tag in [regex]::Matches($html, '<input[^>]*>', 'IgnoreCase')) {
                $t = $tag.Value
                if ($t -notmatch 'type="hidden"') { continue }
                $n = [regex]::Match($t, 'name="([^"]*)"')
                $v = [regex]::Match($t, 'value="([^"]*)"')
                if ($n.Success) {
                    $val = if ($v.Success) { [Net.WebUtility]::HtmlDecode($v.Groups[1].Value) } else { '' }
                    $params.Add([uri]::EscapeDataString($n.Groups[1].Value) + '=' + [uri]::EscapeDataString($val))
                }
            }
            $url = $action + '?' + ($params -join '&')
            continue
        }

        if ([int]$resp.StatusCode -eq 206) {
            # Google accepte la reprise : on complète le fichier partiel
            $total = $deja + $resp.ContentLength
            $mode = [IO.FileMode]::Append
            Write-Journal ('Reprise du téléchargement à {0} sur {1}' -f (Format-Taille $deja), (Format-Taille $total))
        } else {
            $deja = 0L
            $total = $resp.ContentLength
            $mode = [IO.FileMode]::Create
        }
        if ($total -gt 0) {
            try { Assert-EspaceLibre $Partiel (($total - $deja) + 1GB) 'le téléchargement' } catch { $resp.Close(); throw (New-Object Exception($_.Exception.Message)) }
            if ($deja -eq 0) { Write-Journal ('Taille du pack : {0}' -f (Format-Taille $total)) }
        }
        $entree = $resp.GetResponseStream()
        $sortie = New-Object IO.FileStream($Partiel, $mode, [IO.FileAccess]::Write)
        $tampon = New-Object byte[] 262144
        $recu = 0L; $recuPrecedent = 0L; $vitesseLissee = 0.0
        $chrono = [Diagnostics.Stopwatch]::StartNew()
        $dernier = 0L
        $Script:ArretPossible = $true
        try {
            while (($n = $entree.Read($tampon, 0, $tampon.Length)) -gt 0) {
                $sortie.Write($tampon, 0, $n)
                $recu += $n
                Assert-PasArret
                # Point d'accroche pour les tests : simule une coupure réseau
                if ($Script:TestCoupureApres -and $recu -ge $Script:TestCoupureApres) {
                    $Script:TestCoupureApres = 0
                    throw (New-Object IO.IOException('Coupure simulée'))
                }
                if ($chrono.ElapsedMilliseconds - $dernier -ge 120) {
                    $dt = ($chrono.ElapsedMilliseconds - $dernier) / 1000.0
                    $dernier = $chrono.ElapsedMilliseconds
                    $instant = ($recu - $recuPrecedent) / [Math]::Max(0.001, $dt); $recuPrecedent = $recu
                    # Vitesse lissée : le temps restant ne saute pas d'une valeur à l'autre
                    $vitesseLissee = if ($vitesseLissee -le 0) { $instant } else { 0.15 * $instant + 0.85 * $vitesseLissee }
                    $vitesse = $vitesseLissee
                    $fait = $deja + $recu
                    if ($total -gt 0) {
                        $eta = if ($chrono.Elapsed.TotalSeconds -ge 3 -and $vitesse -gt 0) { Format-Duree (($total - $fait) / $vitesse) } else { 'Calcul du temps restant…' }
                        Set-Progression (($fait / $total) * 60) ('Téléchargement  ·  {0} sur {1}  ·  {2}/s' -f (Format-Taille $fait), (Format-Taille $total), (Format-Taille $vitesse)) $eta
                    } else {
                        Set-Progression 30 ('Téléchargement  ·  {0}  ·  {1}/s' -f (Format-Taille $fait), (Format-Taille $vitesse))
                    }
                }
            }
        } finally {
            $Script:ArretPossible = $false
            $sortie.Close(); $entree.Close(); $resp.Close()
        }
        if ($total -gt 0 -and ($deja + $recu) -lt $total) {
            throw (New-Object IO.IOException("Téléchargement incomplet ($(Format-Taille ($deja + $recu)) sur $(Format-Taille $total))"))
        }
        Write-Journal ('Téléchargé : {0}' -f (Format-Taille ($deja + $recu)))
        return
    }
    throw (New-Object Exception('Impossible de récupérer le fichier depuis Google Drive après plusieurs tentatives.'))
}

# ---------------------------------------------------------------- Extraction

function Get-TypeArchive([string]$Fichier) {
    $fs = [IO.File]::OpenRead($Fichier)
    try {
        $b = New-Object byte[] 6
        $null = $fs.Read($b, 0, 6)
    } finally { $fs.Close() }
    if ($b[0] -eq 0x50 -and $b[1] -eq 0x4B) { return 'zip' }
    if ($b[0] -eq 0x52 -and $b[1] -eq 0x61 -and $b[2] -eq 0x72 -and $b[3] -eq 0x21) { return 'rar' }
    if ($b[0] -eq 0x37 -and $b[1] -eq 0x7A -and $b[2] -eq 0xBC -and $b[3] -eq 0xAF) { return '7z' }
    return 'inconnu'
}

function Find-7Zip {
    foreach ($p in @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe")) {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    return $null
}

function Expand-Pack([string]$Archive, [string]$Destination, [double]$Debut = 60, [double]$Fin = 80) {
    $type = Get-TypeArchive $Archive
    [IO.Directory]::CreateDirectory($Destination) | Out-Null
    $destComplete = [IO.Path]::GetFullPath($Destination).TrimEnd('\') + '\'

    if ($type -eq 'zip') {
        $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
        try {
            $nb = $zip.Entries.Count; $i = 0
            foreach ($e in $zip.Entries) {
                $i++
                $cible = [IO.Path]::GetFullPath([IO.Path]::Combine($Destination, $e.FullName))
                if (-not $cible.StartsWith($destComplete, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if ($e.FullName.EndsWith('/') -or $e.FullName.EndsWith('\')) {
                    [IO.Directory]::CreateDirectory($cible) | Out-Null
                    continue
                }
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($cible)) | Out-Null
                [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $cible, $true)
                if ($i % 10 -eq 0 -or $i -eq $nb) {
                    Set-Progression ($Debut + ($i / $nb) * ($Fin - $Debut)) ("Extraction  ·  $i sur $nb fichiers")
                }
            }
        } finally { $zip.Dispose() }
        return
    }

    if ($type -eq 'rar' -or $type -eq '7z') {
        $sz = Find-7Zip
        if (-not $sz) { throw "Ce fichier est au format .$type. Installez 7-Zip (7-zip.org) ou utilisez une version .zip." }
        Set-Progression ($Debut + 5) "Extraction ($type)…"
        $proc = Start-Process -FilePath $sz -ArgumentList @('x', "`"$Archive`"", "-o`"$Destination`"", '-y') -WindowStyle Hidden -PassThru
        while (-not $proc.HasExited) {
            Invoke-Rafraichir
            Start-Sleep -Milliseconds 100
        }
        if ($proc.ExitCode -ne 0) { throw "7-Zip a échoué (code $($proc.ExitCode))." }
        return
    }

    throw "Le fichier n'est pas une archive reconnue (.zip, .rar, .7z)."
}

function Test-NomGta([string]$Nom) {
    # « GTA », « GTA V », « GTA5 », « Grand Theft Auto V », avec « Legacy » / « Enhanced » en option
    return $Nom -match '^(gta( ?(5|v))?|grand theft auto v)( (legacy|enhanced))?$'
}

function Test-NomSon([string]$Nom) {
    return $Nom -match '^(pack ?)?(sons?|sound|sounds|sfx)$'
}

function Get-PlanInstallation([string[]]$Chemins) {
    # $Chemins : fichiers de l'archive, chemins relatifs avec '/'.
    # Renvoie où va chaque fichier :
    #   - dossier "GTA5" / "GTAV" / "GTA V"            -> dossier du jeu GTA V (ENB, asi, dll...)
    #   - dossier "PACK SON"                            -> GTA V\x64\audio\sfx
    #   - dossier qui contient mods / citizen / plugins -> FiveM.app
    #   - le reste (readme, dossiers inconnus)          -> ignoré
    $connus = @('mods', 'citizen', 'plugins')
    $exclus = @('desktop.ini', 'thumbs.db')
    # Racine FiveM = le dossier parent de mods/citizen/plugins qui contient le plus de fichiers du pack
    $candidats = @{}
    foreach ($c in $Chemins) {
        $p = $c.Split('/')
        if ($exclus -contains $p[-1].ToLower()) { continue }
        for ($i = 0; $i -lt $p.Count - 1 -and $i -le 5; $i++) {
            if (Test-NomGta $p[$i]) { break }
            $seg = $p[$i].ToLower()
            $r = $null
            if ($seg -eq 'fivem.app') { $r = ($p[0..$i] -join '/') + '/' }
            elseif ($connus -contains $seg) { $r = if ($i -eq 0) { '' } else { ($p[0..($i - 1)] -join '/') + '/' } }
            if ($null -ne $r) { $candidats[$r] = 1 + [int]$candidats[$r]; break }
        }
    }
    $racine = $null
    if ($candidats.Count -gt 0) {
        $racine = ($candidats.GetEnumerator() | Sort-Object @{ Expression = { $_.Value }; Descending = $true }, @{ Expression = { $_.Key.Length } } | Select-Object -First 1).Key
    }

    $fichiers = New-Object Collections.Generic.List[object]
    $ignores = New-Object Collections.Generic.HashSet[string]
    foreach ($c in $Chemins) {
        $p = $c.Split('/')
        if ($exclus -contains $p[-1].ToLower()) { continue }
        $gta = -1; $son = -1
        for ($i = 0; $i -lt $p.Count - 1 -and $i -le 5; $i++) {
            # Dans mods / citizen / plugins, un sous-dossier « GTA » reste un fichier FiveM
            if (($connus + 'fivem.app') -contains $p[$i].ToLower()) { break }
            if (Test-NomGta $p[$i]) { $gta = $i; break }
            if (Test-NomSon $p[$i]) { $son = $i; break }
        }
        if ($son -ge 0) {
            # Pack son : remplace les .rpf audio du jeu (GTA V\x64\audio\sfx)
            $fichiers.Add([pscustomobject]@{ Source = $c; Cible = 'gta'; Rel = 'x64\audio\sfx\' + ($p[($son + 1)..($p.Count - 1)] -join '\') })
            continue
        }
        if ($gta -ge 0) {
            $fichiers.Add([pscustomobject]@{ Source = $c; Cible = 'gta'; Rel = ($p[($gta + 1)..($p.Count - 1)] -join '\') })
            continue
        }
        if ($null -ne $racine -and $c.StartsWith($racine, [StringComparison]::OrdinalIgnoreCase)) {
            $reste = $c.Substring($racine.Length)
            if ($reste.Contains('/')) {
                $fichiers.Add([pscustomobject]@{ Source = $c; Cible = 'fivem'; Rel = $reste.Replace('/', '\') })
                continue
            }
        }
        $null = $ignores.Add(($c -replace '/[^/]*$', ''))
    }
    return [pscustomobject]@{ Fichiers = $fichiers; Ignores = $ignores }
}

# ---------------------------------------------------------------- Installation

function Install-DepuisArchive([hashtable]$Infos, [string]$Archive, [string]$FiveM, [string]$Temp, [double]$Debut = 60) {
    $type = Get-TypeArchive $Archive
    $zip = $null
    $sources = @{}      # chemin relatif ('/') -> entrée zip ou fichier extrait
    try {
        if ($type -eq 'zip') {
            # Extraction directe vers la destination : pas de copie temporaire (gain de place)
            $zip = [IO.Compression.ZipFile]::OpenRead($Archive)
            foreach ($e in $zip.Entries) {
                if ($e.Name -and -not (Test-FichierNote $e)) { $sources[$e.FullName.Replace('\', '/')] = $e }
            }
            $debutCopie = $Debut
        } else {
            $dExtrait = Join-Path $Temp 'extrait'
            Write-Journal 'Extraction…'
            Expand-Pack $Archive $dExtrait $Debut ($Debut + (100 - $Debut) / 2)
            $base = [IO.Path]::GetFullPath($dExtrait).TrimEnd('\')
            foreach ($f in [IO.Directory]::GetFiles($base, '*', [IO.SearchOption]::AllDirectories)) {
                $sources[$f.Substring($base.Length + 1).Replace('\', '/')] = $f
            }
            $debutCopie = $Debut + (100 - $Debut) / 2
        }

        $plan = Get-PlanInstallation ([string[]]@($sources.Keys))
        if ($plan.Fichiers.Count -eq 0) {
            throw "Structure non reconnue : l'archive ne contient ni dossier « mods », « citizen » ou « plugins », ni dossier « GTA V »."
        }
        foreach ($ig in ($plan.Ignores | Select-Object -First 8)) { if ($ig) { Write-Journal "Ignoré (emplacement inconnu) : $ig" } }

        $gta = $null
        if (@($plan.Fichiers | Where-Object { $_.Cible -eq 'gta' }).Count -gt 0) {
            $gta = Find-CheminGta $FiveM
            if (-not $gta) { throw "Ce pack contient des fichiers pour le dossier de GTA V, mais celui-ci est introuvable. Lancez FiveM une fois puis réessayez." }
            Assert-Ecriture $gta
            Write-Journal "Dossier GTA V : $gta"
        }
        Assert-Ecriture $FiveM

        if ($zip) {
            $totalOctets = 0L
            foreach ($f in $plan.Fichiers) { $totalOctets += $sources[$f.Source].Length }
            Assert-EspaceLibre $FiveM ($totalOctets + 512MB) 'l''installation'
        }

        # Le pack fournit un dossier citizen : l'ancien est entièrement mis de côté (sauvegardé) et remplacé
        $aRetirer = @()
        if (@($plan.Fichiers | Where-Object { $_.Cible -eq 'fivem' -and $_.Rel -like 'citizen\*' }).Count -gt 0) {
            $dCitizen = Join-Path $FiveM 'citizen'
            if ([IO.Directory]::Exists($dCitizen)) {
                $n = $dCitizen.TrimEnd('\').Length + 1
                $aRetirer = @([IO.Directory]::GetFiles($dCitizen, '*', [IO.SearchOption]::AllDirectories) | ForEach-Object { 'citizen\' + $_.Substring($n) })
                Write-Journal "Ce pack remplace le dossier citizen : $($aRetirer.Count) fichiers actuels mis de côté."
            }
        }
        Install-Plan $Infos $plan $sources ([bool]$zip) $FiveM $gta $debutCopie $aRetirer
    } finally {
        if ($zip) { $zip.Dispose() }
    }
}

function Test-FichierNote($Entree) {
    # Fichiers "notes" vides sans extension (ex. "PERFORMANCE DROP - do not install...") et docs : jamais copiés
    $nom = if ($Entree -is [string]) { [IO.Path]::GetFileName($Entree) } else { $Entree.Name }
    $taille = if ($Entree -is [string]) { (New-Object IO.FileInfo($Entree)).Length } else { $Entree.Length }
    $ext = [IO.Path]::GetExtension($nom).ToLower()
    return ($taille -eq 0 -and -not $ext) -or ($ext -in '.md', '.html', '.htm')
}

function Install-Plan([hashtable]$Infos, $Plan, [hashtable]$Sources, [bool]$DepuisZip, [string]$FiveM, [string]$Gta, [double]$Debut, [string[]]$AMettreDeCote = @()) {
    # Nouvelle couche
    $dCouches = Join-Path (Join-Path $FiveM $Script:NomEtat) 'couches'
    [IO.Directory]::CreateDirectory($dCouches) | Out-Null
    $max = 0
    foreach ($d in (Get-ChildItem -LiteralPath $dCouches -Directory)) { $n = 0; if ([int]::TryParse($d.Name, [ref]$n) -and $n -gt $max) { $max = $n } }
    $dCouche = Join-Path $dCouches ('{0:D4}' -f ($max + 1))
    $dSauv = Join-Path $dCouche 'sauvegarde'
    [IO.Directory]::CreateDirectory($dSauv) | Out-Null

    $ajoutes = New-Object Collections.Generic.List[string]
    $remplaces = New-Object Collections.Generic.List[string]
    $racineF = [IO.Path]::GetFullPath($FiveM).TrimEnd('\') + '\'
    $racineG = if ($Gta) { [IO.Path]::GetFullPath($Gta).TrimEnd('\') + '\' } else { $null }

    $ecrireEtat = {
        $etat = [ordered]@{
            nom        = [string]$Infos.nom
            version    = [string]$Infos.version
            type       = [string]$Infos.type
            date       = (Get-Date -Format 'dd/MM/yyyy HH:mm')
            lien       = [string]$Infos.lien
            chemin_gta = [string]$Gta
            ajoutes    = $ajoutes.ToArray()
            remplaces  = $remplaces.ToArray()
        }
        # Pack composé : mods installés ("id@version"), pour savoir s'il est à jour
        if ($Infos.elements) { $etat['elements'] = @($Infos.elements) }
        $etat | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $dCouche 'installe.json') -Encoding UTF8
        return $etat
    }

    $fichiers = $Plan.Fichiers
    $nb = $fichiers.Count; $i = 0
    $nbGta = @($fichiers | Where-Object { $_.Cible -eq 'gta' }).Count
    Write-Journal ("Installation de {0} fichiers ({1} dans FiveM.app, {2} dans GTA V)…" -f $nb, ($nb - $nbGta), $nbGta)
    $chrono = [Diagnostics.Stopwatch]::StartNew(); $dernier = -1000L
    $dejaEcrits = New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    try {
        # Fichiers en conflit à retirer (mis de côté dans la sauvegarde, remis en place à l'annulation)
        foreach ($cle in $AMettreDeCote) {
            $p = [IO.Path]::Combine($FiveM, $cle)
            if ([IO.File]::Exists($p)) {
                $sauv = [IO.Path]::Combine($dSauv, $cle)
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($sauv)) | Out-Null
                [IO.File]::SetAttributes($p, [IO.FileAttributes]::Normal)
                [IO.File]::Move($p, $sauv)
                $remplaces.Add($cle)
                if (-not $cle.StartsWith('citizen\', [StringComparison]::OrdinalIgnoreCase)) { Write-Journal "Mis de côté (conflit) : $cle" }
            }
        }
        # Remplacement complet de citizen : les sous-dossiers vidés disparaissent aussi
        $dCitizen = Join-Path $FiveM 'citizen'
        if (@($AMettreDeCote | Where-Object { $_ -like 'citizen\*' }).Count -gt 0 -and [IO.Directory]::Exists($dCitizen)) {
            foreach ($d in ([IO.Directory]::GetDirectories($dCitizen, '*', [IO.SearchOption]::AllDirectories) | Sort-Object Length -Descending)) {
                if ([IO.Directory]::GetFileSystemEntries($d).Count -eq 0) { [IO.Directory]::Delete($d) }
            }
        }
        foreach ($f in $fichiers) {
            $i++
            if ($f.Cible -eq 'gta') {
                $dst = [IO.Path]::GetFullPath([IO.Path]::Combine($Gta, $f.Rel)); $racine = $racineG; $cle = '@gta\' + $f.Rel
            } else {
                $dst = [IO.Path]::GetFullPath([IO.Path]::Combine($FiveM, $f.Rel)); $racine = $racineF; $cle = $f.Rel
            }
            if (-not $dst.StartsWith($racine, [StringComparison]::OrdinalIgnoreCase)) { continue }   # chemin suspect (..)
            if ($dejaEcrits.Contains($cle)) {
                # Déjà écrit par cette même installation (ex. preset QuantV qui remplace une texture de Part1) :
                # on écrase sans toucher à la sauvegarde, qui doit garder la version d'avant l'installation
            } elseif ([IO.File]::Exists($dst)) {
                $sauv = [IO.Path]::Combine($dSauv, $cle)
                [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($sauv)) | Out-Null
                [IO.File]::Copy($dst, $sauv, $true)
                [IO.File]::SetAttributes($dst, [IO.FileAttributes]::Normal)
                $remplaces.Add($cle)
            } else {
                $ajoutes.Add($cle)
            }
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst)) | Out-Null
            $src = $Sources[$f.Source]
            # Entrée de zip ou fichier extrait (un pack composé peut mélanger les deux : un .zip et un .rar)
            if ($src -is [IO.Compression.ZipArchiveEntry]) { [IO.Compression.ZipFileExtensions]::ExtractToFile($src, $dst, $true) }
            else { [IO.File]::Copy($src, $dst, $true) }
            $null = $dejaEcrits.Add($cle)
            if ($chrono.ElapsedMilliseconds - $dernier -ge 100 -or $i -eq $nb) {
                $dernier = $chrono.ElapsedMilliseconds
                # Temps restant estimé d'après le rythme de copie depuis le début de l'installation
                $fraction = $i / [Math]::Max(1, $nb)
                $eta = if ($chrono.Elapsed.TotalSeconds -ge 2 -and $fraction -gt 0) { Format-Duree ($chrono.Elapsed.TotalSeconds * (1 - $fraction) / $fraction) } else { '' }
                Set-Progression ($Debut + $fraction * (100 - $Debut)) ("Installation  ·  $i sur $nb fichiers") $eta
            }
        }
    } catch {
        # Échec en cours de copie : retour automatique à l'état précédent
        Write-Journal "Erreur pendant la copie, retour à l'état précédent…"
        $etat = & $ecrireEtat
        try { Restore-Couche $FiveM $dCouche ([pscustomobject]$etat) } catch { }
        throw
    }
    $null = & $ecrireEtat
    Write-Journal ("Terminé : {0} fichiers ajoutés, {1} remplacés (sauvegardés)." -f $ajoutes.Count, $remplaces.Count)
}

# ---------------------------------------------------------------- Installation propre
# Met de côté (sans supprimer) les anciens mods / ReShade / ENB installés à la main,
# dans une couche "nettoyage" placée tout en bas. Elle reste en place quand on change de pack ;
# "Tout restaurer" la retire et remet exactement l'ancien contenu.

$Script:FichiersEnbGta = @('d3d11.dll', 'dxgi.dll', 'd3dcompiler_46e.dll', 'enbfeeder.asi', 'enbfeeder.ini', 'enblocal.ini',
                           'enbseries.ini', 'enbhost.exe', 'ReShade.ini', 'ReShadePreset.ini')
$Script:DossiersEnbGta = @('enbseries', 'reshade-shaders')

function Get-ContenuANettoyer([string]$FiveM, [string]$Gta) {
    # Renvoie la liste des fichiers à mettre de côté : clé de sauvegarde ("mods\x.rpf" ou "@gta\enbseries.ini")
    $res = New-Object Collections.Generic.List[string]
    foreach ($d in 'mods', 'plugins') {
        $dir = Join-Path $FiveM $d
        if ([IO.Directory]::Exists($dir)) {
            foreach ($f in [IO.Directory]::GetFiles($dir, '*', [IO.SearchOption]::AllDirectories)) {
                $res.Add($f.Substring($FiveM.TrimEnd('\').Length + 1))
            }
        }
    }
    if ($Gta -and [IO.Directory]::Exists($Gta)) {
        $base = $Gta.TrimEnd('\')
        foreach ($n in $Script:FichiersEnbGta) { if ([IO.File]::Exists((Join-Path $base $n))) { $res.Add('@gta\' + $n) } }
        foreach ($d in $Script:DossiersEnbGta) {
            $dir = Join-Path $base $d
            if ([IO.Directory]::Exists($dir)) {
                foreach ($f in [IO.Directory]::GetFiles($dir, '*', [IO.SearchOption]::AllDirectories)) { $res.Add('@gta\' + $f.Substring($base.Length + 1)) }
            }
        }
    }
    return , $res
}

function Test-BasePropre([string]$FiveM) {
    return @(Get-Couches $FiveM | Where-Object { $_.Etat.type -eq 'nettoyage' }).Count -gt 0
}

function Get-CitizenDesPacks([string]$FiveM) {
    # Fichiers de FiveM.app\citizen posés par les packs installés. Original = fichier de FiveM d'avant
    # le premier pack qui l'a touché (dans la sauvegarde de cette couche), ou $null si le pack l'a ajouté.
    # Present = le fichier est en place en ce moment (sinon le pack l'a retiré en remplaçant tout citizen).
    $vus = [ordered]@{}
    foreach ($c in @(Get-Couches $FiveM)) {
        # Les fichiers mis de côté (remplaces) passent avant : une même couche peut retirer puis réajouter un fichier
        foreach ($rel in @($c.Etat.remplaces)) {
            if ($rel -and $rel -like 'citizen\*' -and -not $vus.Contains($rel)) {
                $vus[$rel] = [IO.Path]::Combine($c.Dossier, 'sauvegarde', $rel)
            }
        }
        foreach ($rel in @($c.Etat.ajoutes)) {
            if ($rel -and $rel -like 'citizen\*' -and -not $vus.Contains($rel)) { $vus[$rel] = '' }
        }
    }
    $res = New-Object Collections.Generic.List[object]
    foreach ($k in $vus.Keys) {
        $present = [IO.File]::Exists([IO.Path]::Combine($FiveM, $k))
        $orig = if ($vus[$k] -and [IO.File]::Exists($vus[$k])) { $vus[$k] } else { $null }
        if ($present -or $orig) { $res.Add([pscustomobject]@{ Cle = $k; Original = $orig; Present = $present }) }
    }
    return , $res
}

function New-CoucheNettoyage([string]$FiveM, [string]$Gta, [string]$Nom = 'Anciens mods, ReShade et ENB', [string]$Type = 'nettoyage') {
    $contenu = Get-ContenuANettoyer $FiveM $Gta
    # Jeu vanilla : les fichiers citizen des packs sont aussi retirés, et ceux d'origine de FiveM remis en place
    $citizen = if ($Type -eq 'vanilla') { Get-CitizenDesPacks $FiveM } else { New-Object Collections.Generic.List[object] }
    $originaux = @{}
    $aRemettre = New-Object Collections.Generic.List[string]   # fichiers d'origine absents en ce moment : recopiés
    foreach ($ci in $citizen) {
        if ($ci.Present) { if (-not $contenu.Contains($ci.Cle)) { $contenu.Add($ci.Cle) }; $originaux[$ci.Cle] = $ci.Original }
        else { $aRemettre.Add($ci.Cle); $originaux[$ci.Cle] = $ci.Original }
    }
    if ($contenu.Count -eq 0 -and $aRemettre.Count -eq 0) { Write-Journal 'Rien à mettre de côté : aucun mod, ReShade ni ENB en place.'; return $false }
    if (@($contenu | Where-Object { $_.StartsWith('@gta\') }).Count -gt 0) { Assert-Ecriture $Gta }
    $quoi = if ($Type -eq 'vanilla') { 'Jeu vanilla' } else { 'Installation propre' }
    $quels = if ($citizen.Count -gt 0) { 'mods, ReShade, ENB, citizen' } else { 'mods, ReShade, ENB' }
    Write-Journal "$quoi : $($contenu.Count) fichiers mis de côté ($quels)…"

    $dCouches = Join-Path (Join-Path $FiveM $Script:NomEtat) 'couches'
    [IO.Directory]::CreateDirectory($dCouches) | Out-Null
    $max = 0
    foreach ($d in (Get-ChildItem -LiteralPath $dCouches -Directory)) { $n = 0; if ([int]::TryParse($d.Name, [ref]$n) -and $n -gt $max) { $max = $n } }
    $dCouche = Join-Path $dCouches ('{0:D4}' -f ($max + 1))
    $dSauv = Join-Path $dCouche 'sauvegarde'
    [IO.Directory]::CreateDirectory($dSauv) | Out-Null

    $deplaces = New-Object Collections.Generic.List[string]
    $recopies = New-Object Collections.Generic.List[string]
    $etat = { [ordered]@{ nom = $Nom; version = ''; type = $Type; date = (Get-Date -Format 'dd/MM/yyyy HH:mm');
                          chemin_gta = [string]$Gta; ajoutes = $recopies.ToArray(); remplaces = $deplaces.ToArray() } }
    $dossiers = New-Object Collections.Generic.HashSet[string]
    $i = 0
    try {
        foreach ($cle in $contenu) {
            $i++
            $src = if ($cle.StartsWith('@gta\')) { [IO.Path]::Combine($Gta, $cle.Substring(5)) } else { [IO.Path]::Combine($FiveM, $cle) }
            $dst = [IO.Path]::Combine($dSauv, $cle)
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst)) | Out-Null
            [IO.File]::SetAttributes($src, [IO.FileAttributes]::Normal)
            [IO.File]::Move($src, $dst)
            $deplaces.Add($cle)
            if ($originaux[$cle]) { [IO.File]::Copy($originaux[$cle], $src, $true) }
            else { $null = $dossiers.Add([IO.Path]::GetDirectoryName($src)) }
            if ($i % 50 -eq 0 -or $i -eq $contenu.Count) { Set-Progression 60 "Mise de côté de l'ancien contenu  ·  $i sur $($contenu.Count)" }
        }
        # citizen d'origine de FiveM retiré par un pack : recopié depuis la sauvegarde du pack
        foreach ($cle in $aRemettre) {
            $dst = [IO.Path]::Combine($FiveM, $cle)
            [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dst)) | Out-Null
            $recopies.Add($cle)
            [IO.File]::Copy($originaux[$cle], $dst, $true)
        }
    } catch {
        Write-Journal "Erreur pendant la mise de côté, retour à l'état précédent…"
        & $etat | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $dCouche 'installe.json') -Encoding UTF8
        try { Restore-Couche $FiveM $dCouche ([pscustomobject](& $etat)) } catch { }
        throw
    }
    & $etat | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $dCouche 'installe.json') -Encoding UTF8

    # Supprime les dossiers devenus vides (sauf mods et plugins eux-mêmes)
    $garder = @((Join-Path $FiveM 'mods'), (Join-Path $FiveM 'plugins'), $FiveM.TrimEnd('\'), ([string]$Gta).TrimEnd('\'))
    foreach ($d in ($dossiers | Sort-Object Length -Descending)) {
        $cur = $d
        while ($cur -and ($garder -notcontains $cur) -and [IO.Directory]::Exists($cur) -and [IO.Directory]::GetFileSystemEntries($cur).Count -eq 0) {
            [IO.Directory]::Delete($cur)
            $cur = [IO.Path]::GetDirectoryName($cur)
        }
    }
    return $true
}

function Test-JeuVanilla([string]$FiveM) {
    $couches = @(Get-Couches $FiveM)
    return $couches.Count -gt 0 -and $couches[-1].Etat.type -eq 'vanilla'
}

function Set-JeuVanilla([string]$FiveM) {
    # Met de côté tout ce qui est graphique, par-dessus les packs : « Annuler la dernière installation » les remet tels quels
    Assert-FiveMFerme
    Assert-Ecriture $FiveM
    Assert-CouchesModifiables $FiveM
    if (Test-JeuVanilla $FiveM) { return $false }
    $gta = Find-CheminGta $FiveM
    Write-Journal 'Passage en jeu vanilla…'
    $fait = New-CoucheNettoyage $FiveM $gta 'Jeu vanilla (sans pack graphique)' 'vanilla'
    if ($fait) { Write-Journal 'Jeu vanilla : aucun pack graphique actif.' }
    return [bool]$fait
}

function Remove-CouchesAuDessusBase([string]$FiveM) {
    # Retire les packs et mises à jour, mais garde la base propre si elle existe
    Assert-CouchesModifiables $FiveM
    while ($true) {
        $couches = @(Get-Couches $FiveM)
        if ($couches.Count -eq 0 -or $couches[-1].Etat.type -eq 'nettoyage') { break }
        $null = Remove-DerniereCouche $FiveM
    }
}

function Install-Pack($Pack, [string]$FiveM, [bool]$Propre = $false) {
    Assert-FiveMFerme
    # Vérifications avant de télécharger plusieurs Go pour rien
    Assert-Ecriture $FiveM
    Assert-CouchesModifiables $FiveM
    $gta = Find-CheminGta $FiveM
    if ($Pack.dossier_gta) {
        if (-not $gta) { throw "Ce pack modifie le dossier de GTA V, mais celui-ci est introuvable. Lancez FiveM une fois puis réessayez." }
        Assert-Ecriture $gta
    }
    if ($Propre -and -not (Test-BasePropre $FiveM) -and $gta) {
        $contenu = Get-ContenuANettoyer $FiveM $gta
        if (@($contenu | Where-Object { $_.StartsWith('@gta\') }).Count -gt 0) { Assert-Ecriture $gta }
    }
    $temp = Join-Path $env:TEMP ('PackGFX_' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($temp) | Out-Null
    # Dossier persistant : un téléchargement interrompu reprend à la prochaine installation
    [IO.Directory]::CreateDirectory($Script:DossierTelechargements) | Out-Null
    $archive = Join-Path $Script:DossierTelechargements (Get-NomTelechargement $Pack)
    try {
        $gardee = Get-ArchiveGardee $Pack
        if ($gardee) {
            # Pack déjà téléchargé et gardé sur le PC : pas de téléchargement
            Write-Journal "« $($Pack.nom) » est déjà sur ce PC : installation sans téléchargement."
            try { Install-PackDepuisArchive $Pack $gardee $FiveM $temp $Propre }
            catch {
                # Archive abîmée ? On l'oublie : la prochaine installation retéléchargera le pack
                if ($_.Exception.Message -ne 'ADMIN_REQUIS') { try { [IO.File]::Delete($gardee) } catch { } }
                throw
            }
            [IO.File]::SetLastWriteTime($gardee, (Get-Date))   # le plus récent est gardé en dernier
            return
        }
        if ([IO.File]::Exists("$archive.part")) {
            Write-Journal "Téléchargement de « $($Pack.nom) » : reprise d'un téléchargement interrompu…"
        } else {
            Write-Journal "Téléchargement de « $($Pack.nom) » depuis Google Drive…"
        }
        Receive-FichierDrive $Pack.lien $archive
        Install-PackDepuisArchive $Pack $archive $FiveM $temp $Propre
        # Installé : l'archive est gardée pour pouvoir revenir à ce pack sans retélécharger
        try { Save-ArchiveGardee $Pack $archive } catch { Write-Journal "Archive non gardée : $($_.Exception.Message)" }
        Get-ChildItem -LiteralPath $Script:DossierTelechargements -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    } finally {
        try { [IO.Directory]::Delete($temp, $true) } catch { }
        if ([IO.File]::Exists($archive)) { try { [IO.File]::Delete($archive) } catch { } }
    }
}

# ---- Packs gardés sur le PC (changer de pack sans retélécharger)
# Les 3 derniers packs installés restent dans %LOCALAPPDATA%\7734\packs-gardes, tant qu'il reste de la place.

$Script:DossierArchives = Join-Path $env:LOCALAPPDATA '7734\packs-gardes'
$Script:MaxArchives = 3
$Script:EspaceMinArchives = 15GB

function Get-PrefixeArchive($Pack) {
    return (([string]$Pack.nom) -replace '[^A-Za-z0-9-]', '-') + '__'
}

function Get-NomArchive($Pack) {
    # Nom lié au fichier Drive et à la version : un pack mis à jour ne réutilise jamais l'ancienne archive
    $id = $null; try { $id = Get-DriveId ([string]$Pack.lien) } catch { }
    if (-not $id) { return $null }
    $v = ([string]$Pack.version) -replace '[^A-Za-z0-9.-]', '-'
    return (Get-PrefixeArchive $Pack) + $id + '_' + $v + '.zip'
}

function Get-ArchiveGardee($Pack) {
    $nom = Get-NomArchive $Pack
    if (-not $nom) { return $null }
    $p = Join-Path $Script:DossierArchives $nom
    if ([IO.File]::Exists($p) -and (New-Object IO.FileInfo($p)).Length -gt 0) { return $p }
    return $null
}

function Get-ArchivesGardees {
    if (-not [IO.Directory]::Exists($Script:DossierArchives)) { return @() }
    return @(Get-ChildItem -LiteralPath $Script:DossierArchives -File -Filter '*.zip' | Sort-Object LastWriteTime -Descending)
}

function Get-EspaceLibre([string]$Chemin) {
    try { return (New-Object IO.DriveInfo([IO.Path]::GetPathRoot([IO.Path]::GetFullPath($Chemin)))).AvailableFreeSpace } catch { return [long]::MaxValue }
}

function Save-ArchiveGardee($Pack, [string]$Archive) {
    $nom = Get-NomArchive $Pack
    if (-not $nom -or -not [IO.File]::Exists($Archive)) { return }
    [IO.Directory]::CreateDirectory($Script:DossierArchives) | Out-Null
    # Ancienne version du même pack : remplacée
    $prefixe = Get-PrefixeArchive $Pack
    foreach ($f in (Get-ArchivesGardees)) { if ($f.Name.StartsWith($prefixe, [StringComparison]::OrdinalIgnoreCase)) { $f.Delete() } }
    $dst = Join-Path $Script:DossierArchives $nom
    [IO.File]::Move($Archive, $dst)
    [IO.File]::SetLastWriteTime($dst, (Get-Date))
    Limit-ArchivesGardees
    if ([IO.File]::Exists($dst)) { Write-Journal "Archive gardée : « $($Pack.nom) » pourra être réinstallé sans téléchargement." }
}

function Limit-ArchivesGardees {
    # Garde les plus récentes, et jamais au point de remplir le disque
    $liste = @(Get-ArchivesGardees)
    for ($i = $liste.Count - 1; $i -ge 0; $i--) {
        $trop = $i -ge $Script:MaxArchives
        $plein = (Get-EspaceLibre $Script:DossierArchives) -lt $Script:EspaceMinArchives
        if ($trop -or $plein) { try { $liste[$i].Delete() } catch { } }
    }
}

function Clear-ArchivesGardees {
    $total = 0L
    foreach ($f in (Get-ArchivesGardees)) { $total += $f.Length; $f.Delete() }
    return $total
}

function Clear-TelechargementsAnciens {
    # Téléchargements interrompus abandonnés depuis plus de 7 jours : on libère la place
    if (-not (Test-Path -LiteralPath $Script:DossierTelechargements)) { return }
    Get-ChildItem -LiteralPath $Script:DossierTelechargements -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-7) } | Remove-Item -Force -ErrorAction SilentlyContinue
}

function Get-NomTelechargement($Pack) {
    # Lié au fichier Drive ET à la version : un fichier remplacé sur Drive (nouvelle version, même lien)
    # ne reprend jamais la fin d'un téléchargement de l'ancienne version
    $id = $null; try { $id = Get-DriveId ([string]$Pack.lien) } catch { }
    if (-not $id) { return $null }
    $v = ([string]$Pack.version) -replace '[^A-Za-z0-9.-]', '-'
    if ($v) { return "${id}_$v.zip" }
    return "$id.zip"
}

function Get-TelechargementInterrompu($Pack) {
    # Octets déjà reçus d'un téléchargement coupé de ce pack (0 s'il n'y en a pas)
    $nom = Get-NomTelechargement $Pack
    if (-not $nom) { return 0L }
    $f = Join-Path $Script:DossierTelechargements "$nom.part"
    if ([IO.File]::Exists($f)) { return (New-Object IO.FileInfo($f)).Length }
    return 0L
}

# ---- Historique des versions d'un pack (rempli dans 7734 Studio, le plus récent en premier)

function Get-HistoriquePack($Pack) {
    return @($Pack.historique | Where-Object { $_ -and ([string]$_.texte).Trim() })
}

function Get-VersionInstallee($Pack, $Couches) {
    $c = @($Couches | Where-Object { $_.Etat.type -eq 'pack' -and $_.Etat.nom -eq $Pack.nom }) | Select-Object -Last 1
    if ($c) { return [string]$c.Etat.version }
    return $null
}

function Get-NouveautesDepuis($Pack, [string]$VersionInstallee) {
    # Versions sorties depuis celle installée (toutes celles listées avant elle)
    $h = Get-HistoriquePack $Pack
    if (-not $VersionInstallee) { return @($h | Select-Object -First 1) }
    $res = @()
    foreach ($e in $h) { if ([string]$e.version -eq $VersionInstallee) { break }; $res += $e }
    return $res
}

function Format-DateHistorique([string]$Date) {
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact($Date, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return $d.ToString('dd/MM/yyyy') }
    return $Date
}

function Install-PackDepuisArchive($Pack, [string]$Archive, [string]$FiveM, [string]$Temp, [bool]$Propre) {
    # L'ancien pack n'est retiré qu'une fois le nouveau bien téléchargé
    Set-Progression 60 'Retrait de l''installation précédente…'
    if ($Propre -and -not (Test-BasePropre $FiveM)) {
        Remove-ToutesCouches $FiveM
        $null = New-CoucheNettoyage $FiveM (Find-CheminGta $FiveM)
    } else {
        Remove-CouchesAuDessusBase $FiveM
    }
    $id = $null; try { $id = Get-DriveId ([string]$Pack.lien) } catch { }
    Install-DepuisArchive @{ nom = [string]$Pack.nom; version = [string]$Pack.version; type = 'pack'; lien = [string]$id } $Archive $FiveM $Temp 60
}

function Get-EtatPack($Pack, $Couches) {
    # 'absent' : pas installé  |  'ajour' : installé, rien à faire  |  'maj' : une nouvelle version est en ligne
    $c = @($Couches | Where-Object { $_.Etat.type -eq 'pack' -and $_.Etat.nom -eq $Pack.nom }) | Select-Object -Last 1
    if (-not $c) { return 'absent' }
    # Jeu vanilla posé par-dessus : le pack est mis de côté, donc pas actif
    $liste = @($Couches)
    $iPack = [array]::IndexOf($liste, $c)
    for ($j = $iPack + 1; $j -lt $liste.Count; $j++) { if ($liste[$j].Etat.type -eq 'vanilla') { return 'absent' } }
    $e = $c.Etat
    $id = $null; try { $id = Get-DriveId ([string]$Pack.lien) } catch { }
    # Nouveau fichier sur Google Drive (lien changé dans packs.json)
    if ($e.lien -and $id -and $e.lien -ne $id) { return 'maj' }
    # Ou numéro de version changé dans packs.json (fichier remplacé sur Drive sans changer le lien)
    if ($e.version -and $Pack.version -and [string]$e.version -ne [string]$Pack.version) { return 'maj' }
    return 'ajour'
}

function Install-MiseAJour([string]$Fichier, [string]$FiveM) {
    Assert-FiveMFerme
    if (-not (Test-Path -LiteralPath $Fichier)) { throw "Fichier introuvable : $Fichier" }
    $temp = Join-Path $env:TEMP ('PackGFX_' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($temp) | Out-Null
    try {
        $nom = [IO.Path]::GetFileNameWithoutExtension($Fichier)
        Write-Journal "Installation de la mise à jour « $nom »…"
        Install-DepuisArchive @{ nom = $nom; version = ''; type = 'maj' } $Fichier $FiveM $temp 0
    } finally {
        try { [IO.Directory]::Delete($temp, $true) } catch { }
    }
}

# ---------------------------------------------------------------- QuantV
# Procédure officielle QuantV pour FiveM (README fourni dans le zip) :
#   1. retirer d3d11.dll / dxgi.dll / ReShade.asi de plugins   2. Part1 : mods + plugins
#   3. Part2 : un seul dxgi.dll (NUI in-process GPU on = défaut, off = anciennes cartes GTX 1000)
#   4. QV_Optionals : .rpf facultatifs (mods), presets visuels (plugins)   5. vider data\cache

$Script:LibellesOptionsQuantV = @(
    @{ Motif = '*blizzard*';     Nom = 'Neige et pluie (RP)';                 Desc = 'Blizzard avec neige, éclaircies avec pluie' },
    @{ Motif = '*long draw*';    Nom = 'Longue distance et réflexions';       Desc = 'Baisse de FPS : seulement pour les PC puissants' },
    @{ Motif = '*in fivem*';     Nom = 'Flou de mouvement en jeu';            Desc = 'Active le flou de mouvement dans FiveM' },
    @{ Motif = '*r editor*';     Nom = 'Flou de mouvement (Rockstar Editor)'; Desc = 'Uniquement dans le Rockstar Editor' },
    @{ Motif = '*vehshare*';     Nom = 'Véhicules HD';                        Desc = 'Pneus HD et plaques californiennes' },
    @{ Motif = '*trainer*';      Nom = 'Trainer QuantV';                      Desc = 'Nécessite ScriptHookV autorisé par le serveur' }
)

function Get-InfosQuantV([string]$Zip) {
    # Renvoie la structure d'un zip QuantV FiveM, ou $null si ce n'en est pas un
    if ((Get-TypeArchive $Zip) -ne 'zip') { return $null }
    $z = [IO.Compression.ZipFile]::OpenRead($Zip)
    try {
        $noms = @($z.Entries | Where-Object { $_.Name -and -not (Test-FichierNote $_) } | ForEach-Object { $_.FullName.Replace('\', '/') })
    } finally { $z.Dispose() }
    if (-not ($noms | Where-Object { $_ -like 'Part1/FiveM_App_data/*' })) { return $null }

    $variantes = New-Object Collections.Generic.List[string]
    $options = New-Object Collections.Generic.List[string]
    $presets = New-Object Collections.Generic.List[string]
    foreach ($n in $noms) {
        if ($n -match '^Part2/([^/]+)/FiveM_App_data/') { if (-not $variantes.Contains($Matches[1])) { $variantes.Add($Matches[1]) } }
        elseif ($n -match '^QV_Optionals/(.+?)/FiveM_App_data/') { if (-not $options.Contains($Matches[1])) { $options.Add($Matches[1]) } }
        elseif ($n -match '^QV_Optionals/- visual presets/([^/]+)/') { if (-not $presets.Contains($Matches[1])) { $presets.Add($Matches[1]) } }
    }
    $defaut = @($variantes | Where-Object { $_ -match 'default|\bon\b' } | Select-Object -First 1)
    return [pscustomobject]@{
        Variantes = @($variantes | ForEach-Object {
            [pscustomobject]@{ Dossier = $_; Ancienne = ($_ -match '\boff\b|old'); Defaut = ($defaut -contains $_) } })
        Options = @($options | ForEach-Object {
            $d = $_; $lib = $Script:LibellesOptionsQuantV | Where-Object { $d.ToLower() -like $_.Motif } | Select-Object -First 1
            [pscustomobject]@{ Dossier = $d; Nom = $(if ($lib) { $lib.Nom } else { $d.Split('/')[-1] }); Desc = $(if ($lib) { $lib.Desc } else { '' }) } })
        Presets = @($presets | ForEach-Object { [pscustomobject]@{ Dossier = $_; Nom = ($_ -replace '^ReShade Preset - ', '') } })
    }
}

function Get-CarteGraphique {
    # 1. La carte réellement utilisée par le jeu (gta5_settings.xml de FiveM)
    try {
        if (Test-Path -LiteralPath $Script:FichierReglages) {
            $doc = New-Object Xml.XmlDocument
            $doc.Load($Script:FichierReglages)
            $n = $doc.SelectSingleNode('/Settings/VideoCardDescription')
            if ($n -and $n.InnerText.Trim()) { return $n.InnerText.Trim() }
        }
    } catch { }
    # 2. Sinon Windows : carte dédiée en priorité (NVIDIA, puis AMD), jamais le pilote de base
    try {
        $cartes = @(Get-CimInstance Win32_VideoController -ErrorAction Stop | ForEach-Object { [string]$_.Name } |
                    Where-Object { $_ -and $_ -notmatch 'Microsoft Basic|Remote|Virtual|Parsec' })
        foreach ($motif in 'NVIDIA|GeForce', 'Radeon RX|Radeon Pro|AMD', '.') {
            $c = $cartes | Where-Object { $_ -match $motif } | Select-Object -First 1
            if ($c) { return $c }
        }
    } catch { }
    return $null
}

function Test-CarteAncienne([string]$Nom) {
    # Le README de QuantV cite la série GeForce GTX 1000 comme "ancienne" (Part2 : NUI in-process GPU off).
    # On y classe donc les GeForce 10xx et plus anciennes (GTX/GT 9xx, 7xx...). Tout le reste garde le choix par défaut.
    if ($Nom -match '\bGTX?\s*(\d{3,4})\b') {
        $n = [int]$Matches[1]
        return ($n -lt 1100)
    }
    return $false
}

function Test-EnbPlugins([string]$FiveM) {
    # Les packs 7734 font tourner leur ENB via FiveM.app\plugins\d3d11.dll (« ENBSeries for GTA 5 »)
    $f = Join-Path $FiveM 'plugins\d3d11.dll'
    if (-not (Test-Path -LiteralPath $f)) { return $false }
    $v = (Get-Item -LiteralPath $f).VersionInfo
    return ([string]$v.ProductName -like '*ENB*') -or ([string]$v.FileDescription -like '*ENB*')
}

function Test-ReShadeAutorise([string]$FiveM) {
    # QuantV : ReShade doit être autorisé dans CitizenFX.ini ([Addons] ReShade5=ID:...)
    $ini = Join-Path $FiveM 'CitizenFX.ini'
    if (-not (Test-Path -LiteralPath $ini)) { return $false }
    return [bool](Get-Content -LiteralPath $ini -Encoding UTF8 | Where-Object { $_ -match '^\s*ReShade\d*\s*=\s*ID:' })
}

function Install-QuantV([string]$Zip, [string]$FiveM, [hashtable]$Choix) {
    # $Choix : Variante (dossier Part2), Options (dossiers QV_Optionals), Preset (dossier ou $null), Cache (bool)
    Assert-FiveMFerme
    Assert-Ecriture $FiveM
    $z = [IO.Compression.ZipFile]::OpenRead($Zip)
    try {
        $sources = @{}
        foreach ($e in $z.Entries) { if ($e.Name -and -not (Test-FichierNote $e)) { $sources[$e.FullName.Replace('\', '/')] = $e } }

        $prefixes = New-Object Collections.Generic.List[string]
        $prefixes.Add('Part1/FiveM_App_data/')
        if ($Choix.Variante) { $prefixes.Add("Part2/$($Choix.Variante)/FiveM_App_data/") }
        foreach ($o in @($Choix.Options)) { if ($o) { $prefixes.Add("QV_Optionals/$o/FiveM_App_data/") } }
        $prefixePreset = if ($Choix.Preset) { "QV_Optionals/- visual presets/$($Choix.Preset)/" } else { $null }

        $liste = New-Object Collections.Generic.List[object]
        foreach ($n in $sources.Keys) {
            $rel = $null; $ordre = 0
            for ($k = 0; $k -lt $prefixes.Count; $k++) {
                if ($n.StartsWith($prefixes[$k], [StringComparison]::OrdinalIgnoreCase)) { $rel = $n.Substring($prefixes[$k].Length); $ordre = $k; break }
            }
            if (-not $rel -and $prefixePreset -and $n.StartsWith($prefixePreset, [StringComparison]::OrdinalIgnoreCase)) {
                $rel = 'plugins/' + $n.Substring($prefixePreset.Length)   # presets ReShade : dans plugins
                $ordre = 999
            }
            if ($rel) { $liste.Add([pscustomobject]@{ Source = $n; Cible = 'fivem'; Rel = $rel.Replace('/', '\'); Ordre = $ordre }) }
        }
        # Ordre de la procédure : Part1, puis Part2, puis options, puis preset (qui doit gagner sur Part1)
        $fichiers = New-Object Collections.Generic.List[object]
        foreach ($f in ($liste | Sort-Object Ordre)) { $fichiers.Add($f) }
        if ($fichiers.Count -eq 0) { throw 'Aucun fichier QuantV à installer dans ce zip.' }
        $total = 0L; foreach ($f in $fichiers) { $total += $sources[$f.Source].Length }
        Assert-EspaceLibre $FiveM ($total + 256MB) 'l''installation'

        $nom = [IO.Path]::GetFileNameWithoutExtension($Zip)
        Write-Journal ("QuantV : Part1{0}, {1} option(s){2}." -f $(if ($Choix.Variante) { " + Part2 ($($Choix.Variante))" } else { '' }), @($Choix.Options).Count, $(if ($Choix.Preset) { ", preset $($Choix.Preset)" } else { '' }))
        $plan = [pscustomobject]@{ Fichiers = $fichiers; Ignores = @() }
        # Étape 1 de la procédure officielle : l'ancien ReShade est mis de côté (restaurable).
        # Exception : si le pack installé utilise un ENB (plugins\d3d11.dll), on le garde, sinon l'ENB ne se charge plus.
        $aRetirer = @('plugins\dxgi.dll', 'plugins\ReShade.asi')
        if ($Choix.GarderEnb -and (Test-EnbPlugins $FiveM)) {
            Write-Journal 'ENB du pack détecté (plugins\d3d11.dll) : il est conservé.'
        } else {
            $aRetirer = @('plugins\d3d11.dll') + $aRetirer
        }
        Install-Plan @{ nom = $nom; version = ''; type = 'maj' } $plan $sources $true $FiveM $null 0 $aRetirer
    } finally { $z.Dispose() }

    if ($Choix.Cache) {
        Write-Journal 'Nettoyage du cache (recommandé par QuantV)…'
        $null = Clear-CacheFiveM $FiveM
    }
}

# ---------------------------------------------------------------- Communauté : sondages (Google Forms)
# Le sondage est un formulaire Google public à une question à choix multiple.
# Vote : envoi direct au formulaire (anonyme). Résultats : feuille de réponses publiée en CSV.

function Get-UrlFormulaire([string]$Lien, [string]$Fin) {
    if ($Lien -notmatch '(https://docs\.google\.com/forms/d/e/[A-Za-z0-9_-]+)') {
        throw 'Lien de formulaire Google invalide (attendu : https://docs.google.com/forms/d/e/...).'
    }
    return "$($Matches[1])/$Fin"
}

function Find-QuestionFormulaire($Noeud, [int]$Profondeur = 0) {
    # Cherche dans les données du formulaire : [id, "Question", ..., ..., [[idEntree, [["Choix 1"], ["Choix 2"]...]]]]
    if ($Profondeur -gt 12 -or $null -eq $Noeud -or -not ($Noeud -is [array])) { return $null }
    if ($Noeud.Count -ge 5 -and $Noeud[1] -is [string] -and $Noeud[4] -is [array] -and $Noeud[4].Count -gt 0 -and
        $Noeud[4][0] -is [array] -and $Noeud[4][0].Count -ge 2 -and $Noeud[4][0][0] -is [ValueType] -and $Noeud[4][0][1] -is [array]) {
        $options = @($Noeud[4][0][1] | Where-Object { $_ -is [array] -and $_[0] -is [string] -and $_[0] } | ForEach-Object { [string]$_[0] })
        if ($options.Count -gt 0) {
            return [pscustomobject]@{ Question = [string]$Noeud[1]; Entree = 'entry.' + [string]$Noeud[4][0][0]; Options = $options }
        }
    }
    foreach ($enfant in $Noeud) {
        $r = Find-QuestionFormulaire $enfant ($Profondeur + 1)
        if ($r) { return $r }
    }
    return $null
}

function Read-FormulaireGoogle([string]$Lien) {
    # Lit un formulaire Google public (lien long ou forms.gle) : question, choix et identifiant du champ
    $req = [Net.HttpWebRequest]::Create($Lien)
    $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
    $req.Timeout = 10000
    $resp = $req.GetResponse()
    try {
        $final = $resp.ResponseUri.AbsoluteUri
        $html = (New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd()
    } finally { $resp.Close() }
    if ($final -match 'accounts\.google\.com') { throw 'Ce formulaire demande une connexion Google. Dans ses paramètres, désactivez « Limiter à une réponse » et la collecte des adresses e-mail.' }
    $m = [regex]::Match($html, 'FB_PUBLIC_LOAD_DATA_\s*=\s*(.*?);\s*</script>', 'Singleline')
    if (-not $m.Success) { throw 'Impossible de lire ce formulaire. Vérifiez que c''est bien le lien de partage du formulaire (bouton « Envoyer »).' }
    $donnees = $m.Groups[1].Value | ConvertFrom-Json
    $q = Find-QuestionFormulaire $donnees
    if (-not $q) { throw 'Aucune question à choix multiple trouvée dans ce formulaire.' }
    $q | Add-Member -NotePropertyName Formulaire -NotePropertyValue ((Get-UrlFormulaire $final 'viewform'))
    return $q
}

function Send-VoteSondage($Sondage, [string]$Choix) {
    $url = Get-UrlFormulaire ([string]$Sondage.formulaire) 'formResponse'
    $corps = [Text.Encoding]::UTF8.GetBytes(([string]$Sondage.entree) + '=' + [uri]::EscapeDataString($Choix))
    $req = [Net.HttpWebRequest]::Create($url)
    $req.Method = 'POST'
    $req.ContentType = 'application/x-www-form-urlencoded'
    $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
    $req.Timeout = 10000
    $req.ContentLength = $corps.Length
    $flux = $req.GetRequestStream(); $flux.Write($corps, 0, $corps.Length); $flux.Close()
    try {
        $resp = $req.GetResponse()
        $final = $resp.ResponseUri.AbsoluteUri
        $resp.Close()
    } catch [Net.WebException] {
        throw "Le vote n'a pas pu être envoyé. Vérifiez votre connexion Internet et réessayez."
    }
    if ($final -match 'accounts\.google\.com') { throw 'Le formulaire du sondage demande une connexion Google : signalez-le sur le Discord.' }
}

function Get-ResultatsSondage($Sondage) {
    # Compte les votes depuis la feuille de réponses publiée en CSV (Fichier > Partager > Publier sur le Web)
    if (-not $Sondage.resultats_csv) { return $null }
    $url = [string]$Sondage.resultats_csv
    $sep = if ($url.Contains('?')) { '&' } else { '?' }
    return ConvertTo-ResultatsSondage (Get-TexteWeb ($url + $sep + 't=' + [DateTime]::UtcNow.Ticks) 6000) $Sondage
}

function ConvertTo-ResultatsSondage([string]$Csv, $Sondage) {
    $lignes = @($Csv | ConvertFrom-Csv)
    $compte = [ordered]@{}
    foreach ($o in @($Sondage.options)) { $compte[[string]$o] = 0 }
    foreach ($l in $lignes) {
        foreach ($prop in $l.PSObject.Properties) {
            $v = ([string]$prop.Value).Trim()
            if ($compte.Contains($v)) { $compte[$v]++; break }
        }
    }
    $total = 0; foreach ($k in $compte.Keys) { $total += $compte[$k] }
    return [pscustomobject]@{ Compte = $compte; Total = $total }
}

# ---------------------------------------------------------------- Paramètres graphiques

function Get-ReglagesActuels {
    if (-not (Test-Path -LiteralPath $Script:FichierReglages)) { return $null }
    $doc = New-Object Xml.XmlDocument
    $doc.Load($Script:FichierReglages)
    $r = @{}
    foreach ($def in $Script:DefReglages) {
        $n = $doc.SelectSingleNode("/Settings/$($def.Section)/$($def.Cle)")
        if ($n -and $n.Attributes['value']) { $r[$def.Cle] = $n.Attributes['value'].Value }
    }
    return $r
}

function Get-SauvegardesReglages {
    if (-not (Test-Path -LiteralPath $Script:DossierSauvRegl)) { return @() }
    return @(Get-ChildItem -LiteralPath $Script:DossierSauvRegl -Filter 'gta5_settings_*.xml' | Sort-Object Name -Descending)
}

function Save-Reglages([hashtable]$Valeurs) {
    Assert-FiveMFerme
    if (-not (Test-Path -LiteralPath $Script:FichierReglages)) {
        throw 'Fichier de paramètres FiveM introuvable. Lancez FiveM une fois puis réessayez.'
    }
    # Sauvegarde avant modification
    [IO.Directory]::CreateDirectory($Script:DossierSauvRegl) | Out-Null
    $sauv = Join-Path $Script:DossierSauvRegl ('gta5_settings_{0}.xml' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    Copy-Item -LiteralPath $Script:FichierReglages -Destination $sauv -Force

    $doc = New-Object Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.Load($Script:FichierReglages)
    foreach ($def in $Script:DefReglages) {
        if (-not $Valeurs.ContainsKey($def.Cle)) { continue }
        $section = $doc.SelectSingleNode("/Settings/$($def.Section)")
        if (-not $section) { continue }
        $n = $section.SelectSingleNode($def.Cle)
        if (-not $n) {
            $n = $doc.CreateElement($def.Cle)
            $null = $section.AppendChild($n)
        }
        $n.SetAttribute('value', [string]$Valeurs[$def.Cle])
    }
    $sw = New-Object IO.StreamWriter($Script:FichierReglages, $false, (New-Object Text.UTF8Encoding $false))
    try { $doc.Save($sw) } finally { $sw.Close() }
    Write-Journal "Paramètres graphiques enregistrés (sauvegarde : $([IO.Path]::GetFileName($sauv)))."
}

function Restore-Reglages {
    Assert-FiveMFerme
    $s = @(Get-SauvegardesReglages)
    if ($s.Count -eq 0) { return $false }
    Copy-Item -LiteralPath $s[0].FullName -Destination $Script:FichierReglages -Force
    Remove-Item -LiteralPath $s[0].FullName -Force
    Write-Journal 'Paramètres graphiques précédents restaurés.'
    return $true
}

# Réglages graphiques d'un pack (7734 Studio, champ « reglages ») : le nom d'un préréglage ("Qualité"),
# ou les valeurs de la section graphics copiées depuis le gta5_settings.xml de l'auteur du pack
function Get-ReglagesPack($Pack) {
    if (-not $Pack) { return $null }
    $r = $Pack.reglages
    if (-not $r) { return $null }
    $valeurs = @{}
    if ($r -is [string]) {
        if (-not $Script:Prereglages.Contains($r)) { return $null }
        $pre = $Script:Prereglages[$r]
        foreach ($k in $pre.Keys) { $valeurs[$k] = [string]$pre[$k] }
        return @{ Libelle = "préréglage « $r »"; Valeurs = $valeurs }
    }
    foreach ($prop in $r.PSObject.Properties) {
        # Noms d'éléments XML sûrs seulement ; DX_Version dépend de la machine du joueur
        if ($prop.Name -notmatch '^[A-Za-z_][A-Za-z0-9_]{0,60}$' -or $prop.Name -eq 'DX_Version') { continue }
        if ($null -eq $prop.Value -or [string]$prop.Value -eq '' -or [string]$prop.Value -match '[<>&"]') { continue }
        $valeurs[$prop.Name] = [string]$prop.Value
    }
    if ($valeurs.Count -eq 0) { return $null }
    return @{ Libelle = 'réglages personnalisés'; Valeurs = $valeurs }
}

function Save-ReglagesGraphiques([hashtable]$Valeurs) {
    # Écrit les valeurs dans la section graphics de gta5_settings.xml, après une sauvegarde (restaurable dans Paramètres)
    Assert-FiveMFerme
    if (-not (Test-Path -LiteralPath $Script:FichierReglages)) { throw 'Fichier de paramètres FiveM introuvable. Lance FiveM une fois puis réessaie.' }
    [IO.Directory]::CreateDirectory($Script:DossierSauvRegl) | Out-Null
    $sauv = Join-Path $Script:DossierSauvRegl ('gta5_settings_{0}.xml' -f (Get-Date -Format 'yyyyMMdd_HHmmss'))
    Copy-Item -LiteralPath $Script:FichierReglages -Destination $sauv -Force
    $doc = New-Object Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.Load($Script:FichierReglages)
    $section = $doc.SelectSingleNode('/Settings/graphics')
    if (-not $section) { throw 'Section « graphics » absente du fichier de paramètres FiveM.' }
    foreach ($k in $Valeurs.Keys) {
        $n = $section.SelectSingleNode($k)
        if (-not $n) { $n = $doc.CreateElement($k); $null = $section.AppendChild($n) }
        $n.SetAttribute('value', [string]$Valeurs[$k])
    }
    $sw = New-Object IO.StreamWriter($Script:FichierReglages, $false, (New-Object Text.UTF8Encoding $false))
    try { $doc.Save($sw) } finally { $sw.Close() }
    Write-Journal "Réglages graphiques du pack appliqués (sauvegarde : $([IO.Path]::GetFileName($sauv)))."
}

# ---------------------------------------------------------------- Cache

function Get-TailleDossier([string]$Dossier) {
    if (-not [IO.Directory]::Exists($Dossier)) { return 0L }
    $t = 0L
    try {
        foreach ($f in (New-Object IO.DirectoryInfo($Dossier)).EnumerateFiles('*', [IO.SearchOption]::AllDirectories)) { $t += $f.Length }
    } catch { }
    return $t
}

function Clear-CacheFiveM([string]$FiveM) {
    Assert-FiveMFerme
    $avant = 0L; $echecs = 0
    $entrees = @()
    foreach ($c in $Script:DossiersCache) {
        $d = [IO.Path]::Combine($FiveM, 'data', $c.Nom)
        if ([IO.Directory]::Exists($d)) {
            $avant += Get-TailleDossier $d
            $entrees += [IO.Directory]::GetFileSystemEntries($d)
        }
    }
    $nb = $entrees.Count; $i = 0
    foreach ($e in $entrees) {
        $i++
        try {
            if ([IO.Directory]::Exists($e)) { [IO.Directory]::Delete($e, $true) } else { [IO.File]::Delete($e) }
        } catch { $echecs++ }
        Set-Progression (($i / [Math]::Max(1, $nb)) * 100) ("Nettoyage  ·  $i sur $nb éléments")
    }
    $apres = 0L
    foreach ($c in $Script:DossiersCache) { $apres += Get-TailleDossier ([IO.Path]::Combine($FiveM, 'data', $c.Nom)) }
    Write-Journal ("Cache vidé : {0} libérés." -f (Format-Taille ($avant - $apres)))
    if ($echecs -gt 0) { Write-Journal "$echecs élément(s) n'ont pas pu être supprimés (en cours d'utilisation)." }
    return ($avant - $apres)
}

# ---- Compte Discord et packs perso
# Le serveur (Cloudflare Worker, adresse "serveur" dans packs.json) fait la connexion Discord et ne renvoie
# au joueur que les packs qui lui sont attribués. L'appli garde seulement un jeton 7734 signé (pas celui de Discord).

function Get-SessionDiscord {
    $p = Get-Parametres
    if ($p -and $p.discord_jeton) { return [pscustomobject]@{ Jeton = [string]$p.discord_jeton; Id = [string]$p.discord_id; Nom = [string]$p.discord_nom; Avatar = [string]$p.discord_avatar } }
    return $null
}

function Invoke-ServeurPerso([string]$Chemin, [string]$Jeton) {
    $req = [Net.HttpWebRequest]::Create(([string]$Script:Config.serveur).TrimEnd('/') + $Chemin)
    $req.UserAgent = '7734-PacksGFX'
    $req.Timeout = 6000; $req.ReadWriteTimeout = 6000
    if ($Jeton) { $req.Headers['Authorization'] = 'Bearer ' + $Jeton }
    try {
        $rep = $req.GetResponse()
    } catch [Net.WebException] {
        $r = $_.Exception.Response
        if ($r -and [int]$r.StatusCode -eq 401) { return 'SESSION_INVALIDE' }
        throw
    }
    try {
        $lecteur = New-Object IO.StreamReader($rep.GetResponseStream(), [Text.Encoding]::UTF8)
        return $lecteur.ReadToEnd() | ConvertFrom-Json
    } finally { $rep.Close() }
}

function Update-PacksPerso {
    # Renvoie $true si la liste a pu être lue (connecté), $false si la session a expiré
    $s = Get-SessionDiscord
    if (-not $s -or -not $Script:Config.serveur) { $Script:PacksPerso = @(); return $false }
    $d = Invoke-ServeurPerso '/packs' $s.Jeton
    if ($d -eq 'SESSION_INVALIDE') { Disconnect-Discord; return $false }
    Set-DonneesPerso $d $s
    return $true
}

function Get-SignaturePerso {
    # Ce qui compte pour l'affichage : packs perso (nom, version, lien) et liens donnés aux membres
    $p = @($Script:PacksPerso | ForEach-Object { "$($_.nom)|$($_.version)|$($_.lien)" }) -join ';'
    $l = @($Script:PacksPublics | ForEach-Object { "$($_.nom)|$($_.lien)" }) -join ';'
    return "$p#$l#$($Script:Membre)"
}

function Set-DonneesPerso($d, $s) {
    # Réponse de /packs : packs perso du joueur, statut de membre et liens de mes packs
    # Le serveur renouvelle la session après avoir revérifié l'appartenance au serveur Discord
    if ($d.jeton) { Set-Parametre 'discord_jeton' ([string]$d.jeton) }
    $Script:PacksPerso = @($d.packs | Where-Object { $_ -and (Test-Sorti $_) } | ForEach-Object { $_ | Add-Member -NotePropertyName perso -NotePropertyValue $true -Force -PassThru })
    $Script:Membre = [bool]$d.utilisateur.membre
    if ($d.utilisateur.nom -and $d.utilisateur.nom -ne $s.Nom) { Set-Parametre 'discord_nom' ([string]$d.utilisateur.nom) }
    if ([string]$d.utilisateur.avatar -ne $s.Avatar) { Set-Parametre 'discord_avatar' ([string]$d.utilisateur.avatar) }
    # Liens de mes packs : donnés seulement aux membres, jamais écrits dans packs.json
    Clear-LiensServeur
    $Script:DerniersLiens = $d.liens
    Set-LiensServeur
}

function Test-PackCustom($Pack) {
    # Pack perso du joueur ou pack custom (7734 Studio) : rangé dans « Vos packs », jamais dans « 7734 Packs »
    return [bool]($Pack.perso -or $Pack.custom)
}

function Get-TousPacksPublics {
    if ($null -ne $Script:PacksTous) { return @($Script:PacksTous) }
    return @($Script:PacksPublics)
}

function Set-LiensServeur {
    # Remet les liens reçus du serveur sur le catalogue (y compris un pack qui vient de sortir)
    $l = $Script:DerniersLiens
    if (-not $l) { return }
    foreach ($p in (Get-TousPacksPublics)) {
        $id = [string]$p.id
        if ($id -and $l.PSObject.Properties[$id] -and -not $p.lien) {
            $p | Add-Member -NotePropertyName lien -NotePropertyValue ([string]$l.$id) -Force
            $p | Add-Member -NotePropertyName lien_serveur -NotePropertyValue $true -Force
        }
    }
}

function Clear-LiensServeur {
    foreach ($p in (Get-TousPacksPublics)) { if ($p.lien_serveur) { $p.lien = ''; $p.lien_serveur = $false } }
}

# ---- Sorties programmées (réglées dans 7734 Studio)
# « sortie » : absent = sorti, 'brouillon' = caché, sinon date ISO avec fuseau. Avant la date, le pack ou l'actualité
# n'apparaît pas ; le serveur ne donne pas non plus le lien de téléchargement.

function Get-DateSortieIso($Objet) {
    $v = [string]$Objet.sortie
    if (-not $v -or $v -eq 'brouillon') { return $null }
    $d = [DateTimeOffset]::MinValue
    if ([DateTimeOffset]::TryParse($v, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d }
    return $null
}

function Test-Sorti($Objet) {
    $v = [string]$Objet.sortie
    if (-not $v) { return $true }
    $d = Get-DateSortieIso $Objet
    return [bool]($d -and $d -le [DateTimeOffset]::Now)
}

function Set-Catalogue($Config) {
    # Catalogue complet (avec les sorties à venir), puis ce qui est visible aujourd'hui
    $Script:PacksTous = @($Config.packs | Where-Object { $_ })
    $Script:ActusToutes = @($Config.actus | Where-Object { $_ })
    Update-Visibles
}

function Get-SignatureVisibles {
    $p = @($Script:PacksTous | Where-Object { Test-Sorti $_ } | ForEach-Object { [string]$_.nom }) -join ';'
    $a = @($Script:ActusToutes | Where-Object { Test-Sorti $_ } | ForEach-Object { [string]$_.id }) -join ';'
    return "$p#$a"
}

function Show-Sorties {
    # Sortie atteinte pendant que l'appli est ouverte : listes mises à jour, notification, et lien demandé au serveur
    Update-Visibles
    Update-ListePacks
    $C = $Script:C
    if ($C.PageAccueil.Visibility -eq 'Visible') { Update-PageAccueil }
    if ($C.PageCatalogue.Visibility -eq 'Visible') { Update-Affiches }
    if ($C.PageCommu.Visibility -eq 'Visible') { Update-PageCommu }
    try { Update-BadgeCommu } catch { }
    Send-Nouveautes
    $Script:DerniereVerif = [datetime]::MinValue
    Start-VerifFond
}

function Update-Visibles {
    $Script:PacksPublics = @($Script:PacksTous | Where-Object { Test-Sorti $_ })
    $Script:Config | Add-Member -NotePropertyName actus -NotePropertyValue @($Script:ActusToutes | Where-Object { Test-Sorti $_ }) -Force
    $Script:SignatureVisibles = Get-SignatureVisibles
    Set-LiensServeur
}

function Disconnect-Discord {
    foreach ($k in 'discord_jeton', 'discord_id', 'discord_nom', 'discord_avatar') { Set-Parametre $k '' }
    $Script:PacksPerso = @()
    $Script:Membre = $false
    Clear-LiensServeur
}

function Request-AccesPack($Pack) {
    # Pack sans lien : il faut être connecté et membre du serveur Discord pour le télécharger
    if (-not $Script:Config.serveur) { $null = Show-Alerte 'Téléchargement indisponible' 'Le lien de ce pack n''est pas disponible pour le moment.'; return }
    $s = Get-SessionDiscord
    if (-not $s) {
        if (Show-Alerte 'Gratuit pour les membres' 'Mes packs sont gratuits pour les membres du serveur Discord 7734. Connecte-toi avec ton compte Discord pour les télécharger.' $true 'Se connecter') { Start-ConnexionDiscord }
        return
    }
    if (-not $Script:Membre) {
        # Pas d'invitation proposée : l'accès est réservé aux membres déjà sur le serveur
        if (Show-Alerte 'Réservé aux membres' "Mes packs sont réservés aux membres du serveur Discord 7734, et ton compte $($s.Nom) n'en fait pas partie." $true 'Revérifier') {
            Disconnect-Discord; Update-ListePacks; Start-ConnexionDiscord
        }
        return
    }
    $null = Show-Alerte 'Lien pas encore disponible' "Le lien de « $($Pack.nom) » n'est pas encore en ligne. Réessaie un peu plus tard."
}

# ---------------------------------------------------------------- Vérification en arrière-plan
# Toutes les 10 min, et quand la fenêtre revient au premier plan : packs perso, catalogue et notifications.
# Les requêtes tournent à part (l'interface ne se fige jamais) ; le résultat est appliqué ici.

$Script:ScriptVerifFond = {
    param([string]$UrlPerso, [string]$Jeton, [string]$UrlConfig)
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $lire = {
        param([string]$Url, [string]$Auth)
        $req = [Net.HttpWebRequest]::Create($Url)
        $req.UserAgent = '7734-PacksGFX'
        $req.Timeout = 8000; $req.ReadWriteTimeout = 8000
        if ($Auth) { $req.Headers['Authorization'] = 'Bearer ' + $Auth }
        try { $rep = $req.GetResponse() } catch [Net.WebException] {
            $r = $_.Exception.Response
            if ($r -and [int]$r.StatusCode -eq 401) { return 'SESSION_INVALIDE' }
            throw
        }
        try { return (New-Object IO.StreamReader($rep.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } finally { $rep.Close() }
    }
    $res = @{ Perso = $null; Config = $null }
    if ($UrlPerso -and $Jeton) { try { $res.Perso = & $lire $UrlPerso $Jeton } catch { } }
    if ($UrlConfig) { try { $res.Config = & $lire $UrlConfig $null } catch { } }
    return $res
}

function Start-VerifFond {
    if ($Script:TacheFond -or $Script:Occupe -or -not $Script:Fenetre) { return }
    $Script:DerniereVerif = Get-Date
    $s = Get-SessionDiscord
    $urlPerso = if ($s -and $Script:Config.serveur) { ([string]$Script:Config.serveur).TrimEnd('/') + '/packs' } else { $null }
    $urlConfig = Get-UrlConfigDistante $Script:Config
    if (-not $urlPerso -and -not $urlConfig) { return }
    $ps = [PowerShell]::Create()
    $null = $ps.AddScript($Script:ScriptVerifFond).AddArgument($urlPerso).AddArgument($(if ($s) { $s.Jeton } else { '' })).AddArgument($urlConfig)
    $Script:TacheFond = @{ PS = $ps; Res = $ps.BeginInvoke(); Jeton = $(if ($s) { $s.Jeton } else { '' }) }
    if (-not $Script:MinuteurFond) {
        $Script:MinuteurFond = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurFond.Interval = [TimeSpan]::FromMilliseconds(400)
        $Script:MinuteurFond.Add_Tick({ Receive-VerifFond })
    }
    $Script:MinuteurFond.Start()
}

function Receive-VerifFond {
        $tache = $Script:TacheFond
        if (-not $tache -or -not $tache.Res.IsCompleted) { return }
        $Script:MinuteurFond.Stop()
        $Script:TacheFond = $null
        $res = $null
        try { $res = @($tache.PS.EndInvoke($tache.Res))[0] } catch { } finally { $tache.PS.Dispose() }
        if ($res) { try { Complete-VerifFond $res $tache.Jeton } catch { } }
}

function Complete-VerifFond($Res, [string]$JetonEnvoye) {
    # Une installation a démarré entre-temps : on ne touche pas aux listes, la prochaine vérification s'en chargera
    if ($Script:Occupe) { return }
    $avant = Get-SignaturePerso
    $changeCatalogue = $false

    if ($Res.Config -and $Res.Config -ne $Script:TexteConfig) {
        try {
            $cfg = ConvertFrom-ConfigDistante $Res.Config $Script:Config
            if ($cfg) {
                if ($Script:Config.serveur -and -not $cfg.serveur) { $cfg | Add-Member -NotePropertyName serveur -NotePropertyValue $Script:Config.serveur -Force }
                $Script:TexteConfig = $Res.Config
                Save-ConfigCache $Res.Config
                $Script:Config = $cfg
                $changeCatalogue = $true
                # Catalogue visible + liens de mes packs déjà reçus du serveur
                Set-Catalogue $cfg
            }
        } catch { }
    }

    $s = Get-SessionDiscord
    if ($Res.Perso -and $s -and $s.Jeton -eq $JetonEnvoye) {
        if ($Res.Perso -eq 'SESSION_INVALIDE') {
            Disconnect-Discord
        } else {
            try { Set-DonneesPerso ($Res.Perso | ConvertFrom-Json) $s } catch { }
        }
    }

    if ($changeCatalogue -or (Get-SignaturePerso) -ne $avant) {
        Update-ListePacks
        $C = $Script:C
        if ($C.PageAccueil.Visibility -eq 'Visible') { Update-PageAccueil }
        if ($C.PageCatalogue.Visibility -eq 'Visible') { Update-Affiches }
        if ($changeCatalogue) { try { Update-BadgeCommu } catch { } }
    }
    Send-Nouveautes
}

# ---------------------------------------------------------------- Notifications Windows
# Nouveau pack, pack du mois, nouveau pack perso, mise à jour du pack installé.
# Chaque nouveauté n'est annoncée qu'une fois (liste « notifs_vues » dans les paramètres).

function Get-Nouveautes {
    $res = New-Object Collections.Generic.List[object]
    $une = Get-PackALaUne
    $couches = @(Get-Couches $Script:CheminFiveM)
    foreach ($p in @($Script:Packs)) {
        $nom = [string]$p.nom
        if (-not $nom) { continue }
        if ($p.perso) {
            $res.Add([pscustomobject]@{ Cle = "perso:$nom"; Titre = "Ton pack perso est prêt : $nom"; Texte = 'Il t''attend dans l''appli 7734. Clique pour le voir.'; Pack = $nom })
        } elseif ($une -and $une.nom -eq $nom) {
            $res.Add([pscustomobject]@{ Cle = "une:$nom"; Titre = "Pack du mois : $nom"; Texte = 'Disponible maintenant dans l''appli 7734.'; Pack = $nom; Aussi = "pack:$nom" })
        } else {
            $res.Add([pscustomobject]@{ Cle = "pack:$nom"; Titre = "Nouveau pack : $nom"; Texte = 'Disponible maintenant dans l''appli 7734.'; Pack = $nom })
        }
        if ($Script:CheminFiveM -and (Get-EtatPack $p $couches) -eq 'maj') {
            # Le texte de la nouvelle version (Studio) remplace le message générique
            $quoi = @(Get-HistoriquePack $p | Where-Object { [string]$_.version -eq [string]$p.version }) | Select-Object -First 1
            $texteMaj = if ($quoi) { (([string]$quoi.texte).Trim() -split "`r?`n")[0] } else { 'Une nouvelle version de ton pack est disponible. Clique pour l''installer.' }
            if ($texteMaj.Length -gt 180) { $texteMaj = $texteMaj.Substring(0, 177) + '...' }
            $res.Add([pscustomobject]@{ Cle = "maj:${nom}:$($p.version):$($p.lien)"; Titre = "Mise à jour de $nom"; Texte = $texteMaj; Pack = $nom })
        }
    }
    return , $res
}

function Send-Nouveautes([switch]$Silencieux) {
    $p = Get-Parametres
    $premiere = -not ($p -and $p.PSObject.Properties['notifs_vues'])
    $vues = New-Object 'Collections.Generic.HashSet[string]'
    if (-not $premiere) { foreach ($v in @($p.notifs_vues)) { if ($v) { $null = $vues.Add([string]$v) } } }
    $nouvelles = @((Get-Nouveautes) | Where-Object { -not $vues.Contains($_.Cle) })
    if ($nouvelles.Count -eq 0 -and -not $premiere) { return }
    foreach ($n in $nouvelles) { $null = $vues.Add($n.Cle); if ($n.Aussi) { $null = $vues.Add($n.Aussi) } }
    Set-Parametre 'notifs_vues' @($vues)
    # Premier lancement, ou au démarrage (l'appli montre déjà tout) : rien n'est annoncé
    if ($premiere -or $Silencieux -or ($p -and $p.notifs_off)) { return }
    # Pack du mois annoncé : pas de seconde bulle « Nouveau pack » pour le même
    $aMontrer = @($nouvelles | Where-Object { $c = $_.Cle; -not ($nouvelles | Where-Object { $_.Aussi -eq $c }) })
    if ($aMontrer.Count -eq 0) { return }
    $n = $aMontrer[0]
    if ($aMontrer.Count -gt 1) {
        $n = [pscustomobject]@{ Titre = "$($aMontrer.Count) nouveautés dans 7734"; Texte = (@($aMontrer | ForEach-Object { $_.Titre }) -join "`n"); Pack = $aMontrer[0].Pack }
    }
    Show-Notification $n.Titre $n.Texte $n.Pack
}

function Show-Notification([string]$Titre, [string]$Texte, [string]$Pack) {
    if (-not $Script:IconeNotif) {
        Add-Type -AssemblyName System.Drawing
        $ic = New-Object Windows.Forms.NotifyIcon
        try {
            $bmp = New-Object Drawing.Bitmap(([Drawing.Image]::FromFile($Script:FichierLogo)), 32, 32)
            $ic.Icon = [Drawing.Icon]::FromHandle($bmp.GetHicon())
        } catch { $ic.Icon = [Drawing.SystemIcons]::Information }
        $ic.Text = '7734'
        $ic.Visible = $true
        $ouvrir = {
            $f = $Script:Fenetre
            if (-not $f) { return }
            if ($f.WindowState -eq 'Minimized') { $f.WindowState = 'Normal' }
            $null = $f.Activate()
            $nom = $Script:PackNotif
            $Script:PackNotif = $null
            if ($nom -and -not $Script:Occupe) {
                $i = [array]::IndexOf(@($Script:Packs | ForEach-Object { [string]$_.nom }), $nom)
                if ($i -ge 0) { $Script:C.ListePacks.SelectedIndex = -1; $Script:C.ListePacks.SelectedIndex = $i }
            }
        }
        $ic.Add_BalloonTipClicked($ouvrir)
        $ic.Add_MouseClick($ouvrir)
        $Script:IconeNotif = $ic
    }
    $Script:PackNotif = $Pack
    $Script:IconeNotif.ShowBalloonTip(8000, $Titre, $Texte, [Windows.Forms.ToolTipIcon]::None)
}

# ---------------------------------------------------------------- Pack en place

function Get-ExeFiveM {
    if (-not $Script:CheminFiveM) { return $null }
    $exe = Join-Path (Split-Path -Parent ([string]$Script:CheminFiveM).TrimEnd('\')) 'FiveM.exe'
    if ([IO.File]::Exists($exe)) { return $exe }
    return $null
}

function Get-PackActif {
    # Pack en place en ce moment : @{ Pack; Etat } ; Etat = 'vanilla', 'ajour', 'maj' ou 'aucun'
    $couches = @(Get-Couches $Script:CheminFiveM)
    if ($couches.Count -gt 0 -and $couches[-1].Etat.type -eq 'vanilla') { return @{ Pack = $null; Etat = 'vanilla' } }
    foreach ($p in @($Script:Packs)) {
        $e = Get-EtatPack $p $couches
        if ($e -ne 'absent') { return @{ Pack = $p; Etat = $e } }
    }
    # Pack composé par le joueur (page Composer)
    $r = @($couches | Where-Object { $_.Etat.type -eq 'recette' }) | Select-Object -Last 1
    if ($r) { return @{ Pack = [pscustomobject]@{ nom = [string]$r.Etat.nom }; Etat = 'ajour' } }
    return @{ Pack = $null; Etat = 'aucun' }
}


# ---------------------------------------------------------------- Commande de pack perso

function Initialize-Commande {
    $C = $Script:C
    $Script:SegStyle = New-Segments 'cmdstyle' @(@('Réaliste', 'Réaliste'), @('Cinématique', 'Cinématique'), @('Coloré', 'Coloré'), @('Sombre', 'Sombre'), @('Simple', 'Simple'), @('Opti', 'Opti')) 0
    $Script:SegFps = New-Segments 'cmdfps' @(@('Max FPS', 'Max FPS'), @('Équilibré', 'Équilibré'), @('Qualité max', 'Qualité max')) 1
    $C.SegCmdStyle.Content = $Script:SegStyle.Piste
    $C.SegCmdFps.Content = $Script:SegFps.Piste
}

function Update-ZoneCommande {
    $C = $Script:C
    if (-not $Script:Config.serveur) { $C.ZoneCommande.Visibility = 'Collapsed'; return }
    $C.ZoneCommande.Visibility = 'Visible'
    $s = Get-SessionDiscord
    $C.TxtCmdInfo.Text = if ($s) { "Je te réponds sur Discord ($($s.Nom))." } else { 'Connecte-toi avec Discord pour envoyer une demande.' }
    $C.BtnCommander.IsEnabled = [bool]$s
}

function Send-Commande {
    $C = $Script:C
    $ambiance = $C.TxtCmdAmbiance.Text.Trim()
    $message = $C.TxtCmdMessage.Text.Trim()
    if (-not $ambiance -or -not $message) { $null = Show-Alerte 'Il manque des infos' 'Donne un nom à ton pack, et décris ton idée en quelques mots.'; return }
    $style = [string](@($Script:SegStyle.Radios | Where-Object { $_.IsChecked })[0].Tag)
    $fps = [string](@($Script:SegFps.Radios | Where-Object { $_.IsChecked })[0].Tag)
    $C.BtnCommander.IsEnabled = $false
    $C.BtnCommander.Content = 'Envoi…'
    Invoke-Rafraichir
    try {
        try { $r = Invoke-ServeurRequete 'POST' '/commande' @{ ambiance = $ambiance; style = $style; fps = $fps; message = $message } }
        catch { $null = Show-Alerte 'Demande non envoyée' 'Le serveur ne répond pas. Réessaie dans un moment.'; return }
        switch ($r.Statut) {
            200 {
                $C.TxtCmdAmbiance.Text = ''; $C.TxtCmdMessage.Text = ''
                $nom = (Get-SessionDiscord).Nom
                $null = Show-Alerte 'Demande envoyée' "Merci ! Je te contacte sur Discord ($nom) pour en parler. Vérifie que tu acceptes les messages privés des membres du serveur 7734. Avec la mise à jour en cours, compte un délai plus long que d'habitude."
            }
            401 { Disconnect-Discord; Update-ListePacks; $null = Show-Alerte 'Reconnexion nécessaire' 'Ta session a expiré : reconnecte-toi avec Discord.' }
            429 { $null = Show-Alerte 'Demande déjà envoyée' 'Tu as envoyé une demande il y a moins de 30 minutes. Je te réponds dès que possible sur Discord.' }
            503 { $null = Show-Alerte 'Commandes fermées' 'Les commandes de packs perso sont fermées pour le moment.' }
            default { $null = Show-Alerte 'Demande non envoyée' 'Le serveur a refusé la demande. Réessaie dans un moment.' }
        }
    } finally {
        $C.BtnCommander.Content = 'Envoyer ma demande'
        Update-ZoneCommande
    }
}

function New-PinceauFige([string]$Hex) {
    $b = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString($Hex))
    $b.Freeze()
    return $b.PSObject.BaseObject
}

function Update-ListePacks {
    # Reconstruit la liste de la barre latérale : packs publics puis packs perso (pastille bleue PERSO)
    $C = $Script:C
    $selection = if ($Script:IndexPack -ge 0 -and $Script:Packs -and $Script:IndexPack -lt $Script:Packs.Count) { [string]$Script:Packs[$Script:IndexPack].nom } else { $null }
    $Script:Packs = @($Script:PacksPublics) + @($Script:PacksPerso)
    $orangeFond = New-PinceauFige '#33FF9F0A'; $orangeTexte = New-PinceauFige '#FFB340'
    $bleuFond = New-PinceauFige '#335E8BFF'; $bleuTexte = New-PinceauFige '#8EB4FF'
    $Script:ElementsPacks = @(foreach ($p in $Script:Packs) {
        $morceaux = @()
        if ($p.version) { $morceaux += "Version $($p.version)" }
        if ($p.taille) { $morceaux += [string]$p.taille }
        $base = if ($morceaux) { $morceaux -join '  ·  ' } else { 'Pack graphique' }
        $n = Split-NomPack ([string]$p.nom)
        $vignette = $null
        if ($p.image) { $ch = Get-ImageApercu ([string]$p.image); if ($ch) { $vignette = New-ImageBrush $ch 96 } }
        if (-not $vignette) { $vignette = New-ImageBrush $Script:FichierLogo 96 }
        if ($vignette) { $vignette.Stretch = 'UniformToFill'; $vignette.Freeze(); $vignette = $vignette.PSObject.BaseObject }   # objet WPF brut : la liaison XAML n'accepte pas l'enveloppe PowerShell
        $perso = [bool]$p.perso
        $etiquette = if ($perso) { 'PERSO' } else { $n.Etiquette }
        [pscustomobject]@{
            Nom = $n.Nom; Base = $base; Sous = $base; Vignette = $vignette
            Etiquette = $etiquette; EtiquetteVisible = $(if ($etiquette) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed })
            EtiquetteFond = $(if ($perso) { $bleuFond } else { $orangeFond }); EtiquetteTexte = $(if ($perso) { $bleuTexte } else { $orangeTexte })
        }
    })
    $C.ListePacks.ItemsSource = $Script:ElementsPacks
    if ($selection) {
        $i = [array]::IndexOf(@($Script:Packs | ForEach-Object { [string]$_.nom }), $selection)
        if ($i -ge 0) { $C.ListePacks.SelectedIndex = $i }
    }
    Update-EtatsPacks
    Update-CarteCompte
}

function Update-CarteCompte {
    $C = $Script:C
    if (-not $C.CarteCompte) { return }
    # Pas de serveur configuré : la fonction n'existe pas encore pour les joueurs
    if (-not $Script:Config.serveur) { $C.CarteCompte.Visibility = 'Collapsed'; return }
    $C.CarteCompte.Visibility = 'Visible'
    $s = Get-SessionDiscord
    if ($Script:AttenteDiscord) {
        $C.TxtCompteNom.Text = 'Connexion en cours…'
        $C.TxtCompteSous.Text = 'Termine dans ton navigateur'
        $C.TxtCompteSous.Visibility = 'Visible'
        $C.BtnCompte.Content = 'Annuler'
    } elseif ($s) {
        $C.TxtCompteInitiale.FontFamily = New-Object Windows.Media.FontFamily('Segoe UI')
        $C.TxtCompteInitiale.Text = if ($s.Nom) { $s.Nom.Substring(0, 1).ToUpper() } else { '?' }
        # Photo de profil Discord (cdn.discordapp.com/avatars/<id>/<avatar>.png), sinon l'initiale sur fond violet
        $photo = $null
        if ($s.Avatar -and $s.Avatar -match '^[A-Za-z0-9_]+$' -and $s.Id -match '^\d+$') {
            $ch = Get-ImageApercu "https://cdn.discordapp.com/avatars/$($s.Id)/$($s.Avatar).png?size=128"
            if ($ch) { $photo = New-ImageBrush $ch 128 }
        }
        if ($photo) {
            $C.RondCompte.Background = $photo
            $C.TxtCompteInitiale.Visibility = 'Collapsed'
        } else {
            $C.RondCompte.Background = New-PinceauFige '#5865F2'
            $C.TxtCompteInitiale.Visibility = 'Visible'
        }
        $C.TxtCompteNom.Text = $s.Nom
        # Statut seulement s'il bloque quelque chose (pas membre du serveur)
        $C.TxtCompteSous.Text = if ($Script:Membre) { '' } else { 'Pas encore membre du Discord' }
        $C.TxtCompteSous.Visibility = if ($C.TxtCompteSous.Text) { 'Visible' } else { 'Collapsed' }
        # Icône seule (éteindre)
        $C.BtnCompte.Content = [string][char]0xE7E8
        $C.BtnCompte.FontFamily = $Script:Fenetre.FindResource('Icones')
        $C.BtnCompte.Padding = New-Object Windows.Thickness(11, 9, 11, 9)
        $C.BtnCompte.ToolTip = 'Se déconnecter'
        $C.BtnCompte.Background = New-PinceauFige '#26FFFFFF'
    } else {
        $C.TxtCompteInitiale.FontFamily = $Script:Fenetre.FindResource('Icones')
        $C.TxtCompteInitiale.Text = [string][char]0xE77B
        $C.TxtCompteInitiale.Visibility = 'Visible'
        $C.RondCompte.Background = New-PinceauFige '#5865F2'
        $C.TxtCompteNom.Text = 'Connexion Discord'
        $C.TxtCompteSous.Text = 'Pour télécharger les packs'
        $C.TxtCompteSous.Visibility = 'Visible'
        $C.BtnCompte.Content = 'Connexion'
        $C.BtnCompte.FontFamily = New-Object Windows.Media.FontFamily('Segoe UI Variable Display, Segoe UI')
        $C.BtnCompte.Padding = New-Object Windows.Thickness(12, 6, 12, 6)
        $C.BtnCompte.ToolTip = $null
        $C.BtnCompte.Background = New-PinceauFige '#5865F2'
    }
    # Écran d'accueil ouvert sur l'étape Discord : suit l'état de la connexion
    if ($C.Bienvenue -and $C.Bienvenue.Visibility -eq 'Visible' -and $Script:EtapeBienvenue -eq 'discord') { Show-Bienvenue 'discord' }
}

$Script:ScriptAttenteDiscord = {
    # Tourne à part (l'interface reste fluide) : attend que le navigateur revienne sur 127.0.0.1 avec le jeton
    param($Ecoute, [string]$Etat)
    $fin = (Get-Date).AddMinutes(5)
    while ((Get-Date) -lt $fin) {
        if (-not $Ecoute.Pending()) { Start-Sleep -Milliseconds 150; continue }
        $client = $Ecoute.AcceptTcpClient()
        try {
            $client.ReceiveTimeout = 4000
            $flux = $client.GetStream()
            $lecteur = New-Object IO.StreamReader($flux, [Text.Encoding]::ASCII)
            $ligne = $lecteur.ReadLine()
            while ($true) { $l = $lecteur.ReadLine(); if ($null -eq $l -or $l -eq '') { break } }
            $jeton = $null
            if ($ligne -match '^GET /retour\?(\S+) HTTP') {
                $vals = @{}
                foreach ($morceau in $Matches[1].Split('&')) {
                    $kv = $morceau.Split('=', 2)
                    if ($kv.Count -eq 2) { $vals[$kv[0]] = [Uri]::UnescapeDataString($kv[1].Replace('+', ' ')) }
                }
                if ($vals['etat'] -eq $Etat -and $vals['jeton']) { $jeton = $vals['jeton'] }
            }
            $titre = if ($jeton) { 'Connecté à 7734' } else { 'Page introuvable' }
            $texte = if ($jeton) { 'Tu peux fermer cet onglet et revenir sur l''application.' } else { '' }
            $html = "<!doctype html><html lang=`"fr`"><meta charset=`"utf-8`"><title>7734</title><body style=`"margin:0;height:100vh;display:grid;place-items:center;background:#1c1c1e;color:#f5f5f7;font-family:Segoe UI,sans-serif`"><div style=`"text-align:center`"><h1 style=`"font-size:22px`">$titre</h1><p style=`"color:#98989f`">$texte</p></div></body></html>"
            $corps = [Text.Encoding]::UTF8.GetBytes($html)
            $entete = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $(if ($jeton) { '200 OK' } else { '404 Not Found' })`r`nContent-Type: text/html; charset=utf-8`r`nContent-Length: $($corps.Length)`r`nConnection: close`r`n`r`n")
            $flux.Write($entete, 0, $entete.Length); $flux.Write($corps, 0, $corps.Length); $flux.Flush()
            if ($jeton) { return $jeton }
        } catch { } finally { $client.Close() }
    }
    return $null
}

function Start-ConnexionDiscord {
    if ($Script:AttenteDiscord -or -not $Script:Config.serveur) { return }
    $ecoute = New-Object Net.Sockets.TcpListener([Net.IPAddress]::Loopback, 0)
    $ecoute.Start()
    $port = ([Net.IPEndPoint]$ecoute.LocalEndpoint).Port
    # Valeur aléatoire vérifiée au retour : seul ce navigateur, lancé par cette appli, peut terminer la connexion
    $octets = New-Object byte[] 16
    ([Security.Cryptography.RandomNumberGenerator]::Create()).GetBytes($octets)
    $etat = -join ($octets | ForEach-Object { $_.ToString('x2') })
    $ps = [PowerShell]::Create()
    $null = $ps.AddScript($Script:ScriptAttenteDiscord).AddArgument($ecoute).AddArgument($etat)
    $Script:AttenteDiscord = @{ Ecoute = $ecoute; Etat = $etat; Ps = $ps; Resultat = $ps.BeginInvoke() }
    Start-Process (([string]$Script:Config.serveur).TrimEnd('/') + "/connexion?port=$port&etat=$etat")
    Update-CarteCompte
    $Script:MinuteurDiscord = New-Object Windows.Threading.DispatcherTimer
    $Script:MinuteurDiscord.Interval = [TimeSpan]::FromMilliseconds(300)
    $Script:MinuteurDiscord.Add_Tick({
        $a = $Script:AttenteDiscord
        if (-not $a -or -not $a.Resultat.IsCompleted) { return }
        $jeton = $null
        try { $jeton = @($a.Ps.EndInvoke($a.Resultat)) | Select-Object -Last 1 } catch { }
        Stop-ConnexionDiscord
        if ($jeton) { Complete-ConnexionDiscord ([string]$jeton) }
    })
    $Script:MinuteurDiscord.Start()
}

function Stop-ConnexionDiscord {
    $a = $Script:AttenteDiscord
    $Script:AttenteDiscord = $null
    if ($Script:MinuteurDiscord) { $Script:MinuteurDiscord.Stop() }
    if ($a) {
        try { $a.Ecoute.Stop() } catch { }
        try { if (-not $a.Resultat.IsCompleted) { $a.Ps.Stop() } } catch { }
        try { $a.Ps.Dispose() } catch { }
    }
    Update-CarteCompte
}

function Complete-ConnexionDiscord([string]$Jeton) {
    # Lit l'identité dans le jeton (la signature est vérifiée par le serveur à chaque requête)
    try {
        $corps = $Jeton.Split('.')[0].Replace('-', '+').Replace('_', '/')
        $corps += '=' * ((4 - $corps.Length % 4) % 4)
        $id = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($corps)) | ConvertFrom-Json
        Set-Parametre 'discord_jeton' $Jeton
        Set-Parametre 'discord_id' ([string]$id.id)
        Set-Parametre 'discord_nom' ([string]$id.nom)
        Set-Parametre 'discord_avatar' ([string]$id.av)
        $null = Update-PacksPerso
    } catch {
        $null = Show-Alerte 'Connexion impossible' 'Le serveur des packs perso ne répond pas. Réessaie dans un moment.'
    }
    Update-ListePacks
    # Écran d'accueil : connexion faite, on passe aux dossiers du jeu
    if ($Script:EtapeBienvenue -eq 'discord' -and (Get-SessionDiscord)) { Show-Bienvenue 'dossiers' }
    $nb = @($Script:PacksPerso).Count
    if ($nb -gt 0) {
        $null = Show-Alerte "Bienvenue $((Get-SessionDiscord).Nom) !" $(if ($nb -eq 1) { 'Ton pack perso est disponible dans la liste des packs.' } else { "Tes $nb packs perso sont disponibles dans la liste des packs." })
    }
}

# ---------------------------------------------------------------- Composer son pack (2.0)
# Catalogue de mods : packs.json, clé « catalogue » = { id 'el-…', nom, categorie, description, taille '1,8 Go',
# version, impact ''|leger|moyen|lourd, image, incompatibles ['el-…'] }. Le lien Google Drive d'un mod vient du
# serveur (carte « liens », membres connectés seulement), sous son id, comme pour mes packs.
# Recette = pack composé par le joueur : une liste d'ids de mods. Un de mes packs peut lister ses mods
# (champ optionnel « elements ») : le joueur part alors de ce pack et retire ce qu'il ne veut pas.
# Sans « elements », un pack s'installe en entier comme avant.
# Les recettes sont enregistrées sur ce PC (%APPDATA%\InstallateurPacksGFX\packs-composes.json), privées pour l'instant.

$Script:FichierRecettes = Join-Path $Script:DossierParam 'packs-composes.json'
$Script:DossierImports = Join-Path $Script:DossierParam 'imports'
# Perte de FPS estimée par mod selon son impact, en % (cumulée : 2 mods « moyen » = 1 - 0,95 x 0,95)
$Script:PerteImpact = @{ leger = 2.0; moyen = 5.0; lourd = 10.0 }
$Script:LibellesImpactMod = @{ leger = 'Léger'; moyen = 'Moyen'; lourd = 'Lourd' }
# Routes Communauté du serveur (voir serveur/GUIDE.md, « Communauté : packs des joueurs »)
$Script:RouteMesPacks = '/mes-packs'
$Script:RouteCommunaute = '/communaute'
# « Créer votre pack » : retiré du menu pour le moment (le code reste en place).
# $Script:CreateurActif = $true le remet ; $Script:ComposerBientot = $true affiche alors « Arrive bientôt » à la place.
$Script:CreateurActif = $false
$Script:ComposerBientot = $true
$Script:NomMaxCommu = 40

function Invoke-ServeurRequete([string]$Methode, [string]$Chemin, $Corps = $null) {
    # Requête authentifiée vers le serveur ; renvoie @{ Statut; Donnees }. Garde le jeton renouvelé par le serveur
    $s = Get-SessionDiscord
    $req = [Net.HttpWebRequest]::Create(([string]$Script:Config.serveur).TrimEnd('/') + $Chemin)
    $req.Method = $Methode
    $req.UserAgent = '7734-PacksGFX'
    $req.Timeout = 8000
    if ($s) { $req.Headers['Authorization'] = 'Bearer ' + $s.Jeton }
    if ($null -ne $Corps) {
        $octets = [Text.Encoding]::UTF8.GetBytes(($Corps | ConvertTo-Json -Compress -Depth 5))
        $req.ContentType = 'application/json; charset=utf-8'
        $req.ContentLength = $octets.Length
        $flux = $req.GetRequestStream(); $flux.Write($octets, 0, $octets.Length); $flux.Close()
    } elseif ($Methode -in 'POST', 'PUT', 'DELETE') {
        $req.ContentLength = 0
    }
    try { $rep = $req.GetResponse() } catch [Net.WebException] {
        $rep = $_.Exception.Response
        if (-not $rep) { throw }
    }
    try {
        $texte = (New-Object IO.StreamReader($rep.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd()
        $d = $null; try { $d = $texte | ConvertFrom-Json } catch { }
        if ($d -and $d.jeton) { Set-Parametre 'discord_jeton' ([string]$d.jeton) }
        return @{ Statut = [int]$rep.StatusCode; Donnees = $d }
    } finally { $rep.Close() }
}

function Get-CatalogueMods {
    if (-not $Script:Config) { return @() }
    return @($Script:Config.catalogue | Where-Object { $_ -and [string]$_.id })
}

function Get-ModCatalogue([string]$Id) {
    if (-not $Id) { return $null }
    foreach ($m in (Get-CatalogueMods)) { if ([string]$m.id -eq $Id) { return $m } }
    return $null
}

function Get-NomMod([string]$Id) {
    $m = Get-ModCatalogue $Id
    if ($m -and $m.nom) { return [string]$m.nom }
    return $Id
}

function Get-CategoriesMods {
    # Catégories dans l'ordre du catalogue, mods triés par nom dans chacune
    $groupes = [ordered]@{}
    foreach ($m in (Get-CatalogueMods)) {
        $c = ([string]$m.categorie).Trim(); if (-not $c) { $c = 'Autres' }
        if (-not $groupes.Contains($c)) { $groupes[$c] = New-Object Collections.Generic.List[object] }
        $groupes[$c].Add($m)
    }
    $res = New-Object Collections.Generic.List[object]
    foreach ($k in $groupes.Keys) { $res.Add([pscustomobject]@{ Nom = $k; Mods = @($groupes[$k] | Sort-Object { [string]$_.nom }) }) }
    return $res.ToArray()
}

function ConvertFrom-TailleTexte([string]$Texte) {
    # « 1,8 Go », « 650 Mo », « 1.2 GB », « 900 Ko » -> octets (0 si illisible)
    if ($Texte -notmatch '^\s*([0-9]+(?:[.,][0-9]+)?)\s*([kKmMgGtT]?)[oObB]?\s*$') { return 0.0 }
    $n = [double]::Parse($Matches[1].Replace(',', '.'), [Globalization.CultureInfo]::InvariantCulture)
    switch ($Matches[2].ToUpper()) {
        'K' { return $n * 1KB }
        'M' { return $n * 1MB }
        'G' { return $n * 1GB }
        'T' { return $n * 1TB }
    }
    return $n
}

function Test-ModsIncompatibles([string]$A, [string]$B) {
    # Dans les deux sens : il suffit qu'un des deux mods cite l'autre
    if (-not $A -or -not $B -or $A -eq $B) { return $false }
    $ma = Get-ModCatalogue $A; $mb = Get-ModCatalogue $B
    return [bool]((@($ma.incompatibles) -contains $B) -or (@($mb.incompatibles) -contains $A))
}

function Get-ConflitsMod([string]$Id, [string[]]$Selection) {
    # Mods déjà cochés qui empêchent de cocher $Id
    return @($Selection | Where-Object { $_ -and (Test-ModsIncompatibles $Id $_) })
}

function Get-ConflitsSelection([string[]]$Selection) {
    # Paires incompatibles dans une sélection (ex. pack enregistré avant un changement du catalogue)
    $res = New-Object Collections.Generic.List[object]
    $l = @($Selection | Where-Object { $_ } | Select-Object -Unique)
    for ($i = 0; $i -lt $l.Count; $i++) {
        for ($j = $i + 1; $j -lt $l.Count; $j++) {
            if (Test-ModsIncompatibles $l[$i] $l[$j]) { $res.Add([pscustomobject]@{ A = $l[$i]; B = $l[$j] }) }
        }
    }
    return $res.ToArray()
}

function Get-MessageConflit([string]$Id, [string[]]$Conflits) {
    $noms = @($Conflits | ForEach-Object { '« ' + (Get-NomMod $_) + ' »' }) -join ', '
    $nom = Get-NomMod $Id
    $lequel = if (@($Conflits).Count -gt 1) { 'ces mods' } else { 'ce mod' }
    return "« $nom » ne peut pas aller avec $noms : ils modifient la même chose et se gênent en jeu. Décoche d'abord $lequel si tu préfères « $nom »."
}

function Add-ModSelection([string[]]$Selection, [string]$Id) {
    # Coche un mod. Refusé s'il est incompatible avec un mod déjà coché : la sélection ne change pas
    $sel = @($Selection | Where-Object { $_ })
    if ($sel -contains $Id) { return [pscustomobject]@{ Ok = $true; Selection = $sel; Conflits = @(); Message = '' } }
    if (-not (Get-ModCatalogue $Id)) { return [pscustomobject]@{ Ok = $false; Selection = $sel; Conflits = @(); Message = 'Ce mod n''est plus dans le catalogue.' } }
    $conflits = @(Get-ConflitsMod $Id $sel)
    if ($conflits.Count -gt 0) {
        return [pscustomobject]@{ Ok = $false; Selection = $sel; Conflits = $conflits; Message = (Get-MessageConflit $Id $conflits) }
    }
    return [pscustomobject]@{ Ok = $true; Selection = @($sel + $Id); Conflits = @(); Message = '' }
}

function Remove-ModSelection([string[]]$Selection, [string]$Id) {
    return @($Selection | Where-Object { $_ -and $_ -ne $Id })
}

function Get-ResumeSelection([string[]]$Selection) {
    # Ce qu'affiche « Mon pack » en direct : mods, taille totale, estimation FPS, conflits
    $mods = New-Object Collections.Generic.List[object]
    $manquants = New-Object Collections.Generic.List[string]
    $octets = 0.0; $reste = 1.0
    foreach ($id in @($Selection | Where-Object { $_ } | Select-Object -Unique)) {
        $m = Get-ModCatalogue $id
        if (-not $m) { $manquants.Add($id); continue }
        $mods.Add($m)
        $octets += ConvertFrom-TailleTexte ([string]$m.taille)
        $p = $Script:PerteImpact[[string]$m.impact]
        if ($p) { $reste *= (1 - $p / 100) }
    }
    $perte = [int][Math]::Round((1 - $reste) * 100)
    $niveau = if ($mods.Count -eq 0) { '' } elseif ($perte -lt 5) { 'leger' } elseif ($perte -lt 15) { 'moyen' } else { 'lourd' }
    $texte = if ($mods.Count -eq 0) { 'Coche des mods pour voir l''impact sur tes FPS.' }
             elseif ($perte -eq 0) { 'Impact sur les FPS non indiqué pour ces mods.' }
             else { "Environ -$perte % de FPS par rapport au jeu sans mod (estimation)." }
    return [pscustomobject]@{
        Mods = $mods.ToArray(); Manquants = $manquants.ToArray(); Octets = $octets
        Taille = $(if ($octets -gt 0) { Format-Taille $octets } else { '' })
        PerteFps = $perte; Niveau = $niveau; TexteFps = $texte
        Conflits = @(Get-ConflitsSelection $Selection)
    }
}

# ---- Créer votre pack : une étape par catégorie, un seul mod par catégorie
# Nom = catégorie du catalogue (7734 Studio). Import : le joueur peut aussi y mettre son propre fichier.
$Script:EtapesCreateur = @(
    [pscustomobject]@{ Nom = 'Arbres';         Titre = 'Les arbres';                 Import = '' }
    [pscustomobject]@{ Nom = 'Végétation';     Titre = 'La végétation';              Import = '' }
    [pscustomobject]@{ Nom = 'Route';          Titre = 'La route';                   Import = '' }
    [pscustomobject]@{ Nom = 'Lampadaires';    Titre = 'La couleur des lampadaires'; Import = '' }
    [pscustomobject]@{ Nom = 'Ciel';           Titre = 'Le ciel';                    Import = '' }
    [pscustomobject]@{ Nom = 'Plage';          Titre = 'La plage';                   Import = '' }
    [pscustomobject]@{ Nom = 'Eau';            Titre = 'L''eau';                     Import = '' }
    [pscustomobject]@{ Nom = 'Sang (BloodFX)'; Titre = 'Le sang';                    Import = '' }
    [pscustomobject]@{ Nom = 'ReShade';        Titre = 'Le ReShade';                 Import = 'reshade' }
    [pscustomobject]@{ Nom = 'ENB';            Titre = 'L''ENB';                     Import = 'enb' }
)

function Test-ModEtape($Mod, $Etape) {
    return [bool]($Mod -and $Etape -and ([string]$Mod.categorie).Trim() -ieq $Etape.Nom)
}

function Get-ModsEtape($Etape) {
    return @(Get-CatalogueMods | Where-Object { Test-ModEtape $_ $Etape } | Sort-Object { [string]$_.nom })
}

function Get-ChoixEtape([string[]]$Selection, $Etape) {
    # Mod choisi à cette étape ('' = jeu de base)
    foreach ($id in @($Selection | Where-Object { $_ })) { if (Test-ModEtape (Get-ModCatalogue $id) $Etape) { return $id } }
    return ''
}

function Set-ChoixEtape([string[]]$Selection, $Etape, [string]$Id) {
    # Un seul mod par étape : il remplace l'ancien choix de la catégorie. $Id vide = jeu de base.
    # Refusé (sélection inchangée) si le mod n'est pas de cette étape ou s'il est incompatible avec un autre choix
    $avant = @($Selection | Where-Object { $_ })
    $reste = @($avant | Where-Object { -not (Test-ModEtape (Get-ModCatalogue $_) $Etape) })
    if (-not $Id) { return [pscustomobject]@{ Ok = $true; Selection = $reste; Conflits = @(); Message = '' } }
    $m = Get-ModCatalogue $Id
    if ($m -and -not (Test-ModEtape $m $Etape)) {
        return [pscustomobject]@{ Ok = $false; Selection = $avant; Conflits = @(); Message = "« $($m.nom) » ne fait pas partie de l'étape « $($Etape.Nom) »." }
    }
    $r = Add-ModSelection $reste $Id
    if (-not $r.Ok) { $r.Selection = $avant }
    return $r
}

# ---- ReShade et ENB du joueur (fichiers gardés dans les données de l'appli, jamais envoyés au serveur)

function Get-CheminImport([string]$Nom) {
    if (-not $Nom -or $Nom -match '[\\/:]' -or $Nom.Contains('..')) { return $null }
    return Join-Path $Script:DossierImports $Nom
}

function Get-NomImport([string]$Nom) {
    # Nom affiché : le nom du fichier d'origine
    return ($Nom -replace '^(reshade|enb)-[0-9a-f]{8}-', '')
}

function Get-PlanImport([string]$Type, [string[]]$Chemins) {
    # Déjà rangé comme un mod (plugins, dossier GTA V) : installé tel quel. Sinon, à partir du dossier qui contient
    # ses fichiers : l'ENB va dans le dossier de GTA V, le ReShade dans FiveM.app\plugins
    $plan = Get-PlanInstallation $Chemins
    if ($plan.Fichiers.Count -gt 0) { return $plan }
    $exclus = @('desktop.ini', 'thumbs.db')
    $reperes = if ($Type -eq 'enb') { @('enbseries.ini', 'enblocal.ini', 'd3d11.dll', 'enbseries') } else { @('reshade.ini', 'dxgi.dll', 'reshade.asi', 'reshade-shaders') }
    $fichiers = New-Object Collections.Generic.List[object]
    $ignores = New-Object Collections.Generic.HashSet[string]
    $racine = $null
    foreach ($c in $Chemins) {
        $p = $c.Split('/')
        for ($i = 0; $i -lt $p.Count; $i++) {
            if ($reperes -contains $p[$i].ToLower()) {
                $r = if ($i -eq 0) { '' } else { ($p[0..($i - 1)] -join '/') + '/' }
                if ($null -eq $racine -or $r.Length -lt $racine.Length) { $racine = $r }
                break
            }
        }
    }
    if ($null -eq $racine -and $Type -eq 'reshade') {
        # Un preset seul : ReShade lit ReShadePreset.ini par défaut
        $inis = @($Chemins | Where-Object { $_ -match '\.ini$' -and $exclus -notcontains $_.Split('/')[-1].ToLower() })
        if ($inis.Count -eq 1) { $fichiers.Add([pscustomobject]@{ Source = $inis[0]; Cible = 'fivem'; Rel = 'plugins\ReShadePreset.ini' }) }
    }
    if ($null -ne $racine) {
        foreach ($c in $Chemins) {
            if ($exclus -contains $c.Split('/')[-1].ToLower()) { continue }
            if (-not $c.StartsWith($racine, [StringComparison]::OrdinalIgnoreCase)) { $null = $ignores.Add(($c -replace '/[^/]*$', '')); continue }
            $reste = $c.Substring($racine.Length).Replace('/', '\')
            if ($Type -eq 'enb') { $fichiers.Add([pscustomobject]@{ Source = $c; Cible = 'gta'; Rel = $reste }) }
            else { $fichiers.Add([pscustomobject]@{ Source = $c; Cible = 'fivem'; Rel = 'plugins\' + $reste }) }
        }
    }
    return [pscustomobject]@{ Fichiers = $fichiers; Ignores = $ignores }
}

function Import-FichierPerso([string]$Type, [string]$Chemin) {
    # Copie le ReShade ou l'ENB choisi par le joueur ; renvoie le nom du fichier gardé
    if ($Type -notin 'reshade', 'enb') { throw 'Type d''import inconnu.' }
    if (-not $Chemin -or -not [IO.File]::Exists($Chemin)) { throw 'Fichier introuvable.' }
    $ext = [IO.Path]::GetExtension($Chemin).ToLower()
    if ($Type -eq 'reshade' -and $ext -notin '.ini', '.zip', '.rar', '.7z') { throw 'Choisis ton preset ReShade (.ini) ou une archive (.zip, .rar, .7z).' }
    if ($Type -eq 'enb' -and $ext -notin '.zip', '.rar', '.7z') { throw 'Choisis l''archive de ton ENB (.zip, .rar ou .7z).' }
    if ($ext -eq '.zip') {
        $z = [IO.Compression.ZipFile]::OpenRead($Chemin)
        try { $noms = @($z.Entries | Where-Object { $_.Name } | ForEach-Object { $_.FullName.Replace('\', '/') }) } finally { $z.Dispose() }
        if ((Get-PlanImport $Type ([string[]]$noms)).Fichiers.Count -eq 0) {
            if ($Type -eq 'enb') { throw 'Aucun ENB reconnu dans cette archive (enbseries.ini, enblocal.ini ou d3d11.dll).' }
            throw 'Aucun ReShade reconnu dans cette archive (preset .ini, ReShade.ini ou dxgi.dll).'
        }
    }
    [IO.Directory]::CreateDirectory($Script:DossierImports) | Out-Null
    $base = ([IO.Path]::GetFileName($Chemin)) -replace '[^\w\.\- ]', '_'
    $nom = "$Type-" + [Guid]::NewGuid().ToString('N').Substring(0, 8) + "-$base"
    [IO.File]::Copy($Chemin, (Join-Path $Script:DossierImports $nom))
    return $nom
}

function Get-ImportsRecette($Recette) {
    $res = @()
    foreach ($type in 'reshade', 'enb') {
        $nom = [string]$Recette."$($type)_import"
        if ($nom) { $res += [pscustomobject]@{ Type = $type; Fichier = $nom; Nom = (Get-NomImport $nom); Chemin = (Get-CheminImport $nom) } }
    }
    return $res
}

function Get-SignatureRecette($Recette) {
    # Mods (id@version) et fichiers importés : change dès qu'un choix change
    $s = @(Get-SignatureMods $Recette.elements) + @(Get-ImportsRecette $Recette | ForEach-Object { "import-$($_.Type)@$($_.Fichier)" })
    return @($s | Sort-Object)
}

# ---- Partir d'un de mes packs

function Get-ElementsPack($Pack) {
    # Mods d'un de mes packs (champ optionnel « elements ») ; vide si le pack n'est pas encore découpé en mods
    if (-not $Pack) { return @() }
    return @($Pack.elements | Where-Object { $_ } | ForEach-Object { [string]$_ } | Where-Object { Get-ModCatalogue $_ } | Select-Object -Unique)
}

function Get-PacksAvecMods {
    return @(@($Script:PacksPublics) + @($Script:PacksPerso) | Where-Object { $_ -and @(Get-ElementsPack $_).Count -gt 0 })
}

function New-Recette([string]$Nom, [string[]]$Elements, [string]$Base = '') {
    return [pscustomobject][ordered]@{
        id       = 'rc-' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
        nom      = $Nom
        elements = @($Elements | Where-Object { $_ } | Select-Object -Unique)
        base     = $Base
        creee    = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        modifiee = (Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')
        publiee  = $false
        serveur_id = ''   # id du pack sur le serveur (jp-…), une fois envoyé dans la Communauté
        source   = ''     # id du pack de la Communauté dont il vient (pack d'un autre joueur)
        reshade_import = ''   # ReShade importé par le joueur (fichier dans imports\, jamais publié)
        enb_import = ''       # ENB importé par le joueur
    }
}

function New-RecetteDepuisPack($Pack) {
    $el = @(Get-ElementsPack $Pack)
    if ($el.Count -eq 0) { throw "« $($Pack.nom) » n'est pas encore découpé en mods : compose ton pack à partir du catalogue." }
    $base = if ($Pack.id) { [string]$Pack.id } else { [string]$Pack.nom }
    return New-Recette "$($Pack.nom) perso" $el $base
}

# ---- Packs composés enregistrés sur ce PC

function ConvertTo-Recette($Objet) {
    return [pscustomobject][ordered]@{
        id       = [string]$Objet.id
        nom      = [string]$Objet.nom
        elements = @($Objet.elements | Where-Object { $_ } | ForEach-Object { [string]$_ })
        base     = [string]$Objet.base
        creee    = [string]$Objet.creee
        modifiee = [string]$Objet.modifiee
        publiee  = [bool]$Objet.publiee
        serveur_id = [string]$Objet.serveur_id
        source   = [string]$Objet.source
        reshade_import = [string]$Objet.reshade_import
        enb_import = [string]$Objet.enb_import
    }
}

function Get-MesRecettes {
    if (-not [IO.File]::Exists($Script:FichierRecettes)) { return @() }
    try { $d = [IO.File]::ReadAllText($Script:FichierRecettes, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return @() }
    return @($d | Where-Object { $_ -and $_.id } | ForEach-Object { ConvertTo-Recette $_ })
}

function Get-Recette([string]$Id) {
    foreach ($r in (Get-MesRecettes)) { if ($r.id -eq $Id) { return $r } }
    return $null
}

function Save-MesRecettes($Liste) {
    [IO.Directory]::CreateDirectory($Script:DossierParam) | Out-Null
    $json = ConvertTo-Json -InputObject @($Liste) -Depth 5
    [IO.File]::WriteAllText($Script:FichierRecettes, $json, (New-Object Text.UTF8Encoding $false))
}

function Save-Recette($Recette) {
    # Ajoute ou remplace (même id). Refuse un pack vide, sans nom ou avec des mods incompatibles
    $r = ConvertTo-Recette $Recette
    $r.nom = $r.nom.Trim()
    if (-not $r.nom) { throw 'Donne un nom à ton pack.' }
    if ($r.nom.Length -gt 60) { throw 'Le nom est trop long (60 caractères au plus).' }
    if ($r.elements.Count -eq 0 -and -not $r.reshade_import -and -not $r.enb_import) { throw 'Choisis au moins un élément pour ton pack.' }
    $c = @((Get-ConflitsSelection $r.elements))
    if ($c.Count -gt 0) { throw (Get-MessageConflit $c[0].B @($c[0].A)) }
    if (-not $r.id) { $r.id = (New-Recette 'x' @()).id }
    if (-not $r.creee) { $r.creee = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss' }
    $r.modifiee = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
    $liste = @(Get-MesRecettes | Where-Object { $_.id -ne $r.id }) + $r
    Save-MesRecettes $liste
    return $r
}

function Remove-Recette([string]$Id) {
    $avant = @(Get-MesRecettes)
    $apres = @($avant | Where-Object { $_.id -ne $Id })
    if ($apres.Count -eq $avant.Count) { return $false }
    Save-MesRecettes $apres
    return $true
}

# ---- Communauté : publier ses packs composés, voir ceux des autres, liker, compter les installations

function Get-MessageErreurCommu($Reponse) {
    # Message clair pour une réponse refusée par le serveur (@{ Statut; Donnees })
    $code = if ($Reponse -and $Reponse.Donnees) { [string]$Reponse.Donnees.erreur } else { '' }
    switch ($code) {
        'SESSION_INVALIDE'    { return 'Ta session Discord a expiré : reconnecte-toi.' }
        'RESERVE_AUX_MEMBRES' { return 'Les packs customs sont réservés aux membres du serveur Discord 7734.' }
        'PACK_MODERE'         { return 'Ce pack a été retiré de Vos packs par l''admin : il reste privé.' }
        'TROP_DE_PACKS'       { return "Tu as déjà $(if ($Reponse.Donnees.max) { $Reponse.Donnees.max } else { 10 }) packs sur le serveur, le maximum. Supprimes-en un pour en publier un autre." }
        'TROP_DE_REQUETES'    { return 'Trop d''actions en peu de temps : réessaie dans quelques minutes.' }
        'NOM_INVALIDE'        { return "Pour être partagé, le nom doit faire $($Script:NomMaxCommu) caractères au plus." }
        'ELEMENTS_INVALIDES'  { return 'Le serveur refuse la liste de mods de ce pack.' }
        'PACK_INCONNU'        { return 'Ce pack n''existe plus dans Vos packs.' }
    }
    return 'Le serveur a refusé la demande. Réessaie dans un moment.'
}

function Test-ReponseOk($Reponse) { return $Reponse -and $Reponse.Statut -ge 200 -and $Reponse.Statut -lt 300 }

function Assert-Communaute {
    if (-not $Script:Config -or -not $Script:Config.serveur) { throw 'Le serveur 7734 n''est pas configuré.' }
    if (-not (Get-SessionDiscord)) { throw 'Connecte-toi avec Discord pour utiliser les packs customs.' }
}

function Get-CorpsPublication($Recette, [bool]$Public = $true) {
    # Seulement ce qui est utile aux autres joueurs : pas de chemin du PC, pas de lien Drive. L'auteur vient de la session.
    return [ordered]@{
        nom      = ([string]$Recette.nom).Trim()
        elements = @($Recette.elements | Where-Object { Get-ModCatalogue $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
        public   = $Public
    }
}

function Publish-Recette($Recette, [bool]$Public = $true) {
    # Publie (ou retire avec -Public $false) un pack composé dans la Communauté. Renvoie le pack enregistré sur ce PC.
    if (-not $Script:Config -or -not $Script:Config.serveur) { throw 'Le serveur 7734 n''est pas configuré.' }
    if (-not (Get-SessionDiscord)) { throw 'Connecte-toi avec Discord pour publier ton pack.' }
    $r = ConvertTo-Recette $Recette
    if (-not $Public -and -not $r.serveur_id) { $r.publiee = $false; return (Save-Recette $r) }
    if ($r.source) { throw 'Ce pack vient de Vos packs : seul son auteur peut le publier.' }
    $corps = Get-CorpsPublication $r $Public
    if (-not $corps.nom) { throw 'Donne un nom à ton pack.' }
    if ($corps.nom.Length -gt $Script:NomMaxCommu) { throw "Pour être partagé, le nom doit faire $($Script:NomMaxCommu) caractères au plus. Renomme ton pack." }
    if (@($corps.elements).Count -eq 0) { throw 'Ce pack ne contient aucun mod du catalogue.' }
    if (@(Get-ConflitsSelection $corps.elements).Count -gt 0) { throw 'Ton pack contient des mods incompatibles : corrige-le avant de le publier.' }
    $rep = $null
    if ($r.serveur_id) {
        $rep = Invoke-ServeurRequete 'PUT' ($Script:RouteMesPacks + '?id=' + [Uri]::EscapeDataString($r.serveur_id)) $corps
        if ($rep.Statut -eq 404) { $rep = $null; $r.serveur_id = '' }   # supprimé du serveur entre-temps : on le recrée
    }
    if (-not $rep) {
        if (-not $Public) { $r.publiee = $false; return (Save-Recette $r) }
        $rep = Invoke-ServeurRequete 'POST' $Script:RouteMesPacks $corps
    }
    if (-not (Test-ReponseOk $rep) -or -not $rep.Donnees.pack) { throw (Get-MessageErreurCommu $rep) }
    $r.serveur_id = [string]$rep.Donnees.pack.id
    $r.publiee = [bool]$rep.Donnees.pack.public
    return (Save-Recette $r)
}

function Remove-RecetteServeur($Recette) {
    # Supprime la copie du serveur (si le pack y a été envoyé). $true si plus rien n'y reste
    if (-not $Recette.serveur_id) { return $true }
    if (-not $Script:Config.serveur -or -not (Get-SessionDiscord)) { return $false }
    try {
        $rep = Invoke-ServeurRequete 'DELETE' ($Script:RouteMesPacks + '?id=' + [Uri]::EscapeDataString([string]$Recette.serveur_id))
        return ((Test-ReponseOk $rep) -or $rep.Statut -eq 404)
    } catch { return $false }
}

function Get-PacksCommunaute {
    Assert-Communaute
    $rep = Invoke-ServeurRequete 'GET' $Script:RouteCommunaute
    if (-not (Test-ReponseOk $rep)) { throw (Get-MessageErreurCommu $rep) }
    return @($rep.Donnees.packs | Where-Object { $_ -and $_.id })
}

function Set-LikeCommu([string]$Id, [bool]$Aime) {
    # Renvoie { id, likes, installations, aime, installe }
    Assert-Communaute
    $rep = Invoke-ServeurRequete $(if ($Aime) { 'POST' } else { 'DELETE' }) ($Script:RouteCommunaute + '/like?id=' + [Uri]::EscapeDataString($Id))
    if (-not (Test-ReponseOk $rep)) { throw (Get-MessageErreurCommu $rep) }
    return $rep.Donnees
}

function Send-InstallationCommu([string]$Id) {
    # Compteur d'installations : une fois par membre et par pack côté serveur. Sans conséquence si ça échoue
    if (-not $Id -or -not $Script:Config.serveur -or -not (Get-SessionDiscord)) { return $null }
    try {
        $rep = Invoke-ServeurRequete 'POST' ($Script:RouteCommunaute + '/installation?id=' + [Uri]::EscapeDataString($Id))
        if (Test-ReponseOk $rep) { return $rep.Donnees }
    } catch { }
    return $null
}

function Get-RecetteDepuisSource([string]$Source) {
    if (-not $Source) { return $null }
    return @(Get-MesRecettes | Where-Object { $_.source -eq $Source }) | Select-Object -First 1
}

function Save-RecetteDepuisCommu($Pack) {
    # Copie locale d'un pack de la Communauté pour l'installer (mise à jour si elle existe déjà)
    $el = @($Pack.elements | Where-Object { Get-ModCatalogue $_ } | ForEach-Object { [string]$_ } | Select-Object -Unique)
    if ($el.Count -eq 0) { throw "« $($Pack.nom) » ne contient aucun mod de ton catalogue. Mets l'appli à jour." }
    $r = Get-RecetteDepuisSource ([string]$Pack.id)
    if (-not $r) { $r = New-Recette ([string]$Pack.nom) $el; $r.source = [string]$Pack.id }
    $r.nom = [string]$Pack.nom; $r.elements = $el
    return (Save-Recette $r)
}

function Get-PackCommuMien($Pack) {
    # Pack de la Communauté publié depuis ce PC, ou par le compte Discord connecté
    $s = Get-SessionDiscord
    if ($s -and $s.Id -and $Pack.auteur -and [string]$Pack.auteur.id -eq $s.Id) { return $true }
    return [bool](@(Get-MesRecettes | Where-Object { $_.serveur_id -and $_.serveur_id -eq [string]$Pack.id }).Count)
}

# ---- Installation d'un pack composé : chaque mod est téléchargé (avec reprise), puis tout est installé
# en une seule couche, avec le même plan que mes packs. « Annuler la dernière installation » le retire d'un coup.

function Get-LienMod([string]$Id) {
    $l = $Script:DerniersLiens
    if (-not $l -or -not $Id) { return $null }
    if ($l -is [Collections.IDictionary]) { return [string]$l[$Id] }
    if ($l.PSObject.Properties[$Id]) { return [string]$l.$Id }
    return $null
}

function Get-NomTelechargementMod($Mod) {
    $n = Get-NomTelechargement ([pscustomobject]@{ lien = (Get-LienMod ([string]$Mod.id)); version = [string]$Mod.version })
    if ($n) { return 'mod_' + $n }
    return $null
}

function Get-SignatureMods([string[]]$Ids) {
    # "id@version" triés : change si un mod est ajouté, retiré ou mis à jour dans le catalogue
    return @($Ids | Where-Object { $_ } | Select-Object -Unique | Sort-Object | ForEach-Object {
        $m = Get-ModCatalogue $_
        '{0}@{1}' -f $_, $(if ($m) { [string]$m.version } else { '' })
    })
}

function Get-CoucheRecette($Recette, $Couches) {
    return @($Couches | Where-Object { $_.Etat.type -eq 'recette' -and [string]$_.Etat.lien -eq [string]$Recette.id }) | Select-Object -Last 1
}

function Get-EtatRecette($Recette, $Couches) {
    # 'absent' | 'ajour' | 'maj' (un mod a une nouvelle version) | 'modifie' (mods ajoutés ou retirés depuis l'installation)
    $c = Get-CoucheRecette $Recette $Couches
    if (-not $c) { return 'absent' }
    $liste = @($Couches)
    for ($j = [array]::IndexOf($liste, $c) + 1; $j -lt $liste.Count; $j++) { if ($liste[$j].Etat.type -eq 'vanilla') { return 'absent' } }
    $installes = @($c.Etat.elements | Where-Object { $_ } | ForEach-Object { [string]$_ } | Sort-Object)
    $attendus = @(Get-SignatureRecette $Recette)
    if (($installes -join ';') -eq ($attendus -join ';')) { return 'ajour' }
    $idsInstalles = @($installes | ForEach-Object { ($_ -split '@')[0] }) -join ';'
    $idsAttendus = @($attendus | ForEach-Object { ($_ -split '@')[0] }) -join ';'
    if ($idsInstalles -eq $idsAttendus) { return 'maj' }
    return 'modifie'
}

function Test-ModsInstallables($Recette) {
    # Message d'erreur clair, ou $null si le pack peut être installé
    $r = Get-ResumeSelection $Recette.elements
    $imports = @(Get-ImportsRecette $Recette)
    foreach ($i in $imports) {
        if (-not $i.Chemin -or -not [IO.File]::Exists($i.Chemin)) {
            return "Ton $(if ($i.Type -eq 'enb') { 'ENB' } else { 'ReShade' }) importé (« $($i.Nom) ») n'est plus sur ce PC. Importe-le à nouveau dans « Créer votre pack »."
        }
    }
    if ($r.Mods.Count -eq 0 -and $imports.Count -eq 0) { return "« $($Recette.nom) » ne contient aucun mod." }
    if ($r.Manquants.Count -gt 0) { return "$($r.Manquants.Count) mod(s) de « $($Recette.nom) » ne sont plus dans le catalogue. Ouvre ce pack dans « Créer votre pack » et enregistre-le à nouveau." }
    if ($r.Conflits.Count -gt 0) { return (Get-MessageConflit $r.Conflits[0].B @($r.Conflits[0].A)) }
    return $null
}

function Get-ModsSansLien($Recette) {
    return @((Get-ResumeSelection $Recette.elements).Mods | Where-Object { -not (Get-LienMod ([string]$_.id)) })
}

function Install-Recette($Recette, [string]$FiveM) {
    Assert-FiveMFerme
    Assert-Ecriture $FiveM
    Assert-CouchesModifiables $FiveM
    $erreur = Test-ModsInstallables $Recette
    if ($erreur) { throw $erreur }
    $sansLien = @(Get-ModsSansLien $Recette)
    if ($sansLien.Count -gt 0) {
        throw ("Lien pas encore disponible pour : " + (@($sansLien | ForEach-Object { [string]$_.nom }) -join ', ') + ". Les mods sont réservés aux membres du serveur Discord 7734 connectés.")
    }
    $mods = @((Get-ResumeSelection $Recette.elements).Mods)
    $gta = Find-CheminGta $FiveM
    $temp = Join-Path $env:TEMP ('PackGFX_' + [Guid]::NewGuid().ToString('N'))
    [IO.Directory]::CreateDirectory($temp) | Out-Null
    [IO.Directory]::CreateDirectory($Script:DossierTelechargements) | Out-Null
    $archives = New-Object Collections.Generic.List[object]
    try {
        $n = $mods.Count; $k = 0
        foreach ($m in $mods) {
            $k++
            $fichier = Join-Path $Script:DossierTelechargements (Get-NomTelechargementMod $m)
            Set-Progression 0 "Mod $k sur $n  ·  $($m.nom)"
            if ([IO.File]::Exists($fichier)) {
                # Déjà téléchargé en entier (installation précédente interrompue après le téléchargement)
                Write-Journal "Mod $k sur $n : « $($m.nom) » déjà téléchargé."
            } else {
                if ([IO.File]::Exists("$fichier.part")) { Write-Journal "Mod $k sur $n : reprise du téléchargement de « $($m.nom) »…" }
                else { Write-Journal "Mod $k sur $n : téléchargement de « $($m.nom) »…" }
                Receive-FichierDrive (Get-LienMod ([string]$m.id)) $fichier
            }
            $archives.Add([pscustomobject]@{ Mod = $m; Archive = $fichier; Import = '' })
        }
        # ReShade et ENB du joueur : installés avec le reste, dans la même couche
        foreach ($i in @(Get-ImportsRecette $Recette)) {
            $libelle = if ($i.Type -eq 'enb') { 'Ton ENB' } else { 'Ton ReShade' }
            $archives.Add([pscustomobject]@{ Mod = [pscustomobject]@{ nom = "$libelle ($($i.Nom))" }; Archive = $i.Chemin; Import = $i.Type })
        }
        Install-RecetteDepuisArchives $Recette $archives.ToArray() $FiveM $gta $temp
        # Installé : les archives des mods ne servent plus (les fichiers importés sont gardés)
        foreach ($a in $archives) { if (-not $a.Import) { try { [IO.File]::Delete($a.Archive) } catch { } } }
    } finally {
        try { [IO.Directory]::Delete($temp, $true) } catch { }
    }
}

function Install-RecetteDepuisArchives($Recette, $Archives, [string]$FiveM, [string]$Gta, [string]$Temp, [double]$Debut = 60) {
    # Un plan par mod (chaque archive a sa propre racine FiveM), réunis dans une seule couche.
    # Contrairement à un pack complet, un mod qui touche citizen ne remplace pas tout le dossier : fichier par fichier.
    $sources = @{}
    $fichiers = New-Object Collections.Generic.List[object]
    $zips = New-Object Collections.Generic.List[object]
    try {
        $k = 0
        foreach ($a in @($Archives)) {
            $k++
            $locales = @{}
            if ($a.Archive -match '\.ini$') {
                # Preset ReShade seul
                $locales[[IO.Path]::GetFileName($a.Archive)] = $a.Archive
            } elseif ((Get-TypeArchive $a.Archive) -eq 'zip') {
                $z = [IO.Compression.ZipFile]::OpenRead($a.Archive)
                $zips.Add($z)
                foreach ($e in $z.Entries) { if ($e.Name -and -not (Test-FichierNote $e)) { $locales[$e.FullName.Replace('\', '/')] = $e } }
            } else {
                $d = Join-Path $Temp "mod$k"
                Write-Journal "Extraction de « $($a.Mod.nom) »…"
                Expand-Pack $a.Archive $d $Debut $Debut
                $base = [IO.Path]::GetFullPath($d).TrimEnd('\')
                foreach ($f in [IO.Directory]::GetFiles($base, '*', [IO.SearchOption]::AllDirectories)) {
                    if (-not (Test-FichierNote $f)) { $locales[$f.Substring($base.Length + 1).Replace('\', '/')] = $f }
                }
            }
            $plan = if ($a.Import) { Get-PlanImport $a.Import ([string[]]@($locales.Keys)) } else { Get-PlanInstallation ([string[]]@($locales.Keys)) }
            if ($plan.Fichiers.Count -eq 0) {
                throw "Structure non reconnue pour le mod « $($a.Mod.nom) » : ni dossier « mods », « citizen » ou « plugins », ni dossier « GTA V »."
            }
            foreach ($ig in ($plan.Ignores | Select-Object -First 4)) { if ($ig) { Write-Journal "Ignoré dans « $($a.Mod.nom) » : $ig" } }
            foreach ($f in $plan.Fichiers) {
                $cle = "$k/" + $f.Source
                $sources[$cle] = $locales[$f.Source]
                $fichiers.Add([pscustomobject]@{ Source = $cle; Cible = $f.Cible; Rel = $f.Rel })
            }
        }

        if (@($fichiers | Where-Object { $_.Cible -eq 'gta' }).Count -gt 0) {
            if (-not $Gta) { throw "Un des mods contient des fichiers pour le dossier de GTA V, mais celui-ci est introuvable. Lancez FiveM une fois puis réessayez." }
            Assert-Ecriture $Gta
        }
        Assert-Ecriture $FiveM
        $total = 0L
        foreach ($f in $fichiers) {
            $s = $sources[$f.Source]
            $total += $(if ($s -is [IO.Compression.ZipArchiveEntry]) { $s.Length } else { (New-Object IO.FileInfo($s)).Length })
        }
        Assert-EspaceLibre $FiveM ($total + 512MB) 'l''installation'

        # Comme pour mes packs : l'installation précédente n'est retirée qu'une fois tout téléchargé
        Set-Progression $Debut 'Retrait de l''installation précédente…'
        if (-not (Test-BasePropre $FiveM)) {
            Remove-ToutesCouches $FiveM
            $null = New-CoucheNettoyage $FiveM $Gta
        } else {
            Remove-CouchesAuDessusBase $FiveM
        }
        $infos = @{ nom = [string]$Recette.nom; version = ''; type = 'recette'; lien = [string]$Recette.id; elements = @(Get-SignatureRecette $Recette) }
        $plan = [pscustomobject]@{ Fichiers = $fichiers; Ignores = (New-Object Collections.Generic.HashSet[string]) }
        Install-Plan $infos $plan $sources $true $FiveM $Gta $Debut
    } finally {
        foreach ($z in $zips) { $z.Dispose() }
    }
}

function Uninstall-Recette($Recette, [string]$FiveM) {
    # Retire le pack composé (fichiers d'avant remis en place). Les couches sont empilées :
    # ce qui a été installé par-dessus (mise à jour, jeu vanilla) est retiré d'abord
    Assert-FiveMFerme
    Assert-CouchesModifiables $FiveM
    $c = Get-CoucheRecette $Recette @(Get-Couches $FiveM)
    if (-not $c) { return $false }
    while ($true) {
        $couches = @(Get-Couches $FiveM)
        if ($couches.Count -eq 0) { break }
        $haut = $couches[-1]
        $null = Remove-DerniereCouche $FiveM
        if ($haut.Dossier -eq $c.Dossier) { break }
    }
    return $true
}

function Get-NombreCouchesAuDessus($Recette, $Couches) {
    $liste = @($Couches)
    $c = Get-CoucheRecette $Recette $liste
    if (-not $c) { return 0 }
    return $liste.Count - 1 - [array]::IndexOf($liste, $c)
}

if ($ChargerSeulement) { return }

# ---------------------------------------------------------------- Interface (WPF)

$Script:Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="__TITRE__" Width="1636" Height="996"
        WindowStyle="None" AllowsTransparency="False" Background="#05070D"
        ResizeMode="CanMinimize" WindowStartupLocation="Manual"
        FontFamily="Segoe UI Variable Display, Segoe UI" UseLayoutRounding="True"
        TextOptions.TextFormattingMode="Ideal">
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="__ACCENT__"/>
    <SolidColorBrush x:Key="Fond" Color="#05070D"/>
    <SolidColorBrush x:Key="Carte" Color="#121624"/>
    <SolidColorBrush x:Key="Texte" Color="#F5F5F7"/>
    <SolidColorBrush x:Key="Texte2" Color="#A3A9BD"/>
    <SolidColorBrush x:Key="Separateur" Color="#232838"/>
    <FontFamily x:Key="Icones">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>

    <Style x:Key="Pilule" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="26,9"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="18" Padding="{TemplateBinding Padding}" RenderTransformOrigin="0.5,0.5">
              <Border.RenderTransform><ScaleTransform ScaleX="1" ScaleY="1"/></Border.RenderTransform>
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.88"/></Trigger>
              <Trigger Property="IsPressed" Value="True">
                <Setter TargetName="b" Property="Opacity" Value="0.8"/>
                <!-- Petit enfoncement du bouton au clic -->
                <Trigger.EnterActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="b" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="0.95" Duration="0:0:0.08"/>
                      <DoubleAnimation Storyboard.TargetName="b" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="0.95" Duration="0:0:0.08"/>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.EnterActions>
                <Trigger.ExitActions>
                  <BeginStoryboard>
                    <Storyboard>
                      <DoubleAnimation Storyboard.TargetName="b" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleX)" To="1" Duration="0:0:0.18"/>
                      <DoubleAnimation Storyboard.TargetName="b" Storyboard.TargetProperty="(UIElement.RenderTransform).(ScaleTransform.ScaleY)" To="1" Duration="0:0:0.18"/>
                    </Storyboard>
                  </BeginStoryboard>
                </Trigger.ExitActions>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Secondaire" TargetType="Button" BasedOn="{StaticResource Pilule}">
      <Setter Property="Background" Value="#232A3C"/>
      <Setter Property="Foreground" Value="#F5F5F7"/>
    </Style>

    <Style x:Key="Lien" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" Padding="6,4">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.75"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.35"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="BoutonFenetre" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Foreground" Value="#D9FFFFFF"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="f" Width="40" Height="40" CornerRadius="20" Background="#33000000" BorderBrush="#1FFFFFFF" BorderThickness="1">
              <TextBlock x:Name="t" Text="{TemplateBinding Content}" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="11"
                         Foreground="{TemplateBinding Foreground}" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True">
                <Setter TargetName="f" Property="Background" Value="#26FFFFFF"/>
                <Setter TargetName="t" Property="Foreground" Value="White"/>
              </Trigger>
              <MultiTrigger>
                <MultiTrigger.Conditions>
                  <Condition Property="IsMouseOver" Value="True"/>
                  <Condition Property="Tag" Value="fermer"/>
                </MultiTrigger.Conditions>
                <Setter TargetName="f" Property="Background" Value="{StaticResource Accent}"/>
                <Setter TargetName="f" Property="BorderBrush" Value="{StaticResource Accent}"/>
              </MultiTrigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="f" Property="Opacity" Value="0.8"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Feu" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Grid Background="Transparent">
              <Ellipse Width="12" Height="12" Fill="{TemplateBinding Background}" Stroke="#33000000" StrokeThickness="0.5"/>
              <TextBlock x:Name="t" Text="{TemplateBinding Content}" FontSize="9" FontWeight="Bold" Foreground="#99000000"
                         HorizontalAlignment="Center" VerticalAlignment="Center" Margin="0,-1,0,0" Visibility="Hidden"/>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="t" Property="Visibility" Value="Visible"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Interrupteur" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="piste" Width="46" Height="28" CornerRadius="14" Background="#48484A">
              <Ellipse x:Name="bouton" Width="24" Height="24" Fill="White" HorizontalAlignment="Left" Margin="2,0,0,0">
                <Ellipse.Effect>
                  <DropShadowEffect BlurRadius="4" ShadowDepth="1" Direction="270" Opacity="0.3"/>
                </Ellipse.Effect>
              </Ellipse>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="piste" Property="Background" Value="#30D158"/>
                <Setter TargetName="bouton" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="bouton" Property="Margin" Value="0,0,2,0"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Segment" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="6" Padding="11,4" Margin="1" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#48484A"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#636366"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="SegmentAccent" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="8" Padding="10,8" Margin="1" Background="Transparent">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#232A3C"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="{StaticResource Accent}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" CornerRadius="10" Padding="10,6" Margin="0,1" Background="Transparent" BorderBrush="Transparent" BorderThickness="1">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#12FFFFFF"/></Trigger>
              <!-- Sélection en verre dépoli, plus douce qu'un aplat de couleur -->
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="b" Property="Background" Value="#24FFFFFF"/>
                <Setter TargetName="b" Property="BorderBrush" Value="#14FFFFFF"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ProgressBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" CornerRadius="3" Background="#232A3C"/>
              <Border x:Name="PART_Indicator" CornerRadius="3" Background="{StaticResource Accent}" HorizontalAlignment="Left"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="MinWidth" Value="6"/>
      <Setter Property="Margin" Value="0,4,4,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb>
                <Thumb>
                  <Thumb.Template>
                    <ControlTemplate TargetType="Thumb">
                      <Border CornerRadius="3" Background="#50FFFFFF"/>
                    </ControlTemplate>
                  </Thumb.Template>
                </Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Rond" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Width="40" Height="40" CornerRadius="20" Background="#8C000000">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#CC000000"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Choix" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="10" Padding="16,12" Margin="0,0,0,8" Background="#232A3C" BorderBrush="Transparent" BorderThickness="2">
              <Grid>
                <ContentPresenter VerticalAlignment="Center"/>
                <Ellipse x:Name="rond" Width="18" Height="18" HorizontalAlignment="Right" Stroke="#636366" StrokeThickness="2"/>
                <Ellipse x:Name="point" Width="8" Height="8" HorizontalAlignment="Right" Margin="0,0,5,0" Fill="White" Visibility="Collapsed"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#48484A"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="b" Property="BorderBrush" Value="{StaticResource Accent}"/>
                <Setter TargetName="rond" Property="Fill" Value="{StaticResource Accent}"/>
                <Setter TargetName="rond" Property="Stroke" Value="{StaticResource Accent}"/>
                <Setter TargetName="point" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="TitrePage" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Bahnschrift"/>
      <Setter Property="FontSize" Value="40"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Foreground" Value="{StaticResource Texte}"/>
    </Style>
    <Style x:Key="SousTitrePage" TargetType="TextBlock">
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="Foreground" Value="{StaticResource Texte2}"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="0,4,0,0"/>
    </Style>
    <!-- Titres de section : grands et en minuscules, comme dans les apps Apple -->
    <Style x:Key="Rubrique" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Bahnschrift"/>
      <Setter Property="FontSize" Value="22"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Foreground" Value="{StaticResource Texte}"/>
      <Setter Property="Margin" Value="2,34,0,12"/>
    </Style>
    <!-- Petite étiquette colorée (ex. BUG QuantV) tirée des crochets du nom du pack -->
    <Style x:Key="Etiquette" TargetType="Border">
      <Setter Property="CornerRadius" Value="6"/>
      <Setter Property="Padding" Value="6,1,6,2"/>
      <Setter Property="Background" Value="#33FF9F0A"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <!-- Verre : léger dégradé translucide, liseré lumineux en haut (style « liquid glass ») -->
    <Style x:Key="Verre" TargetType="Border">
      <Setter Property="Background">
        <Setter.Value>
          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
            <GradientStop Color="#EB161B2A" Offset="0"/>
            <GradientStop Color="#EB0C0F1A" Offset="1"/>
          </LinearGradientBrush>
        </Setter.Value>
      </Setter>
      <Setter Property="BorderBrush">
        <Setter.Value>
          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
            <GradientStop Color="#30FFFFFF" Offset="0"/>
            <GradientStop Color="#0AFFFFFF" Offset="0.55"/>
            <GradientStop Color="#18FFFFFF" Offset="1"/>
          </LinearGradientBrush>
        </Setter.Value>
      </Setter>
      <Setter Property="BorderThickness" Value="1"/>
    </Style>
    <!-- Verre plus dense pour ce qui flotte au-dessus du contenu (barre d'outils, écran d'accueil) -->
    <Style x:Key="VerreFort" TargetType="Border">
      <Setter Property="Background">
        <Setter.Value>
          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
            <GradientStop Color="#F01A2031" Offset="0"/>
            <GradientStop Color="#F00C0F1A" Offset="1"/>
          </LinearGradientBrush>
        </Setter.Value>
      </Setter>
      <Setter Property="BorderBrush">
        <Setter.Value>
          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
            <GradientStop Color="#66FFFFFF" Offset="0"/>
            <GradientStop Color="#14FFFFFF" Offset="0.5"/>
            <GradientStop Color="#26FFFFFF" Offset="1"/>
          </LinearGradientBrush>
        </Setter.Value>
      </Setter>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="Effect">
        <Setter.Value><DropShadowEffect BlurRadius="30" ShadowDepth="8" Direction="270" Opacity="0.45" Color="Black"/></Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PiluleOutil" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <!-- Menu façon générique de film : texte seul, trait lumineux de la couleur du pack sous la page ouverte -->
            <Grid x:Name="b" Margin="12,0" Background="Transparent" Opacity="0.62">
              <ContentPresenter Margin="0,8,0,10"/>
              <Border x:Name="trait" Height="2" CornerRadius="1" VerticalAlignment="Bottom" Background="{StaticResource Accent}" Visibility="Hidden">
                <Border.Effect><DropShadowEffect BlurRadius="10" ShadowDepth="0" Opacity="0.9" Color="White"/></Border.Effect>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.9"/></Trigger>
              <Trigger Property="IsSelected" Value="True">
                <Setter TargetName="b" Property="Opacity" Value="1"/>
                <Setter TargetName="trait" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <!-- Fenêtre opaque : l'ombre et les coins arrondis sont dessinés par Windows (rendu accéléré par la carte graphique) -->
  <shell:WindowChrome.WindowChrome>
    <shell:WindowChrome CaptionHeight="0" ResizeBorderThickness="0" GlassFrameThickness="0,0,0,1" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </shell:WindowChrome.WindowChrome>

  <Border x:Name="Cadre" Background="{StaticResource Fond}">
    <Grid x:Name="Racine">
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="0"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>

      <!-- Barre latérale -->
      <Border x:Name="Cote" Grid.Column="0" Visibility="Collapsed" BorderBrush="#26FFFFFF" BorderThickness="0,0,1,0">
        <Border.Background>
          <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
            <GradientStop Color="#1B1B1E" Offset="0"/>
            <GradientStop Color="#131315" Offset="1"/>
          </LinearGradientBrush>
        </Border.Background>
        <DockPanel Margin="16,14,12,16">
          

          

          

          

          <ListBox x:Name="ListeAccueil" DockPanel.Dock="Top" Background="Transparent" BorderThickness="0" Margin="0,14,0,0">
            <ListBox.ItemTemplate>
              <DataTemplate>
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="{Binding Icone}" FontFamily="{StaticResource Icones}" FontSize="15" Foreground="{StaticResource Accent}" Width="26" VerticalAlignment="Center"/>
                  <TextBlock Text="{Binding Nom}" FontSize="13.5" FontWeight="SemiBold" Foreground="#F5F5F7" VerticalAlignment="Center"/>
                </StackPanel>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>

          <TextBlock DockPanel.Dock="Top" Text="Packs" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="8,10,0,4"/>

          <ListBox x:Name="ListePacks" Background="Transparent" BorderThickness="0" Margin="0,0,0,12"
                   ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Auto">
            <ListBox.ItemTemplate>
              <DataTemplate>
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                  </Grid.ColumnDefinitions>
                  <Border Width="38" Height="38" CornerRadius="9" Background="{Binding Vignette}" VerticalAlignment="Center">
                    <Border CornerRadius="9" BorderBrush="#1FFFFFFF" BorderThickness="1"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="11,0,0,0" VerticalAlignment="Center">
                    <DockPanel>
                      <Border DockPanel.Dock="Right" Style="{StaticResource Etiquette}" Background="{Binding EtiquetteFond}" Margin="6,0,0,0" Visibility="{Binding EtiquetteVisible}">
                        <TextBlock Text="{Binding Etiquette}" FontSize="9.5" FontWeight="Bold" Foreground="{Binding EtiquetteTexte}"/>
                      </Border>
                      <TextBlock Text="{Binding Nom}" FontSize="13.5" FontWeight="SemiBold" Foreground="#F5F5F7" TextTrimming="CharacterEllipsis"/>
                    </DockPanel>
                    <TextBlock Text="{Binding Sous}" FontSize="11" Foreground="White" Opacity="0.5" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                </Grid>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>
        </DockPanel>
      </Border>

      <!-- Contenu -->
      <Grid Grid.Column="1">
        <Grid.RowDefinitions>
          <RowDefinition Height="*"/>
          <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <!-- Teinte de la couleur du pack affiché, en haut de la page -->
        <Border x:Name="TeinteHaut" Grid.RowSpan="2" IsHitTestVisible="False"/>

        <Grid x:Name="Pages">

          <!-- Page : accueil (design Cinéma) -->
          <ScrollViewer x:Name="PageAccueil" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
            <StackPanel>
              <TextBlock x:Name="TxtAccueilTitre" Visibility="Collapsed"/>
              <Grid x:Name="CarteMois" Height="600" ClipToBounds="True">
                <Border x:Name="MoisFond"/>
                <Rectangle>
                  <Rectangle.Fill>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                      <GradientStop Color="#F005070D" Offset="0"/>
                      <GradientStop Color="#9905070D" Offset="0.38"/>
                      <GradientStop Color="#0005070D" Offset="0.72"/>
                    </LinearGradientBrush>
                  </Rectangle.Fill>
                </Rectangle>
                <Rectangle>
                  <Rectangle.Fill>
                    <LinearGradientBrush StartPoint="0,1" EndPoint="0,0">
                      <GradientStop Color="#FF05070D" Offset="0"/>
                      <GradientStop Color="#0005070D" Offset="0.45"/>
                    </LinearGradientBrush>
                  </Rectangle.Fill>
                </Rectangle>
                <StackPanel x:Name="GrilleMois" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="64,40,0,0" MaxWidth="720">
                  <TextBlock x:Name="TxtMoisBadge" FontSize="13" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                  <TextBlock x:Name="TxtMoisNom" FontSize="104" FontWeight="Bold" Foreground="White" Margin="-5,2,0,0" TextTrimming="CharacterEllipsis"/>
                  <TextBlock x:Name="TxtMoisMeta" FontSize="15" Foreground="#D0FFFFFF" Margin="0,6,0,0"/>
                  <TextBlock x:Name="TxtMoisDesc" FontSize="17" Foreground="#CCFFFFFF" TextWrapping="Wrap" LineHeight="25" Margin="0,14,0,0" MaxHeight="76" TextTrimming="WordEllipsis"/>
                  <StackPanel Orientation="Horizontal" Margin="0,28,0,0">
                    <Button x:Name="BtnMoisInstaller" Style="{StaticResource Pilule}" Content="Installer" MinWidth="160" FontSize="16" Padding="32,13"/>
                    <Button x:Name="BtnMoisVoir" Style="{StaticResource Secondaire}" Content="Voir le pack" FontSize="16" Padding="28,13" Margin="12,0,0,0"/>
                  </StackPanel>
                </StackPanel>
                <Border x:Name="MoisCouverture" Visibility="Collapsed"/>
              </Grid>
              <!-- Prochain pack : grand compte à rebours sur le teaser flouté -->
              <Border x:Name="CarteProchain" Margin="64,-50,64,0" MaxWidth="1400" Height="250" CornerRadius="20" Background="#161B2A" BorderBrush="#1FFFFFFF" BorderThickness="1">
                <Grid x:Name="GrilleProchain">
                  <Border x:Name="ProchainFond" Margin="-60">
                    <Border.Effect><BlurEffect Radius="40" RenderingBias="Performance"/></Border.Effect>
                  </Border>
                  <Rectangle>
                    <Rectangle.Fill>
                      <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                        <GradientStop Color="#E605070D" Offset="0"/>
                        <GradientStop Color="#9905070D" Offset="0.5"/>
                        <GradientStop Color="#B305070D" Offset="1"/>
                      </LinearGradientBrush>
                    </Rectangle.Fill>
                  </Rectangle>
                  <Grid Margin="44,0,44,0">
                    <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                    <StackPanel VerticalAlignment="Center" Margin="0,0,30,0">
                      <TextBlock Text="PROCHAIN PACK" FontSize="12" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                      <TextBlock x:Name="TxtProchainTitre" FontFamily="Bahnschrift" FontSize="44" FontWeight="Bold" Foreground="White" Margin="0,4,0,0" TextTrimming="CharacterEllipsis"/>
                      <TextBlock x:Name="TxtProchainIndice" FontSize="14" Foreground="White" Opacity="0.8" TextWrapping="Wrap" Margin="0,4,0,0" MaxHeight="40" TextTrimming="WordEllipsis"/>
                      <TextBlock x:Name="TxtProchainDate" FontSize="13" Foreground="White" Opacity="0.65" Margin="0,12,0,0"/>
                    </StackPanel>
                    <StackPanel x:Name="Compteur" Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                      <StackPanel Width="118"><TextBlock x:Name="CptJ" FontFamily="Bahnschrift" FontSize="86" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center"/><TextBlock Text="JOURS" FontSize="11" FontWeight="Bold" Foreground="White" Opacity="0.6" HorizontalAlignment="Center"/></StackPanel>
                      <TextBlock Text=":" FontFamily="Bahnschrift" FontSize="64" Foreground="White" Opacity="0.35" Margin="2,0,2,26" VerticalAlignment="Center"/>
                      <StackPanel Width="118"><TextBlock x:Name="CptH" FontFamily="Bahnschrift" FontSize="86" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center"/><TextBlock Text="HEURES" FontSize="11" FontWeight="Bold" Foreground="White" Opacity="0.6" HorizontalAlignment="Center"/></StackPanel>
                      <TextBlock Text=":" FontFamily="Bahnschrift" FontSize="64" Foreground="White" Opacity="0.35" Margin="2,0,2,26" VerticalAlignment="Center"/>
                      <StackPanel Width="118"><TextBlock x:Name="CptM" FontFamily="Bahnschrift" FontSize="86" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center"/><TextBlock Text="MIN" FontSize="11" FontWeight="Bold" Foreground="White" Opacity="0.6" HorizontalAlignment="Center"/></StackPanel>
                      <TextBlock Text=":" FontFamily="Bahnschrift" FontSize="64" Foreground="White" Opacity="0.35" Margin="2,0,2,26" VerticalAlignment="Center"/>
                      <StackPanel Width="118"><TextBlock x:Name="CptS" FontFamily="Bahnschrift" FontSize="86" FontWeight="Bold" Foreground="{StaticResource Accent}" HorizontalAlignment="Center"/><TextBlock Text="SEC" FontSize="11" FontWeight="Bold" Foreground="White" Opacity="0.6" HorizontalAlignment="Center"/></StackPanel>
                    </StackPanel>
                  </Grid>
                </Grid>
              </Border>

              <!-- Actualités à gauche, sondage à droite -->
              <Grid x:Name="GrilleInfos" Margin="64,30,64,56" MaxWidth="1400">
                <Grid.ColumnDefinitions><ColumnDefinition Width="3*"/><ColumnDefinition Width="28"/><ColumnDefinition Width="2*"/></Grid.ColumnDefinitions>
                <StackPanel x:Name="ZoneActus">
                  <TextBlock Text="Actualités" Style="{StaticResource Rubrique}"/>
                  <StackPanel x:Name="ListeActus"/>
                  <TextBlock x:Name="TxtAucuneActu" Text="Aucune actualité pour le moment." FontSize="13" Foreground="{StaticResource Texte2}" Margin="6,0,0,0"/>
                </StackPanel>
                <StackPanel x:Name="ZoneSondage" Grid.Column="2" Visibility="Collapsed">
                  <TextBlock Text="Sondage" Style="{StaticResource Rubrique}"/>
                  <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="20,18,20,16">
                    <StackPanel>
                      <TextBlock x:Name="TxtSondageQuestion" FontSize="19" FontWeight="Bold" Foreground="{StaticResource Texte}" TextWrapping="Wrap"/>
                      <TextBlock x:Name="TxtSondageSous" FontSize="12" Foreground="{StaticResource Texte2}" Margin="0,4,0,16" TextWrapping="Wrap"/>
                      <StackPanel x:Name="ListeChoix"/>
                      <Grid Margin="0,6,0,0">
                        <TextBlock x:Name="TxtSondageInfo" FontSize="12" Foreground="{StaticResource Texte2}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,140,0"/>
                        <Button x:Name="BtnVoter" Style="{StaticResource Pilule}" Content="Voter" MinWidth="120" HorizontalAlignment="Right" IsEnabled="False"/>
                      </Grid>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Grid>
            </StackPanel>
          </ScrollViewer>

          <!-- Page : tous les packs (affiches) -->
          <!-- Page : mes packs en carrousel (modèle 9) : le pack choisi au centre, les autres inclinés sur les côtés,
               fond flou aux couleurs du pack -->
          <ScrollViewer x:Name="PageCatalogue" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
           <Grid>
            <StackPanel Margin="30,104,30,96" MaxWidth="1240">
              <TextBlock Text="7734 Packs" Style="{StaticResource TitrePage}"/>
              <TextBlock Text="Clique sur un pack pour voir ses images, l'avant / après et l'installer." FontSize="14" Foreground="{StaticResource Texte2}" Margin="2,6,0,0"/>
              <WrapPanel x:Name="ListePacksOfficiels" Margin="0,24,0,0"/>
              <TextBlock x:Name="TxtAucunPack" Text="Aucun pack pour le moment." FontSize="13" Foreground="{StaticResource Texte2}" Margin="6,0,0,0" Visibility="Collapsed"/>
            </StackPanel>
            <Grid x:Name="ScenePacks" ClipToBounds="True" Background="Transparent" Visibility="Collapsed">
              <Border x:Name="CarFond" Margin="-90" Opacity="0.75">
                <Border.Effect><BlurEffect Radius="70" KernelType="Gaussian" RenderingBias="Performance"/></Border.Effect>
              </Border>
              <Rectangle IsHitTestVisible="False">
                <Rectangle.Fill>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                    <GradientStop Color="#C005070D" Offset="0"/>
                    <GradientStop Color="#7005070D" Offset="0.35"/>
                    <GradientStop Color="#9005070D" Offset="0.7"/>
                    <GradientStop Color="#F205070D" Offset="1"/>
                  </LinearGradientBrush>
                </Rectangle.Fill>
              </Rectangle>
              <Canvas x:Name="CarScene" Height="500" VerticalAlignment="Top" Margin="0,104,0,0"/>
              <Button x:Name="CarPrec" Style="{StaticResource Rond}" Content="&#xE76B;" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="56,334,0,0" ToolTip="Pack précédent"/>
              <Button x:Name="CarSuiv" Style="{StaticResource Rond}" Content="&#xE76C;" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,334,56,0" ToolTip="Pack suivant"/>
              <StackPanel x:Name="CarInfo" VerticalAlignment="Top" HorizontalAlignment="Center" Margin="0,628,0,0">
                <TextBlock x:Name="CarSur" FontSize="12.5" FontWeight="Bold" Foreground="{StaticResource Accent}" HorizontalAlignment="Center"/>
                <TextBlock x:Name="CarNom" FontFamily="Bahnschrift" FontSize="66" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" Margin="0,2,0,0">
                  <TextBlock.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="0" Opacity="0.6" Color="Black"/></TextBlock.Effect>
                </TextBlock>
                <TextBlock x:Name="CarMeta" FontSize="15" Foreground="#D6DAE8" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,22,0,0">
                  <Button x:Name="CarInstaller" Style="{StaticResource Pilule}" Content="Installer" MinWidth="170" FontSize="16" Padding="32,13"/>
                  <Button x:Name="CarVoir" Style="{StaticResource Secondaire}" Content="Voir le pack" FontSize="16" Padding="28,13" Margin="12,0,0,0"/>
                </StackPanel>
                <StackPanel x:Name="CarPoints" Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,24,0,0"/>
              </StackPanel>
            </Grid>
           </Grid>
          </ScrollViewer>

          <!-- Page : pack -->
          <ScrollViewer x:Name="PagePack" VerticalScrollBarVisibility="Auto">
            <StackPanel>
              <!-- En-tête Cinéma : image du jeu en plein écran, très grand titre, pochette inclinée -->
              <Border x:Name="CarteHero" Background="#0A0D16">
                <Grid x:Name="HeroGrille" Height="620" ClipToBounds="True">
                  <Border x:Name="HeroFond" Margin="-90">
                    <Border.Effect>
                      <BlurEffect Radius="70" KernelType="Gaussian" RenderingBias="Performance"/>
                    </Border.Effect>
                  </Border>
                  <Rectangle>
                    <Rectangle.Fill>
                      <LinearGradientBrush StartPoint="0,0" EndPoint="1,0">
                        <GradientStop Color="#F005070D" Offset="0"/>
                        <GradientStop Color="#9905070D" Offset="0.4"/>
                        <GradientStop Color="#1005070D" Offset="0.75"/>
                      </LinearGradientBrush>
                    </Rectangle.Fill>
                  </Rectangle>
                  <Rectangle>
                    <Rectangle.Fill>
                      <LinearGradientBrush StartPoint="0,1" EndPoint="0,0">
                        <GradientStop Color="#FF05070D" Offset="0"/>
                        <GradientStop Color="#0005070D" Offset="0.4"/>
                      </LinearGradientBrush>
                    </Rectangle.Fill>
                  </Rectangle>
                  <Grid Margin="64,96,72,56">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel VerticalAlignment="Center" Margin="0,0,40,0">
                      <TextBlock x:Name="TxtKickerPack" Text="PACK GRAPHIQUE FIVEM" FontSize="13" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                      <WrapPanel Margin="0,2,0,0">
                        <TextBlock x:Name="TxtNomPack" FontSize="96" FontWeight="Bold" Foreground="White" TextWrapping="Wrap" Margin="-4,0,16,0"/>
                        <Border x:Name="BadgeEtiquette" Style="{StaticResource Etiquette}" Padding="10,4" CornerRadius="9" Margin="0,40,0,0" Visibility="Collapsed">
                          <TextBlock x:Name="TxtEtiquette" FontSize="13" FontWeight="Bold" Foreground="#FFB340"/>
                        </Border>
                      </WrapPanel>
                      <StackPanel Orientation="Horizontal" Margin="0,8,0,0">
                        <Border x:Name="BadgePerf" CornerRadius="7" Padding="8,2" Margin="0,0,10,0" VerticalAlignment="Center" Visibility="Collapsed">
                          <TextBlock x:Name="TxtPerf" FontSize="11.5" FontWeight="Bold" Foreground="White"/>
                        </Border>
                        <TextBlock x:Name="TxtVersion" FontSize="15" Foreground="#D0FFFFFF" VerticalAlignment="Center"/>
                      </StackPanel>
                      <TextBlock x:Name="TxtDesc" FontSize="17" Foreground="#CCFFFFFF" TextWrapping="Wrap" Margin="0,16,0,0" LineHeight="25" MaxWidth="660" HorizontalAlignment="Left"/>
                      <StackPanel Orientation="Horizontal" Margin="0,28,0,0">
                        <Button x:Name="BtnInstaller" Style="{StaticResource Pilule}" Content="Installer" MinWidth="160" FontSize="16" Padding="32,13"/>
                        <Button x:Name="BtnAvantApres" Style="{StaticResource Secondaire}" Content="Avant / après" FontSize="16" Padding="28,13" Margin="12,0,0,0" Visibility="Collapsed"/>
                      </StackPanel>
                    </StackPanel>
                    <Border x:Name="HeroCouverture" Grid.Column="1" Height="300" Width="300" CornerRadius="24" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
                      <Border.RenderTransform><RotateTransform Angle="3"/></Border.RenderTransform>
                      <Border.Effect>
                        <DropShadowEffect BlurRadius="50" ShadowDepth="18" Direction="270" Opacity="0.65" Color="Black"/>
                      </Border.Effect>
                    </Border>
                  </Grid>
                </Grid>
              </Border>
              <StackPanel Margin="30,4,30,26" MaxWidth="1240">
              <Border x:Name="AvertPerf" CornerRadius="10" Background="#26FF9F0A" Padding="14,9" Margin="0,12,0,0" Visibility="Collapsed">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE7BA;" FontFamily="{StaticResource Icones}" FontSize="14" Foreground="#FF9F0A" VerticalAlignment="Center"/>
                  <TextBlock x:Name="TxtAvertPerf" FontSize="12.5" Foreground="#FFD60A" TextWrapping="Wrap" Margin="10,0,0,0" VerticalAlignment="Center" MaxWidth="560"/>
                </StackPanel>
              </Border>

              <!-- Historique des versions (rempli dans 7734 Studio) -->
              <StackPanel x:Name="ZoneHistorique" Visibility="Collapsed">
                <TextBlock Text="Nouveautés" Style="{StaticResource Rubrique}"/>
                <Border Style="{StaticResource Verre}" CornerRadius="18" Padding="24,18">
                  <StackPanel x:Name="ListeHistorique"/>
                </Border>
              </StackPanel>

              <!-- Galerie de captures en jeu -->
              <StackPanel x:Name="ZoneGalerie" Visibility="Collapsed">
                <TextBlock Text="Galerie" Style="{StaticResource Rubrique}"/>
                <Grid x:Name="CadreGalerie" Height="320">
                  <Border x:Name="GalImage" CornerRadius="14" Background="#161B2A"/>
                  <Button x:Name="GalPrec" Style="{StaticResource Rond}" Content="&#xE76B;" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="14,0,0,0"/>
                  <Button x:Name="GalSuiv" Style="{StaticResource Rond}" Content="&#xE76C;" HorizontalAlignment="Right" VerticalAlignment="Center" Margin="0,0,14,0"/>
                  <Border CornerRadius="8" Background="#99000000" Padding="9,3" HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="12" IsHitTestVisible="False">
                    <TextBlock x:Name="TxtGalCompte" FontSize="11" FontWeight="Bold" Foreground="White"/>
                  </Border>
                </Grid>
                <StackPanel x:Name="GalMiniatures" Orientation="Horizontal" Margin="0,10,0,0"/>
              </StackPanel>

              <!-- Comparateur avant / après : glisser pour comparer -->
              <StackPanel x:Name="ZoneComparateur" Visibility="Collapsed">
                <TextBlock Text="Avant / après" Style="{StaticResource Rubrique}"/>
                <!-- Une pastille par scène quand le pack a plusieurs comparaisons -->
                <Border x:Name="CompPiste" CornerRadius="8" Background="#161B2A" Padding="2" HorizontalAlignment="Left" Margin="0,0,0,10" Visibility="Collapsed">
                  <StackPanel x:Name="CompOnglets" Orientation="Horizontal"/>
                </Border>
                <Grid x:Name="Comparateur" Height="300" Cursor="SizeWE" Background="#161B2A">
                  <Border x:Name="CompAvant"/>
                  <Border x:Name="CompApres"/>
                  <Rectangle x:Name="CompTrait" Width="2" Fill="White" HorizontalAlignment="Left" IsHitTestVisible="False"/>
                  <Border x:Name="CompPoignee" Width="38" Height="38" CornerRadius="19" Background="White" HorizontalAlignment="Left"
                          VerticalAlignment="Center" IsHitTestVisible="False">
                    <Border.Effect><DropShadowEffect BlurRadius="10" ShadowDepth="2" Direction="270" Opacity="0.4"/></Border.Effect>
                    <StackPanel Orientation="Horizontal" HorizontalAlignment="Center" VerticalAlignment="Center">
                      <TextBlock Text="&#xE76B;" FontFamily="{StaticResource Icones}" FontSize="11" Foreground="#05070D"/>
                      <TextBlock Text="&#xE76C;" FontFamily="{StaticResource Icones}" FontSize="11" Foreground="#05070D"/>
                    </StackPanel>
                  </Border>
                  <Border CornerRadius="6" Background="#99000000" Padding="9,3" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="12" IsHitTestVisible="False">
                    <TextBlock Text="AVANT" FontSize="11" FontWeight="Bold" Foreground="White"/>
                  </Border>
                  <Border CornerRadius="6" Background="#99000000" Padding="9,3" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="12" IsHitTestVisible="False">
                    <TextBlock Text="APRÈS" FontSize="11" FontWeight="Bold" Foreground="White"/>
                  </Border>
                </Grid>
              </StackPanel>

              <!-- Avis des membres du serveur Discord -->
              <StackPanel x:Name="ZoneAvis" Visibility="Collapsed">
                <TextBlock Text="Avis" Style="{StaticResource Rubrique}"/>
                <Border Style="{StaticResource Verre}" CornerRadius="18" Padding="24,20">
                  <Grid>
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="190"/>
                      <ColumnDefinition Width="1"/>
                      <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel VerticalAlignment="Center">
                      <TextBlock x:Name="TxtAvisMoyenne" Text="-" FontSize="54" FontWeight="Bold" Foreground="White"/>
                      <TextBlock x:Name="TxtAvisEtoiles" FontSize="18" Foreground="#FFD60A" Margin="2,0,0,0"/>
                      <TextBlock x:Name="TxtAvisNombre" FontSize="12.5" Foreground="{StaticResource Texte2}" Margin="2,6,0,0"/>
                    </StackPanel>
                    <Border Grid.Column="1" Background="#1FFFFFFF" Margin="0,4"/>
                    <StackPanel Grid.Column="2" Margin="24,0,0,0">
                      <TextBlock x:Name="TxtAvisFormTitre" Text="Ton avis" FontSize="15" FontWeight="SemiBold" Foreground="White"/>
                      <StackPanel x:Name="EtoilesAvis" Orientation="Horizontal" Margin="-4,6,0,0"/>
                      <Border CornerRadius="12" Background="#14FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1" Margin="0,8,0,0">
                        <TextBox x:Name="TxtAvisTexte" MaxLength="500" Height="72" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto"
                                 Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" FontSize="13" Padding="10,8"/>
                      </Border>
                      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,10,0,0">
                        <Button x:Name="BtnAvisSupprimer" Style="{StaticResource Lien}" Foreground="#98989F" Content="Supprimer mon avis" Visibility="Collapsed" Margin="0,0,10,0"/>
                        <Button x:Name="BtnAvisPublier" Style="{StaticResource Pilule}" Content="Publier mon avis" FontSize="13" Padding="18,8"/>
                      </StackPanel>
                      <TextBlock x:Name="TxtAvisInfo" FontSize="12" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,8,0,0" Visibility="Collapsed"/>
                    </StackPanel>
                  </Grid>
                </Border>
                <StackPanel x:Name="ListeAvis" Margin="0,12,0,0"/>
              </StackPanel>

              <StackPanel x:Name="LignePropre" Visibility="Collapsed">
                <Grid Margin="16,12,14,12">
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <StackPanel Margin="0,0,16,0">
                    <TextBlock x:Name="TxtPropre" Text="Installation propre" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                    <TextBlock x:Name="TxtPropreSous" FontSize="12" Foreground="{StaticResource Texte2}" Margin="0,2,0,0" TextWrapping="Wrap"/>
                  </StackPanel>
                  <CheckBox x:Name="ChkPropre" Grid.Column="1" Style="{StaticResource Interrupteur}" IsChecked="True" VerticalAlignment="Center"/>
                </Grid>
                <Border Height="1" Background="{StaticResource Separateur}" Margin="16,0,0,0"/>
              </StackPanel>
              </StackPanel>
            </StackPanel>
          </ScrollViewer>

          <!-- Page : QuantV update (design Cinéma) : grand titre, étapes, dépôt du fichier et explications -->
          <ScrollViewer x:Name="PageImport" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
            <StackPanel>
              <Grid Height="340" ClipToBounds="True">
                <Border x:Name="FondImport" Margin="-80" Opacity="0.8">
                  <Border.Effect><BlurEffect Radius="50" RenderingBias="Performance"/></Border.Effect>
                </Border>
                <Rectangle>
                  <Rectangle.Fill>
                    <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                      <GradientStop Color="#B305070D" Offset="0"/>
                      <GradientStop Color="#6605070D" Offset="0.45"/>
                      <GradientStop Color="#FF05070D" Offset="1"/>
                    </LinearGradientBrush>
                  </Rectangle.Fill>
                </Rectangle>
                <Grid Margin="64,0,64,26" MaxWidth="1400" VerticalAlignment="Bottom">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel VerticalAlignment="Bottom">
                    <TextBlock Text="MISE À JOUR" FontSize="13" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                    <TextBlock Text="QuantV" FontFamily="Bahnschrift" FontSize="96" FontWeight="Bold" Foreground="White" Margin="-4,0,0,0"/>
                  </StackPanel>
                  <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Bottom" Margin="20,0,0,6">
                    <StackPanel Width="96">
                      <Border x:Name="EtapeQ1" Width="40" Height="40" CornerRadius="20" Background="#26FFFFFF" BorderBrush="#40FFFFFF" BorderThickness="1" HorizontalAlignment="Center">
                        <TextBlock Text="1" FontFamily="Bahnschrift" FontSize="17" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Border>
                      <TextBlock Text="Le fichier" FontSize="12.5" FontWeight="SemiBold" Foreground="White" Opacity="0.8" HorizontalAlignment="Center" Margin="0,8,0,0"/>
                    </StackPanel>
                    <Rectangle Width="34" Height="2" Fill="#33FFFFFF" VerticalAlignment="Top" Margin="0,19,0,0"/>
                    <StackPanel Width="96">
                      <Border x:Name="EtapeQ2" Width="40" Height="40" CornerRadius="20" Background="#26FFFFFF" BorderBrush="#40FFFFFF" BorderThickness="1" HorizontalAlignment="Center">
                        <TextBlock Text="2" FontFamily="Bahnschrift" FontSize="17" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Border>
                      <TextBlock Text="Tes options" FontSize="12.5" FontWeight="SemiBold" Foreground="White" Opacity="0.8" HorizontalAlignment="Center" Margin="0,8,0,0"/>
                    </StackPanel>
                    <Rectangle Width="34" Height="2" Fill="#33FFFFFF" VerticalAlignment="Top" Margin="0,19,0,0"/>
                    <StackPanel Width="96">
                      <Border x:Name="EtapeQ3" Width="40" Height="40" CornerRadius="20" Background="#26FFFFFF" BorderBrush="#40FFFFFF" BorderThickness="1" HorizontalAlignment="Center">
                        <TextBlock Text="3" FontFamily="Bahnschrift" FontSize="17" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Border>
                      <TextBlock Text="Installer" FontSize="12.5" FontWeight="SemiBold" Foreground="White" Opacity="0.8" HorizontalAlignment="Center" Margin="0,8,0,0"/>
                    </StackPanel>
                  </StackPanel>
                </Grid>
              </Grid>

              <Grid Margin="64,14,64,96" MaxWidth="1400">
                <Grid.ColumnDefinitions><ColumnDefinition Width="3*"/><ColumnDefinition Width="28"/><ColumnDefinition Width="2*"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="TON FICHIER" FontSize="12" FontWeight="Bold" Foreground="{StaticResource Texte2}" Margin="4,0,0,10"/>
                  <Grid x:Name="ZoneDepot" Height="250" AllowDrop="True" Background="Transparent">
                    <Rectangle x:Name="CadreDepot" RadiusX="20" RadiusY="20" Stroke="#59FFFFFF" StrokeThickness="1.5" StrokeDashArray="6 4" Fill="#0DFFFFFF"/>
                    <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center">
                      <Border Width="64" Height="64" CornerRadius="32" Background="{StaticResource Accent}" HorizontalAlignment="Center">
                        <Border.Effect><DropShadowEffect BlurRadius="28" ShadowDepth="0" Opacity="0.6" Color="Black"/></Border.Effect>
                        <TextBlock Text="&#xE898;" FontFamily="{StaticResource Icones}" FontSize="26" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                      </Border>
                      <TextBlock x:Name="TxtDepot" Text="Déposez le fichier de la mise à jour ici" FontSize="17" FontWeight="SemiBold" Foreground="{StaticResource Texte}" HorizontalAlignment="Center" Margin="0,16,0,0" TextTrimming="CharacterEllipsis" MaxWidth="560"/>
                      <TextBlock x:Name="TxtDepotSous" Text="Fichier .zip (ou .rar / .7z si 7-Zip est installé)" FontSize="12.5" Foreground="{StaticResource Texte2}" HorizontalAlignment="Center" Margin="0,4,0,16"/>
                      <Button x:Name="BtnChoisirFichier" Style="{StaticResource Secondaire}" Content="Choisir un fichier…" HorizontalAlignment="Center" FontSize="13" Padding="18,7"/>
                    </StackPanel>
                  </Grid>
                  <StackPanel x:Name="ZoneQuantV" Visibility="Collapsed">
                    <TextBlock Text="TES OPTIONS" FontSize="12" FontWeight="Bold" Foreground="{StaticResource Texte2}" Margin="4,22,0,10"/>
                    <Border CornerRadius="14" Style="{StaticResource Verre}">
                      <StackPanel x:Name="ListeOptionsQuantV"/>
                    </Border>
                  </StackPanel>
                  <Border CornerRadius="16" Style="{StaticResource VerreFort}" Padding="20,16" Margin="0,20,0,0">
                    <Grid>
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                      </Grid.ColumnDefinitions>
                      <TextBlock x:Name="TxtNoteImport" TextWrapping="Wrap" FontSize="12.5" Foreground="{StaticResource Texte2}" VerticalAlignment="Center" LineHeight="18"
                                 Text="Annulable depuis Paramètres."/>
                      <Button x:Name="BtnInstallerMaj" Grid.Column="1" Style="{StaticResource Pilule}" Content="Installer" MinWidth="170" FontSize="15" Padding="26,11" Margin="20,0,0,0" IsEnabled="False"/>
                    </Grid>
                  </Border>
                </StackPanel>

                <StackPanel Grid.Column="2">
                  <TextBlock Text="COMMENT ÇA MARCHE" FontSize="12" FontWeight="Bold" Foreground="{StaticResource Texte2}" Margin="4,0,0,10"/>
                  <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18">
                    <StackPanel>
                      <Grid Margin="0">
                        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                        <Border Width="30" Height="30" CornerRadius="15" Background="{StaticResource Accent}" VerticalAlignment="Top">
                          <TextBlock Text="1" FontFamily="Bahnschrift" FontSize="14" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <StackPanel Grid.Column="1" Margin="14,0,0,0">
                          <TextBlock Text="Récupère le .zip" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                          <TextBlock Text="Le fichier « QuantV FiveM » de Patreon, sans le décompresser." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" LineHeight="18" Margin="0,3,0,0"/>
                        </StackPanel>
                      </Grid>
                      <Grid Margin="0,16,0,0">
                        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                        <Border Width="30" Height="30" CornerRadius="15" Background="{StaticResource Accent}" VerticalAlignment="Top">
                          <TextBlock Text="2" FontFamily="Bahnschrift" FontSize="14" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <StackPanel Grid.Column="1" Margin="14,0,0,0">
                          <TextBlock Text="Dépose-le ici" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                          <TextBlock Text="Choisis tes options." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" LineHeight="18" Margin="0,3,0,0"/>
                        </StackPanel>
                      </Grid>
                      <Grid Margin="0,16,0,0">
                        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                        <Border Width="30" Height="30" CornerRadius="15" Background="{StaticResource Accent}" VerticalAlignment="Top">
                          <TextBlock Text="3" FontFamily="Bahnschrift" FontSize="14" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <StackPanel Grid.Column="1" Margin="14,0,0,0">
                          <TextBlock Text="Installe" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                          <TextBlock Text="L'ancien ReShade est mis de côté, ton ENB est gardé." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" LineHeight="18" Margin="0,3,0,0"/>
                        </StackPanel>
                      </Grid>
                    </StackPanel>
                  </Border>
                </StackPanel>
              </Grid>
            </StackPanel>
          </ScrollViewer>
          <!-- Page : paramètres (jeu vanilla, restauration, cache FiveM, réglages de l'appli) -->
          <ScrollViewer x:Name="PageParametres" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
            <StackPanel Margin="30,104,30,96" MaxWidth="1240">
              <TextBlock Text="Paramètres" Style="{StaticResource TitrePage}"/>

              <!-- Jeu vanilla : retire tous les graphismes sans rien supprimer, réversible en un clic -->
              <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" Margin="0,24,0,0">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <Border Width="44" Height="44" CornerRadius="12" Background="#2664D2FF" VerticalAlignment="Center">
                    <TextBlock Text="&#xE7FC;" FontFamily="{StaticResource Icones}" FontSize="20" Foreground="#64D2FF" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="16,0,16,0" VerticalAlignment="Center">
                    <TextBlock Text="Passer en vanilla" FontSize="16" FontWeight="Bold" Foreground="{StaticResource Texte}"/>
                    <TextBlock x:Name="TxtVanilla" FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,3,0,0"
                               Text="Mods, ReShade et ENB mis de côté, rien n'est supprimé."/>
                  </StackPanel>
                  <Button x:Name="BtnVanilla" Grid.Column="2" Style="{StaticResource Secondaire}" Content="Passer en vanilla" VerticalAlignment="Center"/>
                </Grid>
              </Border>

              <!-- QuantV : installation d'une nouvelle version (page dédiée, hors du menu) -->
              <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" Margin="0,12,0,0">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <Border Width="44" Height="44" CornerRadius="12" Background="#26FF9F0A" VerticalAlignment="Center">
                    <TextBlock Text="&#xE898;" FontFamily="{StaticResource Icones}" FontSize="20" Foreground="#FF9F0A" HorizontalAlignment="Center" VerticalAlignment="Center"/>
                  </Border>
                  <StackPanel Grid.Column="1" Margin="16,0,16,0" VerticalAlignment="Center">
                    <TextBlock Text="QuantV" FontSize="16" FontWeight="Bold" Foreground="{StaticResource Texte}"/>
                    <TextBlock FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,3,0,0"
                               Text="Nouvelle version de QuantV ? Dépose le .zip de Patreon, l'app l'installe proprement."/>
                  </StackPanel>
                  <Button x:Name="BtnQuantV" Grid.Column="2" Style="{StaticResource Secondaire}" Content="Installer QuantV" VerticalAlignment="Center"/>
                </Grid>
              </Border>

              <!-- Points de restauration : chaque installation est une étape, on peut revenir à n'importe laquelle -->
              <TextBlock Text="Restaurer" Style="{StaticResource Rubrique}"/>
              <Border CornerRadius="12" Style="{StaticResource Verre}">
                <StackPanel x:Name="ListeCouches"/>
              </Border>
              <Grid Margin="0,10,0,0" Visibility="Collapsed">
                <Button x:Name="BtnAnnulerDerniere" Style="{StaticResource Lien}" Content="Annuler la dernière installation" HorizontalAlignment="Left"/>
                <Button x:Name="BtnToutRestaurer" Style="{StaticResource Lien}" Foreground="#FF453A" Content="Tout restaurer (graphismes d'origine)" HorizontalAlignment="Right"/>
              </Grid>
              <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,12,12,12" Margin="0,12,0,0">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <StackPanel>
                    <TextBlock x:Name="TxtSauvRegl2" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                    <TextBlock x:Name="TxtSauvRegl2Sous" FontSize="12" Foreground="{StaticResource Texte2}" Margin="0,2,0,0"/>
                  </StackPanel>
                  <Button x:Name="BtnRestaurerReglages" Grid.Column="1" Style="{StaticResource Lien}" Content="Restaurer"/>
                </Grid>
              </Border>

              <!-- Cache de FiveM -->
              <TextBlock Text="Cache FiveM" Style="{StaticResource Rubrique}"/>
              <Border CornerRadius="12" Style="{StaticResource Verre}">
                <StackPanel x:Name="ListeCache"/>
              </Border>
              <Grid Margin="0,12,0,0">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Margin="6,0,16,0" VerticalAlignment="Center">
                  <TextBlock x:Name="TxtCacheTotal" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                </StackPanel>
                <Button x:Name="BtnViderCache" Grid.Column="1" Style="{StaticResource Pilule}" Background="#FF453A" Content="Vider le cache" VerticalAlignment="Center"/>
              </Grid>

              <!-- Réglages de l'appli -->
              <TextBlock Text="Application" Style="{StaticResource Rubrique}"/>
              <Border CornerRadius="12" Style="{StaticResource Verre}">
                <StackPanel>
                  <Grid Margin="16,12,12,12">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel>
                      <TextBlock Text="Dossier FiveM" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                      <TextBlock x:Name="TxtChemin" FontSize="12" Foreground="{StaticResource Texte2}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                    </StackPanel>
                    <Button x:Name="BtnOuvrir" Grid.Column="1" Style="{StaticResource Lien}" Content="Ouvrir" Margin="12,0,4,0"/>
                    <Button x:Name="BtnParcourir" Grid.Column="2" Style="{StaticResource Lien}" Content="Modifier…"/>
                  </Grid>
                  <Border Height="1" Background="{StaticResource Separateur}" Margin="16,0,0,0"/>
                  <Grid Margin="16,12,12,12">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel>
                      <TextBlock Text="Dossier GTA V" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                      <TextBlock x:Name="TxtCheminGta" FontSize="12" Foreground="{StaticResource Texte2}" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
                    </StackPanel>
                    <Button x:Name="BtnOuvrirGta" Grid.Column="1" Style="{StaticResource Lien}" Content="Ouvrir" Margin="12,0,4,0"/>
                    <Button x:Name="BtnParcourirGta" Grid.Column="2" Style="{StaticResource Lien}" Content="Modifier…"/>
                  </Grid>
                  <Border Height="1" Background="{StaticResource Separateur}" Margin="16,0,0,0"/>
                  <Grid Margin="16,12,14,12">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Margin="0,0,16,0">
                      <TextBlock Text="Notifications Windows" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                    </StackPanel>
                    <CheckBox x:Name="ChkNotifs" Grid.Column="1" Style="{StaticResource Interrupteur}" IsChecked="True" VerticalAlignment="Center"/>
                  </Grid>
                  <Border Height="1" Background="{StaticResource Separateur}" Margin="16,0,0,0"/>
                  <Grid Margin="16,12,12,12">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel Margin="0,0,16,0">
                      <TextBlock x:Name="TxtArchives" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                      <TextBlock x:Name="TxtArchivesSous" FontSize="12" Foreground="{StaticResource Texte2}" Margin="0,2,0,0" TextWrapping="Wrap"/>
                    </StackPanel>
                    <Button x:Name="BtnViderArchives" Grid.Column="1" Style="{StaticResource Lien}" Content="Libérer la place"/>
                  </Grid>
                  <Border Height="1" Background="{StaticResource Separateur}" Margin="16,0,0,0"/>
                  <Grid Margin="16,12,12,12">
                    <Grid.ColumnDefinitions>
                      <ColumnDefinition Width="*"/>
                      <ColumnDefinition Width="Auto"/>
                      <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <StackPanel>
                      <TextBlock x:Name="TxtVersionApp" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                    </StackPanel>
                    <Button x:Name="BtnRevoirTuto" Grid.Column="1" Style="{StaticResource Lien}" Content="Revoir le tutoriel" Margin="12,0,4,0"/>
                    <Button x:Name="BtnVerifMaj" Grid.Column="2" Style="{StaticResource Lien}" Content="Rechercher une mise à jour"/>
                  </Grid>
                </StackPanel>
              </Border>
            </StackPanel>
          </ScrollViewer>
          <!-- Page : vos packs (packs composés et publiés par les joueurs, routes /communaute) -->
          <ScrollViewer x:Name="PageCommu" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
            <StackPanel Margin="30,104,30,96" MaxWidth="1240">
              <Grid>
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="Packs customs" Style="{StaticResource TitrePage}"/>
                </StackPanel>
                <Button x:Name="BtnComposerCommu" Grid.Column="1" Style="{StaticResource Pilule}" Content="Créer le mien" VerticalAlignment="Center" Margin="16,0,0,0" Visibility="Collapsed"/>
              </Grid>

              <StackPanel x:Name="ZonePacksPerso" Margin="0,24,0,0">
                <WrapPanel x:Name="ListePacksPerso"/>
                <TextBlock x:Name="TxtPacksCustom" FontSize="13" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="6,0,0,0" Visibility="Collapsed"/>
              </StackPanel>
              <StackPanel x:Name="ZonePacksJoueurs" Margin="0,24,0,0" Visibility="Collapsed">
                <WrapPanel x:Name="ListePacksJoueurs"/>
                <TextBlock x:Name="TxtPacksJoueurs" FontSize="13" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="6,0,0,0"/>
              </StackPanel>
              <!-- Commande d'un pack perso : envoyée dans un salon du Discord 7734 -->
              <StackPanel x:Name="ZoneCommande" Visibility="Collapsed">
                <TextBlock Text="Commander un pack perso" Style="{StaticResource Rubrique}"/>
                <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="20,18,20,16">
                  <StackPanel>
                    <TextBlock Text="Un pack graphique fait pour toi : décris ce que tu veux, je te réponds sur Discord." FontSize="13" Foreground="{StaticResource Texte2}" TextWrapping="Wrap"/>
                    <Border CornerRadius="10" Background="#24FF9F0A" BorderBrush="#66FF9F0A" BorderThickness="1" Padding="14,10" Margin="0,14,0,0">
                      <TextBlock FontSize="13" Foreground="#FFB340" TextWrapping="Wrap" LineHeight="19">
                        <Run FontWeight="Bold" Text="Délais rallongés."/>
                        <Run Text="La mise à jour 2.0 et ses nouvelles fonctionnalités prennent du temps à mettre en place : les demandes seront traitées avec beaucoup de retard. Merci de ta patience."/>
                      </TextBlock>
                    </Border>
                    <TextBlock Text="Nom du pack" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,16,0,6"/>
                    <Border CornerRadius="12" Background="#14FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1">
                      <TextBox x:Name="TxtCmdAmbiance" MaxLength="80" Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" FontSize="13" Padding="10,8"/>
                    </Border>
                    <Grid Margin="0,16,0,0">
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="32"/>
                        <ColumnDefinition Width="Auto"/>
                      </Grid.ColumnDefinitions>
                      <StackPanel>
                        <TextBlock Text="Style" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,0,0,6"/>
                        <ContentControl x:Name="SegCmdStyle"/>
                      </StackPanel>
                      <StackPanel Grid.Column="2">
                        <TextBlock Text="Priorité" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,0,0,6"/>
                        <ContentControl x:Name="SegCmdFps"/>
                      </StackPanel>
                    </Grid>
                    <TextBlock Text="Ton idée" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,16,0,6"/>
                    <Border CornerRadius="12" Background="#14FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1">
                      <TextBox x:Name="TxtCmdMessage" MaxLength="1000" Height="90" TextWrapping="Wrap" AcceptsReturn="True" VerticalScrollBarVisibility="Auto"
                               Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" FontSize="13" Padding="10,8"/>
                    </Border>
                    <Grid Margin="0,12,0,0">
                      <TextBlock x:Name="TxtCmdInfo" FontSize="12" Foreground="{StaticResource Texte2}" VerticalAlignment="Center" TextWrapping="Wrap" Margin="0,0,200,0"/>
                      <Button x:Name="BtnCommander" Style="{StaticResource Pilule}" Content="Envoyer ma demande" HorizontalAlignment="Right"/>
                    </Grid>
                  </StackPanel>
                </Border>
              </StackPanel>
            </StackPanel>
          </ScrollViewer>
          <!-- Page : « Créer votre pack » arrive bientôt (affichée à la place du composeur tant que $Script:ComposerBientot est vrai) -->
          <ScrollViewer x:Name="PageBientot" VerticalScrollBarVisibility="Disabled" Visibility="Collapsed">
            <Grid>
              <Border x:Name="FondBientot" Opacity="0.5"/>
              <Border>
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                    <GradientStop Color="#B3050710" Offset="0"/>
                    <GradientStop Color="#80050710" Offset="0.45"/>
                    <GradientStop Color="#F5050710" Offset="1"/>
                  </LinearGradientBrush>
                </Border.Background>
              </Border>
              <StackPanel VerticalAlignment="Center" HorizontalAlignment="Center" MaxWidth="960" Margin="30,80,30,60">
                <TextBlock Text="CRÉER VOTRE PACK" FontSize="14" FontWeight="Bold" Foreground="{StaticResource Accent}" HorizontalAlignment="Center"/>
                <TextBlock Text="ARRIVE BIENTÔT" FontFamily="Bahnschrift" FontSize="104" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" Margin="0,4,0,0"/>
                <TextBlock Text="Compose ton propre pack, mod par mod, directement dans l'appli." FontSize="17" Foreground="#D1D1D6" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <UniformGrid Columns="3" Margin="0,44,0,0">
                  <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" Margin="6,0">
                    <StackPanel>
                      <TextBlock Text="01" FontFamily="Bahnschrift" FontSize="22" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                      <TextBlock Text="Choisis tes mods" FontSize="15" FontWeight="SemiBold" Foreground="White" Margin="0,8,0,0"/>
                      <TextBlock Text="Taille et impact sur les FPS en direct." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                    </StackPanel>
                  </Border>
                  <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" Margin="6,0">
                    <StackPanel>
                      <TextBlock Text="02" FontFamily="Bahnschrift" FontSize="22" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                      <TextBlock Text="Partage-le" FontSize="15" FontWeight="SemiBold" Foreground="White" Margin="0,8,0,0"/>
                      <TextBlock Text="Avec les joueurs du Discord 7734." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                    </StackPanel>
                  </Border>
                  <Border CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" Margin="6,0">
                    <StackPanel>
                      <TextBlock Text="03" FontFamily="Bahnschrift" FontSize="22" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                      <TextBlock Text="Likes et installations" FontSize="15" FontWeight="SemiBold" Foreground="White" Margin="0,8,0,0"/>
                      <TextBlock Text="Les packs les plus aimés passent devant." FontSize="12.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                    </StackPanel>
                  </Border>
                </UniformGrid>
              </StackPanel>
            </Grid>
          </ScrollViewer>
          <!-- Page : créer son pack, étape par étape (une catégorie par écran, un seul mod par catégorie, puis le récap) -->
          <ScrollViewer x:Name="PageComposer" VerticalScrollBarVisibility="Auto" Visibility="Collapsed">
            <StackPanel Margin="30,104,30,96" MaxWidth="1240">
              <TextBlock Text="Créer votre pack" Style="{StaticResource TitrePage}"/>
              <WrapPanel x:Name="ListeEtapesCreateur" Margin="0,18,0,0"/>
              <TextBlock x:Name="TxtEtapeKicker" FontSize="13" FontWeight="Bold" Foreground="{StaticResource Accent}" Margin="2,28,0,0"/>
              <TextBlock x:Name="TxtEtapeTitre" FontFamily="Bahnschrift" FontSize="34" FontWeight="Bold" Foreground="{StaticResource Texte}" Margin="0,2,0,0"/>
              <Border x:Name="AlerteConflit" CornerRadius="10" Background="#24FF9F0A" BorderBrush="#66FF9F0A" BorderThickness="1" Padding="14,10" Margin="0,14,0,0" Visibility="Collapsed">
                <TextBlock x:Name="TxtConflit" FontSize="13" Foreground="#FFB340" TextWrapping="Wrap" LineHeight="19"/>
              </Border>
              <StackPanel x:Name="ZoneChoix" Margin="0,18,0,0">
                <WrapPanel x:Name="ListeChoixCreateur"/>
                <TextBlock x:Name="TxtCatalogueVide" Text="Pas encore de mod dans cette catégorie." FontSize="13" Foreground="{StaticResource Texte2}" Margin="2,0,0,0" Visibility="Collapsed"/>
              </StackPanel>
              <Grid x:Name="ZoneRecap" Margin="0,18,0,0" Visibility="Collapsed">
                <Grid.ColumnDefinitions>
                  <ColumnDefinition Width="*"/>
                  <ColumnDefinition Width="26"/>
                  <ColumnDefinition Width="380"/>
                </Grid.ColumnDefinitions>
                <Border CornerRadius="16" Style="{StaticResource Verre}" VerticalAlignment="Top">
                  <StackPanel x:Name="ListeRecapChoix" Margin="0,6"/>
                </Border>
                <Border Grid.Column="2" CornerRadius="16" Style="{StaticResource Verre}" Padding="20,18" VerticalAlignment="Top">
                  <StackPanel>
                    <TextBlock Text="Nom du pack" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,0,0,6"/>
                    <Border CornerRadius="12" Background="#14FFFFFF" BorderBrush="#1FFFFFFF" BorderThickness="1">
                      <TextBox x:Name="TxtNomRecette" MaxLength="60" Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" FontSize="14" Padding="10,8"/>
                    </Border>
                    <Grid Margin="0,20,0,0">
                      <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="*"/>
                      </Grid.ColumnDefinitions>
                      <StackPanel>
                        <TextBlock Text="À télécharger" FontSize="12" Foreground="{StaticResource Texte2}"/>
                        <TextBlock x:Name="TxtTailleRecette" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Foreground="{StaticResource Texte}"/>
                      </StackPanel>
                      <StackPanel Grid.Column="1">
                        <TextBlock Text="Impact FPS" FontSize="12" Foreground="{StaticResource Texte2}"/>
                        <TextBlock x:Name="TxtNiveauFps" FontFamily="Bahnschrift" FontSize="26" FontWeight="Bold" Foreground="{StaticResource Texte}"/>
                      </StackPanel>
                    </Grid>
                    <TextBlock x:Name="TxtFpsRecette" FontSize="12" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,8,0,0"/>
                    <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,20,0,0">
                      <Button x:Name="BtnEnregistrerRecette" Style="{StaticResource Secondaire}" Content="Enregistrer"/>
                      <Button x:Name="BtnInstallerRecette" Style="{StaticResource Pilule}" Content="Installer" Margin="8,0,0,0"/>
                    </StackPanel>
                    <TextBlock x:Name="TxtInfoRecette" FontSize="11.5" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,10,0,0" Visibility="Collapsed"/>
                  </StackPanel>
                </Border>
              </Grid>
              <Grid Margin="0,22,0,0">
                <Button x:Name="BtnEtapePrec" Style="{StaticResource Secondaire}" Content="Précédent" HorizontalAlignment="Left"/>
                <Button x:Name="BtnEtapeSuiv" Style="{StaticResource Pilule}" Content="Suivant" HorizontalAlignment="Right"/>
              </Grid>
              <TextBlock Text="Tes packs créés" Style="{StaticResource Rubrique}"/>
              <Border CornerRadius="12" Style="{StaticResource Verre}">
                <StackPanel x:Name="ListeRecettes"/>
              </Border>
            </StackPanel>
          </ScrollViewer>
        </Grid>

        <!-- Outils : capsule flottante en verre, au-dessus des pages -->
        <Border x:Name="BarreOutils" VerticalAlignment="Top" HorizontalAlignment="Center" Margin="0,22,0,0" Padding="5" Background="Transparent">
          <ListBox x:Name="ListeOutils" Background="Transparent" BorderThickness="0" ItemContainerStyle="{StaticResource PiluleOutil}"
                   ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Disabled">
            <ListBox.ItemsPanel>
              <ItemsPanelTemplate><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate>
            </ListBox.ItemsPanel>
            <ListBox.ItemTemplate>
              <DataTemplate>
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="{Binding Nom}" FontSize="15" FontWeight="SemiBold" Foreground="#F5F5F7" VerticalAlignment="Center">
                    <TextBlock.Effect><DropShadowEffect BlurRadius="12" ShadowDepth="0" Opacity="0.8" Color="Black"/></TextBlock.Effect>
                  </TextBlock>
                  <Ellipse Width="7" Height="7" Fill="{StaticResource Accent}" Margin="6,0,0,0" VerticalAlignment="Top" Visibility="{Binding Badge}"/>
                </StackPanel>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>
        </Border>

        <!-- En-tête (design Cinéma) : feux et logo à gauche, compte à droite -->
        <StackPanel Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="28,20,0,0">
          <Grid VerticalAlignment="Center">            <Button x:Name="BtnAide" Style="{StaticResource Lien}" HorizontalAlignment="Right" ToolTip="Revoir le tutoriel" Margin="0,-4,0,-4" Visibility="Collapsed">
              <Border Width="22" Height="22" CornerRadius="11" Background="#161B2A">
                <TextBlock Text="?" FontSize="12" FontWeight="Bold" Foreground="#98989F" HorizontalAlignment="Center" VerticalAlignment="Center"/>
              </Border>
            </Button>
          </Grid>
          <Grid Width="250" VerticalAlignment="Center">
            <StackPanel Orientation="Horizontal">
              <Border x:Name="LogoPetit" Width="50" Height="50" CornerRadius="12" Background="#161B2A"/>
              <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
                <TextBlock x:Name="TxtTitre" FontSize="20" FontWeight="Bold" Foreground="{StaticResource Texte}"/>
              </StackPanel>
            </StackPanel>
          </Grid>
        </StackPanel>
        <Border x:Name="CarteCompte" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,22,116,0" CornerRadius="26" Padding="5,5,6,5" Style="{StaticResource VerreFort}" Visibility="Collapsed">
          <StackPanel Orientation="Horizontal">
            <Border x:Name="RondCompte" Width="40" Height="40" CornerRadius="20" Background="#5865F2" BorderBrush="{StaticResource Accent}" BorderThickness="2" VerticalAlignment="Center">
              <TextBlock x:Name="TxtCompteInitiale" Text="&#xE77B;" FontFamily="{StaticResource Icones}" FontSize="15" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <StackPanel Margin="11,0,14,0" VerticalAlignment="Center" MaxWidth="170">
              <TextBlock x:Name="TxtCompteNom" Text="Connexion Discord" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}" TextTrimming="CharacterEllipsis"/>
              <TextBlock x:Name="TxtCompteSous" FontSize="11.5" Foreground="{StaticResource Texte2}" TextTrimming="CharacterEllipsis" Visibility="Collapsed"/>
            </StackPanel>
            <Button x:Name="BtnCompte" Style="{StaticResource Pilule}" Background="#5865F2" Content="Connexion" FontSize="12" Padding="14,7" VerticalAlignment="Center"/>
          </StackPanel>
        </Border>
        <!-- Boutons de la fenêtre, à droite -->
        <StackPanel HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,28,22,0" Orientation="Horizontal">
          <Button x:Name="BtnReduire" Style="{StaticResource BoutonFenetre}" Content="&#xE921;" ToolTip="Réduire"/>
          <Button x:Name="BtnFermer" Style="{StaticResource BoutonFenetre}" Tag="fermer" Content="&#xE8BB;" ToolTip="Fermer" Margin="6,0,0,0"/>
        </StackPanel>        <!-- Progression d'une installation : carte flottante en bas à droite -->
        <Grid HorizontalAlignment="Right" VerticalAlignment="Bottom" Margin="0,0,22,22" Width="330">
            <Border x:Name="CarteInstalle" CornerRadius="10" Style="{StaticResource Verre}" Padding="14,11" Visibility="Collapsed">
              <StackPanel>
                <TextBlock Text="ACTUELLEMENT INSTALLÉ" FontSize="10" FontWeight="SemiBold" Foreground="{StaticResource Texte2}"/>
                <TextBlock x:Name="TxtInstalle" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,4,0,0" TextWrapping="Wrap"/>
                <TextBlock x:Name="TxtInstalleDate" FontSize="11" Foreground="{StaticResource Texte2}" Margin="0,1,0,0" TextWrapping="Wrap"/>
              </StackPanel>
            </Border>
            <!-- Progression : visible depuis toutes les pages, l'appli reste navigable -->
            <Border x:Name="CarteProgression" CornerRadius="16" Style="{StaticResource VerreFort}" Padding="14,11" Visibility="Collapsed"
                    BorderBrush="{StaticResource Accent}" BorderThickness="1">
              <StackPanel>
                <TextBlock x:Name="TxtProgTitre" Text="INSTALLATION EN COURS" FontSize="10" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
                <TextBlock x:Name="TxtProgNom" FontSize="14" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,3,0,0" TextTrimming="CharacterEllipsis"/>
                <ProgressBar x:Name="Barre" Height="6" Maximum="100" Margin="0,8,0,7"/>
                <TextBlock x:Name="TxtStatut" FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap"/>
                <TextBlock x:Name="TxtEta" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="0,2,0,0"/>
                <StackPanel Orientation="Horizontal" Margin="-6,3,0,-4">
                  <Button x:Name="BtnDetails" Style="{StaticResource Lien}" Content="Détails" FontSize="11"/>
                  <Button x:Name="BtnArreter" Style="{StaticResource Lien}" Content="Arrêter le téléchargement" FontSize="11" Foreground="#FF453A" Margin="6,0,0,0" Visibility="Collapsed"/>
                </StackPanel>
              </StackPanel>
            </Border>
          </Grid>

        <!-- Détails techniques (journal), ouverts depuis la carte de progression -->
        <Border x:Name="ZoneProgression" Grid.Row="1" Margin="30,0,30,20" Visibility="Collapsed">
          <StackPanel>
            <Border x:Name="ZoneLog" CornerRadius="10" Background="#161618" Margin="0,6,0,0">
              <TextBox x:Name="TxtLog" Height="100" IsReadOnly="True" Background="Transparent" BorderThickness="0"
                       Foreground="#98989F" FontFamily="Cascadia Mono, Consolas" FontSize="11" Padding="10"
                       VerticalScrollBarVisibility="Auto" TextWrapping="Wrap"/>
            </Border>
          </StackPanel>
        </Border>
      </Grid>

      <!-- Premier lancement : connexion Discord obligatoire, puis dossiers FiveM et GTA V -->
      <Grid x:Name="Bienvenue" Grid.ColumnSpan="2" Visibility="Collapsed">
        <Rectangle>
          <Rectangle.Fill>
            <RadialGradientBrush Center="0.5,0.3" GradientOrigin="0.5,0.25" RadiusX="0.9" RadiusY="0.9">
              <GradientStop Color="#F52A2430" Offset="0"/>
              <GradientStop Color="#FC0E0E10" Offset="1"/>
            </RadialGradientBrush>
          </Rectangle.Fill>
        </Rectangle>
        <Border Width="540" Style="{StaticResource VerreFort}" CornerRadius="30" Padding="44,38" HorizontalAlignment="Center" VerticalAlignment="Center">
          <StackPanel>
            <Border x:Name="BienvenueLogo" Width="88" Height="88" CornerRadius="21" HorizontalAlignment="Center" Background="#232A3C"/>
            <TextBlock x:Name="BienvenueEtape" FontSize="11.5" FontWeight="Bold" Foreground="{StaticResource Accent}" HorizontalAlignment="Center" Margin="0,24,0,0"/>
            <TextBlock x:Name="BienvenueTitre" FontSize="28" FontWeight="Bold" Foreground="White" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,6,0,0"/>
            <TextBlock x:Name="BienvenueTexte" FontSize="14" Foreground="#B8FFFFFF" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" LineHeight="21" Margin="0,10,0,0"/>
            <StackPanel x:Name="EtapeDiscord" Margin="0,28,0,0">
              <Button x:Name="BtnBienvenueDiscord" Style="{StaticResource Pilule}" Background="#5865F2" HorizontalAlignment="Center" Padding="30,12" FontSize="15">
                <StackPanel Orientation="Horizontal">
                  <TextBlock Text="&#xE77B;" FontFamily="{StaticResource Icones}" Margin="0,0,10,0" VerticalAlignment="Center"/>
                  <TextBlock x:Name="TxtBtnBienvenue" Text="Se connecter avec Discord" VerticalAlignment="Center"/>
                </StackPanel>
              </Button>
              <TextBlock x:Name="TxtBienvenueStatut" FontSize="12" Foreground="#98989F" HorizontalAlignment="Center" TextAlignment="Center" TextWrapping="Wrap" Margin="0,14,0,0"/>
            </StackPanel>
            <StackPanel x:Name="EtapeDossiers" Margin="0,26,0,0" Visibility="Collapsed">
              <Border Style="{StaticResource Verre}" CornerRadius="14" Padding="16,12">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <TextBlock x:Name="TxtEtatFiveM" FontFamily="{StaticResource Icones}" FontSize="16" VerticalAlignment="Center" Margin="0,0,12,0"/>
                  <StackPanel Grid.Column="1" VerticalAlignment="Center">
                    <TextBlock Text="FiveM" FontSize="13.5" FontWeight="SemiBold" Foreground="White"/>
                    <TextBlock x:Name="TxtBienvenueFiveM" FontSize="11.5" Foreground="#98989F" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                  <Button x:Name="BtnBienvenueFiveM" Grid.Column="2" Style="{StaticResource Lien}" Content="Choisir…"/>
                </Grid>
              </Border>
              <Border Style="{StaticResource Verre}" CornerRadius="14" Padding="16,12" Margin="0,10,0,0">
                <Grid>
                  <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="Auto"/>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                  </Grid.ColumnDefinitions>
                  <TextBlock x:Name="TxtEtatGta" FontFamily="{StaticResource Icones}" FontSize="16" VerticalAlignment="Center" Margin="0,0,12,0"/>
                  <StackPanel Grid.Column="1" VerticalAlignment="Center">
                    <TextBlock Text="GTA V" FontSize="13.5" FontWeight="SemiBold" Foreground="White"/>
                    <TextBlock x:Name="TxtBienvenueGta" FontSize="11.5" Foreground="#98989F" TextTrimming="CharacterEllipsis"/>
                  </StackPanel>
                  <Button x:Name="BtnBienvenueGta" Grid.Column="2" Style="{StaticResource Lien}" Content="Choisir…"/>
                </Grid>
              </Border>
              <Button x:Name="BtnBienvenueContinuer" Style="{StaticResource Pilule}" Content="C'est parti" HorizontalAlignment="Center" Margin="0,26,0,0" Padding="36,11" FontSize="15"/>
            </StackPanel>
          </StackPanel>
        </Border>
      </Grid>

      <!-- Tutoriel (premier lancement) : voile avec un trou autour de l'élément expliqué -->
      <Grid x:Name="Tuto" Grid.ColumnSpan="2" Visibility="Collapsed">
        <Path x:Name="TutoMasque" Fill="#A8000000"/>
        <Border x:Name="TutoHalo" BorderBrush="{StaticResource Accent}" BorderThickness="2" CornerRadius="12"
                HorizontalAlignment="Left" VerticalAlignment="Top" IsHitTestVisible="False" Visibility="Collapsed">
          <Border.Effect>
            <DropShadowEffect BlurRadius="22" ShadowDepth="0" Opacity="0.35" Color="White"/>
          </Border.Effect>
        </Border>
        <Border x:Name="TutoCarte" Width="372" CornerRadius="20" BorderBrush="#2EFFFFFF" BorderThickness="1"
                Padding="24,22,22,20" HorizontalAlignment="Left" VerticalAlignment="Top">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
              <GradientStop Color="#F2303033" Offset="0"/>
              <GradientStop Color="#F2242426" Offset="1"/>
            </LinearGradientBrush>
          </Border.Background>
          <Border.Effect>
            <DropShadowEffect BlurRadius="50" ShadowDepth="14" Direction="270" Opacity="0.65" Color="Black"/>
          </Border.Effect>
          <StackPanel>
            <Border x:Name="TutoLogo" Width="68" Height="68" CornerRadius="16" HorizontalAlignment="Left" Margin="0,0,0,18" Background="#232A3C"/>
            <TextBlock x:Name="TutoEtape" FontSize="11.5" FontWeight="Bold" Foreground="{StaticResource Accent}"/>
            <TextBlock x:Name="TutoTitre" FontSize="21" FontWeight="Bold" Foreground="{StaticResource Texte}" TextWrapping="Wrap" Margin="0,4,0,0"/>
            <TextBlock x:Name="TutoTexte" FontSize="13.5" Foreground="#B8FFFFFF" TextWrapping="Wrap" Margin="0,8,0,0" LineHeight="20"/>
            <!-- Avancement du tour : une capsule qui se remplit -->
            <Grid x:Name="TutoPiste" Height="4" Margin="0,20,0,0">
              <Border CornerRadius="2" Background="#2EFFFFFF"/>
              <Border x:Name="TutoRemplissage" CornerRadius="2" Background="{StaticResource Accent}" HorizontalAlignment="Left" Width="0"/>
            </Grid>
            <Grid Margin="0,16,0,0">
              <Button x:Name="TutoPasser" Style="{StaticResource Lien}" Foreground="#98989F" Content="Passer le tour" HorizontalAlignment="Left" Margin="-6,0,0,0"/>
              <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
                <Button x:Name="TutoPrecedent" Style="{StaticResource Secondaire}" Content="Retour" FontSize="13" Padding="16,7"/>
                <Button x:Name="TutoSuivant" Style="{StaticResource Pilule}" Content="Suivant" FontSize="13" Padding="20,7" Margin="8,0,0,0"/>
              </StackPanel>
            </Grid>
          </StackPanel>
        </Border>
      </Grid>

      <!-- Alerte -->
      <Border x:Name="Voile" Grid.ColumnSpan="2" Background="#A6000000" Visibility="Collapsed">
        <Border Width="340" CornerRadius="14" Background="#161B2A" BorderBrush="#48484A" BorderThickness="1"
                HorizontalAlignment="Center" VerticalAlignment="Center" Padding="22,24,22,20">
          <Border.Effect>
            <DropShadowEffect BlurRadius="40" ShadowDepth="10" Direction="270" Opacity="0.6" Color="Black"/>
          </Border.Effect>
          <StackPanel>
            <Border x:Name="LogoAlerte" Width="60" Height="60" CornerRadius="14" HorizontalAlignment="Center" Background="#232A3C"/>
            <TextBlock x:Name="AlerteTitre" FontSize="15" FontWeight="Bold" Foreground="{StaticResource Texte}"
                       TextAlignment="Center" TextWrapping="Wrap" Margin="0,16,0,0"/>
            <TextBlock x:Name="AlerteMessage" FontSize="12.5" Foreground="{StaticResource Texte2}"
                       TextAlignment="Center" TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="18"/>
            <Grid Margin="0,20,0,0">
              <Grid.ColumnDefinitions>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="10"/>
                <ColumnDefinition Width="*"/>
              </Grid.ColumnDefinitions>
              <Button x:Name="AlerteNon" Grid.Column="0" Style="{StaticResource Secondaire}" Content="Annuler" Padding="10,8"/>
              <Button x:Name="AlerteOui" Grid.Column="2" Style="{StaticResource Pilule}" Content="OK" Padding="10,8"/>
            </Grid>
          </StackPanel>
        </Border>
      </Border>
    </Grid>
  </Border>
</Window>
'@

function New-ImageBrush([string]$Chemin, [int]$Largeur = 0) {
    if (-not $Chemin -or -not (Test-Path -LiteralPath $Chemin)) { return $null }
    # Image déjà décodée : réutilisée (changer de pack ne relit plus chaque image sur le disque)
    if (-not $Script:CacheImages) { $Script:CacheImages = @{} }
    $cle = "$Chemin|$Largeur|" + (Get-Item -LiteralPath $Chemin).LastWriteTimeUtc.Ticks
    if ($Script:CacheImages.ContainsKey($cle)) {
        $b = New-Object Windows.Media.ImageBrush($Script:CacheImages[$cle])
        $b.Stretch = 'UniformToFill'
        return $b
    }
    try {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit()
        $bi.CacheOption = 'OnLoad'
        # Décodage proportionnel à l'agrandissement de l'interface (1440p, 4K) pour garder des images nettes
        if ($Largeur -gt 0) { $bi.DecodePixelWidth = [int]($Largeur * $(if ($Script:EchelleImages) { $Script:EchelleImages } else { 1 })) }
        $bi.UriSource = New-Object Uri($Chemin)
        $bi.EndInit()
        $bi.Freeze()
        $Script:CacheImages[$cle] = $bi
        $b = New-Object Windows.Media.ImageBrush($bi)
        $b.Stretch = 'UniformToFill'
        return $b
    } catch { return $null }
}

function Get-ImageApercu([string]$Lien) {
    # Chemin local de l'image d'aperçu d'un pack (téléchargée et mise en cache)
    if (-not $Lien) { return $null }
    if ($Lien -notmatch '://') {
        # Image fournie avec l'application (ex. "images/california.png")
        $local = Join-Path $PSScriptRoot $Lien
        if (Test-Path -LiteralPath $local) { return $local }
        if (Test-Path -LiteralPath "$local.jpg") { return "$local.jpg" }   # version allégée embarquée par Construire-App.ps1
        return $null
    }
    try {
        $id = Get-DriveId $Lien
        $url = $Lien
        if ($id -and $Lien -match 'google\.com') { $url = "https://drive.usercontent.google.com/download?id=$id&export=download" }
        $cle = if ($id) { $id } else { [Math]::Abs($Lien.GetHashCode()).ToString() }
        $cache = Join-Path $env:TEMP ("PackGFX_apercu_$cle.img")
        if (-not (Test-Path -LiteralPath $cache)) {
            $wc = New-Object Net.WebClient
            $wc.Headers['User-Agent'] = 'Mozilla/5.0'
            $wc.DownloadFile($url, $cache)
        }
        return $cache
    } catch { return $null }
}

function New-Texte([string]$Texte, [double]$Taille = 13, [string]$Poids = 'Normal', [string]$Couleur = '#F5F5F7') {
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Texte
    $t.FontSize = $Taille
    $t.FontWeight = [Windows.FontWeights]::$Poids
    $t.Foreground = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString($Couleur))
    $t.TextTrimming = 'CharacterEllipsis'
    return $t
}

function New-Separateur {
    $s = New-Object Windows.Controls.Border
    $s.Height = 1
    $s.Margin = '16,0,0,0'
    $s.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#3A3A3C'))
    return $s
}

function New-Ligne([string]$Titre, [string]$Sous, $Droite) {
    # Ligne de carte façon Réglages iOS : titre + sous-titre à gauche, élément à droite
    $g = New-Object Windows.Controls.Grid
    $g.Margin = '16,10,12,10'
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = '*'
    $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = 'Auto'
    $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.VerticalAlignment = 'Center'
    $null = $sp.Children.Add((New-Texte $Titre 13 'SemiBold'))
    if ($Sous) {
        $t2 = New-Texte $Sous 12 'Normal' '#98989F'
        $t2.Margin = '0,2,0,0'
        $null = $sp.Children.Add($t2)
    }
    $null = $g.Children.Add($sp)
    if ($Droite) {
        [Windows.Controls.Grid]::SetColumn($Droite, 1)
        $Droite.VerticalAlignment = 'Center'
        $null = $g.Children.Add($Droite)
    }
    return $g
}

function Show-Alerte([string]$Titre, [string]$Message, [bool]$Question = $false, [string]$Oui = 'OK', [string]$Non = 'Annuler') {
    $C = $Script:C
    $C.AlerteTitre.Text = $Titre
    $C.AlerteMessage.Text = $Message
    $C.AlerteOui.Content = $Oui
    $C.AlerteNon.Content = $Non
    if ($Question) {
        $C.AlerteNon.Visibility = 'Visible'
        [Windows.Controls.Grid]::SetColumn($C.AlerteOui, 2)
        [Windows.Controls.Grid]::SetColumnSpan($C.AlerteOui, 1)
    } else {
        $C.AlerteNon.Visibility = 'Collapsed'
        [Windows.Controls.Grid]::SetColumn($C.AlerteOui, 0)
        [Windows.Controls.Grid]::SetColumnSpan($C.AlerteOui, 3)
    }
    $C.Voile.Visibility = 'Visible'
    if (-not $Script:Fenetre.IsVisible) { return $true }
    $Script:ReponseAlerte = $false
    $Script:CadreAlerte = New-Object Windows.Threading.DispatcherFrame
    [Windows.Threading.Dispatcher]::PushFrame($Script:CadreAlerte)
    $C.Voile.Visibility = 'Collapsed'
    return $Script:ReponseAlerte
}

# ---- Navigation

function Show-Page([string]$Nom) {
    $C = $Script:C
    if ($Nom -eq 'PageComposer' -and $Script:ComposerBientot) { $Nom = 'PageBientot' }
    foreach ($p in 'PageAccueil', 'PageCatalogue', 'PageComposer', 'PageBientot', 'PagePack', 'PageImport', 'PageParametres', 'PageCommu') {
        $C[$p].Visibility = if ($p -eq $Nom) { 'Visible' } else { 'Collapsed' }
    }
    $C[$Nom].ScrollToTop()
    Start-Apparition $C[$Nom]
    # Couleur du pack sur sa page et sur « À la une », couleur 7734 ailleurs
    if ($Nom -notin 'PagePack', 'PageAccueil') { Set-Accent $null }
    switch ($Nom) {
        'PageAccueil'     { Update-PageAccueil }
        'PageCatalogue'   { Update-Affiches }
        'PageParametres'  { Update-PageParametres }
        'PageCommu'       { Update-PageCommu }
        'PageComposer'    { Update-PageComposer }
        'PageBientot'     { Update-PageBientot }
    }
}

function Select-Outil([string]$Page) {
    if ($Page -eq 'PageComposer' -and -not $Script:CreateurActif) { return }
    $i = [array]::IndexOf(@($Script:Outils | ForEach-Object { $_.Page }), $Page)
    if ($i -lt 0) { $Script:C.ListePacks.SelectedIndex = -1; Show-Page $Page; return }
    # Déjà sélectionné (ex. retour depuis la page d'un pack) : on affiche quand même la page
    if ($Script:C.ListeOutils.SelectedIndex -eq $i) { $Script:C.ListePacks.SelectedIndex = -1; Show-Page $Page; return }
    $Script:C.ListeOutils.SelectedIndex = $i
}

# ---- Barre latérale et page pack

function Update-Installe {
    $C = $Script:C
    $couches = @(Get-Couches $Script:CheminFiveM)
    if (-not $Script:CheminFiveM) {
        $C.TxtInstalle.Text = 'FiveM introuvable'
        $C.TxtInstalleDate.Text = 'Indiquez le dossier dans la page du pack'
    } elseif ($couches.Count -eq 0) {
        $C.TxtInstalle.Text = 'Graphismes d''origine'
        $C.TxtInstalleDate.Text = 'Aucun pack installé'
    } elseif ($couches[-1].Etat.type -eq 'vanilla') {
        $C.TxtInstalle.Text = 'Jeu vanilla'
        $C.TxtInstalleDate.Text = "Sans pack graphique  ·  depuis le $($couches[-1].Etat.date)"
    } else {
        $packs = @($couches | Where-Object { $_.Etat.type -eq 'pack' -or $_.Etat.type -eq 'recette' })
        $majs = @($couches | Where-Object { $_.Etat.type -eq 'maj' })
        $propre = @($couches | Where-Object { $_.Etat.type -eq 'nettoyage' }).Count -gt 0
        $base = if ($packs.Count -gt 0) { $e = $packs[-1].Etat; if ($e.version) { "$($e.nom) $($e.version)" } else { $e.nom } }
                elseif ($propre) { 'Base propre' } else { 'Graphismes d''origine' }
        $C.TxtInstalle.Text = $base
        $C.TxtInstalleDate.Text = if ($majs.Count -gt 0) {
            '+ {0} mise{1} à jour  ·  {2}' -f $majs.Count, $(if ($majs.Count -gt 1) { 's' } else { '' }), $couches[-1].Etat.date
        } elseif ($packs.Count -eq 0) { 'Aucun pack installé' }
        else { "Depuis le $($couches[-1].Etat.date)" }
    }
    Update-LignePropre
    $C.TxtChemin.Text = if ($Script:CheminFiveM) { $Script:CheminFiveM } else { 'Introuvable : cliquez sur Modifier…' }
    $gtaAff = Find-CheminGta $Script:CheminFiveM
    $C.TxtCheminGta.Text = if ($gtaAff) { $gtaAff } else { 'Introuvable : cliquez sur Modifier…' }

    $i = $Script:IndexPack
    if ($i -ge 0) {
        $p = $Script:Packs[$i]
        $enCours = $Script:Occupe -and $Script:PackEnCours -and $Script:PackEnCours.nom -eq $p.nom
        $etatPack = Get-EtatPack $p $couches
        # Téléchargement coupé (réseau, appli fermée) : il reprendra là où il s'est arrêté
        $partiel = if ($etatPack -ne 'ajour' -and -not $enCours) { Get-TelechargementInterrompu $p } else { 0L }
        $morceaux = @()
        if ($p.version) { $morceaux += "Version $($p.version)" }
        if ($partiel -gt 0) { $morceaux += "$(Format-Taille $partiel) déjà téléchargés" }
        elseif ($p.taille) { $morceaux += "$($p.taille) à télécharger" }
        $C.TxtVersion.Text = $morceaux -join '  ·  '
        Show-HistoriquePack $p
        if ($enCours) {
            # On revient sur le pack en cours d'installation pendant l'opération
            $C.BtnInstaller.Content = 'Installation…'
            $C.BtnInstaller.Background = $Script:BrosseAccent
            return
        }
        $C.BtnInstaller.Content = if ($partiel -gt 0) { 'Reprendre le téléchargement' } else {
            switch ($etatPack) {
                'ajour' { 'Installé  ✓' }
                'maj'   { 'Mettre à jour' }
                default { 'Installer' }
            }
        }
        # Gris quand il n'y a rien à faire (comme « Ouvrir » sur l'App Store), couleur de la marque sinon
        if ($etatPack -eq 'ajour') {
            $C.BtnInstaller.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#3A3A3C'))
        } else {
            # Lié à la couleur d'accent : suit la transition de couleur du pack
            $C.BtnInstaller.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, 'Accent')
        }
    }
}

function Update-LignePropre {
    # Option "Installation propre" : visible seulement s'il y a d'anciens fichiers à mettre de côté
    $C = $Script:C
    $Script:NbANettoyer = 0
    if (-not $Script:CheminFiveM) { $C.LignePropre.Visibility = 'Collapsed'; return }
    if (Test-BasePropre $Script:CheminFiveM) {
        $C.LignePropre.Visibility = 'Collapsed'   # installation propre obligatoire : rien à afficher
        $C.ChkPropre.Visibility = 'Collapsed'
        $C.TxtPropre.Text = 'Base propre active'
        $C.TxtPropreSous.Text = 'Vos anciens mods, ReShade et ENB sont mis de côté. « Tout restaurer » dans Paramètres les remet en place.'
        return
    }
    $contenu = Get-ContenuANettoyer $Script:CheminFiveM (Find-CheminGta $Script:CheminFiveM)
    $suivis = @(Get-Couches $Script:CheminFiveM).Count -gt 0
    if ($contenu.Count -eq 0) { $C.LignePropre.Visibility = 'Collapsed'; return }
    $Script:NbANettoyer = $contenu.Count
    $C.LignePropre.Visibility = 'Collapsed'   # installation propre obligatoire : rien à afficher
    $C.ChkPropre.Visibility = 'Visible'
    $C.TxtPropre.Text = 'Installation propre (recommandé)'
    $nbMods = @($contenu | Where-Object { $_ -like 'mods\*' }).Count
    $nbEnb = @($contenu | Where-Object { $_ -like '@gta\*' }).Count
    $detail = if ($suivis) { 'vos anciens mods, ReShade et ENB' }
              else { '{0} mod{1}, le ReShade et {2} fichier{3} ENB déjà présents' -f $nbMods, $(if ($nbMods -gt 1) { 's' } else { '' }), $nbEnb, $(if ($nbEnb -gt 1) { 's' } else { '' }) }
    $C.TxtPropreSous.Text = "Met de côté $detail avant d'installer, pour éviter les mélanges. Rien n'est supprimé."
}

function Split-NomPack([string]$Nom) {
    # « Miami [ BUG QuantV ] » : nom « Miami » + étiquette « BUG QuantV » affichée en pastille
    $etiquette = ''
    if ($Nom -match '^(.*?)\s*\[\s*([^\]]+?)\s*\]\s*(.*)$') {
        $etiquette = $Matches[2]
        $Nom = ($Matches[1] + ' ' + $Matches[3]).Trim()
    }
    return [pscustomobject]@{ Nom = $Nom; Etiquette = $etiquette }
}

function Set-Hero([string]$Chemin) {
    # Affiche le visuel en entier (quel que soit son format) sur un fond flou du même visuel
    $C = $Script:C
    $net = New-ImageBrush $Chemin 900
    if (-not $net) { return $false }
    $net.Stretch = 'Uniform'
    $fond = New-ImageBrush $Chemin 300
    $C.HeroFond.Background = $fond
    $C.HeroCouverture.Background = $net
    $src = $net.ImageSource
    $ratio = if ($src.PixelHeight -gt 0) { $src.PixelWidth / $src.PixelHeight } else { 1 }
    # Pochette : 230 px de haut, et jamais plus large que 40 % de l'en-tête (visuels très larges)
    $h = 300
    $l = [Math]::Min($h * $ratio, [Math]::Max(180, $C.HeroGrille.ActualWidth * 0.4))
    if ($l -lt $h * $ratio) { $h = $l / $ratio }
    $C.HeroCouverture.Width = $l
    $C.HeroCouverture.Height = $h
    return $true
}

function Show-Pack([int]$Index) {
    $C = $Script:C
    if ($Index -lt 0) { return }
    $Script:IndexPack = $Index
    $p = $Script:Packs[$Index]
    $n = Split-NomPack ([string]$p.nom)
    $C.TxtNomPack.Text = $n.Nom
    $C.TxtKickerPack.Text = if ($p.perso) { 'PACK PERSO  ·  RIEN QUE POUR TOI' } elseif ($p.custom) { 'PACK CUSTOM' } else { 'PACK GRAPHIQUE FIVEM' }
    $C.TxtEtiquette.Text = $n.Etiquette
    $C.BadgeEtiquette.Visibility = if ($n.Etiquette) { 'Visible' } else { 'Collapsed' }
    $C.TxtDesc.Text = [string]$p.description
    $chemin = $null
    if ($p.image) { $chemin = Get-ImageApercu ([string]$p.image) }
    if (-not (Set-Hero $chemin)) { $null = Set-Hero $Script:FichierLogo }
    Set-Accent (Get-CouleurPack $p)
    Show-Performance $p
    Show-Comparateur $p
    Show-Galerie $p
    # En-tête Cinéma : la capture en jeu en grand (nette), sinon la couverture floutée
    $scene = $null
    foreach ($u in @($p.galerie | Where-Object { $_ })) { $scene = Get-ImageApercu ([string]$u); if ($scene) { break } }
    if ($scene) {
        $fond = New-ImageBrush $scene 1600
        if ($fond) { $C.HeroFond.Background = $fond; $C.HeroFond.Margin = New-Object Windows.Thickness(0); $C.HeroFond.Effect.Radius = 0 }
    } else { $C.HeroFond.Margin = New-Object Windows.Thickness(-90); $C.HeroFond.Effect.Radius = 70 }
    $C.BtnAvantApres.Visibility = $C.ZoneComparateur.Visibility
    Update-Installe
    Show-Avis $p
}

# ---- Avis des membres (stockés sur le serveur 7734)

function Format-Etoiles([double]$Note) {
    $plein = [int][Math]::Round($Note)
    return ([string][char]0x2605 * $plein) + ([string][char]0x2606 * (5 - $plein))
}

function Show-Avis($Pack) {
    $C = $Script:C
    $Script:AvisPack = $null
    if (-not $Script:Config.serveur -or -not [string]$Pack.id -or $Pack.perso) { $C.ZoneAvis.Visibility = 'Collapsed'; return }
    $Script:AvisPack = [string]$Pack.id
    $C.ZoneAvis.Visibility = 'Visible'
    $C.TxtAvisMoyenne.Text = '-'; $C.TxtAvisEtoiles.Text = ''; $C.TxtAvisNombre.Text = 'Chargement des avis…'
    $C.ListeAvis.Children.Clear()
    $C.TxtAvisTexte.Text = ''; $Script:NoteChoisie = 0; Update-EtoilesAvis
    # Lecture en arrière-plan : changer de pack reste instantané
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = '7734-PacksGFX'
    $Script:TacheAvis = @{ Pack = $Script:AvisPack; Tache = $wc.DownloadStringTaskAsync(([string]$Script:Config.serveur).TrimEnd('/') + '/avis?pack=' + [Uri]::EscapeDataString($Script:AvisPack)) }
    if (-not $Script:MinuteurAvis) {
        $Script:MinuteurAvis = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurAvis.Interval = [TimeSpan]::FromMilliseconds(150)
        $Script:MinuteurAvis.Add_Tick({
            $t = $Script:TacheAvis
            if (-not $t -or -not $t.Tache.IsCompleted) { return }
            $Script:TacheAvis = $null
            $Script:MinuteurAvis.Stop()
            if ($t.Pack -ne $Script:AvisPack) { return }   # l'utilisateur a changé de pack entre-temps
            if ($t.Tache.Status -eq 'RanToCompletion') { try { Show-ResultatAvis ($t.Tache.Result | ConvertFrom-Json) } catch { } }
            else { $Script:C.TxtAvisNombre.Text = 'Avis indisponibles pour le moment.' }
        })
    }
    $Script:MinuteurAvis.Start()
}

function Update-EtoilesAvis {
    # Cinq étoiles cliquables pour noter le pack
    $C = $Script:C
    $C.EtoilesAvis.Children.Clear()
    for ($i = 1; $i -le 5; $i++) {
        $b = New-Object Windows.Controls.Button
        $b.Style = $Script:Fenetre.FindResource('Lien')
        $b.Content = [string][char]$(if ($i -le $Script:NoteChoisie) { 0x2605 } else { 0x2606 })
        $b.FontSize = 24
        $b.Foreground = New-PinceauFige $(if ($i -le $Script:NoteChoisie) { '#FFD60A' } else { '#636366' })
        $b.Tag = $i
        $b.ToolTip = "$i / 5"
        $b.Add_Click({ param($s, $e) $Script:NoteChoisie = [int]$s.Tag; Update-EtoilesAvis })
        $null = $C.EtoilesAvis.Children.Add($b)
    }
}

function New-CarteAvis($Avis) {
    $carte = New-Object Windows.Controls.Border
    $carte.Style = $Script:Fenetre.FindResource('Verre')
    $carte.CornerRadius = New-Object Windows.CornerRadius(14)
    $carte.Padding = New-Object Windows.Thickness(16, 12, 16, 12)
    $carte.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
    $g = New-Object Windows.Controls.Grid
    foreach ($w in 'Auto', '*') { $cd = New-Object Windows.Controls.ColumnDefinition; $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($w); $g.ColumnDefinitions.Add($cd) }
    # Photo de profil Discord si elle est déjà en cache, sinon l'initiale (la photo est récupérée pour la prochaine fois)
    $rond = New-Object Windows.Controls.Border
    $rond.Width = 36; $rond.Height = 36; $rond.CornerRadius = New-Object Windows.CornerRadius(18); $rond.VerticalAlignment = 'Top'
    $rond.Background = New-PinceauFige '#5865F2'
    $photo = $null
    if ($Avis.av -and [string]$Avis.av -match '^[A-Za-z0-9_]+$' -and [string]$Avis.uid -match '^\d+$') {
        $url = "https://cdn.discordapp.com/avatars/$($Avis.uid)/$($Avis.av).png?size=64"
        $cache = Join-Path $env:TEMP ("PackGFX_apercu_" + [Math]::Abs($url.GetHashCode()).ToString() + ".img")
        if (Test-Path -LiteralPath $cache) { $photo = New-ImageBrush $cache 64 }
        else { try { $wc = New-Object Net.WebClient; $wc.Headers['User-Agent'] = 'Mozilla/5.0'; $null = $wc.DownloadFileTaskAsync($url, $cache) } catch { } }
    }
    if ($photo) { $rond.Background = $photo }
    else {
        $ini = New-Object Windows.Controls.TextBlock
        $ini.Text = if ($Avis.nom) { ([string]$Avis.nom).Substring(0, 1).ToUpper() } else { '?' }
        $ini.FontSize = 14; $ini.FontWeight = 'Bold'; $ini.Foreground = [Windows.Media.Brushes]::White
        $ini.HorizontalAlignment = 'Center'; $ini.VerticalAlignment = 'Center'
        $rond.Child = $ini
    }
    $droite = New-Object Windows.Controls.StackPanel
    $droite.Margin = New-Object Windows.Thickness(12, 0, 0, 0)
    [Windows.Controls.Grid]::SetColumn($droite, 1)
    $entete = New-Object Windows.Controls.TextBlock
    $r1 = New-Object Windows.Documents.Run([string]$Avis.nom); $r1.FontWeight = 'SemiBold'; $r1.Foreground = [Windows.Media.Brushes]::White
    $r2 = New-Object Windows.Documents.Run('   ' + (Format-Etoiles ([double]$Avis.note))); $r2.Foreground = New-PinceauFige '#FFD60A'
    $date = ([DateTimeOffset]::FromUnixTimeSeconds([long]$Avis.date)).LocalDateTime.ToString('dd/MM/yyyy')
    $r3 = New-Object Windows.Documents.Run("   $date"); $r3.Foreground = New-PinceauFige '#98989F'; $r3.FontSize = 11.5
    $entete.Inlines.Add($r1); $entete.Inlines.Add($r2); $entete.Inlines.Add($r3)
    $entete.FontSize = 13.5
    $null = $droite.Children.Add($entete)
    if ($Avis.texte) {
        $txt = New-Object Windows.Controls.TextBlock
        $txt.Text = [string]$Avis.texte; $txt.TextWrapping = 'Wrap'; $txt.FontSize = 13; $txt.LineHeight = 19
        $txt.Foreground = New-PinceauFige '#C8FFFFFF'; $txt.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
        $null = $droite.Children.Add($txt)
    }
    $null = $g.Children.Add($rond); $null = $g.Children.Add($droite)
    $carte.Child = $g
    return $carte
}

function Show-ResultatAvis($Donnees) {
    $C = $Script:C
    $n = [int]$Donnees.nombre
    if ($n -eq 0) {
        $C.TxtAvisMoyenne.Text = '-'
        $C.TxtAvisEtoiles.Text = Format-Etoiles 0
        $C.TxtAvisNombre.Text = 'Aucun avis pour l''instant'
    } else {
        $C.TxtAvisMoyenne.Text = ([double]$Donnees.moyenne).ToString('0.0', [Globalization.CultureInfo]'fr-FR')
        $C.TxtAvisEtoiles.Text = Format-Etoiles ([double]$Donnees.moyenne)
        $C.TxtAvisNombre.Text = if ($n -eq 1) { '1 avis' } else { "$n avis" }
    }
    # Formulaire : seulement pour les membres connectés ; leur avis existant est prérempli (modifiable)
    $s = Get-SessionDiscord
    $mien = if ($s) { @($Donnees.avis) | Where-Object { $_ -and [string]$_.uid -eq $s.Id } | Select-Object -First 1 } else { $null }
    $peut = [bool]$s -and $Script:Membre
    foreach ($el in $C.EtoilesAvis, $C.TxtAvisTexte, $C.BtnAvisPublier) { $el.IsEnabled = $peut }
    $C.TxtAvisInfo.Visibility = if ($peut) { 'Collapsed' } else { 'Visible' }
    $C.TxtAvisInfo.Text = if (-not $s) { 'Connecte-toi avec Discord pour donner ton avis.' } else { 'Les avis sont réservés aux membres du serveur Discord 7734.' }
    $C.TxtAvisFormTitre.Text = if ($mien) { 'Ton avis' } else { 'Donne ton avis' }
    $C.BtnAvisPublier.Content = if ($mien) { 'Modifier mon avis' } else { 'Publier mon avis' }
    $C.BtnAvisSupprimer.Visibility = if ($mien) { 'Visible' } else { 'Collapsed' }
    $Script:NoteChoisie = if ($mien) { [int]$mien.note } else { 0 }
    $C.TxtAvisTexte.Text = if ($mien) { [string]$mien.texte } else { '' }
    Update-EtoilesAvis
    $C.ListeAvis.Children.Clear()
    foreach ($a in @($Donnees.avis | Where-Object { $_ } | Select-Object -First 30)) { $null = $C.ListeAvis.Children.Add((New-CarteAvis $a)) }
}

function Send-Avis([string]$Methode) {
    $C = $Script:C
    if (-not $Script:AvisPack) { return }
    if ($Methode -eq 'POST' -and $Script:NoteChoisie -lt 1) { $null = Show-Alerte 'Choisis une note' 'Clique sur les étoiles pour noter le pack de 1 à 5.'; return }
    $corps = if ($Methode -eq 'POST') { @{ note = $Script:NoteChoisie; texte = $C.TxtAvisTexte.Text.Trim() } } else { $null }
    try {
        $r = Invoke-ServeurRequete $Methode ('/avis?pack=' + [Uri]::EscapeDataString($Script:AvisPack)) $corps
    } catch { $null = Show-Alerte 'Avis non envoyé' 'Le serveur ne répond pas. Réessaie dans un moment.'; return }
    switch ($r.Statut) {
        200 { Show-ResultatAvis $r.Donnees }
        401 { Disconnect-Discord; Update-ListePacks; $null = Show-Alerte 'Reconnexion nécessaire' 'Ta session a expiré : reconnecte-toi avec Discord.' }
        403 { $Script:Membre = $false; Update-CarteCompte; $null = Show-Alerte 'Réservé aux membres' 'Les avis sont réservés aux membres du serveur Discord 7734.' }
        default { $null = Show-Alerte 'Avis non envoyé' 'Le serveur a refusé cet avis. Réessaie dans un moment.' }
    }
}

# ---- Page import

function Select-FichierMaj([string]$Chemin) {
    $C = $Script:C
    $ext = [IO.Path]::GetExtension($Chemin).ToLower()
    if ($ext -notin '.zip', '.rar', '.7z') {
        $null = Show-Alerte 'Format non pris en charge' 'Choisissez un fichier .zip (ou .rar / .7z si 7-Zip est installé).'
        return
    }
    $Script:FichierMaj = $Chemin
    $taille = Format-Taille (Get-Item -LiteralPath $Chemin).Length
    $C.TxtDepot.Text = [IO.Path]::GetFileName($Chemin)
    $C.BtnChoisirFichier.Content = 'Changer de fichier…'
    $C.BtnInstallerMaj.IsEnabled = $true

    $Script:InfosQuantV = $null
    try { $Script:InfosQuantV = Get-InfosQuantV $Chemin } catch { }
    if ($Script:InfosQuantV) {
        $C.TxtDepotSous.Text = "$taille  ·  QuantV FiveM détecté"
        $C.ZoneDepot.Height = 170
        Initialize-OptionsQuantV $Script:InfosQuantV
        $C.ZoneQuantV.Visibility = 'Visible'
        $C.BtnInstallerMaj.Content = 'Installer QuantV'
        Set-EtapeQuantV 2
        $C.TxtNoteImport.Text = if ($Script:CheminFiveM -and (Test-EnbPlugins $Script:CheminFiveM)) {
            'ENB détecté : il est gardé. Annulable depuis Paramètres.'
        } else {
            'L''ancien ReShade est mis de côté. Annulable depuis Paramètres.'
        }
    } else {
        $C.TxtDepotSous.Text = "$taille  ·  prêt à installer"
        $C.ZoneQuantV.Visibility = 'Collapsed'
        $C.BtnInstallerMaj.Content = 'Installer'
        Set-EtapeQuantV 3
        $C.TxtNoteImport.Text = 'Installée par-dessus ce qui est en place. Annulable depuis Paramètres.'
    }
}

function New-Interrupteur([bool]$Coche) {
    $cb = New-Object Windows.Controls.CheckBox
    $cb.Style = $Script:Fenetre.FindResource('Interrupteur')
    $cb.IsChecked = $Coche
    return $cb
}

function New-Segments([string]$Groupe, $Choix, [int]$Defaut) {
    # Contrôle segmenté iOS ; $Choix = liste de @(libellé, valeur). Renvoie @{ Piste ; Radios }
    $piste = New-Object Windows.Controls.Border
    $piste.CornerRadius = 8; $piste.Padding = 2
    $piste.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#3A3A3C'))
    $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'; $piste.Child = $sp
    $radios = @(); $k = 0
    foreach ($c in $Choix) {
        $rb = New-Object Windows.Controls.RadioButton
        $rb.Style = $Script:Fenetre.FindResource('Segment')
        $rb.GroupName = $Groupe; $rb.Content = $c[0]; $rb.Tag = $c[1]
        $rb.IsChecked = ($k -eq $Defaut)
        $null = $sp.Children.Add($rb); $radios += $rb; $k++
    }
    return @{ Piste = $piste; Radios = $radios }
}

function Initialize-OptionsQuantV($Infos) {
    $C = $Script:C
    $liste = $C.ListeOptionsQuantV
    $liste.Children.Clear()
    $Script:CtlQuantV = @{ Variante = $null; Options = @(); Preset = $null; Cache = $null }
    $premier = $true

    if ($Infos.Variantes.Count -gt 1) {
        # Variante par défaut en premier (présélectionnée)
        $choix = @()
        foreach ($v in ($Infos.Variantes | Sort-Object { -not $_.Defaut })) {
            $choix += , @($(if ($v.Ancienne) { 'Ancienne (GTX 1000)' } elseif ($v.Defaut) { 'Récente (par défaut)' } else { $v.Dossier }), $v.Dossier)
        }
        # Détection de la carte graphique pour présélectionner la bonne version de Part2
        if (-not $Script:CarteGPU) { $Script:CarteGPU = Get-CarteGraphique }
        $indexDefaut = 0
        $sous = 'Choix du ReShade (Part2). Dans le doute : Récente.'
        if ($Script:CarteGPU) {
            $ancienne = Test-CarteAncienne $Script:CarteGPU
            if ($ancienne) {
                for ($k = 0; $k -lt $choix.Count; $k++) {
                    if (@($Infos.Variantes | Where-Object { $_.Dossier -eq $choix[$k][1] -and $_.Ancienne }).Count -gt 0) { $indexDefaut = $k }
                }
            }
            $nomCourt = $Script:CarteGPU -replace '^(NVIDIA|AMD|Intel\(R\))\s+', ''
            $sous = "Détectée : $nomCourt  →  $(if ($ancienne) { 'Ancienne' } else { 'Récente' })"
        }
        $seg = New-Segments 'qv_variante' $choix $indexDefaut
        $Script:CtlQuantV.Variante = $seg.Radios
        $null = $liste.Children.Add((New-Ligne 'Carte graphique' $sous $seg.Piste))
        $premier = $false
    }
    foreach ($o in $Infos.Options) {
        if (-not $premier) { $null = $liste.Children.Add((New-Separateur)) }
        $premier = $false
        $cb = New-Interrupteur $false
        $cb.Tag = $o.Dossier
        $Script:CtlQuantV.Options += $cb
        $null = $liste.Children.Add((New-Ligne $o.Nom $o.Desc $cb))
    }
    if ($Infos.Presets.Count -gt 0) {
        if (-not $premier) { $null = $liste.Children.Add((New-Separateur)) }
        $premier = $false
        $choix = @(, @('QuantV', ''))
        foreach ($p in $Infos.Presets) { $choix += , @($p.Nom, $p.Dossier) }
        $seg = New-Segments 'qv_preset' $choix 0
        $Script:CtlQuantV.Preset = $seg.Radios
        $null = $liste.Children.Add((New-Ligne 'Rendu visuel' 'Preset ReShade, à choisir aussi dans le menu ReShade en jeu' $seg.Piste))
    }
    if (-not $premier) { $null = $liste.Children.Add((New-Separateur)) }
    $cb = New-Interrupteur $true
    $Script:CtlQuantV.Cache = $cb
    $null = $liste.Children.Add((New-Ligne 'Vider le cache après' 'Recommandé par QuantV après chaque mise à jour' $cb))
}

function Get-ChoixQuantV {
    $c = $Script:CtlQuantV
    $variante = $null
    if ($c.Variante) { $variante = [string](@($c.Variante | Where-Object { $_.IsChecked })[0].Tag) }
    elseif ($Script:InfosQuantV.Variantes.Count -eq 1) { $variante = $Script:InfosQuantV.Variantes[0].Dossier }
    $preset = $null
    if ($c.Preset) { $t = [string](@($c.Preset | Where-Object { $_.IsChecked })[0].Tag); if ($t) { $preset = $t } }
    return @{
        Variante = $variante
        Options  = @($c.Options | Where-Object { $_.IsChecked } | ForEach-Object { [string]$_.Tag })
        Preset   = $preset
        Cache    = [bool]$c.Cache.IsChecked
        GarderEnb = $true   # l'ENB des packs est toujours conservé
    }
}

function Set-EtapeQuantV([int]$Etape) {
    $C = $Script:C
    for ($n = 1; $n -le 3; $n++) {
        $b = $C["EtapeQ$n"]
        if (-not $b) { continue }
        if ($n -le $Etape) { $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Accent'); $b.Opacity = 1 }
        else { $b.Background = New-PinceauFige '#26FFFFFF'; $b.Opacity = 0.75 }
    }
}

function Reset-PageImport {
    $C = $Script:C
    Set-EtapeQuantV 1
    if ($C.FondImport -and -not $C.FondImport.Background) {
        $une = Get-PackALaUne
        $img = if ($une) { New-ImageBrush (Get-ImageScene $une) 900 } else { $null }
        if ($img) { $C.FondImport.Background = $img }
    }
    $Script:FichierMaj = $null
    $Script:InfosQuantV = $null
    if ($Script:EstAdmin) {
        # Windows bloque le glisser-déposer vers une application lancée en administrateur
        $C.TxtDepot.Text = 'Choisissez le .zip de la mise à jour QuantV'
        $C.TxtDepotSous.Text = 'Fichier .zip  ·  glisser-déposer indisponible en mode administrateur'
    } else {
        $C.TxtDepot.Text = 'Dépose le .zip ici'
        $C.TxtDepotSous.Text = 'ou clique sur le bouton'
    }
    $C.ZoneDepot.Height = 250
    $C.ZoneQuantV.Visibility = 'Collapsed'
    $C.BtnChoisirFichier.Content = 'Choisir un fichier…'
    $C.BtnInstallerMaj.Content = 'Installer'
    $C.BtnInstallerMaj.IsEnabled = $false
}

# ---- Page cache

function Update-PageCache {
    $C = $Script:C
    $C.ListeCache.Children.Clear()
    if (-not $Script:CheminFiveM) {
        $C.TxtCacheTotal.Text = 'Dossier FiveM introuvable.'
        $C.BtnViderCache.IsEnabled = $false
        return
    }
    $C.TxtCacheTotal.Text = 'Calcul de la taille…'
    Invoke-Rafraichir
    $total = 0L; $premier = $true
    foreach ($dc in $Script:DossiersCache) {   # attention : $c et $C sont la même variable en PowerShell
        $t = Get-TailleDossier ([IO.Path]::Combine($Script:CheminFiveM, 'data', $dc.Nom))
        $total += $t
        if (-not $premier) { $null = $C.ListeCache.Children.Add((New-Separateur)) }
        $premier = $false
        $null = $C.ListeCache.Children.Add((New-Ligne $dc.Libelle $null (New-Texte (Format-Taille $t) 13 'SemiBold' '#98989F')))
    }
    $C.TxtCacheTotal.Text = "Total : $(Format-Taille $total) à libérer"
    $C.BtnViderCache.IsEnabled = $total -gt 0
}

# ---- Page sauvegardes

function Update-PageSauvegardes {
    $C = $Script:C
    $C.ListeCouches.Children.Clear()
    $couches = @(Get-Couches $Script:CheminFiveM)
    $styleLien = $Script:Fenetre.FindResource('Lien')
    # Du plus récent au plus ancien : chaque installation est un point où revenir, la plus récente est l'état actuel
    for ($i = $couches.Count - 1; $i -ge 0; $i--) {
        $e = $couches[$i].Etat
        $type = switch ($e.type) { 'maj' { 'Mise à jour' } 'nettoyage' { 'Mis de côté (installation propre)' } 'vanilla' { 'Jeu vanilla (graphismes mis de côté)' } 'recette' { 'Pack créé' } default { 'Pack' } }
        $nb = @($e.ajoutes | Where-Object { $_ }).Count + @($e.remplaces | Where-Object { $_ }).Count
        $titre = if ($e.version) { "$($e.nom) $($e.version)" } else { [string]$e.nom }
        if ($i -eq $couches.Count - 1) { $droite = New-Texte 'Actuel' 12 'SemiBold' '#98989F' }
        else {
            $droite = New-Object Windows.Controls.Button
            $droite.Style = $styleLien; $droite.Content = 'Revenir ici'; $droite.Tag = $couches.Count - 1 - $i
            $droite.Add_Click({ param($s, $ev) Restore-PointCouche ([int]$s.Tag) })
        }
        if ($i -ne $couches.Count - 1) { $null = $C.ListeCouches.Children.Add((New-Separateur)) }
        $null = $C.ListeCouches.Children.Add((New-Ligne $titre "$type  ·  le $($e.date)  ·  $nb fichiers" $droite))
    }
    # Point de départ : le jeu tel qu'il était avant l'appli
    if ($couches.Count -gt 0) {
        $null = $C.ListeCouches.Children.Add((New-Separateur))
        $droite = New-Object Windows.Controls.Button
        $droite.Style = $styleLien; $droite.Content = 'Revenir ici'; $droite.Foreground = New-PinceauFige '#FF453A'; $droite.Tag = $couches.Count
        $droite.Add_Click({ param($s, $ev) Restore-PointCouche ([int]$s.Tag) })
    } else { $droite = New-Texte 'Actuel' 12 'SemiBold' '#98989F' }
    $null = $C.ListeCouches.Children.Add((New-Ligne 'Graphismes d''origine' $null $droite))
    $C.BtnAnnulerDerniere.IsEnabled = $couches.Count -gt 0
    $C.BtnToutRestaurer.IsEnabled = $couches.Count -gt 0
    $vanilla = $couches.Count -gt 0 -and $couches[-1].Etat.type -eq 'vanilla'
    $C.BtnVanilla.IsEnabled = [bool]$Script:CheminFiveM -and -not $vanilla
    $C.BtnVanilla.Content = if ($vanilla) { 'Déjà en vanilla' } else { 'Passer en vanilla' }
    $C.BtnAnnulerDerniere.Content = if ($vanilla) { 'Quitter le vanilla (remettre mes graphismes)' } else { 'Annuler la dernière installation' }

    $s = @(Get-SauvegardesReglages)
    if ($s.Count -eq 0) {
        $C.TxtSauvRegl2.Text = 'Aucune sauvegarde'
        $C.TxtSauvRegl2.Text = 'Réglages graphiques : aucune sauvegarde'
        $C.TxtSauvRegl2Sous.Text = ''
    } else {
        $C.TxtSauvRegl2.Text = 'Réglages graphiques : ' + $(if ($s.Count -eq 1) { '1 sauvegarde' } else { "$($s.Count) sauvegardes" })
        $C.TxtSauvRegl2Sous.Text = 'La plus récente : ' + $s[0].LastWriteTime.ToString('dd/MM/yyyy HH:mm')
    }
    $C.TxtSauvRegl2Sous.Visibility = if ($C.TxtSauvRegl2Sous.Text) { 'Visible' } else { 'Collapsed' }
    $C.BtnRestaurerReglages.IsEnabled = $s.Count -gt 0

    # Packs gardés sur le PC
    $a = @(Get-ArchivesGardees)
    if ($a.Count -eq 0) {
        $C.TxtArchives.Text = 'Packs gardés sur ce PC : aucun'
        $C.TxtArchivesSous.Text = "Après une installation, le pack reste sur ton PC (les $($Script:MaxArchives) derniers) : y revenir se fait en quelques secondes, sans retélécharger."
    } else {
        $total = 0L; foreach ($f in $a) { $total += $f.Length }
        $noms = @($a | ForEach-Object { ($_.Name -split '__')[0] -replace '-', ' ' }) -join ', '
        $C.TxtArchives.Text = 'Packs gardés sur ce PC : ' + $(if ($a.Count -eq 1) { '1 pack' } else { "$($a.Count) packs" }) + "  ·  $(Format-Taille $total)"
        $C.TxtArchivesSous.Text = "$noms : réinstallables en quelques secondes, sans retélécharger."
    }
    $C.BtnViderArchives.IsEnabled = $a.Count -gt 0
}

function Update-PageParametres {
    $C = $Script:C
    Update-PageSauvegardes
    $p = Get-Parametres
    $Script:ChargementParam = $true
    $C.ChkNotifs.IsChecked = -not ($p -and $p.notifs_off)
    $Script:ChargementParam = $false
    $C.TxtVersionApp.Text = if ($Script:VersionApp) { "7734  ·  version $($Script:VersionApp)" } else { '7734' }
    Update-PageCache
}

function Restore-PointCouche([int]$Nombre) {
    # Retire les $Nombre dernières installations (point de restauration choisi dans Paramètres)
    $couches = @(Get-Couches $Script:CheminFiveM)
    if ($Nombre -le 0 -or $Nombre -gt $couches.Count) { return }
    if ($Nombre -eq $couches.Count) {
        $titre = 'Revenir aux graphismes d''origine ?'
        $msg = 'Tout ce que l''appli a installé est retiré, et tes fichiers d''origine sont remis en place.'
    } else {
        $cible = $couches[$couches.Count - 1 - $Nombre].Etat
        $titre = "Revenir à « $($cible.nom) » ?"
        $apres = @($couches | Select-Object -Last $Nombre | ForEach-Object { [string]$_.Etat.nom }) -join ', '
        $msg = "Ce qui a été installé après est retiré ($apres). Les fichiers sont remis exactement comme à ce moment-là."
    }
    if (-not (Show-Alerte $titre $msg $true 'Revenir ici')) { return }
    $Script:NombreARetirer = $Nombre
    Invoke-Operation $null 'Restauration…' {
        Assert-FiveMFerme
        Assert-CouchesModifiables $Script:CheminFiveM
        for ($k = 0; $k -lt $Script:NombreARetirer; $k++) { if (-not (Remove-DerniereCouche $Script:CheminFiveM)) { break } }
        Set-Progression 100 'Point de restauration remis en place.'
    }
}

# ---- Opérations

function Restart-EnAdmin {
    # Relance l'application avec élévation (fenêtre UAC de Windows), puis ferme celle-ci
    try {
        $exe = $env:PACKGFX_EXE
        if ($exe -and (Test-Path -LiteralPath $exe)) {
            Start-Process -FilePath $exe -Verb RunAs
        } else {
            Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`"")
        }
        $Script:Occupe = $false
        $Script:Fenetre.Close()
    } catch {
        $null = Show-Alerte 'Relance annulée' 'Sans le mode administrateur, les packs qui modifient le dossier de GTA V ne peuvent pas être installés.'
    }
}

function Invoke-Operation($Bouton, [string]$Libelle, [scriptblock]$Action) {
    $C = $Script:C
    # Une seule opération à la fois (deux installations en même temps abîmeraient les fichiers),
    # mais l'appli reste navigable pendant ce temps
    if ($Script:Occupe) {
        $null = Show-Alerte 'Une opération est en cours' "Attendez la fin de « $($Script:NomOperation) » (voir la carte en bas à gauche) avant d'en lancer une autre."
        return
    }
    $Script:Occupe = $true
    $Script:DemandeArret = $false; $Script:ArretPossible = $false
    $C.BtnArreter.Visibility = 'Collapsed'
    if (-not $Script:NomOperation) { $Script:NomOperation = $Libelle.TrimEnd('…') }
    $ancien = $null
    if ($Bouton) { $ancien = $Bouton.Content; $Bouton.Content = $Libelle }
    $C.Barre.Value = 0
    $C.TxtStatut.Text = 'Préparation…'
    $C.TxtEta.Text = ''
    $C.TxtProgTitre.Text = ($Libelle.TrimEnd('…') + ' en cours').ToUpper()
    $C.TxtProgNom.Text = $Script:NomOperation
    $C.CarteInstalle.Visibility = 'Collapsed'
    $C.CarteProgression.Visibility = 'Visible'
    Start-Apparition $C.CarteProgression
    try {
        & $Action
    } catch {
        $msg = $_.Exception.Message
        if ($msg -eq 'ARRET_DEMANDE') {
            Write-Journal 'Téléchargement arrêté à la demande. Rien n''a été installé.'
            $C.TxtStatut.Text = 'Téléchargement arrêté.'
            $null = Show-Alerte 'Téléchargement arrêté' 'Rien n''a été installé ni modifié dans ton jeu. Ce qui est déjà téléchargé est gardé sur ce PC : relance l''installation pour reprendre là où tu t''es arrêté.'
        } elseif ($msg -eq 'ADMIN_REQUIS') {
            Write-Journal 'Droits administrateur nécessaires pour modifier le dossier de GTA V.'
            $C.TxtStatut.Text = 'Autorisation nécessaire.'
            if (Show-Alerte 'Autorisation nécessaire' 'Ce pack modifie le dossier de GTA V, protégé par Windows. L''application doit être relancée en mode administrateur. Rien n''a été modifié.' $true 'Relancer') {
                Restart-EnAdmin
            }
        } else {
            Write-Journal "ERREUR : $msg"
            $C.TxtStatut.Text = 'Échec. Cliquez sur « Détails » pour plus d''infos.'
            $null = Show-Alerte 'Une erreur est survenue' $msg
        }
    } finally {
        $Script:Occupe = $false
        $Script:DemandeArret = $false; $Script:ArretPossible = $false
        $C.BtnArreter.Visibility = 'Collapsed'
        $Script:NomOperation = $null
        if ($Bouton) { $Bouton.Content = $ancien }
        $C.CarteProgression.Visibility = 'Collapsed'
        Update-Installe
        Update-EtatsPacks
        foreach ($p in @('PageParametres')) {
            if ($C[$p].Visibility -eq 'Visible') { Show-Page $p }
        }
        # Composer : état « Installé » des packs composés (sans remonter en haut de la page)
        if ($C.PageComposer.Visibility -eq 'Visible') { Update-PageComposer }
    }
}

# ---- Animations et couleur de chaque pack

function Start-Apparition($Element, [int]$DelaiMs = 0) {
    # Fondu + légère montée (style Apple)
    if (-not $Element) { return }
    $ease = New-Object Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'
    $t = New-Object Windows.Media.TranslateTransform(0, 14)
    $Element.RenderTransform = $t
    $Element.Opacity = 0
    $debut = [TimeSpan]::FromMilliseconds($DelaiMs)
    $a = New-Object Windows.Media.Animation.DoubleAnimation(0, 1, [TimeSpan]::FromMilliseconds(280)); $a.BeginTime = $debut; $a.EasingFunction = $ease
    $y = New-Object Windows.Media.Animation.DoubleAnimation(14, 0, [TimeSpan]::FromMilliseconds(320)); $y.BeginTime = $debut; $y.EasingFunction = $ease
    $Element.BeginAnimation([Windows.UIElement]::OpacityProperty, $a)
    $t.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $y)
}

function Get-CouleurDominante([string]$Chemin) {
    # Couleur vive la plus présente dans l'image, ajustée pour rester lisible avec du texte blanc
    if (-not $Chemin -or -not (Test-Path -LiteralPath $Chemin)) { return $null }
    if (-not $Script:CacheCouleurs) { $Script:CacheCouleurs = @{} }
    if ($Script:CacheCouleurs.ContainsKey($Chemin)) { return $Script:CacheCouleurs[$Chemin] }
    try {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.DecodePixelWidth = 40; $bi.UriSource = New-Object Uri($Chemin); $bi.EndInit()
        $img = New-Object Windows.Media.Imaging.FormatConvertedBitmap($bi, [Windows.Media.PixelFormats]::Bgra32, $null, 0)
        $w = $img.PixelWidth; $h = $img.PixelHeight; $pas = $w * 4
        $px = New-Object byte[] ($pas * $h)
        $img.CopyPixels($px, $pas, 0)
        $poids = New-Object double[] 12; $sr = New-Object double[] 12; $sg = New-Object double[] 12; $sb = New-Object double[] 12
        for ($i = 0; $i -lt $px.Length; $i += 4) {
            $b = $px[$i]; $g = $px[$i + 1]; $r = $px[$i + 2]
            $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b))
            if ($max -lt 60) { continue }
            $s = ($max - $min) / $max
            if ($s -lt 0.3) { continue }
            $d = [double]($max - $min)
            $teinte = if ($max -eq $r) { 60 * ((($g - $b) / $d) % 6) } elseif ($max -eq $g) { 60 * ((($b - $r) / $d) + 2) } else { 60 * ((($r - $g) / $d) + 4) }
            if ($teinte -lt 0) { $teinte += 360 }
            $k = [int][Math]::Floor($teinte / 30) % 12
            $wgt = $s * ($max / 255.0)
            $poids[$k] += $wgt; $sr[$k] += $r * $wgt; $sg[$k] += $g * $wgt; $sb[$k] += $b * $wgt
        }
        $best = -1; $bp = 0.0
        for ($k = 0; $k -lt 12; $k++) { if ($poids[$k] -gt $bp) { $bp = $poids[$k]; $best = $k } }
        if ($best -lt 0) { $Script:CacheCouleurs[$Chemin] = $null; return $null }
        $r = $sr[$best] / $bp; $g = $sg[$best] / $bp; $b = $sb[$best] / $bp
        # Saturation et luminosité ramenées dans une plage "bouton" (vif, texte blanc lisible)
        $max = [Math]::Max($r, [Math]::Max($g, $b)); $min = [Math]::Min($r, [Math]::Min($g, $b))
        $v = $max / 255.0; $s = if ($max -gt 0) { ($max - $min) / $max } else { 0 }
        $vCible = [Math]::Min(0.86, [Math]::Max(0.74, $v)); $sCible = [Math]::Max(0.62, $s)
        $f = { param($c) $n = if ($max -gt $min) { ($c - $min) / ($max - $min) } else { 0 }; [byte][Math]::Round(255 * $vCible * (1 - $sCible * (1 - $n))) }
        $col = [Windows.Media.Color]::FromRgb((& $f $r), (& $f $g), (& $f $b))
        # Trop clair pour du texte blanc (ex. vert des palmiers) : on assombrit jusqu'à une luminosité confortable
        for ($k = 0; $k -lt 12; $k++) {
            $lum = (0.2126 * $col.R + 0.7152 * $col.G + 0.0722 * $col.B) / 255
            if ($lum -le 0.5) { break }
            $col = [Windows.Media.Color]::FromRgb([byte]($col.R * 0.9), [byte]($col.G * 0.9), [byte]($col.B * 0.9))
        }
        $Script:CacheCouleurs[$Chemin] = $col
        return $col
    } catch { return $null }
}

function Set-BrosseAccent([Windows.Media.Color]$Couleur) {
    # Remplace la couleur d'accent partout (les éléments y sont liés en ressource dynamique)
    $b = New-Object Windows.Media.SolidColorBrush($Couleur); $b.Freeze()
    $Script:BrosseAccent = $b
    $Script:CouleurAffichee = $Couleur
    $Script:Fenetre.Resources['Accent'] = $b.PSObject.BaseObject
    # Teinte en haut de la page (dégradé vers le transparent)
    $g = New-Object Windows.Media.LinearGradientBrush
    $g.StartPoint = New-Object Windows.Point(0, 0); $g.EndPoint = New-Object Windows.Point(0, 1)
    $g.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.Color]::FromArgb(0x38, $Couleur.R, $Couleur.G, $Couleur.B), 0)))
    $g.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.Color]::FromArgb(0, $Couleur.R, $Couleur.G, $Couleur.B), 0.55)))
    $g.Freeze()
    if ($Script:C.TeinteHaut) { $Script:C.TeinteHaut.Background = $g.PSObject.BaseObject }
}

function Set-Accent($Couleur) {
    # Change la couleur d'accent de toute l'interface en douceur (0,45 s) : boutons, barre, badges, teinte du haut
    if ($null -eq $Couleur) { $Couleur = $Script:CouleurMarque }
    if ($Script:CouleurCourante -eq $Couleur) { return }
    $Script:CouleurCourante = $Couleur
    $Script:AnimDe = if ($Script:CouleurAffichee) { $Script:CouleurAffichee } else { $Script:CouleurMarque }
    $Script:AnimVers = $Couleur
    $Script:AnimChrono = [Diagnostics.Stopwatch]::StartNew()
    if (-not $Script:MinuteurCouleur) {
        $Script:MinuteurCouleur = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurCouleur.Interval = [TimeSpan]::FromMilliseconds(16)
        $Script:MinuteurCouleur.Add_Tick({
            $t = [Math]::Min(1.0, $Script:AnimChrono.Elapsed.TotalMilliseconds / 450.0)
            $e = if ($t -lt 0.5) { 4 * $t * $t * $t } else { 1 - [Math]::Pow(-2 * $t + 2, 3) / 2 }   # ease-in-out
            $de = $Script:AnimDe; $vers = $Script:AnimVers
            $c = [Windows.Media.Color]::FromRgb(
                [byte]($de.R + ($vers.R - $de.R) * $e), [byte]($de.G + ($vers.G - $de.G) * $e), [byte]($de.B + ($vers.B - $de.B) * $e))
            Set-BrosseAccent $c
            if ($t -ge 1) { $Script:MinuteurCouleur.Stop() }
        })
    }
    $Script:MinuteurCouleur.Start()
}

function Get-CouleurPack($Pack) {
    # Couleur choisie dans 7734 Studio, sinon couleur dominante de la couverture
    if ($Pack -and ([string]$Pack.couleur) -match '^#[0-9A-Fa-f]{6}$') {
        return [Windows.Media.ColorConverter]::ConvertFromString([string]$Pack.couleur)
    }
    $chemin = $null
    if ($Pack -and $Pack.image) { $chemin = Get-ImageApercu ([string]$Pack.image) }
    if (-not $chemin) { $chemin = $Script:FichierLogo }
    return Get-CouleurDominante $chemin
}

# ---- Galerie et performance

function Set-ImageGalerie([int]$Index) {
    $C = $Script:C
    $n = $Script:ImagesGalerie.Count
    if ($n -eq 0) { return }
    $Script:IndexGalerie = (($Index % $n) + $n) % $n
    $C.GalImage.Background = $Script:ImagesGalerie[$Script:IndexGalerie]
    $C.TxtGalCompte.Text = "$($Script:IndexGalerie + 1) / $n"
    $a = New-Object Windows.Media.Animation.DoubleAnimation(0.35, 1, [TimeSpan]::FromMilliseconds(260))
    $C.GalImage.BeginAnimation([Windows.UIElement]::OpacityProperty, $a)
    for ($i = 0; $i -lt $C.GalMiniatures.Children.Count; $i++) {
        $m = $C.GalMiniatures.Children[$i]
        $m.BorderBrush = if ($i -eq $Script:IndexGalerie) { $Script:BrosseAccent } else { [Windows.Media.Brushes]::Transparent }
        $m.Opacity = if ($i -eq $Script:IndexGalerie) { 1 } else { 0.6 }
    }
}

function Show-HistoriquePack($Pack) {
    # « Nouveautés » : une ligne par version ; celles que le joueur n'a pas encore sont marquées
    $C = $Script:C
    $C.ListeHistorique.Children.Clear()
    $h = Get-HistoriquePack $Pack
    if ($h.Count -eq 0) { $C.ZoneHistorique.Visibility = 'Collapsed'; return }
    $C.ZoneHistorique.Visibility = 'Visible'
    $nouvelles = @()
    $couches = @(); if ($Script:CheminFiveM) { $couches = @(Get-Couches $Script:CheminFiveM) }
    if ((Get-EtatPack $Pack $couches) -eq 'maj') { $nouvelles = @(Get-NouveautesDepuis $Pack (Get-VersionInstallee $Pack $couches) | ForEach-Object { [string]$_.version }) }
    $blanc = New-Object Windows.Media.SolidColorBrush([Windows.Media.Color]::FromArgb(0xE6, 255, 255, 255))
    $gris = New-Object Windows.Media.SolidColorBrush([Windows.Media.Color]::FromArgb(0x99, 255, 255, 255))
    $n = 0
    foreach ($e in $h) {
        $bloc = New-Object Windows.Controls.StackPanel
        if ($n -gt 0) { $bloc.Margin = New-Object Windows.Thickness(0, 16, 0, 0) }
        $tete = New-Object Windows.Controls.StackPanel
        $tete.Orientation = 'Horizontal'
        $t = New-Object Windows.Controls.TextBlock
        $t.Text = if ([string]$e.version) { "Version $($e.version)" } else { 'Version' }
        $t.FontSize = 15; $t.FontWeight = 'SemiBold'; $t.Foreground = [Windows.Media.Brushes]::White
        $null = $tete.Children.Add($t)
        if ($e.date) {
            $dt = New-Object Windows.Controls.TextBlock
            $dt.Text = '  ·  ' + (Format-DateHistorique ([string]$e.date))
            $dt.FontSize = 13; $dt.Foreground = $gris; $dt.VerticalAlignment = 'Center'
            $null = $tete.Children.Add($dt)
        }
        if ($nouvelles -contains [string]$e.version) {
            $badge = New-Object Windows.Controls.Border
            $badge.CornerRadius = New-Object Windows.CornerRadius(6)
            $badge.Padding = New-Object Windows.Thickness(7, 1, 7, 1)
            $badge.Margin = New-Object Windows.Thickness(10, 0, 0, 0)
            $badge.VerticalAlignment = 'Center'
            $badge.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Accent')
            $bt = New-Object Windows.Controls.TextBlock
            $bt.Text = 'NOUVEAU POUR TOI'; $bt.FontSize = 10.5; $bt.FontWeight = 'Bold'; $bt.Foreground = [Windows.Media.Brushes]::White
            $badge.Child = $bt
            $null = $tete.Children.Add($badge)
        }
        $null = $bloc.Children.Add($tete)
        $tx = New-Object Windows.Controls.TextBlock
        $tx.Text = ([string]$e.texte).Trim()
        $tx.FontSize = 14; $tx.Foreground = $blanc; $tx.TextWrapping = 'Wrap'; $tx.LineHeight = 21
        $tx.Margin = New-Object Windows.Thickness(0, 5, 0, 0)
        $null = $bloc.Children.Add($tx)
        $null = $C.ListeHistorique.Children.Add($bloc)
        $n++
    }
}

function Show-Galerie($Pack) {
    $C = $Script:C
    $Script:ImagesGalerie = New-Object Collections.ArrayList
    $C.GalMiniatures.Children.Clear()
    foreach ($url in @($Pack.galerie | Where-Object { $_ })) {
        $chemin = Get-ImageApercu ([string]$url)
        $b = if ($chemin) { New-ImageBrush $chemin 1400 } else { $null }
        if (-not $b) { continue }
        $null = $Script:ImagesGalerie.Add($b)
        $m = New-Object Windows.Controls.Border
        $m.Width = 92; $m.Height = 56; $m.CornerRadius = 8; $m.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
        $m.BorderThickness = 2; $m.Cursor = [Windows.Input.Cursors]::Hand
        $m.Background = New-ImageBrush $chemin 200
        $m.Tag = $Script:ImagesGalerie.Count - 1
        $m.Add_MouseLeftButtonDown({ param($s, $e) Set-ImageGalerie ([int]$s.Tag); $e.Handled = $true })
        if ($C.GalMiniatures.Children.Count -lt 7) { $null = $C.GalMiniatures.Children.Add($m) }
    }
    $C.ZoneGalerie.Visibility = if ($Script:ImagesGalerie.Count -gt 0) { 'Visible' } else { 'Collapsed' }
    $multi = $Script:ImagesGalerie.Count -gt 1
    foreach ($x in $C.GalPrec, $C.GalSuiv, $C.GalMiniatures) { $x.Visibility = if ($multi) { 'Visible' } else { 'Collapsed' } }
    if ($Script:ImagesGalerie.Count -gt 0) { Set-ImageGalerie 0 }
}

function Show-Performance($Pack) {
    # Badge Léger / Moyen / Lourd (réglé dans 7734 Studio) + avertissement si la carte graphique est ancienne
    $C = $Script:C
    $niveaux = @{
        leger = @('LÉGER EN FPS', '#30D158'); moyen = @('MOYEN EN FPS', '#FF9F0A'); lourd = @('LOURD EN FPS', '#FF453A')
    }
    $perf = ([string]$Pack.performance).ToLower()
    $C.AvertPerf.Visibility = 'Collapsed'
    if (-not $niveaux.ContainsKey($perf)) { $C.BadgePerf.Visibility = 'Collapsed'; return }
    $C.TxtPerf.Text = $niveaux[$perf][0]
    $C.BadgePerf.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString($niveaux[$perf][1]))
    $C.BadgePerf.Visibility = 'Visible'
    if (-not $Script:CarteGPU) { try { $Script:CarteGPU = Get-CarteGraphique } catch { } }
    if ($Script:CarteGPU -and ($perf -in 'lourd', 'moyen') -and (Test-CarteAncienne $Script:CarteGPU)) {
        $nom = $Script:CarteGPU -replace '^(NVIDIA|AMD|Intel\(R\))\s+', ''
        $C.TxtAvertPerf.Text = if ($perf -eq 'lourd') {
            "Ce pack est lourd : votre $nom risque d'avoir du mal (FPS en baisse). Le pack Opti est plus adapté."
        } else {
            "Ce pack demande un peu de puissance : sur votre $nom, baissez les ombres et les réflexions dans Paramètres graphiques si besoin."
        }
        $C.AvertPerf.Visibility = 'Visible'
    }
}

# ---- Page « À la une »

function ConvertTo-DateSortie([string]$Texte) {
    if (-not $Texte) { return $null }
    $formats = [string[]]@('dd/MM/yyyy HH:mm', 'dd/MM/yyyy', 'yyyy-MM-dd HH:mm', 'yyyy-MM-dd', 'yyyy-MM-ddTHH:mm', 'yyyy-MM-ddTHH:mm:ss')
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact($Texte.Trim(), $formats, [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return $d }
    return $null
}

function Get-PackALaUne {
    $nom = [string]$Script:Config.a_la_une.pack
    # Pack « à la une à sa sortie » (7734 Studio) : il prend la place dès qu'il sort,
    # sauf si un autre pack a été choisi à la main après sa sortie
    $auto = @($Script:Packs | Where-Object { -not (Test-PackCustom $_) -and $_.une_a_sortie -and (Get-DateSortieIso $_) } |
              Sort-Object @{ Expression = { (Get-DateSortieIso $_).UtcDateTime } } -Descending) | Select-Object -First 1
    if ($auto) {
        $manuel = $null
        $dm = [DateTimeOffset]::MinValue
        if ($Script:Config.a_la_une.date -and [DateTimeOffset]::TryParse([string]$Script:Config.a_la_une.date, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$dm)) { $manuel = $dm }
        if (-not $manuel -or (Get-DateSortieIso $auto) -gt $manuel) { return $auto }
    }
    $p = $Script:Packs | Where-Object { $_.nom -eq $nom -and -not (Test-PackCustom $_) } | Select-Object -First 1
    if (-not $p) { $p = $Script:Packs | Where-Object { -not (Test-PackCustom $_) } | Select-Object -First 1 }
    if (-not $p -and $Script:Packs.Count -gt 0) { $p = $Script:Packs[0] }
    return $p
}

function Update-Compteur {
    $C = $Script:C
    $d = $Script:DateProchain
    if (-not $d) { return }
    $reste = $d - (Get-Date)
    if ($reste.TotalSeconds -le 0) {
        $C.Compteur.Visibility = 'Collapsed'
        $C.TxtProchainDate.Text = 'Disponible très bientôt dans l''appli !'
        return
    }
    $C.Compteur.Visibility = 'Visible'
    $C.CptJ.Text = [string][Math]::Floor($reste.TotalDays)
    $C.CptH.Text = '{0:00}' -f $reste.Hours
    $C.CptM.Text = '{0:00}' -f $reste.Minutes
    $C.CptS.Text = '{0:00}' -f $reste.Seconds
}

# ---- Design Cinéma : affiches des packs (carrousel de l'accueil, page « Packs ») et pack mis en avant

function Get-ImageScene($Pack) {
    # Grande image d'un pack : première capture en jeu, sinon sa couverture
    foreach ($u in @($Pack.galerie | Where-Object { $_ })) { $ch = Get-ImageApercu ([string]$u); if ($ch) { return $ch } }
    if ($Pack.image) { $ch = Get-ImageApercu ([string]$Pack.image); if ($ch) { return $ch } }
    return $Script:FichierLogo
}

function Get-BadgeAffiche($Pack, $Couches) {
    if ($Pack.perso) { return 'PERSO' }
    if ((Get-EtatPack $Pack $Couches) -eq 'ajour') { return 'Installé' }
    if ((Get-TelechargementInterrompu $Pack) -gt 0) { return 'À reprendre' }
    $une = Get-PackALaUne
    if ($une -and $une.nom -eq $Pack.nom) { return 'Pack du mois' }
    return (Split-NomPack ([string]$Pack.nom)).Etiquette
}

function New-Affiche($Pack, [int]$Index, [double]$Largeur, [double]$Hauteur, [bool]$Choisie, $Couches) {
    $bloc = New-Object Windows.Controls.StackPanel
    $bloc.Width = $Largeur
    $bloc.Margin = New-Object Windows.Thickness(0, 0, 22, 22)
    $bloc.Cursor = 'Hand'
    $bloc.Tag = $Index
    $affiche = New-Object Windows.Controls.Border
    $affiche.Height = $Hauteur
    $affiche.CornerRadius = New-Object Windows.CornerRadius(18)
    $affiche.BorderThickness = New-Object Windows.Thickness(3)
    $affiche.BorderBrush = if ($Choisie) { [Windows.Media.Brushes]::White } else { New-PinceauFige '#1FFFFFFF' }
    $ch = if ($Pack.image) { Get-ImageApercu ([string]$Pack.image) } else { $null }
    if (-not $ch) { $ch = $Script:FichierLogo }
    $img = New-ImageBrush $ch 420
    if ($img) { $affiche.Background = $img }
    $badge = Get-BadgeAffiche $Pack $Couches
    if ($badge) {
        $pastille = New-Object Windows.Controls.Border
        $pastille.Style = $Script:Fenetre.FindResource('VerreFort')
        $pastille.Effect = $null
        $pastille.CornerRadius = New-Object Windows.CornerRadius(9)
        $pastille.Padding = New-Object Windows.Thickness(9, 3, 9, 4)
        $pastille.HorizontalAlignment = 'Left'; $pastille.VerticalAlignment = 'Bottom'
        $pastille.Margin = New-Object Windows.Thickness(10)
        $tb = New-Object Windows.Controls.TextBlock
        $tb.Text = $badge; $tb.FontSize = 11.5; $tb.FontWeight = 'Bold'
        $tb.Foreground = New-PinceauFige $(if ($badge -eq 'PERSO') { '#8EB4FF' } elseif ($badge -eq 'Installé' -or $badge -eq 'Pack du mois') { '#FFFFFF' } else { '#FFB340' })
        $pastille.Child = $tb
        $affiche.Child = $pastille
    }
    $nom = New-Object Windows.Controls.TextBlock
    $nom.Text = (Split-NomPack ([string]$Pack.nom)).Nom
    $nom.FontSize = 15; $nom.FontWeight = 'SemiBold'; $nom.Foreground = [Windows.Media.Brushes]::White
    $nom.TextTrimming = 'CharacterEllipsis'; $nom.Margin = New-Object Windows.Thickness(4, 10, 0, 0)
    $sous = New-Object Windows.Controls.TextBlock
    $sous.Text = @(@("Version $($Pack.version)", [string]$Pack.taille) | Where-Object { $_ -and $_ -ne 'Version ' }) -join '  ·  '
    $sous.FontSize = 12.5; $sous.Foreground = New-PinceauFige '#98989F'; $sous.Margin = New-Object Windows.Thickness(4, 2, 0, 0)
    foreach ($el in $affiche, $nom, $sous) { $null = $bloc.Children.Add($el) }
    return $bloc
}

function Update-Affiches {
    # Carrousel de la page « Packs »
    if (-not $Script:C -or -not $Script:C.ListePacksOfficiels) { return }
    if ($Script:C.PageCatalogue.Visibility -ne 'Visible') { return }
    Update-GrillePacks
}

function Update-GrillePacks {
    # « 7734 Packs » : tous mes packs d'un coup d'œil, l'état de chacun sur sa carte
    $C = $Script:C
    $C.ListePacksOfficiels.Children.Clear()
    $couches = @(Get-Couches $Script:CheminFiveM)
    $une = Get-PackALaUne
    for ($i = 0; $i -lt $Script:Packs.Count; $i++) {
        $p = $Script:Packs[$i]
        if (Test-PackCustom $p) { continue }
        $etat = switch (Get-EtatPack $p $couches) {
            'ajour' { 'Installé  ✓' }
            'maj'   { 'Mise à jour disponible' }
            default { if (Get-TelechargementInterrompu $p) { 'Téléchargement à reprendre' } else { '' } }
        }
        $kicker = if ($une -and [string]$une.nom -eq [string]$p.nom) { 'PACK DU MOIS' } else { 'PACK GRAPHIQUE' }
        if ($etat) { $kicker += "  ·  $etat" }
        $null = $C.ListePacksOfficiels.Children.Add((New-CartePackCustom $p $kicker $i '#FF7A93'))
    }
    $C.TxtAucunPack.Visibility = if ($C.ListePacksOfficiels.Children.Count -eq 0) { 'Visible' } else { 'Collapsed' }
}

# ---- Carrousel de la page « Packs » (modèle 9) : pack choisi au centre, voisins réduits et inclinés,
# fond flou de l'image du pack et couleur d'accent du pack

function Get-PlaceCarrousel([int]$Ecart, [double]$Largeur) {
    # Position cible d'une carte selon son écart avec le pack choisi (0 = centre)
    $a = [Math]::Abs($Ecart)
    $sens = [Math]::Sign($Ecart)
    $p = switch ($a) {
        0       { @{ L = 800; H = 450; Dx = 0;    Op = 1.0;  Inc = 0 } }
        1       { @{ L = 430; H = 320; Dx = 530;  Op = 0.6;  Inc = 5 } }
        2       { @{ L = 330; H = 246; Dx = 790;  Op = 0.3;  Inc = 7 } }
        default { @{ L = 260; H = 190; Dx = 1000; Op = 0.0;  Inc = 8 } }
    }
    return @{
        Gauche = $Largeur / 2 + $sens * $p.Dx - $p.L / 2
        Haut = (500 - $p.H) / 2
        Largeur = $p.L; Hauteur = $p.H; Opacite = $p.Op
        Inclinaison = -$sens * $p.Inc   # les voisins penchent vers le centre
        Z = 10 - [Math]::Min($a, 9)
    }
}

function New-CarteCarrousel($Pack, [int]$Index, $Couches) {
    $b = New-Object Windows.Controls.Border
    $b.CornerRadius = New-Object Windows.CornerRadius(22)
    $b.BorderThickness = New-Object Windows.Thickness(2)
    $b.BorderBrush = [Windows.Media.Brushes]::Transparent
    $b.Cursor = 'Hand'
    $b.Tag = $Index
    $img = New-ImageBrush (Get-ImageScene $Pack) 1000
    $b.Background = if ($img) { $img } else { New-PinceauFige '#121624' }
    $b.RenderTransformOrigin = New-Object Windows.Point(0.5, 0.5)
    $b.RenderTransform = New-Object Windows.Media.SkewTransform(0, 0)
    $badge = Get-BadgeAffiche $Pack $Couches
    if ($badge) {
        $pastille = New-Object Windows.Controls.Border
        $pastille.Style = $Script:Fenetre.FindResource('VerreFort')
        $pastille.Effect = $null
        $pastille.CornerRadius = New-Object Windows.CornerRadius(10)
        $pastille.Padding = New-Object Windows.Thickness(11, 4, 11, 5)
        $pastille.HorizontalAlignment = 'Left'; $pastille.VerticalAlignment = 'Top'
        $pastille.Margin = New-Object Windows.Thickness(16)
        $tb = New-Object Windows.Controls.TextBlock
        $tb.Text = $badge; $tb.FontSize = 12.5; $tb.FontWeight = 'Bold'
        $tb.Foreground = New-PinceauFige $(if ($badge -eq 'PERSO') { '#8EB4FF' } elseif ($badge -eq 'Installé' -or $badge -eq 'Pack du mois') { '#FFFFFF' } else { '#FFB340' })
        $pastille.Child = $tb
        $b.Child = $pastille
    }
    $b.Add_MouseLeftButtonUp({
        param($s, $e)
        $n = [int]$s.Tag
        if ($n -eq $Script:IndexCarrousel) { $Script:C.ListePacks.SelectedIndex = Get-PackCarrousel } else { Set-IndexCarrousel $n }
    })
    return $b
}

function Update-Carrousel($Couches = $null) {
    $C = $Script:C
    if (-not $C.CarScene) { return }
    if ($null -eq $Couches) { $Couches = @(Get-Couches $Script:CheminFiveM) }
    $C.CarScene.Children.Clear()
    $Script:CartesCarrousel = New-Object Collections.Generic.List[object]
    # Seulement mes packs : les packs perso du joueur sont dans « Vos packs »
    $Script:PacksCarrousel = @(for ($i = 0; $i -lt $Script:Packs.Count; $i++) { if (-not (Test-PackCustom $Script:Packs[$i])) { $i } })
    for ($k = 0; $k -lt $Script:PacksCarrousel.Count; $k++) {
        $carte = New-CarteCarrousel $Script:Packs[$Script:PacksCarrousel[$k]] $k $Couches
        $Script:CartesCarrousel.Add($carte)
        $null = $C.CarScene.Children.Add($carte)
    }
    if ($null -eq $Script:IndexCarrousel) { $k = [array]::IndexOf($Script:PacksCarrousel, [int]$Script:Vedette); $Script:IndexCarrousel = [Math]::Max(0, $k) }
    Set-IndexCarrousel $Script:IndexCarrousel -SansAnimation
}

function Set-ProprieteAnimee($Element, $Propriete, [double]$Valeur, [bool]$Animer) {
    if ($Animer) {
        $a = New-Object Windows.Media.Animation.DoubleAnimation($Valeur, [TimeSpan]::FromMilliseconds(420))
        $ease = New-Object Windows.Media.Animation.CubicEase; $ease.EasingMode = 'EaseOut'
        $a.EasingFunction = $ease
        $Element.BeginAnimation($Propriete, $a)
    } else {
        $Element.BeginAnimation($Propriete, $null)
        $Element.SetValue($Propriete, $Valeur)
    }
}

function Get-PackCarrousel {
    # Index (dans $Script:Packs) du pack au centre du carrousel, -1 s'il n'y en a pas
    $k = [int]$Script:IndexCarrousel
    if (-not $Script:PacksCarrousel -or $k -lt 0 -or $k -ge $Script:PacksCarrousel.Count) { return -1 }
    return [int]$Script:PacksCarrousel[$k]
}

function Set-IndexCarrousel([int]$Index, [switch]$SansAnimation) {
    $C = $Script:C
    $n = @($Script:PacksCarrousel).Count
    if ($n -eq 0 -or -not $Script:CartesCarrousel) { $C.CarInfo.Visibility = 'Collapsed'; return }
    $C.CarInfo.Visibility = 'Visible'
    $Index = [Math]::Max(0, [Math]::Min($n - 1, $Index))
    $Script:IndexCarrousel = $Index
    $p = $Script:Packs[$Script:PacksCarrousel[$Index]]
    $largeur = $C.CarScene.ActualWidth
    if ($largeur -le 0) { $largeur = $Script:Fenetre.ActualWidth }
    if ($largeur -le 0) { $largeur = 1636 }
    $couleur = Get-CouleurPack $p
    $animer = -not $SansAnimation
    for ($i = 0; $i -lt $Script:CartesCarrousel.Count; $i++) {
        $carte = $Script:CartesCarrousel[$i]
        $pl = Get-PlaceCarrousel ($i - $Index) $largeur
        Set-ProprieteAnimee $carte ([Windows.Controls.Canvas]::LeftProperty) $pl.Gauche $animer
        Set-ProprieteAnimee $carte ([Windows.Controls.Canvas]::TopProperty) $pl.Haut $animer
        Set-ProprieteAnimee $carte ([Windows.FrameworkElement]::WidthProperty) $pl.Largeur $animer
        Set-ProprieteAnimee $carte ([Windows.FrameworkElement]::HeightProperty) $pl.Hauteur $animer
        Set-ProprieteAnimee $carte ([Windows.UIElement]::OpacityProperty) $pl.Opacite $animer
        Set-ProprieteAnimee $carte.RenderTransform ([Windows.Media.SkewTransform]::AngleYProperty) $pl.Inclinaison $animer
        [Windows.Controls.Panel]::SetZIndex($carte, $pl.Z)
        $carte.IsHitTestVisible = $pl.Opacite -gt 0
        if ($i -eq $Index) {
            # Carte choisie : liseré et halo de la couleur du pack
            $carte.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent')
            $halo = New-Object Windows.Media.Effects.DropShadowEffect
            $halo.Color = $couleur; $halo.BlurRadius = 70; $halo.ShadowDepth = 0; $halo.Opacity = 0.7
            $carte.Effect = $halo
        } else {
            $carte.BorderBrush = New-PinceauFige '#1FFFFFFF'
            $ombre = New-Object Windows.Media.Effects.DropShadowEffect
            $ombre.Color = [Windows.Media.Colors]::Black; $ombre.BlurRadius = 40; $ombre.ShadowDepth = 10; $ombre.Direction = 270; $ombre.Opacity = 0.6
            $carte.Effect = $ombre
        }
    }
    # Textes sous le carrousel
    $C.CarSur.Text = "PACK GRAPHIQUE  ·  $($Index + 1) SUR $n"
    $C.CarNom.Text = (Split-NomPack ([string]$p.nom)).Nom
    $perf = switch ([string]$p.performance) { 'leger' { 'FPS léger' } 'moyen' { 'FPS moyen' } 'lourd' { 'FPS lourd' } }
    $C.CarMeta.Text = @(@($(if ($p.version) { "Version $($p.version)" }), [string]$p.taille, $perf) | Where-Object { $_ }) -join '   ·   '
    $etat = Get-EtatPack $p @(Get-Couches $Script:CheminFiveM)
    $C.CarInstaller.Content = switch ($etat) { 'ajour' { 'Installé  ✓' } 'maj' { 'Mettre à jour' } default { if ((Get-TelechargementInterrompu $p) -gt 0) { 'Reprendre' } else { 'Installer' } } }
    if ($etat -eq 'ajour') { $C.CarInstaller.Background = New-PinceauFige '#232A3C' }
    else { $C.CarInstaller.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, 'Accent') }
    $C.CarPrec.Visibility = if ($Index -gt 0) { 'Visible' } else { 'Hidden' }
    $C.CarSuiv.Visibility = if ($Index -lt $n - 1) { 'Visible' } else { 'Hidden' }
    # Points de position
    $C.CarPoints.Children.Clear()
    for ($i = 0; $i -lt $n; $i++) {
        $pt = New-Object Windows.Controls.Border
        $pt.Height = 8; $pt.CornerRadius = New-Object Windows.CornerRadius(4)
        $pt.Margin = New-Object Windows.Thickness(4, 0, 4, 0)
        if ($i -eq $Index) { $pt.Width = 30; $pt.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Accent') }
        else { $pt.Width = 8; $pt.Background = New-PinceauFige '#4DFFFFFF'; $pt.Cursor = 'Hand'; $pt.Tag = $i; $pt.Add_MouseLeftButtonUp({ param($s, $e) Set-IndexCarrousel ([int]$s.Tag) }) }
        $null = $C.CarPoints.Children.Add($pt)
    }
    # Fond flou et couleur de l'interface : ceux du pack choisi
    $fond = New-ImageBrush (Get-ImageScene $p) 700
    if ($fond) { $C.CarFond.Background = $fond }
    if ($C.PageCatalogue.Visibility -eq 'Visible') { Set-Accent $couleur }
    if ($animer) { Start-Apparition $C.CarInfo }
}

function Set-Vedette([int]$Index) {
    # Pack mis en avant en grand sur l'accueil (le pack du mois au départ, puis celui choisi dans le carrousel)
    $C = $Script:C
    if ($Index -lt 0 -or $Index -ge $Script:Packs.Count) { return }
    $Script:Vedette = $Index
    $p = $Script:Packs[$Index]
    $une = Get-PackALaUne
    $C.TxtMoisBadge.Text = if ($p.perso) { 'PACK PERSO  ·  RIEN QUE POUR TOI' }
                           elseif ($une -and $une.nom -eq $p.nom) { ($(if ($Script:Config.a_la_une.libelle) { [string]$Script:Config.a_la_une.libelle } else { 'Pack du mois' })).ToUpper() }
                           else { 'PACK GRAPHIQUE FIVEM' }
    $C.TxtMoisNom.Text = (Split-NomPack ([string]$p.nom)).Nom
    $C.TxtMoisDesc.Text = [string]$p.description
    $Script:MetaVedette = @(@($(if ($p.version) { "Version $($p.version)" }), [string]$p.taille, $(switch ([string]$p.performance) { 'leger' { 'Léger en FPS' } 'moyen' { 'Moyen en FPS' } 'lourd' { 'Lourd en FPS' } })) | Where-Object { $_ }) -join '  ·  '
    $C.TxtMoisMeta.Text = $Script:MetaVedette
    $img = New-ImageBrush (Get-ImageScene $p) 1600
    if ($img) { $C.MoisFond.Background = $img }
    $etat = Get-EtatPack $p @(Get-Couches $Script:CheminFiveM)
    $C.BtnMoisInstaller.Content = switch ($etat) { 'ajour' { 'Installé  ✓' } 'maj' { 'Mettre à jour' } default { 'Installer' } }
    if ($etat -eq 'ajour') { $C.BtnMoisInstaller.Background = New-PinceauFige '#3A3A3C' }
    else { $C.BtnMoisInstaller.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, 'Accent') }
    Set-Accent (Get-CouleurPack $p)
    Update-Affiches
    Start-Apparition $C.GrilleMois
    # Note des membres, lue en arrière-plan
    if ($Script:Config.serveur -and $p.id -and -not $p.perso) {
        $wc = New-Object Net.WebClient; $wc.Encoding = [Text.Encoding]::UTF8; $wc.Headers['User-Agent'] = '7734-PacksGFX'
        $Script:TacheVedette = @{ Index = $Index; Tache = $wc.DownloadStringTaskAsync(([string]$Script:Config.serveur).TrimEnd('/') + '/avis?pack=' + [Uri]::EscapeDataString([string]$p.id)) }
        if (-not $Script:MinuteurVedette) {
            $Script:MinuteurVedette = New-Object Windows.Threading.DispatcherTimer
            $Script:MinuteurVedette.Interval = [TimeSpan]::FromMilliseconds(150)
            $Script:MinuteurVedette.Add_Tick({
                $t = $Script:TacheVedette
                if (-not $t -or -not $t.Tache.IsCompleted) { return }
                $Script:TacheVedette = $null; $Script:MinuteurVedette.Stop()
                if ($t.Index -ne $Script:Vedette -or $t.Tache.Status -ne 'RanToCompletion') { return }
                try {
                    $d = $t.Tache.Result | ConvertFrom-Json
                    if ([int]$d.nombre -gt 0) {
                        $note = ([double]$d.moyenne).ToString('0.0', [Globalization.CultureInfo]'fr-FR')
                        $Script:C.TxtMoisMeta.Text = "$(Format-Etoiles ([double]$d.moyenne))  $note  ·  $($d.nombre) avis  ·  $($Script:MetaVedette)"
                    }
                } catch { }
            })
        }
        $Script:MinuteurVedette.Start()
    }
}

function Update-PageAccueil {
    $C = $Script:C
    $cfg = $Script:Config
    $p = Get-PackALaUne
    if ($p) { $C.TxtAccueilTitre.Text = if ($cfg.a_la_une.libelle) { [string]$cfg.a_la_une.libelle } else { 'Pack du mois' } }
    if ($null -eq $Script:Vedette -or $Script:Vedette -ge $Script:Packs.Count) { $Script:Vedette = if ($p) { [array]::IndexOf($Script:Packs, $p) } else { 0 } }
    if ($Script:Packs.Count -gt 0) { Set-Vedette ([int]$Script:Vedette) }

    # Prochain pack
    $pr = $cfg.prochain_pack
    $Script:DateProchain = if ($pr) { ConvertTo-DateSortie ([string]$pr.date) } else { $null }
    if ($pr -and ($pr.titre -or $Script:DateProchain)) {
        $C.CarteProchain.Visibility = 'Visible'
        $C.TxtProchainTitre.Text = if ($pr.titre) { [string]$pr.titre } else { 'Pack mystère' }
        $C.TxtProchainIndice.Text = [string]$pr.indice
        $teaser = if ($pr.teaser) { Get-ImageApercu ([string]$pr.teaser) } else { $null }
        $C.ProchainFond.Background = if ($teaser) { New-ImageBrush $teaser 200 } else { $null }
        $C.TxtProchainDate.Text = if ($Script:DateProchain) { 'Sortie le ' + $Script:DateProchain.ToString('dddd d MMMM à HH:mm', [Globalization.CultureInfo]'fr-FR') } else { '' }
        if ($Script:DateProchain) { Update-Compteur } else { $C.Compteur.Visibility = 'Collapsed' }
        $C.GrilleInfos.Margin = New-Object Windows.Thickness(64, 30, 64, 56)
    } else {
        $C.CarteProchain.Visibility = 'Collapsed'
        $C.GrilleInfos.Margin = New-Object Windows.Thickness(64, -40, 64, 56)
    }

    Update-ActusSondage
    Start-Apparition $C.CarteMois 0
    Start-Apparition $C.CarteProchain 90
    Start-Apparition $C.GrilleInfos 160
}

# ---- Comparateur avant / après

function Set-Comparateur([double]$Ratio) {
    $C = $Script:C
    $g = $C.Comparateur
    $w = $g.ActualWidth; $h = $g.ActualHeight
    $Script:RatioComp = [Math]::Max(0.0, [Math]::Min(1.0, $Ratio))
    if ($w -le 0) { return }
    $x = $w * $Script:RatioComp
    # L'image "après" n'est visible qu'à droite du trait
    $C.CompApres.Clip = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect($x, 0, [Math]::Max(0, $w - $x), $h)))
    $C.CompTrait.Margin = New-Object Windows.Thickness(($x - 1), 0, 0, 0)
    $C.CompPoignee.Margin = New-Object Windows.Thickness(($x - 19), 0, 0, 0)
}

function Get-Comparaisons($Pack) {
    # Plusieurs comparaisons (« comparaisons » dans packs.json), ou l'ancien couple avant / après seul
    $liste = New-Object Collections.ArrayList
    foreach ($c in @($Pack.comparaisons | Where-Object { $_ -and $_.avant -and $_.apres })) {
        $null = $liste.Add([pscustomobject]@{ Titre = [string]$c.titre; Avant = [string]$c.avant; Apres = [string]$c.apres })
    }
    if ($liste.Count -eq 0 -and $Pack.avant -and $Pack.apres) {
        $null = $liste.Add([pscustomobject]@{ Titre = ''; Avant = [string]$Pack.avant; Apres = [string]$Pack.apres })
    }
    for ($i = 0; $i -lt $liste.Count; $i++) { if (-not $liste[$i].Titre) { $liste[$i].Titre = "Scène $($i + 1)" } }
    return , $liste
}

function Set-ComparaisonActive([int]$Index) {
    $C = $Script:C
    $scene = $Script:Comparaisons[$Index]
    $a = Get-ImageApercu $scene.Avant; $p = Get-ImageApercu $scene.Apres
    $bA = if ($a) { New-ImageBrush $a 1400 } else { $null }
    $bP = if ($p) { New-ImageBrush $p 1400 } else { $null }
    if (-not ($bA -and $bP)) { return }
    $C.CompAvant.Background = $bA
    $C.CompApres.Background = $bP
    Set-Comparateur 0.5
    # Fondu au changement de scène
    $f = New-Object Windows.Media.Animation.DoubleAnimation(0.3, 1, [TimeSpan]::FromMilliseconds(260))
    $C.Comparateur.BeginAnimation([Windows.UIElement]::OpacityProperty, $f)
}

function Show-Comparateur($Pack) {
    $C = $Script:C
    $Script:Comparaisons = Get-Comparaisons $Pack
    $C.CompOnglets.Children.Clear()
    if ($Script:Comparaisons.Count -eq 0) { $C.ZoneComparateur.Visibility = 'Collapsed'; return }
    if ($Script:Comparaisons.Count -gt 1) {
        $style = $Script:Fenetre.FindResource('Segment')
        for ($i = 0; $i -lt $Script:Comparaisons.Count; $i++) {
            $rb = New-Object Windows.Controls.RadioButton
            $rb.Style = $style; $rb.GroupName = 'comparaison'; $rb.Content = $Script:Comparaisons[$i].Titre; $rb.Tag = $i
            $rb.FontSize = 12.5
            $rb.IsChecked = ($i -eq 0)
            $rb.Add_Checked({ param($s, $e) Set-ComparaisonActive ([int]$s.Tag) })
            $null = $C.CompOnglets.Children.Add($rb)
        }
        $C.CompPiste.Visibility = 'Visible'
    } else {
        $C.CompPiste.Visibility = 'Collapsed'
    }
    $C.ZoneComparateur.Visibility = 'Visible'
    Set-ComparaisonActive 0
}

# ---- Communauté : actualités, sondage, Discord

function Get-ActusVues {
    $p = Get-Parametres
    if ($p -and $p.actus_vues) { return @(([string]$p.actus_vues) -split ',') }
    return @()
}

function Get-MonVote($Sondage) {
    $p = Get-Parametres
    if ($p -and $Sondage -and $Sondage.id) {
        $prop = $p.PSObject.Properties["vote_$($Sondage.id)"]
        if ($prop) { return [string]$prop.Value }
    }
    return $null
}

function Test-SondageActif {
    $s = $Script:Config.sondage
    return [bool]($s -and $s.id -and $s.question -and @($s.options).Count -gt 0 -and $s.formulaire -and $s.entree)
}

function Update-BadgeCommu {
    # Point dans le menu (Accueil) : actualité pas encore lue ou sondage pas encore voté
    $vues = Get-ActusVues
    $nouveau = @($Script:Config.actus | Where-Object { $_ -and $_.id -and ($vues -notcontains [string]$_.id) }).Count -gt 0
    if (-not $nouveau -and (Test-SondageActif) -and -not (Get-MonVote $Script:Config.sondage)) { $nouveau = $true }
    $o = $Script:Outils | Where-Object { $_.Page -eq 'PageAccueil' }
    if ($o) {
        $o.Badge = if ($nouveau) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $Script:C.ListeOutils.Items.Refresh()
    }
}

function New-CarteActu($Actu, [bool]$Nouvelle) {
    $carte = New-Object Windows.Controls.Border
    $carte.CornerRadius = 12
    $carte.Padding = New-Object Windows.Thickness(18, 14, 18, 14)
    $carte.Margin = New-Object Windows.Thickness(0, 0, 0, 10)
    $carte.Style = $Script:Fenetre.FindResource('Verre')
    $carte.CornerRadius = 14
    $sp = New-Object Windows.Controls.StackPanel
    $haut = New-Object Windows.Controls.StackPanel; $haut.Orientation = 'Horizontal'
    if ($Actu.date) { $null = $haut.Children.Add((New-Texte ([string]$Actu.date) 11 'SemiBold' '#98989F')) }
    if ($Nouvelle) {
        $pill = New-Object Windows.Controls.Border
        $pill.CornerRadius = 8; $pill.Padding = New-Object Windows.Thickness(7, 1, 7, 1); $pill.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
        $pill.Background = $Script:BrosseAccent
        $pill.Child = New-Texte 'NOUVEAU' 10 'Bold' '#FFFFFF'
        $null = $haut.Children.Add($pill)
    }
    $null = $sp.Children.Add($haut)
    $titre = New-Texte ([string]$Actu.titre) 16 'Bold'
    $titre.TextWrapping = 'Wrap'; $titre.Margin = New-Object Windows.Thickness(0, 6, 0, 0)
    $null = $sp.Children.Add($titre)
    if ($Actu.texte) {
        $t = New-Texte ([string]$Actu.texte) 13 'Normal' '#98989F'
        $t.TextWrapping = 'Wrap'; $t.TextTrimming = 'None'; $t.LineHeight = 19; $t.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
        $null = $sp.Children.Add($t)
    }
    if ($Actu.lien) {
        $b = New-Object Windows.Controls.Button
        $b.Style = $Script:Fenetre.FindResource('Lien')
        $b.Content = 'En savoir plus'
        $b.Tag = [string]$Actu.lien
        $b.HorizontalAlignment = 'Left'
        $b.Margin = New-Object Windows.Thickness(-6, 6, 0, 0)
        $b.Add_Click({ param($s, $e) try { Start-Process ([string]$s.Tag) } catch { } })
        $null = $sp.Children.Add($b)
    }
    $carte.Child = $sp
    return $carte
}

function Show-ResultatsSondage($Sondage, [string]$MonVote) {
    $C = $Script:C
    $C.ListeChoix.Children.Clear()
    $C.BtnVoter.Visibility = 'Collapsed'
    $r = $null
    # Résultats lus en arrière-plan (gardés 1 min) : l'accueil s'affiche sans attendre la feuille Google
    $memo = $Script:ResultatsSondage
    if ($memo -and $memo.Id -eq [string]$Sondage.id) { $r = $memo.R }
    if (-not $memo -or $memo.Id -ne [string]$Sondage.id -or ((Get-Date) - $memo.Date).TotalSeconds -ge 60) { Start-LectureSondage $Sondage }
    if (-not $r -and $Script:TacheSondage) {
        $C.TxtSondageSous.Text = 'Merci pour ton vote ! Chargement des résultats…'
        $C.TxtSondageInfo.Text = ''
        return
    }
    if ($r -and $r.Total -gt 0) {
        $C.TxtSondageSous.Text = "Merci pour ton vote ! Résultats en direct  ·  $($r.Total) vote$(if ($r.Total -gt 1) { 's' })"
        foreach ($o in @($Sondage.options)) {
            $n = [int]$r.Compte[[string]$o]
            $pct = [int][Math]::Round(100.0 * $n / $r.Total)
            $ligne = New-Object Windows.Controls.StackPanel
            $ligne.Margin = New-Object Windows.Thickness(0, 0, 0, 12)
            $g = New-Object Windows.Controls.Grid
            $nom = New-Texte ([string]$o + $(if ([string]$o -eq $MonVote) { '   ·  ton vote' } else { '' })) 14 'SemiBold'
            $val = New-Texte "$pct %" 14 'SemiBold' '#98989F'; $val.HorizontalAlignment = 'Right'
            $null = $g.Children.Add($nom); $null = $g.Children.Add($val)
            $null = $ligne.Children.Add($g)
            # Barre de progression arrondie (largeur proportionnelle au nombre de votes)
            $barre = New-Object Windows.Controls.Grid
            $barre.Height = 8; $barre.Margin = New-Object Windows.Thickness(0, 6, 0, 0)
            $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength([Math]::Max(0.001, $n), 'Star')
            $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = New-Object Windows.GridLength([Math]::Max(0.001, $r.Total - $n), 'Star')
            $barre.ColumnDefinitions.Add($c1); $barre.ColumnDefinitions.Add($c2)
            $fond = New-Object Windows.Controls.Border; $fond.CornerRadius = 4
            $fond.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#3A3A3C'))
            [Windows.Controls.Grid]::SetColumnSpan($fond, 2)
            $plein = New-Object Windows.Controls.Border; $plein.CornerRadius = 4
            $plein.Background = if ([string]$o -eq $MonVote) { $Script:BrosseAccent } else { New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#8E8E93')) }
            $null = $barre.Children.Add($fond); if ($n -gt 0) { $null = $barre.Children.Add($plein) }
            $null = $ligne.Children.Add($barre)
            $null = $C.ListeChoix.Children.Add($ligne)
        }
        $C.TxtSondageInfo.Text = ''
    } else {
        $C.TxtSondageSous.Text = "Merci, ton vote pour « $MonVote » est bien enregistré !"
        $C.TxtSondageInfo.Text = 'Les résultats seront annoncés sur le Discord.'
    }
}

function Start-LectureSondage($Sondage) {
    if ($Script:TacheSondage -or -not $Sondage.resultats_csv) { return }
    $url = [string]$Sondage.resultats_csv
    $sep = if ($url.Contains('?')) { '&' } else { '?' }
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = '7734-PacksGFX'
    $Script:TacheSondage = @{ Sondage = $Sondage; Tache = $wc.DownloadStringTaskAsync($url + $sep + 't=' + [DateTime]::UtcNow.Ticks); Debut = Get-Date }
    if (-not $Script:MinuteurSondage) {
        $Script:MinuteurSondage = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurSondage.Interval = [TimeSpan]::FromMilliseconds(150)
        $Script:MinuteurSondage.Add_Tick({ Receive-LectureSondage })
    }
    $Script:MinuteurSondage.Start()
}

function Receive-LectureSondage {
    $t = $Script:TacheSondage
    if (-not $t) { $Script:MinuteurSondage.Stop(); return }
    $fini = $t.Tache.IsCompleted
    if (-not $fini -and ((Get-Date) - $t.Debut).TotalSeconds -lt 10) { return }
    $Script:MinuteurSondage.Stop()
    $Script:TacheSondage = $null
    $r = $null
    if ($fini -and -not $t.Tache.IsFaulted -and -not $t.Tache.IsCanceled) { try { $r = ConvertTo-ResultatsSondage $t.Tache.Result $t.Sondage } catch { } }
    $Script:ResultatsSondage = @{ Id = [string]$t.Sondage.id; R = $r; Date = Get-Date }
    # Toujours le même sondage et déjà voté : on affiche les résultats
    $s = $Script:Config.sondage
    if ($s -and [string]$s.id -eq [string]$t.Sondage.id) {
        $vote = Get-MonVote $s
        if ($vote) { Show-ResultatsSondage $s $vote }
    }
}

function Update-PageCommu {
    Update-PacksPersoCommu
    Update-ZoneCommande
    Start-ChargementVitrine
}

function Update-PageBientot {
    # Fond : image du pack à la une
    $p = Get-PackALaUne
    $Script:C.FondBientot.Background = if ($p) { New-ImageBrush (Get-ImageScene $p) 1600 } else { $null }
}

function Start-ChargementVitrine {
    # Vitrine des packs customs de tout le monde (route publique /vitrine : image et nom, jamais le lien), en arrière-plan
    if (-not $Script:Config.serveur -or $Script:TacheVitrine) { return }
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = '7734-PacksGFX'
    $Script:TacheVitrine = $wc.DownloadStringTaskAsync(([string]$Script:Config.serveur).TrimEnd('/') + '/vitrine')
    if (-not $Script:MinuteurVitrine) {
        $Script:MinuteurVitrine = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurVitrine.Interval = [TimeSpan]::FromMilliseconds(150)
        $Script:MinuteurVitrine.Add_Tick({
            $t = $Script:TacheVitrine
            if (-not $t -or -not $t.IsCompleted) { return }
            $Script:TacheVitrine = $null
            $Script:MinuteurVitrine.Stop()
            $liste = @()
            if ($t.Status -eq 'RanToCompletion') { try { $liste = @(($t.Result | ConvertFrom-Json).packs | Where-Object { $_ -and $_.nom }) } catch { } }
            $Script:Vitrine = $liste
            if ($Script:C.PageCommu.Visibility -eq 'Visible') { Update-PacksPersoCommu }
        })
    }
    $Script:MinuteurVitrine.Start()
}

function New-CartePackCustom($Pack, [string]$Kicker, $Index = $null, [string]$CouleurKicker = '#8EB4FF') {
    # Carte d'un pack custom dans « Vos packs ». Sans index : simple vitrine (pack fait pour un autre joueur)
    $carte = New-Object Windows.Controls.Border
    $carte.Width = 392; $carte.Height = 220
    $carte.CornerRadius = New-Object Windows.CornerRadius(16)
    $carte.Margin = New-Object Windows.Thickness(0, 0, 12, 12)
    $carte.BorderThickness = New-Object Windows.Thickness(1); $carte.BorderBrush = New-PinceauFige '#1FFFFFFF'
    $img = New-ImageBrush (Get-ImageScene $Pack) 800
    $carte.Background = if ($img) { $img } else { New-PinceauFige '#161B2A' }
    $g = New-Object Windows.Controls.Grid
    $voile = New-Object Windows.Shapes.Rectangle
    $deg = New-Object Windows.Media.LinearGradientBrush
    $deg.StartPoint = New-Object Windows.Point(0, 0); $deg.EndPoint = New-Object Windows.Point(0, 1)
    $deg.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.Color]::FromArgb(0, 5, 7, 13), 0.3)))
    $deg.GradientStops.Add((New-Object Windows.Media.GradientStop([Windows.Media.Color]::FromArgb(235, 5, 7, 13), 1)))
    $voile.Fill = $deg; $voile.RadiusX = 15; $voile.RadiusY = 15
    $null = $g.Children.Add($voile)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.VerticalAlignment = 'Bottom'; $sp.Margin = New-Object Windows.Thickness(18, 0, 18, 16)
    $null = $sp.Children.Add((New-Texte $Kicker 11 'Bold' $CouleurKicker))
    $nom = New-Texte ((Split-NomPack ([string]$Pack.nom)).Nom) 24 'Bold' '#FFFFFF'
    $nom.FontFamily = New-Object Windows.Media.FontFamily('Bahnschrift'); $nom.TextTrimming = 'CharacterEllipsis'
    $null = $sp.Children.Add($nom)
    $meta = @(@($(if ($Pack.version) { "Version $($Pack.version)" }), [string]$Pack.taille, $(if ($Pack.performance) { switch ([string]$Pack.performance) { 'leger' { 'FPS léger' } 'moyen' { 'FPS moyen' } 'lourd' { 'FPS lourd' } } })) | Where-Object { $_ }) -join '  ·  '
    if ($meta) { $null = $sp.Children.Add((New-Texte $meta 12 'Normal' '#C7C7CC')) }
    $null = $g.Children.Add($sp)
    $carte.Child = $g
    if ($null -ne $Index) {
        $carte.Cursor = 'Hand'; $carte.Tag = $Index
        $carte.Add_MouseLeftButtonUp({ param($s, $e) $Script:C.ListePacks.SelectedIndex = -1; $Script:C.ListePacks.SelectedIndex = [int]$s.Tag })
    }
    return $carte
}

function Update-PacksPersoCommu {
    # « Vos packs » : les packs customs. D'abord ceux que le joueur peut installer (ses packs perso et les packs
    # custom du catalogue), puis la vitrine des packs faits pour les autres joueurs (image seulement)
    $C = $Script:C
    $C.ListePacksPerso.Children.Clear()
    $couches = @(Get-Couches $Script:CheminFiveM)
    $vus = @{}
    for ($i = 0; $i -lt $Script:Packs.Count; $i++) {
        $p = $Script:Packs[$i]
        if (-not (Test-PackCustom $p)) { continue }
        $vus[[string]$p.nom] = $true
        $etat = switch (Get-EtatPack $p $couches) { 'ajour' { 'Installé  ✓' } 'maj' { 'Mise à jour disponible' } default { if ($p.perso) { 'Rien que pour toi' } else { 'Disponible' } } }
        $type = if ($p.perso) { 'PACK PERSO' } else { 'PACK CUSTOM' }
        $null = $C.ListePacksPerso.Children.Add((New-CartePackCustom $p "$type  ·  $etat" $i))
    }
    foreach ($v in @($Script:Vitrine)) {
        if (-not $v -or -not $v.nom -or $vus.ContainsKey([string]$v.nom)) { continue }
        $vus[[string]$v.nom] = $true
        $null = $C.ListePacksPerso.Children.Add((New-CartePackCustom $v 'PACK CUSTOM  ·  FAIT POUR UN JOUEUR'))
    }
    $vide = $C.ListePacksPerso.Children.Count -eq 0
    $C.TxtPacksCustom.Visibility = if ($vide) { 'Visible' } else { 'Collapsed' }
    $C.TxtPacksCustom.Text = if ($null -eq $Script:Vitrine -and $Script:Config.serveur) { 'Chargement des packs customs…' } else { 'Aucun pack custom pour le moment.' }
}

function Update-ActusSondage {
    # Accueil : sondage et actualités (les plus récentes en premier, dans l'ordre de packs.json)
    $C = $Script:C
    $cfg = $Script:Config
    if (Test-SondageActif) {
        $s = $cfg.sondage
        $C.ZoneSondage.Visibility = 'Visible'
        $C.TxtSondageQuestion.Text = [string]$s.question
        $monVote = Get-MonVote $s
        if ($monVote) {
            Show-ResultatsSondage $s $monVote
        } else {
            $C.TxtSondageSous.Text = 'Le vote est anonyme, une seule fois par personne.'
            $C.TxtSondageInfo.Text = ''
            $C.ListeChoix.Children.Clear()
            $style = $Script:Fenetre.FindResource('Choix')
            foreach ($o in @($s.options)) {
                $rb = New-Object Windows.Controls.RadioButton
                $rb.Style = $style; $rb.GroupName = 'sondage'; $rb.Content = [string]$o; $rb.Tag = [string]$o
                $rb.Add_Checked({ $Script:C.BtnVoter.IsEnabled = $true })
                $null = $C.ListeChoix.Children.Add($rb)
            }
            $C.BtnVoter.Visibility = 'Visible'; $C.BtnVoter.IsEnabled = $false; $C.BtnVoter.Content = 'Voter'
        }
        [Windows.Controls.Grid]::SetColumnSpan($C.ZoneActus, 1)
    } else {
        $C.ZoneSondage.Visibility = 'Collapsed'
        [Windows.Controls.Grid]::SetColumnSpan($C.ZoneActus, 3)
    }

    $C.ListeActus.Children.Clear()
    $actus = @($cfg.actus | Where-Object { $_ -and $_.titre })
    $vues = Get-ActusVues
    foreach ($a in $actus) { $null = $C.ListeActus.Children.Add((New-CarteActu $a ($vues -notcontains [string]$a.id))) }
    $C.TxtAucuneActu.Visibility = if ($actus.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    if ($actus.Count -gt 0) { try { Set-Parametre 'actus_vues' ((@($actus | ForEach-Object { [string]$_.id }) + $vues | Select-Object -Unique) -join ',') } catch { } }
    Update-BadgeCommu
}

# ---- Communauté : packs des joueurs

function Start-ChargementPacksJoueurs {
    # Lecture en arrière-plan (comme les avis) : la page s'affiche tout de suite
    $C = $Script:C
    if (-not $Script:Config.serveur) { $C.ListePacksJoueurs.Children.Clear(); $C.TxtPacksJoueurs.Text = 'Les packs des joueurs ne sont pas disponibles pour le moment.'; $C.TxtPacksJoueurs.Visibility = 'Visible'; return }
    $C.ZonePacksJoueurs.Visibility = 'Visible'
    $s = Get-SessionDiscord
    if (-not $s) {
        $C.ListePacksJoueurs.Children.Clear()
        $C.TxtPacksJoueurs.Text = 'Connecte-toi avec Discord pour voir les packs des autres joueurs et publier les tiens.'
        $C.TxtPacksJoueurs.Visibility = 'Visible'
        return
    }
    if (-not $Script:PacksJoueurs) { $C.TxtPacksJoueurs.Text = 'Chargement des packs des joueurs…'; $C.TxtPacksJoueurs.Visibility = 'Visible' }
    $wc = New-Object Net.WebClient
    $wc.Encoding = [Text.Encoding]::UTF8
    $wc.Headers['User-Agent'] = '7734-PacksGFX'
    $wc.Headers['Authorization'] = 'Bearer ' + $s.Jeton
    $Script:TachePacksJoueurs = $wc.DownloadStringTaskAsync(([string]$Script:Config.serveur).TrimEnd('/') + $Script:RouteCommunaute)
    if (-not $Script:MinuteurPacksJoueurs) {
        $Script:MinuteurPacksJoueurs = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurPacksJoueurs.Interval = [TimeSpan]::FromMilliseconds(150)
        $Script:MinuteurPacksJoueurs.Add_Tick({
            $t = $Script:TachePacksJoueurs
            if (-not $t -or -not $t.IsCompleted) { return }
            $Script:TachePacksJoueurs = $null
            $Script:MinuteurPacksJoueurs.Stop()
            if ($t.Status -eq 'RanToCompletion') {
                try {
                    $d = $t.Result | ConvertFrom-Json
                    if ($d.jeton) { Set-Parametre 'discord_jeton' ([string]$d.jeton) }
                    $Script:PacksJoueurs = @($d.packs | Where-Object { $_ -and $_.id })
                    Update-PacksJoueurs
                } catch { $Script:C.TxtPacksJoueurs.Text = 'Packs des joueurs indisponibles pour le moment.' }
                return
            }
            $statut = 0
            try { $statut = [int]$t.Exception.InnerException.Response.StatusCode } catch { }
            $Script:C.ListePacksJoueurs.Children.Clear()
            $Script:C.TxtPacksJoueurs.Visibility = 'Visible'
            $Script:C.TxtPacksJoueurs.Text = switch ($statut) {
                401 { 'Ta session Discord a expiré : reconnecte-toi pour voir les packs des joueurs.' }
                403 { 'Les packs des joueurs sont réservés aux membres du serveur Discord 7734.' }
                default { 'Packs des joueurs indisponibles pour le moment.' }
            }
        })
    }
    $Script:MinuteurPacksJoueurs.Start()
}

function Update-PacksJoueurs {
    $C = $Script:C
    $C.ListePacksJoueurs.Children.Clear()
    $liste = @($Script:PacksJoueurs)
    foreach ($p in $liste) { $null = $C.ListePacksJoueurs.Children.Add((New-CartePackJoueur $p)) }
    $C.TxtPacksJoueurs.Text = 'Aucun pack partagé pour l''instant. Crée le tien et clique sur « Publier » : tu seras le premier.'
    $C.TxtPacksJoueurs.Visibility = if ($liste.Count) { 'Collapsed' } else { 'Visible' }
}

function New-CartePackJoueur($Pack) {
    $res = Get-ResumeSelection @($Pack.elements)
    $mien = Get-PackCommuMien $Pack
    $carte = New-Object Windows.Controls.Border
    $carte.Style = $Script:Fenetre.FindResource('Verre')
    $carte.CornerRadius = New-Object Windows.CornerRadius(16)
    $carte.Padding = New-Object Windows.Thickness(18, 16, 18, 14)
    $carte.Margin = New-Object Windows.Thickness(0, 0, 12, 12)
    $carte.Width = 392
    $sp = New-Object Windows.Controls.StackPanel

    $titre = New-Texte ([string]$Pack.nom) 16 'Bold'
    $titre.TextTrimming = 'CharacterEllipsis'
    $null = $sp.Children.Add($titre)
    $auteur = if ($Pack.auteur -and $Pack.auteur.pseudo) { [string]$Pack.auteur.pseudo } else { 'un joueur' }
    $ligne = "par $auteur"
    if ($mien) { $ligne += '  ·  Ton pack' }
    $t = New-Texte $ligne 12 'Normal' '#98989F'
    $t.Margin = New-Object Windows.Thickness(0, 2, 0, 0)
    $null = $sp.Children.Add($t)
    if ($Pack.description) {
        $d = New-Texte ([string]$Pack.description) 12.5 'Normal' '#C7C7CC'
        $d.TextWrapping = 'Wrap'; $d.MaxHeight = 38; $d.TextTrimming = 'WordEllipsis'
        $d.Margin = New-Object Windows.Thickness(0, 8, 0, 0)
        $null = $sp.Children.Add($d)
    }
    $meta = @("$($res.Mods.Count) mod$(if ($res.Mods.Count -gt 1) { 's' })")
    if ($res.Taille) { $meta += $res.Taille }
    if ($res.Niveau) { $meta += 'FPS : ' + $Script:LibellesImpactMod[$res.Niveau] }
    $m = New-Texte ($meta -join '  ·  ') 12 'SemiBold' '#E5E5EA'
    $m.Margin = New-Object Windows.Thickness(0, 10, 0, 0)
    $null = $sp.Children.Add($m)
    $noms = @($res.Mods | Select-Object -First 4 | ForEach-Object { [string]$_.nom })
    if ($noms.Count) {
        $reste = $res.Mods.Count - $noms.Count
        $n = New-Texte (($noms -join ', ') + $(if ($reste -gt 0) { " et $reste autre$(if ($reste -gt 1) { 's' })" })) 12 'Normal' '#98989F'
        $n.TextWrapping = 'Wrap'
        $n.Margin = New-Object Windows.Thickness(0, 3, 0, 0)
        $null = $sp.Children.Add($n)
    }
    if ($res.Manquants.Count) {
        $x = New-Texte "$($res.Manquants.Count) mod(s) pas encore dans ton appli : mets-la à jour pour l'installer en entier." 12 'Normal' '#FFB340'
        $x.TextWrapping = 'Wrap'; $x.Margin = New-Object Windows.Thickness(0, 4, 0, 0)
        $null = $sp.Children.Add($x)
    }

    # Bas de carte : j'aime, installations, actions
    $bas = New-Object Windows.Controls.DockPanel
    $bas.Margin = New-Object Windows.Thickness(0, 14, 0, 0)
    $like = New-Object Windows.Controls.Button
    $like.Style = $Script:Fenetre.FindResource('Lien')
    $like.FontSize = 13
    $like.Content = "$([string][char]$(if ($Pack.aime) { 0x2665 } else { 0x2661 }))  $([int]$Pack.likes)"
    $like.Foreground = New-PinceauFige $(if ($Pack.aime) { '#FF375F' } else { '#C7C7CC' })
    $like.ToolTip = if ($Pack.aime) { 'Retirer mon j''aime' } else { 'J''aime' }
    $like.Margin = New-Object Windows.Thickness(-6, 0, 4, 0)
    $like.Tag = $Pack
    $like.Add_Click({ param($s, $e) Switch-LikeCommu $s.Tag })
    [Windows.Controls.DockPanel]::SetDock($like, 'Left')
    $null = $bas.Children.Add($like)
    $nbI = [int]$Pack.installations
    $inst = New-Texte "$nbI installation$(if ($nbI -gt 1) { 's' })" 12 'Normal' '#98989F'
    $inst.VerticalAlignment = 'Center'
    [Windows.Controls.DockPanel]::SetDock($inst, 'Left')
    $null = $bas.Children.Add($inst)

    $actions = New-Object Windows.Controls.StackPanel
    $actions.Orientation = 'Horizontal'; $actions.HorizontalAlignment = 'Right'
    $voir = New-Object Windows.Controls.Button
    $voir.Style = $Script:Fenetre.FindResource('Secondaire')
    $voir.Content = 'Modifier'
    $voir.ToolTip = 'Ouvrir ce pack dans « Créer votre pack » pour en faire ta version'
    $voir.Tag = $Pack
    $voir.Add_Click({ param($s, $e) Open-PackJoueurDansComposer $s.Tag })
    $null = $actions.Children.Add($voir)
    $copie = Get-RecetteDepuisSource ([string]$Pack.id)
    $etat = if ($copie) { Get-EtatRecette $copie @(Get-Couches $Script:CheminFiveM) } else { 'absent' }
    $ins = New-Object Windows.Controls.Button
    $ins.Style = $Script:Fenetre.FindResource('Pilule')
    $ins.Content = switch ($etat) { 'ajour' { 'Installé' } 'absent' { 'Installer' } default { 'Réinstaller' } }
    $ins.IsEnabled = $etat -ne 'ajour' -and $res.Mods.Count -gt 0
    $ins.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
    $ins.Tag = $Pack
    $ins.Add_Click({ param($s, $e) Start-InstallPackJoueur $s.Tag })
    $null = $actions.Children.Add($ins)
    $null = $bas.Children.Add($actions)
    $null = $sp.Children.Add($bas)
    $carte.Child = $sp
    return $carte
}

function Switch-LikeCommu($Pack) {
    try { $d = Set-LikeCommu ([string]$Pack.id) (-not $Pack.aime) }
    catch { $null = Show-Alerte 'J''aime non envoyé' $_.Exception.Message; return }
    foreach ($k in 'likes', 'installations', 'aime', 'installe') {
        if ($null -ne $d.$k) { $Pack | Add-Member -NotePropertyName $k -NotePropertyValue $d.$k -Force }
    }
    Update-PacksJoueurs
}

function Open-PackJoueurDansComposer($Pack) {
    $el = @($Pack.elements | Where-Object { Get-ModCatalogue $_ } | ForEach-Object { [string]$_ })
    if (@($Script:Composition.Selection).Count -gt 0 -and
        -not (Show-Alerte "Partir de « $($Pack.nom) » ?" 'Les mods cochés en ce moment seront remplacés par ceux de ce pack.' $true 'Continuer')) { return }
    $nom = [string]$Pack.nom
    if (-not (Get-PackCommuMien $Pack)) { $nom = ($nom + ' (ma version)') }
    if ($nom.Length -gt 60) { $nom = $nom.Substring(0, 60) }
    $Script:Composition = @{ Id = $null; Nom = $nom; Selection = $el; Base = '' }
    $Script:MessageConflit = ''
    Select-Outil 'PageComposer'
}

function Start-InstallPackJoueur($Pack) {
    try { $r = Save-RecetteDepuisCommu $Pack } catch { $null = Show-Alerte 'Installation impossible' $_.Exception.Message; return }
    Start-InstallRecette $r
    if ($Script:C.PageCommu.Visibility -eq 'Visible') { Start-ChargementPacksJoueurs }
}

function Invoke-PublicationRecette($Recette, [bool]$Public) {
    if ($Public) {
        $msg = 'Tous les membres du serveur Discord 7734 pourront le voir, l''installer et le liker dans Vos packs. Ton pseudo Discord sera affiché. Tu pourras le retirer quand tu veux.'
        if (-not (Show-Alerte "Publier « $($Recette.nom) » ?" $msg $true 'Publier')) { return }
    }
    try { $r = Publish-Recette $Recette $Public }
    catch { $null = Show-Alerte $(if ($Public) { 'Pack non publié' } else { 'Pack non retiré' }) $_.Exception.Message; return }
    $Script:PacksJoueurs = $null
    Update-PageComposer
    if ($Public) { $null = Show-Alerte 'C''est publié' "« $($r.nom) » est visible dans Vos packs. Si tu le modifies ici, la version publiée suit." }
    else { $null = Show-Alerte 'Retiré de Vos packs' "« $($r.nom) » est de nouveau privé. Ses j'aime et installations sont gardés si tu le republies." }
}

# ---- Composer mon pack : catalogue de mods à cocher, résumé en direct, packs composés enregistrés sur ce PC

$Script:CouleursImpact = @{ leger = '#30D158'; moyen = '#FF9F0A'; lourd = '#FF453A' }

function Reset-Composition {
    # Pack en cours de composition : Id = pack composé ouvert pour être modifié ($null = nouveau)
    # ReshadeImport / EnbImport : fichier importé par le joueur ; ...Actif : choisi à cette étape. Etape : écran affiché
    $Script:Composition = @{ Id = $null; Nom = ''; Selection = @(); Base = ''; ReshadeImport = ''; ReshadeActif = $false; EnbImport = ''; EnbActif = $false; Etape = 0 }
    $Script:MessageConflit = ''
    if ($Script:C -and $Script:C.TxtNomRecette) { $Script:C.TxtNomRecette.Text = '' }
}

function New-ImageMod($Mod) {
    $b = New-Object Windows.Controls.Border
    $b.Width = 128; $b.Height = 76
    $b.CornerRadius = New-Object Windows.CornerRadius(10)
    $b.VerticalAlignment = 'Top'
    $ch = if ($Mod.image) { Get-ImageApercu ([string]$Mod.image) } else { $null }
    $img = if ($ch) { New-ImageBrush $ch 256 } else { $null }
    if ($img) { $b.Background = $img; return $b }
    $b.Background = New-PinceauFige '#3A3A3C'
    $ic = New-Object Windows.Controls.TextBlock
    $ic.Text = [string][char]0xE7C3
    $ic.FontFamily = $Script:Fenetre.FindResource('Icones')
    $ic.FontSize = 22; $ic.Foreground = New-PinceauFige '#636366'
    $ic.HorizontalAlignment = 'Center'; $ic.VerticalAlignment = 'Center'
    $b.Child = $ic
    return $b
}

function Get-MetaMod($Mod) {
    $m = @()
    if ($Mod.taille) { $m += [string]$Mod.taille }
    if ($Script:LibellesImpactMod.ContainsKey([string]$Mod.impact)) { $m += 'FPS : ' + $Script:LibellesImpactMod[[string]$Mod.impact] }
    if ($Mod.version) { $m += "Version $($Mod.version)" }
    return $m -join '  ·  '
}

function Get-CleImport($Etape) {
    # Clés du pack en cours pour l'import de cette étape ('' si l'étape n'accepte pas d'import)
    switch ($Etape.Import) { 'reshade' { return 'Reshade' } 'enb' { return 'Enb' } }
    return ''
}

function Test-EtapeFaite($Etape) {
    # Un choix autre que le jeu de base
    $k = Get-CleImport $Etape
    if ($k -and $Script:Composition["$($k)Actif"]) { return $true }
    return [bool](Get-ChoixEtape $Script:Composition.Selection $Etape)
}

function Get-LibelleChoix($Etape) {
    $k = Get-CleImport $Etape
    if ($k -and $Script:Composition["$($k)Actif"]) { return 'Le mien : ' + (Get-NomImport ([string]$Script:Composition["$($k)Import"])) }
    $id = Get-ChoixEtape $Script:Composition.Selection $Etape
    if ($id) { return (Get-NomMod $id) }
    return 'Jeu de base'
}

function Set-EtapeCreateur([int]$Index) {
    $Script:Composition.Etape = [Math]::Max(0, [Math]::Min($Index, $Script:EtapesCreateur.Count))
    $Script:MessageConflit = ''
    Update-PageComposer
    $Script:C.PageComposer.ScrollToTop()
}

function New-CarteChoix([string]$Titre, [string]$Meta, [string]$Image, [string]$Icone, [bool]$Choisi, [string]$Tag) {
    # Carte d'un choix : image en haut, nom et infos en bas ; choisie = contour de la couleur 7734 et coche
    $carte = New-Object Windows.Controls.Border
    $carte.Width = 280; $carte.Height = 226
    $carte.CornerRadius = New-Object Windows.CornerRadius(16)
    $carte.Margin = New-Object Windows.Thickness(0, 0, 14, 14)
    $carte.Cursor = 'Hand'; $carte.Tag = $Tag
    $carte.BorderThickness = New-Object Windows.Thickness(2)
    if ($Choisi) { $carte.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') } else { $carte.BorderBrush = New-PinceauFige '#1FFFFFFF' }
    $carte.Background = New-PinceauFige '#121624'
    $g = New-Object Windows.Controls.Grid
    $r1 = New-Object Windows.Controls.RowDefinition; $r1.Height = New-Object Windows.GridLength(150)
    $r2 = New-Object Windows.Controls.RowDefinition; $r2.Height = New-Object Windows.GridLength(1, 'Star')
    $g.RowDefinitions.Add($r1); $g.RowDefinitions.Add($r2)
    $haut = New-Object Windows.Controls.Border
    $haut.CornerRadius = New-Object Windows.CornerRadius(14, 14, 0, 0)
    $ch = if ($Image) { Get-ImageApercu $Image } else { $null }
    $img = if ($ch) { New-ImageBrush $ch 560 } else { $null }
    if ($img) { $haut.Background = $img }
    else {
        $haut.Background = New-PinceauFige '#161B2A'
        $ic = New-Object Windows.Controls.TextBlock
        $ic.Text = $Icone; $ic.FontFamily = $Script:Fenetre.FindResource('Icones'); $ic.FontSize = 30
        $ic.Foreground = New-PinceauFige '#7D849A'; $ic.HorizontalAlignment = 'Center'; $ic.VerticalAlignment = 'Center'
        $haut.Child = $ic
    }
    $null = $g.Children.Add($haut)
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = New-Object Windows.Thickness(16, 12, 16, 10); $sp.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetRow($sp, 1)
    $nom = New-Texte $Titre 15 'SemiBold' '#FFFFFF'; $nom.TextTrimming = 'CharacterEllipsis'
    $null = $sp.Children.Add($nom)
    if ($Meta) { $m = New-Texte $Meta 12 'Normal' '#A3A9BD'; $m.TextTrimming = 'CharacterEllipsis'; $m.Margin = New-Object Windows.Thickness(0, 3, 0, 0); $null = $sp.Children.Add($m) }
    $null = $g.Children.Add($sp)
    if ($Choisi) {
        $coche = New-Object Windows.Controls.Border
        $coche.Width = 28; $coche.Height = 28; $coche.CornerRadius = New-Object Windows.CornerRadius(14)
        $coche.HorizontalAlignment = 'Right'; $coche.VerticalAlignment = 'Top'; $coche.Margin = New-Object Windows.Thickness(0, 10, 10, 0)
        $coche.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'Accent')
        $v = New-Object Windows.Controls.TextBlock
        $v.Text = [string][char]0xE73E; $v.FontFamily = $Script:Fenetre.FindResource('Icones'); $v.FontSize = 13; $v.Foreground = New-PinceauFige '#FFFFFF'
        $v.HorizontalAlignment = 'Center'; $v.VerticalAlignment = 'Center'
        $coche.Child = $v
        $null = $g.Children.Add($coche)
    }
    $carte.Child = $g
    $carte.Add_MouseLeftButtonUp({ param($s, $e) Select-ChoixCreateur ([string]$s.Tag) })
    return $carte
}

function Select-ChoixCreateur([string]$Tag) {
    # base | mod:<id> | import (le fichier déjà importé) | importer (choisir un fichier)
    $e = $Script:EtapesCreateur[[int]$Script:Composition.Etape]
    $k = Get-CleImport $e
    $Script:MessageConflit = ''
    if ($Tag -eq 'importer') {
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = if ($k -eq 'Enb') { 'Choisis l''archive de ton ENB' } else { 'Choisis ton preset ReShade ou son archive' }
        $dlg.Filter = if ($k -eq 'Enb') { 'Archive ENB (*.zip;*.rar;*.7z)|*.zip;*.rar;*.7z' } else { 'ReShade (*.ini;*.zip;*.rar;*.7z)|*.ini;*.zip;*.rar;*.7z' }
        if (-not $dlg.ShowDialog($Script:Fenetre)) { return }
        try { $nom = Import-FichierPerso $e.Import $dlg.FileName }
        catch { $null = Show-Alerte 'Fichier refusé' $_.Exception.Message; return }
        $Script:Composition["$($k)Import"] = $nom
        $Tag = 'import'
    }
    if ($Tag -eq 'import') {
        $Script:Composition.Selection = (Set-ChoixEtape $Script:Composition.Selection $e '').Selection
        $Script:Composition["$($k)Actif"] = $true
    } else {
        $id = if ($Tag -like 'mod:*') { $Tag.Substring(4) } else { '' }
        $r = Set-ChoixEtape $Script:Composition.Selection $e $id
        if ($r.Ok) {
            $Script:Composition.Selection = $r.Selection
            if ($k) { $Script:Composition["$($k)Actif"] = $false }
        } else { $Script:MessageConflit = $r.Message }
    }
    Update-PageComposer
}

function Update-EtapesCreateur {
    # Fil des étapes : numéro (ou coche si un choix est fait), étape ouverte en surbrillance
    $C = $Script:C
    $C.ListeEtapesCreateur.Children.Clear()
    $n = $Script:EtapesCreateur.Count
    for ($k = 0; $k -le $n; $k++) {
        $courante = $k -eq [int]$Script:Composition.Etape
        $b = New-Object Windows.Controls.Border
        $b.CornerRadius = New-Object Windows.CornerRadius(16)
        $b.Padding = New-Object Windows.Thickness(12, 7, 14, 7)
        $b.Margin = New-Object Windows.Thickness(0, 0, 8, 8)
        $b.Cursor = 'Hand'; $b.Tag = $k
        $b.BorderThickness = New-Object Windows.Thickness(1)
        if ($courante) { $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent'); $b.Background = New-PinceauFige '#26FFFFFF' }
        else { $b.BorderBrush = New-PinceauFige '#1AFFFFFF'; $b.Background = New-PinceauFige '#0DFFFFFF' }
        $sp = New-Object Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
        $num = New-Object Windows.Controls.TextBlock
        $num.FontWeight = 'Bold'; $num.VerticalAlignment = 'Center'; $num.Margin = New-Object Windows.Thickness(0, 0, 8, 0)
        $num.SetResourceReference([Windows.Controls.TextBlock]::ForegroundProperty, 'Accent')
        if ($k -lt $n -and (Test-EtapeFaite $Script:EtapesCreateur[$k])) {
            $num.Text = [string][char]0xE73E; $num.FontFamily = $Script:Fenetre.FindResource('Icones'); $num.FontSize = 12
        } else {
            $num.Text = if ($k -lt $n) { '{0:00}' -f ($k + 1) } else { [string][char]0xE8FD }
            if ($k -lt $n) { $num.FontFamily = New-Object Windows.Media.FontFamily('Bahnschrift'); $num.FontSize = 14 } else { $num.FontFamily = $Script:Fenetre.FindResource('Icones'); $num.FontSize = 12 }
        }
        $null = $sp.Children.Add($num)
        $nom = if ($k -lt $n) { $Script:EtapesCreateur[$k].Nom } else { 'Récap' }
        $t = New-Texte $nom 13 'SemiBold' $(if ($courante) { '#FFFFFF' } else { '#C7CBD6' })
        $t.VerticalAlignment = 'Center'
        $null = $sp.Children.Add($t)
        $b.Child = $sp
        $b.Add_MouseLeftButtonUp({ param($s, $e) Set-EtapeCreateur ([int]$s.Tag) })
        $null = $C.ListeEtapesCreateur.Children.Add($b)
    }
}

function Update-PageComposer {
    $C = $Script:C
    if (-not $C.PageComposer) { return }
    if (-not $Script:Composition) { Reset-Composition }
    $n = $Script:EtapesCreateur.Count
    $i = [Math]::Max(0, [Math]::Min([int]$Script:Composition.Etape, $n))
    $Script:Composition.Etape = $i
    Update-EtapesCreateur
    $C.AlerteConflit.Visibility = if ($Script:MessageConflit) { 'Visible' } else { 'Collapsed' }
    $C.TxtConflit.Text = [string]$Script:MessageConflit
    $C.BtnEtapePrec.Visibility = if ($i -gt 0) { 'Visible' } else { 'Hidden' }
    if ($i -lt $n) {
        $e = $Script:EtapesCreateur[$i]
        $C.TxtEtapeKicker.Text = "ÉTAPE $($i + 1) SUR $n"
        $C.TxtEtapeTitre.Text = $e.Titre
        $C.ZoneChoix.Visibility = 'Visible'; $C.ZoneRecap.Visibility = 'Collapsed'
        $C.BtnEtapeSuiv.Visibility = 'Visible'
        $C.BtnEtapeSuiv.Content = if ($i -eq $n - 1) { 'Voir le récap' } else { 'Suivant' }
        $C.ListeChoixCreateur.Children.Clear()
        $k = Get-CleImport $e
        $importActif = $k -and $Script:Composition["$($k)Actif"]
        $choix = Get-ChoixEtape $Script:Composition.Selection $e
        $null = $C.ListeChoixCreateur.Children.Add((New-CarteChoix 'Jeu de base' 'Ne rien changer' '' ([string][char]0xE80F) (-not $choix -and -not $importActif) 'base'))
        $mods = @(Get-ModsEtape $e)
        foreach ($m in $mods) {
            $null = $C.ListeChoixCreateur.Children.Add((New-CarteChoix ([string]$m.nom) (Get-MetaMod $m) ([string]$m.image) ([string][char]0xE7C3) ([string]$m.id -eq $choix) "mod:$($m.id)"))
        }
        if ($k) {
            $fichier = [string]$Script:Composition["$($k)Import"]
            if ($fichier) { $null = $C.ListeChoixCreateur.Children.Add((New-CarteChoix 'Le mien' (Get-NomImport $fichier) '' ([string][char]0xE8B5) ([bool]$importActif) 'import')) }
            $aide = if ($k -eq 'Enb') { 'Archive .zip, .rar ou .7z' } else { 'Preset .ini ou archive' }
            $titre = if ($fichier) { 'Importer un autre' } else { 'Importer le mien' }
            $null = $C.ListeChoixCreateur.Children.Add((New-CarteChoix $titre $aide '' ([string][char]0xE710) $false 'importer'))
        }
        $C.TxtCatalogueVide.Visibility = if ($mods.Count -eq 0 -and -not $k) { 'Visible' } else { 'Collapsed' }
    } else {
        $C.TxtEtapeKicker.Text = 'RÉCAP'
        $C.TxtEtapeTitre.Text = 'Ton pack'
        $C.ZoneChoix.Visibility = 'Collapsed'; $C.ZoneRecap.Visibility = 'Visible'
        $C.BtnEtapeSuiv.Visibility = 'Collapsed'
        Update-RecapCreateur
    }
    Update-ListeRecettes
}

function Update-RecapCreateur {
    $C = $Script:C
    $C.ListeRecapChoix.Children.Clear()
    $n = $Script:EtapesCreateur.Count
    for ($k = 0; $k -lt $n; $k++) {
        $e = $Script:EtapesCreateur[$k]
        if ($k -gt 0) { $null = $C.ListeRecapChoix.Children.Add((New-Separateur)) }
        $g = New-Object Windows.Controls.Grid
        $g.Margin = New-Object Windows.Thickness(18, 9, 10, 9)
        foreach ($w in 190, 0, -1) {
            $cd = New-Object Windows.Controls.ColumnDefinition
            $cd.Width = if ($w -gt 0) { New-Object Windows.GridLength($w) } elseif ($w -eq 0) { New-Object Windows.GridLength(1, 'Star') } else { [Windows.GridLength]::Auto }
            $g.ColumnDefinitions.Add($cd)
        }
        $t1 = New-Texte $e.Nom 13 'Normal' '#A3A9BD'; $t1.VerticalAlignment = 'Center'
        $fait = Test-EtapeFaite $e
        $t2 = New-Texte (Get-LibelleChoix $e) 13.5 $(if ($fait) { 'SemiBold' } else { 'Normal' }) $(if ($fait) { '#FFFFFF' } else { '#7D849A' })
        $t2.VerticalAlignment = 'Center'; $t2.TextTrimming = 'CharacterEllipsis'
        [Windows.Controls.Grid]::SetColumn($t2, 1)
        $b = New-Object Windows.Controls.Button
        $b.Style = $Script:Fenetre.FindResource('Lien'); $b.Content = 'Changer'; $b.FontSize = 12; $b.Tag = $k
        $b.Add_Click({ param($s, $a) Set-EtapeCreateur ([int]$s.Tag) })
        [Windows.Controls.Grid]::SetColumn($b, 2)
        $null = $g.Children.Add($t1); $null = $g.Children.Add($t2); $null = $g.Children.Add($b)
        $null = $C.ListeRecapChoix.Children.Add($g)
    }
    # Taille (mods + fichiers importés) et estimation FPS
    $r = Get-ResumeSelection $Script:Composition.Selection
    $octets = [double]$r.Octets
    $nbImports = 0
    foreach ($k in 'Reshade', 'Enb') {
        if (-not $Script:Composition["$($k)Actif"]) { continue }
        $nbImports++
        $ch = Get-CheminImport ([string]$Script:Composition["$($k)Import"])
        if ($ch -and [IO.File]::Exists($ch)) { $octets += (New-Object IO.FileInfo($ch)).Length }
    }
    $C.TxtTailleRecette.Text = if ($octets -gt 0) { Format-Taille $octets } else { '0 Mo' }
    $C.TxtNiveauFps.Text = if ($r.Niveau) { $Script:LibellesImpactMod[$r.Niveau] } elseif ($r.Mods.Count -eq 0) { 'Aucun' } else { 'Non indiqué' }
    $C.TxtFpsRecette.Text = if ($r.Mods.Count -eq 0 -and $nbImports -eq 0) { 'Jeu de base partout : choisis au moins un élément pour créer ton pack.' }
                            elseif ($r.Mods.Count -eq 0) { 'Impact de ton ReShade ou de ton ENB non calculé.' }
                            else { $r.TexteFps }
    $ok = ($r.Mods.Count + $nbImports) -gt 0 -and $r.Conflits.Count -eq 0
    $C.BtnEnregistrerRecette.IsEnabled = $ok
    $C.BtnInstallerRecette.IsEnabled = $ok
    if ($C.TxtNomRecette.Text -ne [string]$Script:Composition.Nom) { $C.TxtNomRecette.Text = [string]$Script:Composition.Nom }
}
function Open-Recette([string]$Id) {
    $r = Get-Recette $Id
    if (-not $r) { return }
    # Ouvert sur le récap : on voit tout de suite ce qu'il contient
    $Script:Composition = @{ Id = $r.id; Nom = $r.nom; Selection = @($r.elements); Base = $r.base
        ReshadeImport = $r.reshade_import; ReshadeActif = [bool]$r.reshade_import; EnbImport = $r.enb_import; EnbActif = [bool]$r.enb_import
        Etape = $Script:EtapesCreateur.Count }
    $Script:MessageConflit = ''
    Update-PageComposer
    $Script:C.PageComposer.ScrollToTop()
}

function Save-Composition {
    # Enregistre le pack en cours sur ce PC ; renvoie le pack enregistré ($null si refusé)
    $C = $Script:C
    $nom = $C.TxtNomRecette.Text.Trim()
    if (-not $nom) { $null = Show-Alerte 'Il manque un nom' 'Donne un nom à ton pack avant de l''enregistrer.'; $C.TxtNomRecette.Focus(); return $null }
    # Les mods retirés du catalogue depuis l'enregistrement sont enlevés
    $el = @($Script:Composition.Selection | Where-Object { Get-ModCatalogue $_ })
    $r = if ($Script:Composition.Id) { Get-Recette $Script:Composition.Id } else { $null }
    if (-not $r) { $r = New-Recette $nom $el $Script:Composition.Base }
    $r.nom = $nom; $r.elements = $el
    $r.reshade_import = if ($Script:Composition.ReshadeActif) { [string]$Script:Composition.ReshadeImport } else { '' }
    $r.enb_import = if ($Script:Composition.EnbActif) { [string]$Script:Composition.EnbImport } else { '' }
    try { $r = Save-Recette $r } catch { $null = Show-Alerte 'Pack non enregistré' $_.Exception.Message; return $null }
    $info = "« $($r.nom) » est enregistré sur ce PC."
    if ($r.publiee) {
        # La version publiée suit les modifications
        try { $r = Publish-Recette $r $true; $info += ' La version partagée dans Vos packs est à jour.'; $Script:PacksJoueurs = $null }
        catch { $null = Show-Alerte 'Version partagée pas mise à jour' ("Ton pack est enregistré sur ce PC, mais la version publiée n'a pas suivi : " + $_.Exception.Message) }
    }
    $Script:Composition.Id = $r.id; $Script:Composition.Nom = $r.nom; $Script:Composition.Selection = @($r.elements); $Script:Composition.Base = $r.base
    $Script:MessageConflit = ''
    Update-PageComposer
    $C.TxtInfoRecette.Text = $info
    $C.TxtInfoRecette.Visibility = 'Visible'
    return $r
}

function Update-ListeRecettes {
    $C = $Script:C
    $C.ListeRecettes.Children.Clear()
    $liste = @(Get-MesRecettes)
    if ($liste.Count -eq 0) {
        $null = $C.ListeRecettes.Children.Add((New-Ligne 'Aucun pack créé' 'Fais tes choix étape par étape, puis « Enregistrer » sur le récap.' $null))
        return
    }
    $couches = @(Get-Couches $Script:CheminFiveM)
    $k = 0
    foreach ($r in ($liste | Sort-Object modifiee -Descending)) {
        if ($k -gt 0) { $null = $C.ListeRecettes.Children.Add((New-Separateur)) }
        $k++
        $res = Get-ResumeSelection $r.elements
        $etat = Get-EtatRecette $r $couches
        $nbEl = $res.Mods.Count + @(Get-ImportsRecette $r).Count
        $sous = @("$nbEl élément$(if ($nbEl -gt 1) { 's' })")
        if ($res.Taille) { $sous += $res.Taille }
        if ($res.Niveau) { $sous += 'FPS : ' + $Script:LibellesImpactMod[$res.Niveau] }
        switch ($etat) {
            'ajour'   { $sous += 'Installé' }
            'maj'     { $sous += 'Mise à jour dispo' }
            'modifie' { $sous += 'Modifié depuis l''installation' }
        }
        if ($r.publiee) { $sous += 'Publié' }
        elseif ($r.source) { $sous += 'Depuis Vos packs' }
        $boutons = New-Object Windows.Controls.WrapPanel   # passe à la ligne si la colonne est trop étroite
        $actions = New-Object Collections.Generic.List[object]
        $actions.Add(@('Modifier', 'modifier'))
        if ($etat -eq 'absent') { $actions.Add(@('Installer', 'installer')) }
        elseif ($etat -eq 'ajour') { $actions.Add(@('Désinstaller', 'desinstaller')) }
        else { $actions.Add(@('Réinstaller', 'installer')); $actions.Add(@('Désinstaller', 'desinstaller')) }
        if ($Script:Config.serveur -and -not $r.source) {
            if ($r.publiee) { $actions.Add(@('Retirer', 'retirer')) } else { $actions.Add(@('Publier', 'publier')) }
        }
        $actions.Add(@('Supprimer', 'supprimer'))
        foreach ($a in $actions) {
            $b = New-Object Windows.Controls.Button
            $b.Style = $Script:Fenetre.FindResource('Lien')
            $b.Content = $a[0]; $b.FontSize = 12
            if ($a[1] -eq 'supprimer') { $b.Foreground = New-PinceauFige '#FF453A' }
            $b.Tag = "$($a[1])|$($r.id)"
            $b.Add_Click({ param($s, $e) $t = ([string]$s.Tag).Split('|'); Invoke-ActionRecette $t[0] $t[1] })
            $null = $boutons.Children.Add($b)
        }
        # Nom et infos au-dessus, actions en dessous : la colonne est étroite
        $bloc = New-Object Windows.Controls.StackPanel
        $bloc.Margin = New-Object Windows.Thickness(16, 10, 10, 8)
        $null = $bloc.Children.Add((New-Texte $r.nom 13 'SemiBold'))
        $t2 = New-Texte ($sous -join '  ·  ') 12 'Normal' '#98989F'
        $t2.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
        $null = $bloc.Children.Add($t2)
        $boutons.Margin = New-Object Windows.Thickness(-6, 0, 0, 0)
        $null = $bloc.Children.Add($boutons)
        $null = $C.ListeRecettes.Children.Add($bloc)
    }
}

function Invoke-ActionRecette([string]$Action, [string]$Id) {
    $r = Get-Recette $Id
    if (-not $r) { return }
    switch ($Action) {
        'modifier' { Open-Recette $Id }
        'installer' { Start-InstallRecette $r }
        'desinstaller' { Start-DesinstallRecette $r }
        'publier' { Invoke-PublicationRecette $r $true }
        'retirer' { Invoke-PublicationRecette $r $false }
        'supprimer' {
            $installe = (Get-EtatRecette $r @(Get-Couches $Script:CheminFiveM)) -ne 'absent'
            $msg = if ($installe) { 'Il disparaît de ce PC, mais reste installé dans le jeu. Pour retrouver tes graphismes d''avant, désinstalle-le d''abord.' } else { 'Il disparaît de ce PC. Les mods du catalogue restent disponibles.' }
            if ($r.serveur_id) { $msg += ' Il est aussi supprimé de Vos packs, avec ses j''aime.' }
            if (-not (Show-Alerte "Supprimer « $($r.nom) » ?" $msg $true 'Supprimer')) { return }
            if (-not (Remove-RecetteServeur $r)) {
                $null = Show-Alerte 'Suppression impossible' 'Le serveur ne répond pas ou ta session a expiré : ton pack est toujours dans Vos packs. Reconnecte-toi puis réessaie.'
                return
            }
            $Script:PacksJoueurs = $null
            $null = Remove-Recette $Id
            if ($Script:Composition.Id -eq $Id) { $Script:Composition.Id = $null }
            Update-PageComposer
        }
    }
}

function Start-InstallRecette($Recette) {
    if (-not $Script:CheminFiveM) { $null = Show-Alerte 'FiveM introuvable' 'Indiquez le dossier FiveM.app depuis la page d''un pack.'; return }
    $erreur = Test-ModsInstallables $Recette
    if ($erreur) { $null = Show-Alerte 'Installation impossible' $erreur; return }
    $sansLien = @(Get-ModsSansLien $Recette)
    if ($sansLien.Count -gt 0) {
        # Liens donnés seulement aux membres connectés : même parcours que pour mes packs
        Request-AccesPack ([pscustomobject]@{ nom = [string]$sansLien[0].nom })
        return
    }
    $res = Get-ResumeSelection $Recette.elements
    $partiel = 0L
    foreach ($m in $res.Mods) {
        $f = Join-Path $Script:DossierTelechargements ((Get-NomTelechargementMod $m) + '.part')
        if ([IO.File]::Exists($f)) { $partiel += (New-Object IO.FileInfo($f)).Length }
    }
    $msg = "$($res.Mods.Count) mod$(if ($res.Mods.Count -gt 1) { 's' })"
    if ($res.Taille) { $msg += ", $($res.Taille) à télécharger" }
    $msg += ". Installation propre : tes anciens mods, ReShade et ENB, ou le pack installé, sont mis de côté (pas supprimés). Tout reste restaurable depuis Paramètres."
    if ($partiel -gt 0) { $msg += " Le téléchargement reprend là où il s'était arrêté ($(Format-Taille $partiel) déjà téléchargés)." }
    if (-not (Show-Alerte "Installer « $($Recette.nom) » ?" $msg $true 'Installer')) { return }
    if (-not $Script:Occupe) {
        $Script:RecetteEnCours = $Recette
        $Script:NomOperation = [string]$Recette.nom
    }
    Invoke-Operation $Script:C.BtnInstallerRecette 'Installation…' {
        Install-Recette $Script:RecetteEnCours $Script:CheminFiveM
        # Pack d'un autre joueur : compte une installation dans la Communauté (une fois par membre)
        if ($Script:RecetteEnCours.source) { $null = Send-InstallationCommu ([string]$Script:RecetteEnCours.source); $Script:PacksJoueurs = $null }
        Set-Progression 100 'Installé. Vous pouvez lancer FiveM.'
        $null = Show-Alerte "C'est prêt" "« $($Script:RecetteEnCours.nom) » est installé. En cas de souci, passe par Paramètres ou « Désinstaller »."
    }
}

function Start-DesinstallRecette($Recette) {
    if (-not $Script:CheminFiveM) { return }
    $couches = @(Get-Couches $Script:CheminFiveM)
    $dessus = Get-NombreCouchesAuDessus $Recette $couches
    $msg = 'Les fichiers d''avant ce pack sont remis en place. Le pack reste enregistré : tu pourras le réinstaller.'
    if ($dessus -gt 0) { $msg = "Ce qui a été installé après ce pack ($dessus élément$(if ($dessus -gt 1) { 's' })) est aussi retiré. " + $msg }
    if (-not (Show-Alerte "Désinstaller « $($Recette.nom) » ?" $msg $true 'Désinstaller')) { return }
    if (-not $Script:Occupe) {
        $Script:RecetteEnCours = $Recette
        $Script:NomOperation = [string]$Recette.nom
    }
    Invoke-Operation $null 'Désinstallation…' {
        if (Uninstall-Recette $Script:RecetteEnCours $Script:CheminFiveM) { Set-Progression 100 "« $($Script:RecetteEnCours.nom) » désinstallé." }
    }
}

# ---- Installation d'un pack (bouton, ou pop-up de mise à jour au lancement)

function Start-InstallPack([int]$Index, [bool]$DejaConfirme) {
    $C = $Script:C
    if ($Index -lt 0) { return }
    if (-not $Script:CheminFiveM) { $null = Show-Alerte 'FiveM introuvable' 'Indiquez le dossier FiveM.app avec « Modifier… ».'; return }
    $p = $Script:Packs[$Index]
    if (-not $p.lien) { Request-AccesPack $p; return }
    $etat = Get-EtatPack $p @(Get-Couches $Script:CheminFiveM)
    $taille = if ($p.taille) { " ($($p.taille))" } else { '' }
    $dejaLa = [bool](Get-ArchiveGardee $p)

    if (-not $DejaConfirme) {
        if ($etat -eq 'ajour') {
            # Déjà installé et à jour : on évite de re-télécharger plusieurs Go pour rien
            if (-not (Show-Alerte "« $($p.nom) » est déjà installé" "Ce pack est installé et à jour : inutile de le re-télécharger$taille. Réinstallez-le seulement s'il ne fonctionne plus correctement." $true 'Réinstaller quand même')) { return }
        }
        $propre = $true   # installation propre obligatoire : anciens mods, ReShade et ENB toujours mis de côté
        if ($etat -eq 'maj') {
            $titre = "Mettre à jour « $($p.nom) » ?"
            $msg = "La nouvelle version$taille est téléchargée, puis remplace l'ancienne. Votre installation actuelle reste en place jusqu'à la fin du téléchargement."
            $quoi = @(Get-NouveautesDepuis $p (Get-VersionInstallee $p @(Get-Couches $Script:CheminFiveM)))
            if ($quoi.Count) {
                # Court dans la fenêtre : 3 versions au plus, une ligne chacune (le détail est sur la page du pack)
                $lignes = foreach ($e in @($quoi | Select-Object -First 3)) {
                    $t = (([string]$e.texte).Trim() -replace '\s*\r?\n\s*', ' ')
                    if ($t.Length -gt 160) { $t = $t.Substring(0, 157) + '...' }
                    if ([string]$e.version) { "Version $($e.version) : $t" } else { $t }
                }
                $msg = "Nouveautés :`n" + ($lignes -join "`n") + "`n`n" + $msg
            }
            $bouton = 'Mettre à jour'
        } else {
            $titre = "Installer « $($p.nom) » ?"
            $msg = if ($propre) {
                'Installation propre : vos anciens mods, ReShade et ENB seront mis de côté (pas supprimés), puis le pack sera installé. Tout reste restaurable depuis Paramètres.'
            } else {
                'Le pack installé par l''application sera remplacé. Vos autres fichiers restent en place et tout reste restaurable depuis Paramètres.'
            }
            $bouton = 'Installer'
        }
        if ($dejaLa) { $msg += ' Ce pack est déjà sur ton PC : pas de téléchargement, c''est prêt en quelques secondes.' }
        else {
            $partiel = Get-TelechargementInterrompu $p
            if ($partiel -gt 0) { $msg += " Le téléchargement reprend là où il s'était arrêté ($(Format-Taille $partiel) déjà téléchargés)." }
        }
        if ($etat -ne 'ajour' -and -not (Show-Alerte $titre $msg $true $bouton)) { return }
    } else {
        $propre = $true
    }

    if (-not $Script:Occupe) {
        $Script:PackEnCours = $p
        $Script:PropreEnCours = $propre
        $Script:NomOperation = [string]$p.nom
    }
    $libelle = if ($etat -eq 'maj') { 'Mise à jour…' } else { 'Installation…' }
    Invoke-Operation $C.BtnInstaller $libelle {
        Install-Pack $Script:PackEnCours $Script:CheminFiveM $Script:PropreEnCours
        Set-Progression 100 'Installé. Vous pouvez lancer FiveM.'
        Request-ReglagesPack $Script:PackEnCours
    }
}

function Request-ReglagesPack($Pack) {
    # Fin d'installation : appliquer les réglages graphiques conçus pour le pack, ou garder ceux du joueur
    $nom = [string]$Pack.nom
    $r = Get-ReglagesPack $Pack
    if (-not $r -or -not (Test-Path -LiteralPath $Script:FichierReglages)) {
        $null = Show-Alerte "C'est prêt" "« $nom » est installé et à jour. Lance FiveM pour en profiter. En cas de souci, passe par Paramètres."
        return
    }
    $msg = "« $nom » est installé. Ce pack a ses propres réglages graphiques ($($r.Libelle)), pensés pour qu'il rende au mieux. Tu peux les appliquer, ou garder les tiens. Si tu les appliques, les tiens sont sauvegardés : tu peux y revenir depuis Paramètres."
    if (-not (Show-Alerte "C'est prêt" $msg $true 'Appliquer ceux du pack' 'Garder les miens')) { return }
    try {
        Save-ReglagesGraphiques $r.Valeurs
        $null = Show-Alerte 'Réglages appliqués' "Les réglages de « $nom » seront pris en compte au prochain lancement de FiveM."
    } catch {
        $null = Show-Alerte 'Réglages non appliqués' $_.Exception.Message
    }
}

function Update-EtatsPacks {
    # Statut affiché sous chaque pack dans la barre latérale
    if (-not $Script:ElementsPacks) { return }
    $couches = @(Get-Couches $Script:CheminFiveM)
    for ($i = 0; $i -lt $Script:Packs.Count; $i++) {
        $el = $Script:ElementsPacks[$i]
        $el.Sous = $el.Base + $(switch (Get-EtatPack $Script:Packs[$i] $couches) { 'ajour' { '  ·  Installé ✓' } 'maj' { '  ·  Mise à jour' } default { '' } })
    }
    $Script:C.ListePacks.Items.Refresh()
    Update-Affiches   # affiches du carrousel et de la page « Packs » (badge Installé, etc.)
}

function Invoke-VerifMajPacks {
    # Au lancement : le pack installé a-t-il une nouvelle version en ligne ?
    if (-not $Script:CheminFiveM) { return }
    $couches = @(Get-Couches $Script:CheminFiveM)
    for ($i = 0; $i -lt $Script:Packs.Count; $i++) {
        $p = $Script:Packs[$i]
        if ((Get-EtatPack $p $couches) -ne 'maj') { continue }
        $taille = if ($p.taille) { " ($($p.taille) à télécharger)" } else { '' }
        if (Show-Alerte "Mise à jour de « $($p.nom) »" "Une nouvelle version du pack $($p.nom) est disponible$taille. Votre installation actuelle reste en place jusqu'à la fin du téléchargement." $true 'Mettre à jour') {
            $Script:C.ListePacks.SelectedIndex = $i
            Start-InstallPack $i $true
        }
        return   # un seul pack installé à la fois
    }
}

# ---- Mise à jour de l'application (GitHub Releases)

function Invoke-VerifMiseAJour {
    $maj = Get-MiseAJourDisponible $Script:Depot $Script:VersionApp
    if (-not $maj) { return }
    $notes = (($maj.Notes -split "`r?`n") | Where-Object { $_.Trim() } | Select-Object -First 4) -join "`n"
    $msg = "La version $($maj.Version) est disponible (vous avez la $($Script:VersionApp)). L'application se met à jour puis se relance toute seule."
    if ($notes) { $msg += "`n`n$notes" }
    if (-not (Show-Alerte 'Mise à jour disponible' $msg $true 'Mettre à jour')) { return }

    $Script:SetupMaj = Join-Path $env:TEMP "7734-Setup-$($maj.Version).exe"
    $Script:MajPrete = $false
    $Script:InfoMaj = $maj
    Invoke-Operation $null '' {
        Write-Journal "Téléchargement de la version $($Script:InfoMaj.Version)…"
        Receive-Fichier $Script:InfoMaj.Url $Script:SetupMaj 'Téléchargement de la mise à jour'
        $Script:MajPrete = $true
    }
    if ($Script:MajPrete) {
        # Le setup attend la fermeture de 7734, installe en silence et relance l'application
        Start-Process -FilePath $Script:SetupMaj -ArgumentList '/silent'
        $Script:Occupe = $false
        $Script:Fenetre.Close()
    }
}

# ---- Tutoriel (premier lancement)

$Script:EtapesTuto = @(
    @{ Cible = $null; Logo = $true; Titre = 'Bienvenue sur 7734'
       Texte = 'Installez mes packs graphiques FiveM en un clic, sans toucher à un seul fichier. L''application s''ouvre en mode administrateur pour pouvoir modifier le dossier de GTA V. Ce petit tour vous montre l''essentiel en moins d''une minute.' },
    @{ Cible = 'packs'; Titre = 'Choisissez un pack'
       Texte = 'Cliquez sur un pack pour voir son aperçu, sa taille et ce qu''il contient.' },
    @{ Cible = 'installer'; Titre = 'Installez-le en un clic'
       Texte = 'L''application télécharge le pack et place chaque fichier au bon endroit (FiveM et GTA V). Pensez juste à fermer FiveM avant d''installer.' },
    @{ Cible = 'propre'; Titre = 'Installation propre'
       Texte = 'Laissez-la activée : vos anciens mods, ReShade et ENB sont mis de côté (jamais supprimés) pour éviter les mélanges entre packs.' },
    @{ Cible = 'outil:PageComposer'; Titre = 'Créez votre pack'
       Texte = 'Bientôt : composez votre propre pack, mod par mod, et partagez-le avec les joueurs du Discord.' },
    @{ Cible = 'outil:PageCommu'; Titre = 'Packs customs'
       Texte = 'Les packs customs : les vôtres et ceux faits pour les autres joueurs. Vous pouvez aussi y commander le vôtre.' },

    @{ Cible = 'outil:PageParametres'; Titre = 'Un souci ? Paramètres'
       Texte = 'Passez en vanilla, installez une nouvelle version de QuantV, revenez à n''importe quel point de restauration ou videz le cache de FiveM.' },
    @{ Cible = $null; Logo = $true; Titre = 'C''est parti !'
       Texte = 'Choisissez votre pack et cliquez sur Installer. Vous pourrez revoir ce tutoriel à tout moment depuis Paramètres.' }
)

function Get-ElementsCible([string]$Cible) {
    $C = $Script:C
    $outil = { param($i) $C.ListeOutils.ItemContainerGenerator.ContainerFromIndex($i) }
    switch ($Cible) {
        'packs'     { return @($C.ListePacks) }
        'installer' { return @($C.BtnInstaller) }
        'propre'    { return @($C.LignePropre) }
        default     { if ($Cible -like 'outil:*') { $n = [array]::IndexOf(@($Script:Outils | ForEach-Object { $_.Page }), $Cible.Substring(6)); if ($n -ge 0) { return @(& $outil $n) } } }
    }
    return @()
}

function Start-Tuto {
    $C = $Script:C
    # Les étapes sur la page d'un pack ont besoin qu'un pack soit affiché
    if ($Script:Packs.Count -gt 0 -and $C.PagePack.Visibility -ne 'Visible') { $C.ListePacks.SelectedIndex = 0 }
    if ($Script:Packs.Count -gt 0 -and $C.ListePacks.SelectedIndex -lt 0) { $C.ListePacks.SelectedIndex = 0 }
    $Script:Fenetre.UpdateLayout()
    $Script:EtapesActives = @($Script:EtapesTuto | Where-Object {
        -not (($_.Cible -eq 'propre' -and $C.LignePropre.Visibility -ne 'Visible') -or
              ($_.Cible -in 'packs', 'installer' -and $Script:Packs.Count -eq 0) -or
              ($_.Cible -eq 'outil:PageComposer' -and -not $Script:CreateurActif))
    })
    $Script:EtapeTuto = 0
    $C.Tuto.Visibility = 'Visible'
    Show-EtapeTuto 0
}

function Stop-Tuto {
    $Script:C.Tuto.Visibility = 'Collapsed'
    try { Set-Parametre 'tuto_vu' $true } catch { }
}

function Show-EtapeTuto([int]$Index) {
    $C = $Script:C
    $etapes = $Script:EtapesActives
    $n = $etapes.Count
    $e = $etapes[$Index]
    $Script:EtapeTuto = $Index

    $C.TutoLogo.Visibility = if ($e.Logo) { 'Visible' } else { 'Collapsed' }
    $C.TutoEtape.Visibility = if ($e.Logo) { 'Collapsed' } else { 'Visible' }
    $C.TutoEtape.Text = 'ÉTAPE {0} SUR {1}' -f $Index, ($n - 2)
    $C.TutoTitre.Text = $e.Titre
    $C.TutoTexte.Text = $e.Texte
    if ($e.Cible -eq 'propre' -and $C.ChkPropre.Visibility -ne 'Visible') {
        $C.TutoTexte.Text = 'C''est déjà fait : vos anciens mods, ReShade et ENB sont mis de côté (jamais supprimés). Vous changez de pack sans mélange, et « Tout restaurer » les remet en place.'
    }
    $C.TutoPrecedent.Visibility = if ($Index -gt 0) { 'Visible' } else { 'Collapsed' }
    $C.TutoPasser.Visibility = if ($Index -lt $n - 1) { 'Visible' } else { 'Collapsed' }
    $C.TutoSuivant.Content = if ($Index -eq 0) { 'Commencer le tour' } elseif ($Index -eq $n - 1) { 'Terminer' } else { 'Suivant' }

    # Capsule d'avancement (animée d'une étape à l'autre)
    $C.TutoCarte.UpdateLayout()
    $cible = ($C.TutoPiste.ActualWidth) * ($Index + 1) / [Math]::Max(1, $n)
    $anim = New-Object Windows.Media.Animation.DoubleAnimation($cible, [TimeSpan]::FromMilliseconds(320))
    $anim.EasingFunction = New-Object Windows.Media.Animation.CubicEase
    $C.TutoRemplissage.BeginAnimation([Windows.FrameworkElement]::WidthProperty, $anim)
    # Légère apparition de la carte à chaque étape
    $fondu = New-Object Windows.Media.Animation.DoubleAnimation(0.0, 1.0, [TimeSpan]::FromMilliseconds(220))
    $C.TutoCarte.BeginAnimation([Windows.UIElement]::OpacityProperty, $fondu)

    $Script:PlacementTuto = ''
    Update-PlacementTuto
    # La zone éclairée suit l'élément visé même s'il bouge (animation, défilement, redimensionnement, plein écran)
    if (-not $Script:SuiviTuto) {
        $Script:SuiviTuto = New-Object Windows.Threading.DispatcherTimer
        $Script:SuiviTuto.Interval = [TimeSpan]::FromMilliseconds(33)
        $Script:SuiviTuto.Add_Tick({
            if ($Script:C.Tuto.Visibility -ne 'Visible') { $Script:SuiviTuto.Stop(); return }
            try { Update-PlacementTuto } catch { }
        })
    }
    $Script:SuiviTuto.Start()
}

function Update-PlacementTuto {
    $C = $Script:C
    $e = $Script:EtapesActives[$Script:EtapeTuto]
    $racine = $C.Racine
    $w = $racine.ActualWidth; $h = $racine.ActualHeight
    $cw = $C.TutoCarte.ActualWidth; $ch = $C.TutoCarte.ActualHeight
    $rayon = 0
    $exterieur = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, $w, $h)), $rayon, $rayon)

    $elements = @(Get-ElementsCible $e.Cible | Where-Object { $_ -and $_.IsVisible })
    # Rien à refaire si la fenêtre et l'élément visé n'ont pas bougé depuis la dernière fois
    $empreinte = "$w|$h|$cw|$ch|" + (@($elements | ForEach-Object {
        $p = $_.TransformToAncestor($racine).Transform((New-Object Windows.Point(0, 0)))
        '{0:0}/{1:0}/{2:0}/{3:0}' -f $p.X, $p.Y, $_.ActualWidth, $_.ActualHeight
    }) -join ';')
    if ($empreinte -eq $Script:PlacementTuto) { return }
    $Script:PlacementTuto = $empreinte
    if ($elements.Count -gt 0) {
        # Zone à mettre en lumière (union des éléments ciblés)
        $x1 = [double]::MaxValue; $y1 = [double]::MaxValue; $x2 = 0.0; $y2 = 0.0
        foreach ($el in $elements) {
            $p = $el.TransformToAncestor($racine).Transform((New-Object Windows.Point(0, 0)))
            $x1 = [Math]::Min($x1, $p.X); $y1 = [Math]::Min($y1, $p.Y)
            $x2 = [Math]::Max($x2, $p.X + $el.ActualWidth); $y2 = [Math]::Max($y2, $p.Y + $el.ActualHeight)
        }
        $m = 6
        $zone = New-Object Windows.Rect(($x1 - $m), ($y1 - $m), ($x2 - $x1 + 2 * $m), ($y2 - $y1 + 2 * $m))
        $trou = New-Object Windows.Media.RectangleGeometry($zone, 10, 10)
        $C.TutoMasque.Data = New-Object Windows.Media.CombinedGeometry([Windows.Media.GeometryCombineMode]::Exclude, $exterieur, $trou)
        $C.TutoHalo.Margin = New-Object Windows.Thickness($zone.X, $zone.Y, 0, 0)
        $C.TutoHalo.Width = $zone.Width; $C.TutoHalo.Height = $zone.Height
        $C.TutoHalo.Visibility = 'Visible'

        # Carte : à droite pour la barre latérale, sinon au-dessus ou en dessous
        if ($zone.X -lt 270 -and ($zone.Right + 18 + $cw) -le ($w - 16)) {
            $gauche = $zone.Right + 18
            $haut = [Math]::Max(16, [Math]::Min($zone.Y + $zone.Height / 2 - $ch / 2, $h - $ch - 16))
        } else {
            $gauche = [Math]::Max(286, [Math]::Min($zone.Right - $cw, $w - $cw - 16))
            $haut = if ($zone.Bottom + 14 + $ch -le $h - 16) { $zone.Bottom + 14 } else { [Math]::Max(16, $zone.Y - $ch - 14) }
        }
    } else {
        $C.TutoMasque.Data = $exterieur
        $C.TutoHalo.Visibility = 'Collapsed'
        $gauche = ($w - $cw) / 2; $haut = ($h - $ch) / 2
    }
    $C.TutoCarte.Margin = New-Object Windows.Thickness($gauche, $haut, 0, 0)
}

# ---- Taille de la fenêtre : fixe, calée sur la résolution de l'écran
#
# L'interface est dessinée une seule fois pour 1600 x 960 (taille de référence), puis agrandie d'un bloc :
#   écran 1080p -> 1600 x 960   ·   1440p -> 2133 x 1280   ·   4K -> 3200 x 1920   (pixels réels)
# Même mise en page partout : rien ne se décale, le tutoriel tombe toujours au même endroit.
$Script:LargeurRef = 1600
$Script:HauteurRef = 960
$Script:MargeOmbre = 0

function Get-FormatEcran([int]$HauteurForcee = 0) {
    $ecran = [Windows.Forms.Screen]::FromPoint([Windows.Forms.Cursor]::Position)
    # Facteur d'échelle Windows (100 %, 150 %, 200 %...) : pixels réels par unité WPF
    $dpi = [Windows.Forms.Screen]::PrimaryScreen.Bounds.Height / [Windows.SystemParameters]::PrimaryScreenHeight
    if ($dpi -le 0) { $dpi = 1.0 }
    $hEcran = if ($HauteurForcee -gt 0) { $HauteurForcee } else { $ecran.Bounds.Height }
    $nom, $hauteur = if ($hEcran -ge 2160) { '4K', 1920 } elseif ($hEcran -ge 1440) { '1440p', 1280 } elseif ($hEcran -ge 1080) { '1080p', 960 } else { 'Petit écran', 960 }
    $reel = $hauteur / $Script:HauteurRef
    if ($HauteurForcee -le 0) {
        # Écran plus petit que prévu (portable 768p, barre des tâches épaisse) : on réduit pour tout faire tenir
        $wa = $ecran.WorkingArea
        $omb = 2 * $Script:MargeOmbre * $dpi
        $reel = [Math]::Min($reel, [Math]::Min(($wa.Height - $omb) / $Script:HauteurRef, ($wa.Width - $omb) / $Script:LargeurRef))
    } else { $dpi = 1.0 }
    return [pscustomobject]@{ Nom = $nom; Reel = $reel; Echelle = $reel / $dpi; Dpi = $dpi; Ecran = $ecran }
}

function Set-TailleFenetre($Format) {
    $f = $Script:Fenetre
    $e = $Format.Echelle
    $Script:C.Cadre.LayoutTransform = New-Object Windows.Media.ScaleTransform($e, $e)
    $f.Width = $Script:LargeurRef * $e + 2 * $Script:MargeOmbre
    $f.Height = $Script:HauteurRef * $e + 2 * $Script:MargeOmbre
    # Centrée sur l'écran où se trouve la souris
    $wa = $Format.Ecran.WorkingArea; $d = $Format.Dpi
    $f.Left = $wa.Left / $d + ($wa.Width / $d - $f.Width) / 2
    $f.Top = [Math]::Max($wa.Top / $d, $wa.Top / $d + ($wa.Height / $d - $f.Height) / 2)
}
# ---- Écran d'accueil (premier lancement) : connexion Discord obligatoire, puis dossiers FiveM et GTA V

function Get-EtapeAccueil {
    if ($Script:Config.serveur -and -not (Get-SessionDiscord)) { return 'discord' }
    $p = Get-Parametres
    if (-not ($p -and $p.dossiers_ok) -or -not $Script:CheminFiveM -or -not (Find-CheminGta $Script:CheminFiveM)) { return 'dossiers' }
    return $null
}

function Set-EtatDossier($Icone, $Texte, [string]$Chemin, [string]$Absent) {
    if ($Chemin) {
        $Icone.Text = [string][char]0xE73E; $Icone.Foreground = New-PinceauFige '#30D158'
        $Texte.Text = $Chemin
    } else {
        $Icone.Text = [string][char]0xE7BA; $Icone.Foreground = New-PinceauFige '#FF9F0A'
        $Texte.Text = $Absent
    }
}

function Show-Bienvenue([string]$Etape) {
    $C = $Script:C
    $Script:EtapeBienvenue = $Etape
    $C.Bienvenue.Visibility = 'Visible'
    if (-not $Script:LogoBienvenue) { $Script:LogoBienvenue = New-ImageBrush $Script:FichierLogo 200 }
    if ($Script:LogoBienvenue) { $C.BienvenueLogo.Background = $Script:LogoBienvenue }
    $avecDiscord = [bool]$Script:Config.serveur
    if ($Etape -eq 'discord') {
        $C.BienvenueEtape.Text = 'ÉTAPE 1 SUR 2'
        $C.BienvenueTitre.Text = 'Bienvenue sur 7734'
        $C.BienvenueTexte.Text = 'Connecte-toi avec ton compte Discord pour accéder à mes packs graphiques FiveM. Ils sont gratuits pour les membres du serveur Discord 7734.'
        $C.EtapeDiscord.Visibility = 'Visible'; $C.EtapeDossiers.Visibility = 'Collapsed'
        if ($Script:AttenteDiscord) {
            $C.TxtBtnBienvenue.Text = 'Annuler'
            $C.TxtBienvenueStatut.Text = 'Termine la connexion dans ton navigateur, puis reviens ici.'
        } else {
            $C.TxtBtnBienvenue.Text = 'Se connecter avec Discord'
            $C.TxtBienvenueStatut.Text = 'Ton navigateur va s''ouvrir sur Discord. 7734 ne voit que ton pseudo, ta photo et ton appartenance au serveur.'
        }
        return
    }
    $s = Get-SessionDiscord
    $C.BienvenueEtape.Text = if ($avecDiscord) { 'ÉTAPE 2 SUR 2' } else { 'PREMIER LANCEMENT' }
    $C.BienvenueTitre.Text = if ($s -and $s.Nom) { "Salut $($s.Nom) !" } else { 'Tes dossiers de jeu' }
    $C.BienvenueTexte.Text = '7734 a cherché FiveM et GTA V sur ton PC. Vérifie les dossiers, ou choisis-les toi-même s''ils sont introuvables.'
    $C.EtapeDiscord.Visibility = 'Collapsed'; $C.EtapeDossiers.Visibility = 'Visible'
    $gta = Find-CheminGta $Script:CheminFiveM
    Set-EtatDossier $C.TxtEtatFiveM $C.TxtBienvenueFiveM $Script:CheminFiveM 'Introuvable : choisis le dossier FiveM.app'
    Set-EtatDossier $C.TxtEtatGta $C.TxtBienvenueGta $gta 'Introuvable : choisis le dossier qui contient GTA5.exe'
    $C.BtnBienvenueContinuer.IsEnabled = [bool]$Script:CheminFiveM -and [bool]$gta
}

function Select-DossierFiveM {
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Sélectionnez le dossier FiveM.app (clic droit sur FiveM > Ouvrir l''emplacement du fichier)'
    if ($Script:CheminFiveM) { $dlg.SelectedPath = $Script:CheminFiveM }
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $p = Resolve-CheminFiveM $dlg.SelectedPath
    if ($p) { $Script:CheminFiveM = $p; Save-Parametres $p; Update-Installe; Update-EtatsPacks }
    else { $null = Show-Alerte 'Dossier invalide' 'Ce dossier ne ressemble pas à FiveM.app (il ne contient pas de dossier « citizen »).' }
}

function Select-DossierGta {
    $dlg = New-Object Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Sélectionnez le dossier de GTA V (celui qui contient GTA5.exe)'
    $actuel = Find-CheminGta $Script:CheminFiveM
    if ($actuel) { $dlg.SelectedPath = $actuel }
    if ($dlg.ShowDialog() -ne 'OK') { return }
    $p = Resolve-CheminGta $dlg.SelectedPath
    if ($p) { Set-Parametre 'chemin_gta' $p; Update-Installe }
    else { $null = Show-Alerte 'Dossier invalide' 'Ce dossier ne contient pas GTA5.exe. Choisis le dossier d''installation de GTA V.' }
}

function Start-Interface {
    # Format de l'écran avant tout chargement d'image : les images sont décodées à la bonne finesse (nettes en 4K)
    $forcee = if ($CaptureEcran -match '^\d+$') { [int]$CaptureEcran } else { 0 }
    $Script:FormatEcran = Get-FormatEcran $forcee
    $Script:EchelleImages = [Math]::Max(1.0, $Script:FormatEcran.Reel)
    $config = Get-Config
    $Script:Config = $config
    Set-Catalogue $config   # packs et actualités programmés dans 7734 Studio : cachés jusqu'à leur sortie
    $Script:PacksPerso = @()
    $Script:Packs = $Script:PacksPublics
    $Script:Depot = [string]$config.depot_github
    $Script:IndexPack = -1
    $titre = if ($config.nom_installateur) { [string]$config.nom_installateur } else { 'Packs graphiques' }
    $sousTitre = if ($config.sous_titre) { [string]$config.sous_titre } else { 'Packs graphiques FiveM' }
    $accent = '#FF375F'
    if ($config.couleur -and $config.couleur -match '^#[0-9A-Fa-f]{6}$') { $accent = $config.couleur }

    # Accent en ressource dynamique : la couleur peut changer à la volée (couleur de chaque pack)
    $xaml = $Script:Xaml.Replace('__ACCENT__', $accent).Replace('__TITRE__', [Security.SecurityElement]::Escape($titre)).Replace('{StaticResource Accent}', '{DynamicResource Accent}')
    # Identité propre dans la barre des tâches (sinon la fenêtre apparaît avec l'icône de PowerShell)
    $Script:BarreOk = $false
    foreach ($d in (Join-Path $PSScriptRoot 'BarreDesTaches.dll'), (Join-Path $PSScriptRoot 'sortie\BarreDesTaches.dll')) {
        if (-not $Script:BarreOk -and (Test-Path -LiteralPath $d)) {
            try { Add-Type -Path $d; [BarreDesTaches]::DefinirIdentite('7734.PacksGFX'); $Script:BarreOk = $true } catch { }
        }
    }

    $win = [Windows.Markup.XamlReader]::Parse($xaml)
    $Script:Fenetre = $win
    if ($Script:BarreOk) {
        $win.Add_SourceInitialized({
            try {
                $h = (New-Object Windows.Interop.WindowInteropHelper($Script:Fenetre)).Handle
                # Si l'utilisateur épingle l'app : c'est 7734.exe (et son icône) qui est épinglé, pas PowerShell
                [BarreDesTaches]::ConfigurerFenetre($h, '7734.PacksGFX', $env:PACKGFX_EXE, '7734')
            } catch { }
            # Coins arrondis par Windows 11 (fenêtre opaque, rendu accéléré : bien plus fluide qu'une fenêtre transparente)
            try { [BarreDesTaches]::ArrondirFenetre((New-Object Windows.Interop.WindowInteropHelper($Script:Fenetre)).Handle) } catch { }
        })
    }

    $Script:C = @{}
    $noms = 'TxtMoisMeta', 'PageCatalogue', 'ListePacksOfficiels', 'TxtAucunPack', 'BtnQuantV', 'ScenePacks', 'CarFond', 'CarScene', 'CarPrec', 'CarSuiv', 'CarInfo', 'CarSur', 'CarNom', 'CarMeta', 'CarInstaller', 'CarVoir', 'CarPoints', 'BtnAvantApres', 'BarreOutils', 'ZoneAvis', 'TxtAvisMoyenne', 'TxtAvisEtoiles', 'TxtAvisNombre', 'TxtAvisFormTitre', 'EtoilesAvis', 'TxtAvisTexte', 'BtnAvisSupprimer', 'BtnAvisPublier', 'TxtAvisInfo', 'ListeAvis', 'TxtCheminGta', 'BtnOuvrirGta', 'BtnParcourirGta', 'Bienvenue', 'BienvenueLogo', 'BienvenueEtape', 'BienvenueTitre', 'BienvenueTexte', 'EtapeDiscord', 'BtnBienvenueDiscord', 'TxtBtnBienvenue', 'TxtBienvenueStatut', 'EtapeDossiers', 'TxtEtatFiveM', 'TxtBienvenueFiveM', 'BtnBienvenueFiveM', 'TxtEtatGta', 'TxtBienvenueGta', 'BtnBienvenueGta', 'BtnBienvenueContinuer', 'RondCompte', 'TxtKickerPack', 'CarteCompte', 'TxtCompteInitiale', 'TxtCompteNom', 'TxtCompteSous', 'BtnCompte', 'CarteHero', 'Cadre', 'CadreGalerie', 'BadgeEtiquette', 'TxtEtiquette', 'Cote', 'Pages', 'BtnFermer', 'BtnReduire', 'LogoPetit', 'TxtTitre', 'TxtInstalle', 'TxtInstalleDate',
            'ListePacks', 'ListeOutils', 'PagePack', 'PageImport', 'PageParametres', 'ChkNotifs', 'TxtVersionApp', 'BtnVerifMaj', 'BtnRevoirTuto', 'ZoneActus', 'GrilleInfos',
            'LignePropre', 'TxtPropre', 'TxtPropreSous', 'ChkPropre',
            'HeroGrille', 'HeroFond', 'HeroCouverture', 'TxtNomPack', 'TxtVersion', 'BtnInstaller', 'TxtDesc', 'TxtChemin', 'BtnOuvrir', 'BtnParcourir',
            'FondImport', 'EtapeQ1', 'EtapeQ2', 'EtapeQ3', 'ZoneDepot', 'CadreDepot', 'TxtDepot', 'TxtDepotSous', 'BtnChoisirFichier', 'BtnInstallerMaj',
            'BtnViderCache', 'ListeCache', 'TxtCacheTotal',
            'ListeCouches', 'BtnVanilla', 'TxtVanilla', 'BtnAnnulerDerniere', 'BtnToutRestaurer', 'TxtSauvRegl2', 'TxtSauvRegl2Sous', 'BtnRestaurerReglages',
            'ZoneProgression', 'Barre', 'TxtStatut', 'BtnDetails', 'ZoneLog', 'TxtLog',
            'CarteInstalle', 'CarteProgression', 'TxtProgTitre', 'TxtProgNom', 'TxtEta', 'BtnArreter',
            'Voile', 'LogoAlerte', 'AlerteTitre', 'AlerteMessage', 'AlerteNon', 'AlerteOui',
            'ZoneQuantV', 'ListeOptionsQuantV', 'TxtNoteImport',
            'ZoneComparateur', 'Comparateur', 'CompAvant', 'CompApres', 'CompTrait', 'CompPoignee', 'CompPiste', 'CompOnglets',
            'PageCommu', 'ZoneSondage', 'TxtSondageQuestion', 'TxtSondageSous', 'ListeChoix', 'TxtSondageInfo',
            'BtnVoter', 'ListeActus', 'TxtAucuneActu',
            'ListeAccueil', 'TeinteHaut', 'PageAccueil', 'TxtAccueilTitre', 'CarteMois', 'GrilleMois', 'MoisFond', 'TxtMoisBadge',
            'TxtMoisNom', 'TxtMoisDesc', 'BtnMoisInstaller', 'BtnMoisVoir', 'MoisCouverture', 'CarteProchain', 'GrilleProchain',
            'ProchainFond', 'TxtProchainTitre', 'TxtProchainIndice', 'Compteur', 'CptJ', 'CptH', 'CptM', 'CptS', 'TxtProchainDate',
            'BadgePerf', 'TxtPerf', 'AvertPerf', 'TxtAvertPerf', 'ZoneHistorique', 'ListeHistorique', 'ZoneGalerie', 'GalImage', 'GalPrec', 'GalSuiv', 'TxtGalCompte', 'GalMiniatures',
            'Racine', 'BtnAide', 'Tuto', 'TutoMasque', 'TutoHalo', 'TutoCarte', 'TutoLogo', 'TutoEtape', 'TutoTitre',
            'TutoTexte', 'TutoPiste', 'TutoRemplissage', 'TutoPasser', 'TutoPrecedent', 'TutoSuivant',
            'TxtArchives', 'TxtArchivesSous', 'BtnViderArchives',
            'ZoneCommande', 'TxtCmdAmbiance', 'SegCmdStyle', 'SegCmdFps', 'TxtCmdMessage', 'TxtCmdInfo', 'BtnCommander',
            'PageComposer', 'ListeEtapesCreateur', 'TxtEtapeKicker', 'TxtEtapeTitre', 'ZoneChoix', 'ListeChoixCreateur', 'TxtCatalogueVide',
            'ZoneRecap', 'ListeRecapChoix', 'TxtNomRecette', 'TxtTailleRecette', 'TxtNiveauFps', 'TxtFpsRecette', 'AlerteConflit', 'TxtConflit',
            'BtnEtapePrec', 'BtnEtapeSuiv', 'BtnEnregistrerRecette', 'BtnInstallerRecette', 'TxtInfoRecette', 'ListeRecettes',
            'ZonePacksPerso', 'ListePacksPerso', 'TxtPacksCustom', 'PageBientot', 'FondBientot', 'ZonePacksJoueurs', 'BtnComposerCommu', 'ListePacksJoueurs', 'TxtPacksJoueurs'
    foreach ($n in $noms) { $Script:C[$n] = $win.FindName($n) }
    $C = $Script:C
    $Script:UI = @{ Log = $C.TxtLog; Barre = $C.Barre; Statut = $C.TxtStatut; Eta = $C.TxtEta }
    $Script:CouleurMarque = [Windows.Media.ColorConverter]::ConvertFromString($accent)
    $Script:CouleurCourante = $Script:CouleurMarque
    $Script:BrosseAccent = New-Object Windows.Media.SolidColorBrush($Script:CouleurMarque)
    # Couleur d'accent en ressource dynamique (BaseObject : WPF doit recevoir la brosse elle-même, pas l'enveloppe PowerShell)
    Set-BrosseAccent $Script:CouleurMarque
    $Script:BrosseCadre = $C.CadreDepot.Stroke

    # Coins arrondis des cartes « À la une » (les fonds flous débordent volontairement)
    foreach ($g in @($C.GrilleProchain)) {
        $g.Add_SizeChanged({
            param($s, $e)
            $r = 19   # coin de la carte (20) moins sa bordure (1)
            $s.Clip = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, $s.ActualWidth, $s.ActualHeight)), $r, $r)
        })
    }
    # Galerie et comparateur grandissent avec la fenêtre (proportion ~2,2:1, entre 300 et 500 px de haut)
    $C.ZoneGalerie.Add_SizeChanged({ param($s, $e) $Script:C.CadreGalerie.Height = [Math]::Max(300, [Math]::Min(500, $s.ActualWidth / 2.2)) })
    $C.ZoneComparateur.Add_SizeChanged({ param($s, $e) $Script:C.Comparateur.Height = [Math]::Max(300, [Math]::Min(500, $s.ActualWidth / 2.2)) })
    # Compte à rebours du prochain pack (mis à jour chaque seconde quand la page est affichée)
    $Script:Minuteur = New-Object Windows.Threading.DispatcherTimer
    $Script:Minuteur.Interval = [TimeSpan]::FromSeconds(1)
    $Script:Minuteur.Add_Tick({ if ($Script:C.PageAccueil.Visibility -eq 'Visible') { Update-Compteur } })
    $Script:Minuteur.Start()
    # Galerie
    $C.GalPrec.Add_Click({ Set-ImageGalerie ($Script:IndexGalerie - 1) })
    $C.GalSuiv.Add_Click({ Set-ImageGalerie ($Script:IndexGalerie + 1) })
    # À la une
    $C.BtnMoisVoir.Add_Click({ $i = [int]$Script:Vedette; if ($i -ge 0 -and $i -lt $Script:Packs.Count) { $Script:C.ListePacks.SelectedIndex = $i } })
    $C.BtnMoisInstaller.Add_Click({
        # Installe le pack mis en avant (choisi dans le carrousel)
        $i = [int]$Script:Vedette
        if ($i -lt 0 -or $i -ge $Script:Packs.Count) { return }
        $Script:C.ListePacks.SelectedIndex = $i
        Start-InstallPack $i $false
    })
    # Carrousel de la page « Packs »
    $C.CarPrec.Add_Click({ Set-IndexCarrousel ($Script:IndexCarrousel - 1) })
    $C.CarSuiv.Add_Click({ Set-IndexCarrousel ($Script:IndexCarrousel + 1) })
    $C.CarVoir.Add_Click({ $i = Get-PackCarrousel; if ($i -ge 0 -and $i -lt $Script:Packs.Count) { $Script:C.ListePacks.SelectedIndex = $i } })
    $C.CarInstaller.Add_Click({
        $i = Get-PackCarrousel
        if ($i -lt 0 -or $i -ge $Script:Packs.Count) { return }
        $Script:C.ListePacks.SelectedIndex = $i
        Start-InstallPack $i $false
    })
    $C.ScenePacks.Add_PreviewMouseWheel({
        param($s, $e)
        $e.Handled = $true
        # Un cran de molette = un pack (pas plus d'un changement toutes les 250 ms)
        $now = [Environment]::TickCount
        if ($Script:DerniereMolette -and ($now - $Script:DerniereMolette) -lt 250) { return }
        $Script:DerniereMolette = $now
        Set-IndexCarrousel ($Script:IndexCarrousel + $(if ($e.Delta -gt 0) { -1 } else { 1 }))
    })
    $C.ScenePacks.Add_SizeChanged({ if ($Script:CartesCarrousel) { Set-IndexCarrousel $Script:IndexCarrousel -SansAnimation } })
    $C.BtnAvantApres.Add_Click({ $Script:C.ZoneComparateur.BringIntoView() })
    $C.BtnQuantV.Add_Click({ Reset-PageImport; Select-Outil 'PageImport' })

    # Logo et icône
    # Bannière : coins arrondis (le fond flou déborde volontairement, on le découpe)
    # Comparateur avant / après : clic et glisser (ne déplace pas la fenêtre)
    $C.Comparateur.Add_MouseLeftButtonDown({
        param($s, $e)
        $g = $Script:C.Comparateur
        $null = $g.CaptureMouse()
        Set-Comparateur ($e.GetPosition($g).X / [Math]::Max(1, $g.ActualWidth))
        $e.Handled = $true
    })
    $C.Comparateur.Add_MouseMove({
        param($s, $e)
        $g = $Script:C.Comparateur
        if ($g.IsMouseCaptured) { Set-Comparateur ($e.GetPosition($g).X / [Math]::Max(1, $g.ActualWidth)) }
    })
    $C.Comparateur.Add_MouseLeftButtonUp({ $Script:C.Comparateur.ReleaseMouseCapture() })
    $C.Comparateur.Add_SizeChanged({
        $g = $Script:C.Comparateur
        $g.Clip = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, $g.ActualWidth, $g.ActualHeight)), 14, 14)
        Set-Comparateur $Script:RatioComp
    })
    $Script:RatioComp = 0.5

    # Sondage (accueil)
    $C.BtnVoter.Add_Click({
        $choix = @($Script:C.ListeChoix.Children | Where-Object { $_.IsChecked } | ForEach-Object { [string]$_.Tag })[0]
        if (-not $choix) { return }
        $Script:C.BtnVoter.IsEnabled = $false
        $Script:C.BtnVoter.Content = 'Envoi…'
        Invoke-Rafraichir
        try {
            Send-VoteSondage $Script:Config.sondage $choix
            Set-Parametre "vote_$($Script:Config.sondage.id)" $choix
            $Script:ResultatsSondage = $null
            Update-ActusSondage
        } catch {
            $Script:C.BtnVoter.Content = 'Voter'
            $Script:C.BtnVoter.IsEnabled = $true
            $null = Show-Alerte 'Vote non envoyé' $_.Exception.Message
        }
    })

    $C.HeroGrille.Add_SizeChanged({
        $g = $Script:C.HeroGrille
        $g.Clip = New-Object Windows.Media.RectangleGeometry((New-Object Windows.Rect(0, 0, $g.ActualWidth, $g.ActualHeight)), 16, 16)
    })
    $petit = New-ImageBrush $Script:FichierLogo 160
    if ($petit) { $C.LogoPetit.Background = $petit; $C.LogoAlerte.Background = $petit; $C.TutoLogo.Background = $petit }
    if (Test-Path -LiteralPath $Script:FichierLogo) {
        # Chargé en mémoire (OnLoad) pour ne pas verrouiller logo.png
        try {
            $ico = New-Object Windows.Media.Imaging.BitmapImage
            $ico.BeginInit(); $ico.CacheOption = 'OnLoad'; $ico.DecodePixelWidth = 256
            $ico.UriSource = New-Object Uri($Script:FichierLogo); $ico.EndInit(); $ico.Freeze()
            $win.Icon = $ico
        } catch { }
    }
    $C.TxtTitre.Text = $titre
    $Script:VersionApp = $null
    $fv = Join-Path $PSScriptRoot 'version.txt'
    if (Test-Path -LiteralPath $fv) { $Script:VersionApp = (Get-Content -LiteralPath $fv -Raw).Trim() }

    # Listes de la barre latérale (packs publics + packs perso du joueur connecté)
    if (-not $Script:ConfigDuCache -and $Script:Config.serveur -and (Get-SessionDiscord)) { try { $null = Update-PacksPerso } catch { } }
    Update-ListePacks
    $Script:Outils = @(
        [pscustomobject]@{ Nom = 'Accueil';          Icone = [string][char]0xE80F; Page = 'PageAccueil';    Badge = [Windows.Visibility]::Collapsed },
        [pscustomobject]@{ Nom = '7734 Packs';       Icone = [string][char]0xE8F1; Page = 'PageCatalogue';  Badge = [Windows.Visibility]::Collapsed },
        [pscustomobject]@{ Nom = 'Créer votre pack'; Icone = [string][char]0xE71D; Page = 'PageComposer';   Badge = [Windows.Visibility]::Collapsed },
        [pscustomobject]@{ Nom = 'Packs customs';    Icone = [string][char]0xE716; Page = 'PageCommu';      Badge = [Windows.Visibility]::Collapsed },
        [pscustomobject]@{ Nom = 'Paramètres';       Icone = [string][char]0xE713; Page = 'PageParametres'; Badge = [Windows.Visibility]::Collapsed }
    )
    if (-not $Script:CreateurActif) { $Script:Outils = @($Script:Outils | Where-Object { $_.Page -ne 'PageComposer' }) }
    $C.ListeOutils.ItemsSource = $Script:Outils
    $C.ListeAccueil.ItemsSource = @([pscustomobject]@{ Nom = 'À la une'; Icone = [string][char]0xE734 })

    $Script:CheminFiveM = Find-CheminFiveM
    try { Clear-TelechargementsAnciens } catch { }
    $Script:EstAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Initialize-Commande
    Reset-PageImport

    # ---- Événements : fenêtre
    $win.Add_MouseLeftButtonDown({ try { $Script:Fenetre.DragMove() } catch { } })
    $C.BtnFermer.Add_Click({ if (-not $Script:Occupe) { $Script:Fenetre.Close() } })
    $C.BtnReduire.Add_Click({ $Script:Fenetre.WindowState = 'Minimized' })
    $win.Add_Closing({ param($s, $e) if ($Script:Occupe) { $e.Cancel = $true } })
    Set-TailleFenetre $Script:FormatEcran
    # Cartes avec fond flou et ombre : rendues une fois puis gardées en image (pas recalculées à chaque flocon qui passe)
    foreach ($carte in $C.CarteHero, $C.CarteMois, $C.CarteProchain) { if ($carte) { $carte.CacheMode = New-Object Windows.Media.BitmapCache([Math]::Max(1.0, $Script:FormatEcran.Reel)) } }

    $C.AlerteOui.Add_Click({ $Script:ReponseAlerte = $true;  if ($Script:CadreAlerte) { $Script:CadreAlerte.Continue = $false } })
    $C.AlerteNon.Add_Click({ $Script:ReponseAlerte = $false; if ($Script:CadreAlerte) { $Script:CadreAlerte.Continue = $false } })

    $C.BtnDetails.Add_Click({
        $z = $Script:C.ZoneProgression
        if ($z.Visibility -eq 'Visible') { $z.Visibility = 'Collapsed'; $Script:C.BtnDetails.Content = 'Détails' }
        else { $z.Visibility = 'Visible'; $Script:C.BtnDetails.Content = 'Masquer les détails' }
    })

    # ---- Navigation
    $C.ListePacks.Add_SelectionChanged({
        $i = $Script:C.ListePacks.SelectedIndex
        if ($i -lt 0) { return }
        # Page d'un pack : l'onglet « Packs » reste allumé dans la barre (sans changer de page)
        $Script:NavSilencieux = $true
        $onglet = if (Test-PackCustom $Script:Packs[$i]) { 'PageCommu' } else { 'PageCatalogue' }
        $Script:C.ListeOutils.SelectedIndex = [array]::IndexOf(@($Script:Outils | ForEach-Object { $_.Page }), $onglet)
        $Script:NavSilencieux = $false
        $Script:C.ListeAccueil.SelectedIndex = -1
        Show-Page 'PagePack'
        Show-Pack $i
    })
    $C.ListeOutils.Add_SelectionChanged({
        $i = $Script:C.ListeOutils.SelectedIndex
        if ($i -lt 0 -or $Script:NavSilencieux) { return }
        $Script:C.ListePacks.SelectedIndex = -1
        $Script:C.ListeAccueil.SelectedIndex = -1
        Show-Page $Script:Outils[$i].Page
    })
    $C.ListeAccueil.Add_SelectionChanged({
        if ($Script:C.ListeAccueil.SelectedIndex -lt 0) { return }
        $Script:C.ListePacks.SelectedIndex = -1
        $Script:C.ListeOutils.SelectedIndex = -1
        Show-Page 'PageAccueil'
    })

    # ---- Page pack
    $C.BtnOuvrir.Add_Click({ if ($Script:CheminFiveM) { Start-Process explorer.exe $Script:CheminFiveM } })
    $C.BtnParcourir.Add_Click({ Select-DossierFiveM })
    $C.BtnParcourirGta.Add_Click({ Select-DossierGta })
    $C.BtnOuvrirGta.Add_Click({ $g = Find-CheminGta $Script:CheminFiveM; if ($g) { Start-Process explorer.exe $g } })

    # ---- Avis
    $C.BtnAvisPublier.Add_Click({ Send-Avis 'POST' })
    $C.BtnAvisSupprimer.Add_Click({ if (Show-Alerte 'Supprimer ton avis ?' 'Ton avis et ta note disparaîtront de ce pack.' $true 'Supprimer') { Send-Avis 'DELETE' } })

    # ---- Écran d'accueil
    $C.BtnBienvenueDiscord.Add_Click({ if ($Script:AttenteDiscord) { Stop-ConnexionDiscord } else { Start-ConnexionDiscord } })
    $C.BtnBienvenueFiveM.Add_Click({ Select-DossierFiveM; Show-Bienvenue 'dossiers' })
    $C.BtnBienvenueGta.Add_Click({ Select-DossierGta; Show-Bienvenue 'dossiers' })
    $C.BtnBienvenueContinuer.Add_Click({
        Set-Parametre 'dossiers_ok' $true
        $Script:EtapeBienvenue = $null
        $Script:C.Bienvenue.Visibility = 'Collapsed'
        Update-Installe; Update-EtatsPacks
        if ($Script:IndexPack -ge 0) { Show-Avis $Script:Packs[$Script:IndexPack] }
    })
    $C.BtnInstaller.Add_Click({ Start-InstallPack $Script:IndexPack $false })

    # ---- Page import
    $C.BtnChoisirFichier.Add_Click({
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Title = 'Choisir le fichier de la mise à jour'
        $dlg.Filter = 'Archives (*.zip;*.rar;*.7z)|*.zip;*.rar;*.7z'
        if ($dlg.ShowDialog($Script:Fenetre)) { Select-FichierMaj $dlg.FileName }
    })
    $C.ZoneDepot.Add_DragOver({ param($s, $e) $e.Effects = 'Copy'; $e.Handled = $true })
    $C.ZoneDepot.Add_DragEnter({ $Script:C.CadreDepot.Stroke = $Script:BrosseAccent })
    $C.ZoneDepot.Add_DragLeave({ $Script:C.CadreDepot.Stroke = $Script:BrosseCadre })
    $C.ZoneDepot.Add_Drop({
        param($s, $e)
        $Script:C.CadreDepot.Stroke = $Script:BrosseCadre
        $f = $e.Data.GetData([Windows.DataFormats]::FileDrop)
        if ($f) { Select-FichierMaj ([string]$f[0]) }
    })
    $C.BtnInstallerMaj.Add_Click({
        if (-not $Script:FichierMaj) { return }
        if (-not $Script:CheminFiveM) { $null = Show-Alerte 'FiveM introuvable' 'Indiquez le dossier FiveM.app depuis la page d''un pack.'; return }
        $nom = [IO.Path]::GetFileName($Script:FichierMaj)
        $f = $Script:FichierMaj
        if ($Script:InfosQuantV) {
            $choix = Get-ChoixQuantV
            $resume = 'Part1 + Part2'
            if ($choix.Options.Count -gt 0) { $resume += ' + {0} option{1}' -f $choix.Options.Count, $(if ($choix.Options.Count -gt 1) { 's' } else { '' }) }
            if ($choix.Preset) { $resume += ' + preset' }
            $detailEnb = if (Test-EnbPlugins $Script:CheminFiveM) { ' L''ENB de votre pack est conservé.' } else { '' }
            if (-not (Show-Alerte "Installer « $nom » ?" "$resume. L'ancien ReShade est mis de côté (pas supprimé) et tout reste annulable depuis Paramètres.$detailEnb" $true 'Installer')) { return }
            Invoke-Operation $Script:C.BtnInstallerMaj 'Installation…' {
                Install-QuantV $f $Script:CheminFiveM $choix
                Set-Progression 100 'QuantV installé.'
                Reset-PageImport
                if (Test-ReShadeAutorise $Script:CheminFiveM) {
                    $null = Show-Alerte 'QuantV est installé' 'Lancez FiveM pour en profiter. Le menu ReShade s''ouvre avec la touche Début (Home). En cas de souci, annulez depuis Paramètres.'
                } else {
                    $null = Show-Alerte 'Dernière étape : autoriser ReShade' 'Lancez FiveM et appuyez sur F8 au menu principal. Copiez le code à la fin de l''erreur rouge « Blocked load ». Fermez FiveM et ajoutez dans FiveM.app\CitizenFX.ini, sous [Addons] : ReShade5=ID:VOTRE_CODE acknowledged that ReShade 5.x has a bug that will lead to game crashes'
                }
            }
        } else {
            if (-not (Show-Alerte "Installer « $nom » ?" 'La mise à jour sera installée par-dessus ce qui est en place. Les fichiers remplacés sont sauvegardés.' $true 'Installer')) { return }
            Invoke-Operation $Script:C.BtnInstallerMaj 'Installation…' {
                Install-MiseAJour $f $Script:CheminFiveM
                Set-Progression 100 'Mise à jour installée.'
                Reset-PageImport
                $null = Show-Alerte 'Mise à jour installée' 'Lancez FiveM pour en profiter. En cas de souci, annulez-la depuis Paramètres.'
            }
        }
    })

    # ---- Page cache
    $C.BtnViderCache.Add_Click({
        if (-not (Show-Alerte 'Vider le cache de FiveM ?' 'Les fichiers temporaires seront supprimés définitivement. Vos fichiers de jeu, réglages et packs ne sont pas touchés.' $true 'Vider')) { return }
        Invoke-Operation $Script:C.BtnViderCache 'Nettoyage…' {
            $libere = Clear-CacheFiveM $Script:CheminFiveM
            Set-Progression 100 "Cache vidé : $(Format-Taille $libere) libérés."
            $null = Show-Alerte 'Cache vidé' "$(Format-Taille $libere) libérés. FiveM recréera le cache au prochain lancement."
        }
    })

    # ---- Page sauvegardes
    $C.BtnArreter.Add_Click({
        if (-not $Script:ArretPossible) { return }
        if (Show-Alerte 'Arrêter le téléchargement ?' 'Rien ne sera installé. Ce qui est déjà téléchargé est gardé : tu pourras reprendre plus tard sans tout retélécharger.' $true 'Arrêter' 'Continuer') {
            $Script:DemandeArret = $true
            $Script:C.TxtStatut.Text = 'Arrêt du téléchargement…'
        }
    })
    $C.BtnAnnulerDerniere.Add_Click({
        $couches = @(Get-Couches $Script:CheminFiveM)
        if ($couches.Count -eq 0) { return }
        $nom = $couches[-1].Etat.nom
        if (-not (Show-Alerte "Annuler « $nom » ?" 'Les fichiers seront remis exactement comme avant cette installation.' $true 'Annuler l''installation')) { return }
        Invoke-Operation $null '' { Assert-FiveMFerme; $null = Remove-DerniereCouche $Script:CheminFiveM; Set-Progression 100 "« $nom » annulé." }
    })
    # ---- Compte Discord (packs perso)
    $C.BtnCompte.Add_Click({
        if ($Script:AttenteDiscord) { Stop-ConnexionDiscord; return }
        if (Get-SessionDiscord) {
            if (-not (Show-Alerte 'Se déconnecter ?' 'Tes packs perso disparaîtront de la liste jusqu''à ta prochaine connexion. Un pack perso déjà installé reste en place.' $true 'Déconnexion')) { return }
            $persoAffiche = $Script:IndexPack -ge 0 -and $Script:IndexPack -lt $Script:Packs.Count -and [bool]$Script:Packs[$Script:IndexPack].perso
            Disconnect-Discord
            Update-ListePacks
            if ($persoAffiche) { $Script:IndexPack = -1; Select-Outil 'PageAccueil' }
            # Connexion obligatoire : retour à l'écran d'accueil
            if ($Script:Config.serveur) { Show-Bienvenue 'discord' }
            return
        }
        Start-ConnexionDiscord
    })
    $win.Add_Closed({
        try { Stop-ConnexionDiscord } catch { }
        if ($Script:IconeNotif) { $Script:IconeNotif.Visible = $false; $Script:IconeNotif.Dispose() }
    })

    # ---- Paramètres de l'appli
    $C.ChkNotifs.Add_Click({ if (-not $Script:ChargementParam) { Set-Parametre 'notifs_off' (-not [bool]$Script:C.ChkNotifs.IsChecked) } })
    $C.BtnRevoirTuto.Add_Click({ if (-not $Script:Occupe) { Start-Tuto } })
    $C.BtnVerifMaj.Add_Click({
        $maj = $null
        try { $maj = Get-MiseAJourDisponible $Script:Depot $Script:VersionApp } catch { $null = Show-Alerte 'Vérification impossible' 'Vérifie ta connexion Internet et réessaie.'; return }
        if ($maj) { Invoke-VerifMiseAJour } else { $null = Show-Alerte 'L''appli est à jour' "Tu as la dernière version ($($Script:VersionApp))." }
    })

    # ---- Commande de pack perso, packs gardés
    $C.BtnCommander.Add_Click({ Send-Commande })

    # ---- Composer mon pack
    Reset-Composition
    $C.TxtNomRecette.Add_TextChanged({ $Script:Composition.Nom = $Script:C.TxtNomRecette.Text })
    $C.BtnEtapePrec.Add_Click({ Set-EtapeCreateur ([int]$Script:Composition.Etape - 1) })
    $C.BtnEtapeSuiv.Add_Click({ Set-EtapeCreateur ([int]$Script:Composition.Etape + 1) })
    $C.BtnEnregistrerRecette.Add_Click({ $null = Save-Composition })
    $C.BtnInstallerRecette.Add_Click({ $r = Save-Composition; if ($r) { Start-InstallRecette $r } })
    $C.BtnComposerCommu.Add_Click({ Select-Outil 'PageComposer' })
    $C.BtnViderArchives.Add_Click({
        $n = @(Get-ArchivesGardees).Count
        if ($n -eq 0) { return }
        if (-not (Show-Alerte 'Libérer la place ?' 'Les packs gardés sur ce PC seront supprimés. Tes packs installés restent en place ; pour revenir à un autre pack, il faudra simplement le retélécharger.' $true 'Libérer')) { return }
        $libere = Clear-ArchivesGardees
        Update-PageSauvegardes
        $null = Show-Alerte 'Place libérée' "$(Format-Taille $libere) libérés."
    })

    $C.BtnVanilla.Add_Click({
        if (-not (Show-Alerte 'Passer en jeu vanilla ?' 'Mods, ReShade et ENB seront mis de côté (rien n''est supprimé). Pour retrouver ton pack : « Quitter le vanilla » sur cette page.' $true 'Passer en vanilla')) { return }
        Invoke-Operation $null '' {
            if (Set-JeuVanilla $Script:CheminFiveM) { Set-Progression 100 'Jeu vanilla : aucun pack graphique actif.' }
            else { Set-Progression 100 'Déjà vanilla : aucun mod, ReShade ni ENB en place.' }
        }
    })
    $C.BtnToutRestaurer.Add_Click({
        if (-not (Show-Alerte 'Revenir aux graphismes d''origine ?' 'Tous les packs et mises à jour installés par l''application seront retirés, et vos fichiers d''origine remis en place.' $true 'Tout restaurer')) { return }
        Invoke-Operation $null '' { Assert-FiveMFerme; Remove-ToutesCouches $Script:CheminFiveM; Set-Progression 100 'Graphismes d''origine restaurés.' }
    })
    $C.BtnRestaurerReglages.Add_Click({
        if (-not (Show-Alerte 'Restaurer les paramètres ?' 'Les paramètres graphiques d''avant votre dernière modification seront remis en place.' $true 'Restaurer')) { return }
        Invoke-Operation $null '' { $null = Restore-Reglages; Set-Progression 100 'Paramètres précédents restaurés.' }
    })

    # ---- Tutoriel
    $C.BtnAide.Add_Click({ if (-not $Script:Occupe) { Start-Tuto } })
    $C.TutoPasser.Add_Click({ Stop-Tuto })
    $C.TutoPrecedent.Add_Click({ if ($Script:EtapeTuto -gt 0) { Show-EtapeTuto ($Script:EtapeTuto - 1) } })
    $C.TutoSuivant.Add_Click({
        if ($Script:EtapeTuto -ge $Script:EtapesActives.Count - 1) { Stop-Tuto } else { Show-EtapeTuto ($Script:EtapeTuto + 1) }
    })
    $win.Add_KeyDown({
        param($s, $e)
        if ($Script:C.Tuto.Visibility -ne 'Visible') {
            # Flèches gauche / droite : pack précédent / suivant dans le carrousel (sauf pendant la saisie d'un texte)
            if ($Script:C.PageCatalogue.Visibility -eq 'Visible' -and -not ($e.OriginalSource -is [Windows.Controls.TextBox])) {
                switch ($e.Key) {
                    'Left'   { Set-IndexCarrousel ($Script:IndexCarrousel - 1); $e.Handled = $true }
                    'Right'  { Set-IndexCarrousel ($Script:IndexCarrousel + 1); $e.Handled = $true }
                    'Return' { $i = Get-PackCarrousel; if ($i -ge 0) { $Script:C.ListePacks.SelectedIndex = $i }; $e.Handled = $true }
                }
            }
            return
        }
        switch ($e.Key) {
            'Escape' { Stop-Tuto; $e.Handled = $true }
            'Right'  { $Script:C.TutoSuivant.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Button]::ClickEvent))); $e.Handled = $true }
            'Return' { $Script:C.TutoSuivant.RaiseEvent((New-Object Windows.RoutedEventArgs([Windows.Controls.Button]::ClickEvent))); $e.Handled = $true }
            'Left'   { if ($Script:EtapeTuto -gt 0) { Show-EtapeTuto ($Script:EtapeTuto - 1) }; $e.Handled = $true }
        }
    })

    # ---- Démarrage
    if ($Script:Packs.Count -gt 0) {
        # On ouvre sur « À la une » (pack du mois, prochain pack, dernière actu)
        Select-Outil 'PageAccueil'
    } else { Select-Outil 'PageImport' }
    Update-Installe
    Update-EtatsPacks
    Update-BadgeCommu

    if (-not $Capture) {
        # Ce qui est déjà visible au lancement n'est pas annoncé en notification
        try { Send-Nouveautes -Silencieux } catch { }
        $Script:DerniereVerif = Get-Date
        # Retour sur la fenêtre : packs perso et catalogue rafraîchis (au plus une fois par minute)
        $win.Add_Activated({
            if (((Get-Date) - $Script:DerniereVerif).TotalSeconds -ge 60) { Start-VerifFond }
        })
        # Toutes les minutes : sorties programmées ; toutes les 10 min : nouveautés
        $Script:TicsVerif = 0
        $Script:MinuteurJouer = New-Object Windows.Threading.DispatcherTimer
        $Script:MinuteurJouer.Interval = [TimeSpan]::FromSeconds(5)
        $Script:MinuteurJouer.Add_Tick({
            $Script:TicsVerif++
            # Toutes les minutes : un pack ou une actualité programmé vient-il de sortir ?
            if ($Script:TicsVerif % 12 -eq 0 -and -not $Script:Occupe -and (Get-SignatureVisibles) -ne $Script:SignatureVisibles) {
                try { Show-Sorties } catch { }
            }
            if ($Script:TicsVerif -ge 120) { $Script:TicsVerif = 0; Start-VerifFond }
        })
        $Script:MinuteurJouer.Start()
    }

    # Une fois la fenêtre dessinée : vérification des mises à jour, puis tutoriel au premier lancement
    $param = Get-Parametres
    $Script:TutoAFaire = $false   # plus de tutoriel au premier lancement : l'écran d'accueil le remplace (bouton « ? » pour le revoir)
    # Écran d'accueil : connexion Discord obligatoire, puis dossiers du jeu (jusqu'à ce que tout soit en place)
    if (-not $Capture) { $etape = Get-EtapeAccueil; if ($etape) { Show-Bienvenue $etape } }
    elseif ($CaptureAccueil) { Show-Bienvenue $CaptureAccueil }
    if (-not $Capture) {
        $win.Add_ContentRendered({
            # 0. Config et packs perso à jour (en arrière-plan) quand l'appli s'est ouverte sur la config gardée
            if ($Script:ConfigDuCache) { try { Start-VerifFond } catch { } }
            # 1. Nouvelle version de l'application ?  2. Nouvelle version du pack installé ?  3. Tutoriel (premier lancement)
            try { Invoke-VerifMiseAJour } catch { Write-Journal "Vérification des mises à jour impossible : $($_.Exception.Message)" }
            if ($Script:TutoAFaire -and $Script:Fenetre.IsVisible) { Start-Tuto }
            elseif ($Script:Fenetre.IsVisible) {
                try { Invoke-VerifMajPacks } catch { Write-Journal "Vérification des packs impossible : $($_.Exception.Message)" }
            }
        })
    }

    if ($Capture) {
        # Mode capture (vérification visuelle) : rend la fenêtre dans un PNG puis quitte
        # Page Composer avec des mods déjà cochés (ids séparés par des virgules)
        if ($CaptureMods) { $Script:Composition = @{ Id = $null; Nom = 'Mon pack'; Selection = @($CaptureMods -split ','); Base = '' } }
        if ($CapturePage -eq 'PageAccueil') { Select-Outil 'PageAccueil' }
        elseif ($CapturePage) { Select-Outil $CapturePage }
        if ($CapturePack -ge 0) { $C.ListePacks.SelectedIndex = $CapturePack }
        if ($CaptureFichier) { Select-FichierMaj $CaptureFichier }
        # Captures publiables : pas de nom d'utilisateur Windows à l'écran
        $C.TxtChemin.Text = 'C:\Users\…\AppData\Local\FiveM\FiveM.app'
        if ($CaptureProgression) {
            $C.CarteInstalle.Visibility = 'Collapsed'; $C.CarteProgression.Visibility = 'Visible'
            $C.TxtProgTitre.Text = 'INSTALLATION EN COURS'; $C.TxtProgNom.Text = 'Miami'
            $C.Barre.Value = 38; $C.TxtStatut.Text = 'Téléchargement  ·  5,2 Go sur 8,2 Go  ·  24,6 Mo/s'; $C.TxtEta.Text = Format-Duree 125
        }
        if ($CaptureTuto -ge 0) {
            $win.Add_ContentRendered({
                Start-Tuto
                Show-EtapeTuto ([Math]::Min($CaptureTuto, $Script:EtapesActives.Count - 1))
                $Script:Fenetre.UpdateLayout()
            })
        }
        if ($CaptureAlerte) { $null = Show-Alerte 'Vider le cache de FiveM ?' 'Les fichiers temporaires seront supprimés définitivement. Vos fichiers de jeu, réglages et packs ne sont pas touchés.' $true 'Vider' }
        $win.Add_ContentRendered({
            $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$Script:Fenetre.ActualWidth, [int]$Script:Fenetre.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($Script:Fenetre.Content)
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create($Capture); $enc.Save($fs); $fs.Close()
            $Script:Fenetre.Close()
        })
    }

    [void]$win.ShowDialog()
}

try {
    Start-Interface
} catch {
    [void][Windows.MessageBox]::Show("Erreur au démarrage : $($_.Exception.Message)", 'Erreur', 'OK', 'Error')
}
