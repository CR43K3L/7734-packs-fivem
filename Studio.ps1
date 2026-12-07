# 7734 Studio : gestion du contenu de l'application (packs, actualités, sondage, Discord) et publication.
# Lancé par le raccourci « 7734 Studio ». Modifie packs.json et images\, puis publie sur GitHub.

param([string]$Capture, [string]$CapturePage, [switch]$SansInterface)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
# Moteur de l'application (liens Drive, lecture des formulaires Google, utilitaires).
# Ses paramètres arrivent dans ce même contexte : on garde les nôtres de côté.
$capStudio = $Capture; $pageStudio = $CapturePage; $sansUI = $SansInterface
. (Join-Path $PSScriptRoot 'Installateur.ps1') -ChargerSeulement
$Capture = $capStudio; $CapturePage = $pageStudio; $SansInterface = $sansUI

function New-ImageBrush([string]$Chemin, [int]$Largeur = 0) {
    if (-not $Chemin -or -not (Test-Path -LiteralPath $Chemin)) { return $null }
    try {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.CacheOption = 'OnLoad'
        if ($Largeur -gt 0) { $bi.DecodePixelWidth = $Largeur }
        $bi.UriSource = New-Object Uri($Chemin); $bi.EndInit(); $bi.Freeze()
        $b = New-Object Windows.Media.ImageBrush($bi); $b.Stretch = 'UniformToFill'
        return $b
    } catch { return $null }
}

function Get-ImageApercu([string]$Lien) {
    try {
        $cache = Join-Path $env:TEMP ('7734studio_' + [Math]::Abs($Lien.GetHashCode()) + '.img')
        if (-not (Test-Path -LiteralPath $cache)) { (New-Object Net.WebClient).DownloadFile($Lien, $cache) }
        return $cache
    } catch { return $null }
}

$Script:FichierPacks = Join-Path $PSScriptRoot 'packs.json'
$Script:Fr = [Globalization.CultureInfo]'fr-FR'
$Script:Modifie = $false
$Script:Chargement = $false

# ---------------------------------------------------------------- Données

function Set-Prop($Objet, [string]$Nom, $Valeur) {
    if ($Objet.PSObject.Properties[$Nom]) { $Objet.$Nom = $Valeur } else { $Objet | Add-Member -NotePropertyName $Nom -NotePropertyValue $Valeur }
}

function Get-Empreinte { return (Get-FileHash -LiteralPath $Script:FichierPacks -Algorithm SHA256).Hash }

function Read-Contenu {
    $Script:Cfg = Get-Content -LiteralPath $Script:FichierPacks -Raw -Encoding UTF8 | ConvertFrom-Json
    # État du fichier à l'ouverture : sert à repérer une modification faite ailleurs pendant que le Studio est ouvert
    $Script:EmpreinteLue = Get-Empreinte
    $Script:Depot = [string]$Script:Cfg.depot_github
    $Script:ListePacks = New-Object Collections.ArrayList
    foreach ($p in @($Script:Cfg.packs)) { if ($p) { $null = $Script:ListePacks.Add($p) } }
    $Script:ListeElements = New-Object Collections.ArrayList
    foreach ($e in @($Script:Cfg.catalogue)) { if ($e) { $null = $Script:ListeElements.Add($e) } }
    Read-PacksPerso
    foreach ($p in $Script:ListePacks) { Set-Prop $p '_apercu' ([string](Get-CheminImageLocal ([string]$p.image))) }   # aperçu des affiches, jamais enregistré
    $Script:ListeActus = New-Object Collections.ArrayList
    foreach ($a in @($Script:Cfg.actus)) { if ($a) { $null = $Script:ListeActus.Add($a) } }
    Update-LibellesSortie   # pastilles « BROUILLON » / « LE 01/01 18:00 », jamais enregistrées
    Update-AffichageElements
}

function Save-Contenu([switch]$Forcer) {
    if (-not $Forcer -and (Test-Path -LiteralPath $Script:FichierPacks) -and (Get-Empreinte) -ne $Script:EmpreinteLue) {
        throw 'MODIFIE_AILLEURS'
    }
    # packs.json (public) : jamais les packs perso, ni la liste des comptes autorisés.
    # Avec le serveur configuré, les liens Google Drive n'y sont plus écrits non plus (gardés sur le serveur + copie locale)
    $avecServeur = Test-ServeurPerso
    $publics = @(foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso })) {
        foreach ($n in 'perso', 'proprietaires') { if ($p.PSObject.Properties[$n]) { $p.PSObject.Properties.Remove($n) } }
        if ($avecServeur) { Set-IdPack $p }
        # Copie sans l'aperçu local (_apercu, affichage seulement) ni, avec le serveur, le lien Google Drive
        $copie = [ordered]@{}
        foreach ($pr in $p.PSObject.Properties) { if (-not $pr.Name.StartsWith('_') -and -not ($avecServeur -and $pr.Name -eq 'lien')) { $copie[$pr.Name] = $pr.Value } }
        [pscustomobject]$copie
    })
    if ($avecServeur) { Save-LiensLocaux (Get-LiensPublics) }
    Set-Prop $Script:Cfg 'packs' $publics
    # Actualités sans les champs d'affichage du Studio (_sortie)
    $actus = @(foreach ($a in $Script:ListeActus) {
        $copie = [ordered]@{}
        foreach ($pr in $a.PSObject.Properties) { if (-not $pr.Name.StartsWith('_')) { $copie[$pr.Name] = $pr.Value } }
        [pscustomobject]$copie
    })
    Set-Prop $Script:Cfg 'actus' $actus
    # Catalogue (2.0) : sans les champs d'affichage et, avec le serveur, sans les liens Google Drive
    if ($Script:ListeElements.Count) { Set-Prop $Script:Cfg 'catalogue' ([object[]](Get-CataloguePublic $avecServeur)) }
    elseif ($Script:Cfg.PSObject.Properties['catalogue']) { $Script:Cfg.PSObject.Properties.Remove('catalogue') }
    $json = $Script:Cfg | ConvertTo-Json -Depth 8
    # ConvertTo-Json (PowerShell 5) échappe certains caractères : on les remet lisibles
    $json = $json -replace '\\u0027', "'" -replace '\\u0026', '&' -replace '\\u003c', '<' -replace '\\u003e', '>'
    $null = $json | ConvertFrom-Json   # vérification
    [IO.File]::WriteAllText($Script:FichierPacks, $json, (New-Object Text.UTF8Encoding $false))
    $Script:EmpreinteLue = Get-Empreinte
}

function Save-ContenuProtege {
    # Enregistre, sauf si packs.json a changé ailleurs : on demande alors quoi faire.
    # Renvoie $true si le contenu du Studio a été enregistré, $false s'il a été rechargé depuis le fichier.
    try { Save-Contenu; return $true } catch {
        if ($_.Exception.Message -ne 'MODIFIE_AILLEURS') { throw }
    }
    $recharger = Show-Alerte 'Le contenu a changé ailleurs' 'packs.json a été modifié en dehors du Studio pendant qu''il était ouvert. « Recharger » affiche cette nouvelle version (vos changements en cours dans le Studio sont abandonnés). « Écraser » garde la version du Studio.' $true 'Recharger' 'Écraser'
    if ($recharger) {
        Read-Contenu
        Update-ListePacks 0; Update-ListeActus 0; Update-ListeElements $null; Show-Sondage
        $Script:Chargement = $true; $Script:S.TxtDiscord.Text = [string]$Script:Cfg.discord; $Script:S.TxtPaiement.Text = [string]$Script:Cfg.lien_paiement; $Script:Chargement = $false
        $Script:Modifie = $false; Update-EtatPublication
        return $false
    }
    Save-Contenu -Forcer
    return $true
}

function Set-Modifie {
    if ($Script:Chargement) { return }
    $Script:Modifie = $true
    Update-EtatPublication
}

# ---------------------------------------------------------------- Packs perso (serveur privé)
# Les packs perso ne vont jamais dans packs.json (public) : ils sont envoyés au Worker Cloudflare,
# qui ne les montre qu'aux comptes Discord autorisés. La clé admin reste sur ce PC, chiffrée pour ta session Windows.

$Script:FichierReglagesStudio = Join-Path $env:APPDATA '7734Studio\reglages.json'

function Get-CleAdmin {
    if (-not (Test-Path -LiteralPath $Script:FichierReglagesStudio)) { return '' }
    try {
        $r = Get-Content -LiteralPath $Script:FichierReglagesStudio -Raw | ConvertFrom-Json
        if (-not $r.cle_admin) { return '' }
        $sec = ConvertTo-SecureString $r.cle_admin
        $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
    } catch { return '' }
}

function Set-CleAdmin([string]$Cle) {
    [IO.Directory]::CreateDirectory((Split-Path $Script:FichierReglagesStudio)) | Out-Null
    $chiffre = if ($Cle) { ConvertTo-SecureString $Cle -AsPlainText -Force | ConvertFrom-SecureString } else { '' }
    @{ cle_admin = $chiffre } | ConvertTo-Json | Set-Content -LiteralPath $Script:FichierReglagesStudio -Encoding UTF8
}

function Test-ServeurPerso { return [bool]([string]$Script:Cfg.serveur) -and [bool](Get-CleAdmin) }

function Invoke-AdminServeur([string]$Methode, $Corps = $null, [string]$Chemin = '/admin/packs') {
    $req = [Net.HttpWebRequest]::Create(([string]$Script:Cfg.serveur).TrimEnd('/') + $Chemin)
    $req.Method = $Methode
    $req.UserAgent = '7734-Studio'
    $req.Timeout = 10000
    $req.Headers['X-Cle-Admin'] = Get-CleAdmin
    if ($null -ne $Corps) {
        $octets = [Text.Encoding]::UTF8.GetBytes($Corps)
        $req.ContentType = 'application/json; charset=utf-8'
        $req.ContentLength = $octets.Length
        $f = $req.GetRequestStream(); $f.Write($octets, 0, $octets.Length); $f.Close()
    }
    try { $rep = $req.GetResponse() } catch [Net.WebException] {
        $r = $_.Exception.Response
        if ($r -and [int]$r.StatusCode -eq 403) { throw 'Clé admin refusée par le serveur. Vérifie-la dans Réglages.' }
        throw "Serveur des packs perso injoignable : $($_.Exception.Message)"
    }
    try { return (New-Object IO.StreamReader($rep.GetResponseStream(), [Text.Encoding]::UTF8)).ReadToEnd() } finally { $rep.Close() }
}

$Script:FichierLiensStudio = Join-Path $env:APPDATA '7734Studio\liens.json'

function Read-LiensLocaux {
    # Copie privée des liens de mes packs (sur ce PC uniquement) : rien n'est perdu si le Studio est fermé sans publier
    $res = @{}
    if (Test-Path -LiteralPath $Script:FichierLiensStudio) {
        try { $o = Get-Content -LiteralPath $Script:FichierLiensStudio -Raw -Encoding UTF8 | ConvertFrom-Json; foreach ($pr in $o.PSObject.Properties) { $res[$pr.Name] = [string]$pr.Value } } catch { }
    }
    return $res
}

function Save-LiensLocaux($Liens) {
    [IO.Directory]::CreateDirectory((Split-Path $Script:FichierLiensStudio)) | Out-Null
    [IO.File]::WriteAllText($Script:FichierLiensStudio, ([pscustomobject]$Liens | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
}

function Set-IdPack($Pack) {
    # Identifiant stable d'un pack : relie le catalogue public (packs.json) à son lien gardé sur le serveur
    if ([string]$Pack.id) { return }
    $base = Get-Slug ([string]$Pack.nom); $id = $base; $n = 2
    while (@($Script:ListePacks | Where-Object { $_ -ne $Pack -and [string]$_.id -eq $id }).Count -gt 0) { $id = "$base-$n"; $n++ }
    Set-Prop $Pack 'id' $id
}

function Get-LiensPublics {
    # Lien de chaque pack du catalogue : celui du Studio, sinon celui déjà sur le serveur
    $liens = @{}
    foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso })) {
        Set-IdPack $p
        $l = [string]$p.lien
        if (-not $l -and $Script:LiensServeur -and $Script:LiensServeur.ContainsKey([string]$p.id)) { $l = $Script:LiensServeur[[string]$p.id] }
        if ($l) { $liens[[string]$p.id] = $l }
    }
    # Mods du catalogue : mêmes règles (donnés aux membres du serveur Discord seulement)
    foreach ($e in @($Script:ListeElements | Where-Object { $_ })) {
        Set-IdElement $e
        $l = [string]$e.lien
        if (-not $l -and $Script:LiensServeur -and $Script:LiensServeur.ContainsKey([string]$e.id)) { $l = $Script:LiensServeur[[string]$e.id] }
        if ($l) { $liens[[string]$e.id] = $l }
    }
    return $liens
}

function Read-PacksPerso {
    # Ajoute les packs perso du serveur à la liste et remet les liens de mes packs pour l'édition.
    # Sans lecture réussie, on ne renverra jamais rien au serveur
    $Script:PersoCharges = $false
    $Script:ErreurPerso = $null
    $Script:LiensServeur = @{}
    $locaux = Read-LiensLocaux
    if (Test-ServeurPerso) {
        try {
            $d = Invoke-AdminServeur 'GET' | ConvertFrom-Json
            foreach ($p in @($d.packs)) {
                if (-not $p) { continue }
                Set-Prop $p 'perso' $true
                $null = $Script:ListePacks.Add($p)
            }
            if ($d.liens) { foreach ($pr in $d.liens.PSObject.Properties) { $Script:LiensServeur[$pr.Name] = [string]$pr.Value } }
            $Script:PersoCharges = $true
        } catch { $Script:ErreurPerso = [string]$_ }
    }
    foreach ($p in @(@($Script:ListePacks | Where-Object { -not $_.perso }) + @($Script:ListeElements) | Where-Object { $_ -and -not $_.lien -and $_.id })) {
        $id = [string]$p.id
        $l = if ($locaux.ContainsKey($id)) { $locaux[$id] } elseif ($Script:LiensServeur.ContainsKey($id)) { $Script:LiensServeur[$id] } else { '' }
        if ($l) { Set-Prop $p 'lien' $l }
    }
}

function Get-JsonServeur {
    $liste = foreach ($p in @($Script:ListePacks | Where-Object { $_.perso })) {
        $copie = [ordered]@{}
        foreach ($pr in $p.PSObject.Properties) { if ($pr.Name -ne 'perso' -and -not $pr.Name.StartsWith('_')) { $copie[$pr.Name] = $pr.Value } }
        $copie['proprietaires'] = @($p.proprietaires | Where-Object { $_ } | ForEach-Object { [string]$_ })
        [pscustomobject]$copie
    }
    $jsonPacks = ConvertTo-Json @($liste) -Depth 8
    if (-not $jsonPacks -or $jsonPacks -eq 'null') { $jsonPacks = '[]' }
    if (-not $jsonPacks.TrimStart().StartsWith('[')) { $jsonPacks = "[$jsonPacks]" }   # un seul pack : PowerShell 5 n'écrit pas de tableau
    $jsonLiens = [pscustomobject](Get-LiensPublics) | ConvertTo-Json -Compress
    if (-not $jsonLiens -or $jsonLiens -eq 'null') { $jsonLiens = '{}' }
    $jsonSorties = [pscustomobject](Get-SortiesPubliques) | ConvertTo-Json -Compress
    if (-not $jsonSorties -or $jsonSorties -eq 'null') { $jsonSorties = '{}' }
    # Prix de mes packs : seuls les VIP et les joueurs débloqués reçoivent le lien d'un pack qui a un prix
    $prix = @{}
    foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso -and [string]$_.prix -and [string]$_.id })) { $prix[[string]$p.id] = ([string]$p.prix).Trim() }
    $jsonPrix = [pscustomobject]$prix | ConvertTo-Json -Compress
    if (-not $jsonPrix -or $jsonPrix -eq 'null') { $jsonPrix = '{}' }
    $promos = @{}
    foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso -and [string]$_.prix -and [string]$_.promo_prix -and [string]$_.promo_fin -and [string]$_.id })) {
        $promos[[string]$p.id] = [pscustomobject]@{ prix = ([string]$p.promo_prix).Trim(); fin = [string]$p.promo_fin }
    }
    $jsonPromos = [pscustomobject]$promos | ConvertTo-Json -Compress -Depth 4
    if (-not $jsonPromos -or $jsonPromos -eq 'null') { $jsonPromos = '{}' }
    return '{"packs":' + $jsonPacks + ',"liens":' + $jsonLiens + ',"sorties":' + $jsonSorties + ',"prix":' + $jsonPrix + ',"promos":' + $jsonPromos + '}'
}

function Send-PacksPerso {
    # Renvoie le nombre de packs perso envoyés, ou -1 si rien n'a été envoyé (serveur non configuré et aucun pack perso)
    $nb = @($Script:ListePacks | Where-Object { $_.perso }).Count
    if (-not (Test-ServeurPerso)) {
        if ($nb -gt 0) { throw 'Des packs perso existent mais le serveur n''est pas configuré : renseigne l''adresse et la clé admin dans Réglages.' }
        return -1
    }
    if (-not $Script:PersoCharges) {
        # Liste du serveur pas encore lue : on la lit d'abord pour ne rien écraser
        $nouveaux = @($Script:ListePacks | Where-Object { $_.perso })
        foreach ($p in $nouveaux) { $Script:ListePacks.Remove($p) }
        Read-PacksPerso
        foreach ($p in $nouveaux) { $null = $Script:ListePacks.Add($p) }
        if (-not $Script:PersoCharges) { throw "Impossible de lire les packs perso du serveur, rien n'a été envoyé. $($Script:ErreurPerso)" }
    }
    $null = Invoke-AdminServeur 'PUT' (Get-JsonServeur)
    $Script:LiensServeur = Get-LiensPublics
    return @($Script:ListePacks | Where-Object { $_.perso }).Count
}

function ConvertTo-DateSortie([string]$Texte) {
    if (-not $Texte) { return $null }
    $formats = [string[]]@('dd/MM/yyyy HH:mm', 'dd/MM/yyyy', 'yyyy-MM-dd HH:mm', 'yyyy-MM-dd')
    $d = [datetime]::MinValue
    if ([datetime]::TryParseExact($Texte.Trim(), $formats, [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$d)) { return $d }
    return $null
}

# ---- Sorties programmées (packs et actualités)
# Champ « sortie » : absent = sorti, 'brouillon' = caché, sinon date ISO avec fuseau (ex. 2027-01-01T18:00:00+01:00),
# lue de la même façon par l'appli et par le serveur, quel que soit le fuseau du joueur.

function ConvertTo-SortieIso([datetime]$Date) {
    return ([DateTimeOffset]$Date).ToString("yyyy-MM-dd'T'HH:mm:sszzz", [Globalization.CultureInfo]::InvariantCulture)
}

function Get-ModeSortie($Objet) {
    $v = [string]$Objet.sortie
    if (-not $v) { return 'maintenant' }
    if ($v -eq 'brouillon') { return 'brouillon' }
    # Date passée : le pack est sorti, il s'affiche comme « Maintenant »
    $d = Get-DateSortieObjet $Objet
    if ($d -and $d -le (Get-Date)) { return 'maintenant' }
    return 'date'
}

function Get-DateSortieObjet($Objet) {
    $v = [string]$Objet.sortie
    if (-not $v -or $v -eq 'brouillon') { return $null }
    $d = [DateTimeOffset]::MinValue
    if ([DateTimeOffset]::TryParse($v, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None, [ref]$d)) { return $d.LocalDateTime }
    return $null
}

function Get-LibelleSortie($Objet) {
    # Pastille affichée dans le Studio : vide une fois sorti
    switch (Get-ModeSortie $Objet) {
        'brouillon' { return 'BROUILLON' }
        'date' {
            $d = Get-DateSortieObjet $Objet
            if (-not $d) { return 'DATE ?' }
            if ($d -gt (Get-Date)) { return 'LE ' + $d.ToString('dd/MM HH:mm') }
            return ''
        }
    }
    return ''
}

function Update-LibellesSortie {
    foreach ($p in $Script:ListePacks) { Set-Prop $p '_sortie' (Get-LibelleSortie $p) }
    foreach ($a in $Script:ListeActus) { Set-Prop $a '_sortie' (Get-LibelleSortie $a) }
}

function Format-InfoSortie($Date) {
    if (-not $Date) { return 'Date non reconnue. Format : 01/01/2027 18:00' }
    if ($Date -le (Get-Date)) { return 'Date déjà passée : visible dès la publication.' }
    return 'Sortie le ' + $Date.ToString('dddd d MMMM yyyy à HH:mm', $Script:Fr) + '. Tu peux publier dès maintenant.'
}

function Set-SortieObjet($Objet, [string]$Mode, [string]$TexteDate) {
    # Renvoie la date retenue (mode « date »), ou $null si la date n'est pas reconnue (rien n'est changé)
    switch ($Mode) {
        'brouillon' { Set-Prop $Objet 'sortie' 'brouillon' }
        'date' {
            $d = ConvertTo-DateSortie $TexteDate
            if (-not $d) { return $null }
            Set-Prop $Objet 'sortie' (ConvertTo-SortieIso $d)
            Set-Prop $Objet '_sortie' (Get-LibelleSortie $Objet)
            return $d
        }
        default {
            # Sortie immédiate d'un brouillon ou d'un pack programmé : on note l'heure de sortie
            # (sert à « à la une à sa sortie »). Un pack déjà sorti garde sa date.
            if ($Objet.PSObject.Properties['sortie'] -and (Get-ModeSortie $Objet) -ne 'maintenant') { Set-Prop $Objet 'sortie' (ConvertTo-SortieIso (Get-Date)) }
        }
    }
    Set-Prop $Objet '_sortie' (Get-LibelleSortie $Objet)
}

function Get-SortiesPubliques {
    # Pour le serveur : il ne donne le lien d'un de mes packs qu'à partir de sa sortie
    $res = @{}
    foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso -and $_.sortie })) { Set-IdPack $p; $res[[string]$p.id] = [string]$p.sortie }
    return $res
}

function Set-NouveautesPack($Pack, [string]$Texte) {
    # Une entrée par version dans « historique » (la plus récente en premier). Texte vide : l'entrée disparaît.
    $v = [string]$Pack.version
    if (-not $v) { return }
    $Texte = $Texte.Trim()
    $liste = New-Object Collections.Generic.List[object]
    $trouve = $false
    foreach ($e in @($Pack.historique | Where-Object { $_ })) {
        if ([string]$e.version -eq $v) {
            $trouve = $true
            if ($Texte) { $liste.Add([pscustomobject][ordered]@{ version = $v; date = [string]$e.date; texte = $Texte }) }
        } else { $liste.Add($e) }
    }
    if (-not $trouve -and $Texte) { $liste.Insert(0, [pscustomobject][ordered]@{ version = $v; date = (Get-Date).ToString('yyyy-MM-dd'); texte = $Texte }) }
    if ($liste.Count) { Set-Prop $Pack 'historique' ([object[]]$liste.ToArray()) }
    elseif ($Pack.PSObject.Properties['historique']) { $Pack.PSObject.Properties.Remove('historique') }
}

# ---------------------------------------------------------------- Catalogue (2.0)
# Les mods un par un ; un pack deviendra une liste de ces éléments. Comme pour mes packs, les infos sont publiques
# dans packs.json (« catalogue ») mais les liens Google Drive restent sur le serveur, sous l'identifiant « el-… ».

# Catégories = étapes de « Créer votre pack » dans l'appli (mêmes noms que $Script:EtapesCreateur)
$Script:CategoriesDefaut = @('Arbres', 'Végétation', 'Route', 'Lampadaires', 'Ciel', 'Plage', 'Eau', 'Sang (BloodFX)', 'ReShade', 'ENB')
$Script:LibellesImpact = @{ leger = 'Léger'; moyen = 'Moyen'; lourd = 'Lourd' }

function Set-IdElement($El) {
    if ([string]$El.id) { return }
    $base = 'el-' + (Get-Slug ([string]$El.nom)); $id = $base; $n = 2
    while (@($Script:ListeElements | Where-Object { $_ -ne $El -and [string]$_.id -eq $id }).Count -gt 0) { $id = "$base-$n"; $n++ }
    Set-Prop $El 'id' $id
}

function Get-CategoriesElements {
    $res = New-Object Collections.Generic.List[string]
    foreach ($c in @($Script:CategoriesDefaut) + @($Script:ListeElements | ForEach-Object { ([string]$_.categorie).Trim() })) {
        if ($c -and -not ($res | Where-Object { $_ -ieq $c })) { $res.Add($c) }
    }
    return , $res
}

function Get-IncompatiblesElement($El) { return @($El.incompatibles | Where-Object { $_ } | ForEach-Object { [string]$_ }) }

function Set-IncompatibiliteElements($A, $B, [bool]$Oui) {
    # Toujours dans les deux sens : si A gêne B, B gêne A
    Set-IdElement $A; Set-IdElement $B
    foreach ($paire in @(@($A, $B), @($B, $A))) {
        $x = $paire[0]; $autre = [string]$paire[1].id
        $liste = @(Get-IncompatiblesElement $x | Where-Object { $_ -ne $autre })
        if ($Oui) { $liste += $autre }
        if ($liste.Count) { Set-Prop $x 'incompatibles' ([object[]]$liste) }
        elseif ($x.PSObject.Properties['incompatibles']) { $x.PSObject.Properties.Remove('incompatibles') }
    }
}

function Remove-Element($El) {
    $id = [string]$El.id
    $null = $Script:ListeElements.Remove($El)
    if (-not $id) { return }
    foreach ($e in @($Script:ListeElements)) { if ((Get-IncompatiblesElement $e) -contains $id) { Set-IncompatibiliteElements $e $El $false } }
}

function Update-AffichageElements {
    # Tri par catégorie puis par nom ; l'en-tête de catégorie n'est affiché que sur le premier de chaque groupe
    $tries = @($Script:ListeElements | Sort-Object @{ Expression = { $c = ([string]$_.categorie).Trim(); if ($c) { "0$c" } else { '1' } } }, @{ Expression = { [string]$_.nom } })
    $Script:ListeElements.Clear()
    $precedente = $null
    foreach ($e in $tries) {
        $c = ([string]$e.categorie).Trim(); if (-not $c) { $c = 'Sans catégorie' }
        Set-Prop $e '_groupe' $(if ($c -ne $precedente) { $c.ToUpper() } else { '' })
        $precedente = $c
        $null = $Script:ListeElements.Add($e)
        Update-SousElement $e
    }
}

function Update-SousElement($El) {
    $m = @()
    if ($El.taille) { $m += [string]$El.taille }
    if ($Script:LibellesImpact.ContainsKey([string]$El.impact)) { $m += 'FPS : ' + $Script:LibellesImpact[[string]$El.impact] }
    $n = @(Get-IncompatiblesElement $El).Count
    if ($n) { $m += "$n incompatible$(if ($n -gt 1) { 's' })" }
    if (-not $El.lien) { $m += 'sans lien' }
    Set-Prop $El '_sous' ($m -join '  ·  ')
}

function Get-CataloguePublic([bool]$SansLiens) {
    return @(foreach ($e in $Script:ListeElements) {
        Set-IdElement $e
        $copie = [ordered]@{}
        foreach ($pr in $e.PSObject.Properties) { if (-not $pr.Name.StartsWith('_') -and -not ($SansLiens -and $pr.Name -eq 'lien')) { $copie[$pr.Name] = $pr.Value } }
        [pscustomobject]$copie
    })
}

function Get-Slug([string]$Texte) {
    $t = $Texte.Normalize([Text.NormalizationForm]::FormD)
    $t = -join ($t.ToCharArray() | Where-Object { [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne 'NonSpacingMark' })
    $t = ($t.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $t) { $t = 'pack' }
    return $t
}

function Get-UrlImage([string]$Fichier) {
    # Adresse publique sur GitHub : fonctionne aussi pour les applis déjà installées
    return "https://raw.githubusercontent.com/$($Script:Depot)/main/images/$Fichier"
}

function Get-CheminImageLocal([string]$Valeur) {
    if (-not $Valeur) { return $null }
    $m = [regex]::Match($Valeur, '/main/(images/.+)$')
    $rel = if ($m.Success) { $m.Groups[1].Value } elseif ($Valeur -notmatch '://') { $Valeur } else { $null }
    if ($rel) {
        $p = Join-Path $PSScriptRoot ($rel -replace '/', '\')
        if (Test-Path -LiteralPath $p) { return $p }
    }
    if ($Valeur -match '://') { return Get-ImageApercu $Valeur }
    return $null
}

function Test-LienDrive([string]$Lien) {
    # Vérifie qu'un lien Google Drive est public et renvoie le nom et la taille du fichier
    if ($Lien -match '/folders/') { throw 'C''est un lien de DOSSIER. Il faut le lien du fichier .zip (clic droit sur le fichier > Partager > Copier le lien).' }
    $id = Get-DriveId $Lien
    if (-not $id) { throw 'Ce n''est pas un lien Google Drive valide.' }
    $req = [Net.HttpWebRequest]::Create("https://drive.usercontent.google.com/download?id=$id&export=download&confirm=t")
    $req.UserAgent = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
    $req.Timeout = 15000
    $req.AddRange([long]0, [long]0)
    try { $resp = $req.GetResponse() } catch [Net.WebException] {
        throw 'Fichier introuvable ou non partagé. Sur Google Drive : Partager > Accès général > « Tous les utilisateurs disposant du lien ».'
    }
    try {
        if ($resp.ContentType -like 'text/html*') { throw 'Google Drive ne donne pas le fichier : vérifiez le partage (« Tous les utilisateurs disposant du lien »).' }
        $total = 0L
        $cr = [string]$resp.Headers['Content-Range']
        if ($cr -match '/(\d+)$') { $total = [long]$Matches[1] } else { $total = $resp.ContentLength }
        $nom = [regex]::Match([string]$resp.Headers['Content-Disposition'], 'filename="([^"]+)"').Groups[1].Value
        return [pscustomobject]@{ Nom = $nom; Taille = $total }
    } finally { $resp.Close() }
}

function Format-TailleFr([double]$Octets) {
    if ($Octets -ge 1GB) { return ($Octets / 1GB).ToString('0.0', $Script:Fr) + ' Go' }
    return ($Octets / 1MB).ToString('0', $Script:Fr) + ' Mo'
}

function Invoke-Git([string[]]$Arguments) {
    # Git écrit sa progression (ex. « To https://github.com/... ») sur la sortie d'erreur, même quand tout va bien.
    # Avec ErrorActionPreference = Stop, PowerShell 5 la prendrait pour une erreur : seul le code de retour compte.
    $ancien = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $sortie = @(& git @Arguments 2>&1 | ForEach-Object { "$_" })
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $ancien }
    if ($code -ne 0) { throw "git $($Arguments[0]) a échoué : $(($sortie -join ' ').Trim())" }
    return $sortie
}

if ($SansInterface) { return }

# ---------------------------------------------------------------- Interface

$Script:Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="7734 Studio" Width="1400" Height="880"
        WindowStyle="None" AllowsTransparency="False" Background="#05070D"
        ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI Variable Display, Segoe UI" UseLayoutRounding="True" TextOptions.TextFormattingMode="Ideal">
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#FF375F"/>
    <SolidColorBrush x:Key="Carte" Color="#121624"/>
    <SolidColorBrush x:Key="Texte" Color="#F5F5F7"/>
    <SolidColorBrush x:Key="Texte2" Color="#A3A9BD"/>
    <FontFamily x:Key="Icones">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>

    <Style x:Key="Pilule" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="20,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="17" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.88"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.7"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="b" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Secondaire" TargetType="Button" BasedOn="{StaticResource Pilule}">
      <Setter Property="Background" Value="#232838"/>
    </Style>
    <Style x:Key="Icone" TargetType="Button" BasedOn="{StaticResource Pilule}">
      <Setter Property="Background" Value="#232838"/>
      <Setter Property="FontFamily" Value="{StaticResource Icones}"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Padding" Value="11,8"/>
    </Style>
    <Style x:Key="Lien" TargetType="Button">
      <Setter Property="Foreground" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" Padding="6,4"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.7"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Feu" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button"><Ellipse Width="12" Height="12" Fill="{TemplateBinding Background}"/></ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Champ" TargetType="TextBox">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="CaretBrush" Value="#F5F5F7"/>
      <Setter Property="SelectionBrush" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="Padding" Value="10,8"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="TextBox">
            <Border x:Name="b" CornerRadius="8" Background="#0B0E17" BorderBrush="#232838" BorderThickness="1">
              <ScrollViewer x:Name="PART_ContentHost" Margin="{TemplateBinding Padding}"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsKeyboardFocused" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="{StaticResource Accent}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Etiquette" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Foreground" Value="#A3A9BD"/>
      <Setter Property="Margin" Value="2,16,0,6"/>
    </Style>
    <Style x:Key="Aide" TargetType="TextBlock">
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="Foreground" Value="#7D849A"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
      <Setter Property="Margin" Value="2,6,0,0"/>
      <Setter Property="LineHeight" Value="17"/>
    </Style>
    <Style x:Key="Titre" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="Bahnschrift"/>
      <Setter Property="FontSize" Value="40"/>
      <Setter Property="FontWeight" Value="Bold"/>
      <Setter Property="Foreground" Value="#F5F5F7"/>
    </Style>
    <Style x:Key="Segment" TargetType="RadioButton">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="b" CornerRadius="6" Padding="12,5" Margin="1" Background="Transparent"><ContentPresenter HorizontalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#232A3C"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#34405E"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <!-- Pastille à cocher (catégories, incompatibilités du catalogue) -->
    <Style x:Key="Puce" TargetType="ToggleButton">
      <Setter Property="Foreground" Value="#F5F5F7"/>
      <Setter Property="FontSize" Value="12"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Margin" Value="0,0,6,6"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Border x:Name="b" CornerRadius="14" Padding="12,5" Background="#232838" BorderBrush="Transparent" BorderThickness="1"><ContentPresenter HorizontalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#232A3C"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#34405E"/><Setter TargetName="b" Property="BorderBrush" Value="#7D849A"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="PuceRouge" TargetType="ToggleButton" BasedOn="{StaticResource Puce}">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ToggleButton">
            <Border x:Name="b" CornerRadius="14" Padding="12,5" Background="#232838" BorderBrush="Transparent" BorderThickness="1"><ContentPresenter HorizontalAlignment="Center"/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#232A3C"/></Trigger>
              <Trigger Property="IsChecked" Value="True"><Setter TargetName="b" Property="Background" Value="#55FF453A"/><Setter TargetName="b" Property="BorderBrush" Value="#FF453A"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="Interrupteur" TargetType="CheckBox">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Border x:Name="piste" Width="46" Height="28" CornerRadius="14" Background="#232A3C">
              <Ellipse x:Name="bouton" Width="24" Height="24" Fill="White" HorizontalAlignment="Left" Margin="2,0,0,0"/>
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
    <Style TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" CornerRadius="8" Padding="10,7" Margin="0,1" Background="Transparent"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Background" Value="#161B2A"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="Background" Value="{StaticResource Accent}"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/>
      <Setter Property="MinWidth" Value="6"/>
      <Setter Property="Margin" Value="0,4,2,4"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ScrollBar">
            <Track x:Name="PART_Track" IsDirectionReversed="True">
              <Track.Thumb>
                <Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="3" Background="#50FFFFFF"/></ControlTemplate></Thumb.Template></Thumb>
              </Track.Thumb>
            </Track>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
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
            <GradientStop Color="#45FFFFFF" Offset="0"/>
            <GradientStop Color="#0AFFFFFF" Offset="0.55"/>
            <GradientStop Color="#18FFFFFF" Offset="1"/>
          </LinearGradientBrush>
        </Setter.Value>
      </Setter>
      <Setter Property="BorderThickness" Value="1"/>
    </Style>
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
    </Style>
    <Style x:Key="PiluleNav" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Grid x:Name="b" Margin="11,0" Background="Transparent" Opacity="0.62">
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
    <!-- Affiche d'un pack dans la rangée (sélection : contour blanc) -->
    <Style x:Key="AfficheItem" TargetType="ListBoxItem">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ListBoxItem">
            <Border x:Name="b" CornerRadius="18" BorderThickness="3" BorderBrush="Transparent" Margin="0,0,14,0" Padding="2">
              <ContentPresenter/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="#40FFFFFF"/></Trigger>
              <Trigger Property="IsSelected" Value="True"><Setter TargetName="b" Property="BorderBrush" Value="White"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <shell:WindowChrome.WindowChrome>
    <shell:WindowChrome CaptionHeight="0" ResizeBorderThickness="0" GlassFrameThickness="0,0,0,1" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </shell:WindowChrome.WindowChrome>

  <Border Background="#05070D">
    <Grid>
      <Grid.ColumnDefinitions>
        <ColumnDefinition Width="0"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>
      <!-- Halo de la couleur 7734 en haut de l'écran -->
      <Border Grid.ColumnSpan="2" IsHitTestVisible="False">
        <Border.Background>
          <RadialGradientBrush Center="0.5,0" GradientOrigin="0.5,0" RadiusX="0.75" RadiusY="0.6">
            <GradientStop Color="#2EFF375F" Offset="0"/>
            <GradientStop Color="#0DFF375F" Offset="0.55"/>
            <GradientStop Color="#00FF375F" Offset="1"/>
          </RadialGradientBrush>
        </Border.Background>
      </Border>

      <!-- Barre latérale -->
      <Border Grid.Column="0" Visibility="Collapsed">
        <DockPanel Margin="16,14,12,16">
          
          

          

          
        </DockPanel>
      </Border>

      <Grid Grid.Column="1" Margin="0,92,0,0">

        <!-- PACKS -->
        <Grid x:Name="PagePacks" Margin="40,0,40,24">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Grid Margin="0,0,0,14">
            <StackPanel>
              <TextBlock Text="Packs" Style="{StaticResource Titre}"/>
            </StackPanel>
            <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Bottom">
              <Button x:Name="BtnPackHaut" Style="{StaticResource Icone}" Content="&#xE76B;" ToolTip="Vers la gauche"/>
              <Button x:Name="BtnPackBas" Style="{StaticResource Icone}" Content="&#xE76C;" Margin="6,0,0,0" ToolTip="Vers la droite"/>
              <Button x:Name="BtnPackSuppr" Style="{StaticResource Icone}" Content="&#xE74D;" Margin="6,0,0,0" ToolTip="Supprimer"/>
              <Button x:Name="BtnPackAjouter" Style="{StaticResource Pilule}" Content="+ Nouveau pack" Padding="16,8" Margin="12,0,0,0"/>
            </StackPanel>
          </Grid>
          <ListBox x:Name="LstPacks" Grid.Row="1" Background="Transparent" BorderThickness="0" ItemContainerStyle="{StaticResource AfficheItem}"
                   ScrollViewer.HorizontalScrollBarVisibility="Auto" ScrollViewer.VerticalScrollBarVisibility="Disabled" Margin="0,0,0,16">
            <ListBox.ItemsPanel><ItemsPanelTemplate><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate></ListBox.ItemsPanel>
            <ListBox.ItemTemplate>
              <DataTemplate>
                <StackPanel Width="130">
                  <Grid Height="150">
                    <Border CornerRadius="14" Background="#121624"/>
                    <Border CornerRadius="14">
                      <Border.Background><ImageBrush ImageSource="{Binding _apercu}" Stretch="UniformToFill"/></Border.Background>
                    </Border>
                    <!-- Pastille PERSO : pack privé, visible seulement par les comptes Discord autorisés -->
                    <Border x:Name="Pastille" CornerRadius="7" Padding="7,2,7,3" Background="#CC1C2A4A" Margin="7" HorizontalAlignment="Left" VerticalAlignment="Bottom" Visibility="Collapsed">
                      <TextBlock Text="PERSO" FontSize="10" FontWeight="Bold" Foreground="#8EB4FF"/>
                    </Border>
                    <!-- Sortie programmée ou brouillon : caché aux joueurs jusque-là -->
                    <Border x:Name="PastilleSortie" CornerRadius="7" Padding="7,2,7,3" Background="#E60B0E17" BorderBrush="#FF9F0A" BorderThickness="1" Margin="7" HorizontalAlignment="Left" VerticalAlignment="Top">
                      <TextBlock Text="{Binding _sortie}" FontSize="10" FontWeight="Bold" Foreground="#FFB340"/>
                    </Border>
                  </Grid>
                  <TextBlock Text="{Binding nom}" FontSize="13" FontWeight="SemiBold" Foreground="#F5F5F7" TextTrimming="CharacterEllipsis" Margin="2,8,0,0"/>
                  <TextBlock Text="{Binding taille}" FontSize="11" Foreground="#A3A9BD" Margin="2,1,0,0"/>
                </StackPanel>
                <DataTemplate.Triggers>
                  <DataTrigger Binding="{Binding perso}" Value="True"><Setter TargetName="Pastille" Property="Visibility" Value="Visible"/></DataTrigger>
                  <DataTrigger Binding="{Binding _sortie}" Value=""><Setter TargetName="PastilleSortie" Property="Visibility" Value="Collapsed"/></DataTrigger>
                  <DataTrigger Binding="{Binding _sortie}" Value="{x:Null}"><Setter TargetName="PastilleSortie" Property="Visibility" Value="Collapsed"/></DataTrigger>
                </DataTemplate.Triggers>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>
          <ScrollViewer Grid.Row="2" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="FormPack" Margin="0,0,12,0" MaxWidth="980" HorizontalAlignment="Left">
              <!-- Sortie : maintenant, brouillon (caché) ou programmée à une date -->
              <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,12" Margin="0,0,0,16">
                <StackPanel>
                  <TextBlock Text="Sortie" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                  <TextBlock Text="Prépare le pack à l'avance et publie quand tu veux : il reste caché aux joueurs jusqu'à sa sortie, puis apparaît tout seul (avec une notification)." FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,2,0,0"/>
                  <Border CornerRadius="8" Background="#232838" Padding="2" HorizontalAlignment="Left" Margin="0,10,0,0">
                    <StackPanel x:Name="SegSortie" Orientation="Horizontal">
                      <RadioButton Style="{StaticResource Segment}" GroupName="sortie" Content="Maintenant" Tag="maintenant"/>
                      <RadioButton Style="{StaticResource Segment}" GroupName="sortie" Content="Brouillon" Tag="brouillon"/>
                      <RadioButton Style="{StaticResource Segment}" GroupName="sortie" Content="Programmé" Tag="date"/>
                    </StackPanel>
                  </Border>
                  <StackPanel x:Name="ZoneDateSortie" Visibility="Collapsed" Margin="0,12,0,0">
                    <TextBlock Text="Date et heure de sortie" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                    <TextBox x:Name="TxtDateSortie" Style="{StaticResource Champ}" Width="220" HorizontalAlignment="Left"/>
                    <TextBlock x:Name="TxtDateSortieInfo" Style="{StaticResource Aide}"/>
                    <Grid x:Name="ZoneUneSortie" Margin="0,8,0,0">
                      <StackPanel>
                        <TextBlock Text="Le mettre à la une à sa sortie" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                        <TextBlock Text="Il devient le pack du mois sur la page d'accueil dès qu'il sort." FontSize="11" Foreground="{StaticResource Texte2}" Margin="0,2,60,0"/>
                      </StackPanel>
                      <CheckBox x:Name="ChkUneSortie" Style="{StaticResource Interrupteur}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                    </Grid>
                  </StackPanel>
                </StackPanel>
              </Border>
              <!-- Pack perso : rangé sur le serveur privé, pas dans packs.json -->
              <Border x:Name="CartePerso" CornerRadius="12" Style="{StaticResource Verre}" Padding="16,12" Margin="0,0,0,16">
                <StackPanel>
                  <Grid>
                    <StackPanel>
                      <TextBlock Text="Pack perso (privé)" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                      <TextBlock x:Name="TxtPersoAide" Text="Visible seulement par les comptes Discord ci-dessous. Couper l'interrupteur le rend gratuit pour tous les membres du serveur Discord." FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,2,60,0"/>
                    </StackPanel>
                    <CheckBox x:Name="ChkPerso" Style="{StaticResource Interrupteur}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <Grid x:Name="ZoneCustom" Margin="0,12,0,0">
                    <StackPanel>
                      <TextBlock Text="Pack custom" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                      <TextBlock Text="Rangé dans « Vos packs » de l'appli au lieu de « 7734 Packs ». Gratuit pour les membres du serveur Discord." FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,2,60,0"/>
                    </StackPanel>
                    <CheckBox x:Name="ChkCustom" Style="{StaticResource Interrupteur}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                  </Grid>
                  <StackPanel x:Name="ZoneProprietaires" Visibility="Collapsed" Margin="0,12,0,0">
                    <TextBlock Text="Identifiants Discord autorisés" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                    <TextBox x:Name="TxtProprietaires" Style="{StaticResource Champ}"/>
                    <TextBlock Style="{StaticResource Aide}" Text="Séparés par des virgules. Sur Discord : Paramètres &gt; Avancés &gt; Mode développeur, puis clic droit sur le profil de la personne &gt; Copier l'identifiant."/>
                  </StackPanel>
                </StackPanel>
              </Border>
              <TextBlock Text="Nom" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
              <TextBox x:Name="TxtNom" Style="{StaticResource Champ}"/>
              <TextBlock Text="Description" Style="{StaticResource Etiquette}"/>
              <TextBox x:Name="TxtDescription" Style="{StaticResource Champ}" TextWrapping="Wrap" AcceptsReturn="True" Height="70" VerticalScrollBarVisibility="Auto"/>
              <TextBlock Text="Lien Google Drive du fichier .zip" Style="{StaticResource Etiquette}"/>
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <TextBox x:Name="TxtLien" Style="{StaticResource Champ}"/>
                <Button x:Name="BtnVerifier" Grid.Column="1" Style="{StaticResource Secondaire}" Content="Vérifier" Margin="8,0,0,0"/>
              </Grid>
              <TextBlock x:Name="TxtVerif" Style="{StaticResource Aide}" Text="Collez le lien de partage du fichier, puis « Vérifier » : la taille se remplit toute seule."/>
              <Grid Margin="0,0,0,0">
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="Taille affichée" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtTaille" Style="{StaticResource Champ}"/>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <TextBlock Text="Version du pack (facultatif)" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtVersion" Style="{StaticResource Champ}"/>
                </StackPanel>
              </Grid>
              <TextBlock Style="{StaticResource Aide}" Text="Nouveau lien Drive, ou nouvelle version : les joueurs qui ont ce pack reçoivent « Mise à jour disponible » au lancement."/>
              <StackPanel x:Name="ZonePrix">
                <TextBlock Text="Prix (vide = gratuit pour les membres)" Style="{StaticResource Etiquette}"/>
                <TextBox x:Name="TxtPrix" Style="{StaticResource Champ}" MaxLength="30"/>
                <TextBlock Style="{StaticResource Aide}" Text="Ex. « 4,99 € ». Les VIP (rôle Discord) l'ont gratuitement ; les autres paient par PayPal et le pack se débloque tout seul. Pris en compte à « Publier »."/>
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <StackPanel>
                    <TextBlock Text="Prix promo (facultatif)" Style="{StaticResource Etiquette}"/>
                    <TextBox x:Name="TxtPromoPrix" Style="{StaticResource Champ}" MaxLength="30"/>
                  </StackPanel>
                  <StackPanel Grid.Column="2">
                    <TextBlock Text="Fin de la promo" Style="{StaticResource Etiquette}"/>
                    <TextBox x:Name="TxtPromoFin" Style="{StaticResource Champ}"/>
                  </StackPanel>
                </Grid>
                <TextBlock x:Name="TxtPromoInfo" Style="{StaticResource Aide}" Text="Ex. « 2,99 € » jusqu'au « 24/12/2026 23:59 ». L'appli affiche l'ancien prix barré et la date de fin."/>
              </StackPanel>
              <TextBlock x:Name="TxtNouveautesTitre" Text="Nouveautés de cette version" Style="{StaticResource Etiquette}"/>
              <TextBox x:Name="TxtNouveautes" Style="{StaticResource Champ}" TextWrapping="Wrap" AcceptsReturn="True" Height="70" VerticalScrollBarVisibility="Auto"/>
              <TextBlock x:Name="TxtHistorique" Style="{StaticResource Aide}"/>
              <Border CornerRadius="10" Style="{StaticResource Verre}" Padding="14,10" Margin="0,16,0,0">
                <Grid>
                  <StackPanel>
                    <TextBlock Text="Modifie le dossier de GTA V" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                    <TextBlock Text="À cocher si le zip contient un dossier « GTA V » (ENB) : l'appli vérifie l'accès avant de télécharger." FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,2,60,0"/>
                  </StackPanel>
                  <CheckBox x:Name="ChkGta" Style="{StaticResource Interrupteur}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                </Grid>
              </Border>
              <TextBlock Text="Images" Style="{StaticResource Etiquette}"/>
              <StackPanel Width="190" HorizontalAlignment="Left">
                <Border x:Name="ImgCouv" Height="110" CornerRadius="10" Style="{StaticResource Verre}"/>
                <TextBlock Text="Couverture (carrée)" FontSize="12" FontWeight="SemiBold" Foreground="{StaticResource Texte}" Margin="2,6,0,0"/>
                <StackPanel Orientation="Horizontal"><Button x:Name="BtnCouv" Style="{StaticResource Lien}" Content="Choisir…"/><Button x:Name="BtnCouvX" Style="{StaticResource Lien}" Foreground="#A3A9BD" Content="Retirer"/></StackPanel>
              </StackPanel>

              <TextBlock Text="Comparaisons avant / après" Style="{StaticResource Etiquette}"/>
              <StackPanel x:Name="CompS"/>
              <Button x:Name="BtnCompAjouter" Style="{StaticResource Secondaire}" Content="+ Ajouter une comparaison" HorizontalAlignment="Left" Margin="0,4,0,0"/>
              <TextBlock Style="{StaticResource Aide}" Text="Chaque comparaison = deux captures prises au même endroit, sans puis avec le pack. Avec plusieurs, les joueurs passent de l'une à l'autre avec des onglets. Cliquez sur une image pour la remplacer."/>

              <TextBlock Text="Galerie (captures en jeu)" Style="{StaticResource Etiquette}"/>
              <WrapPanel x:Name="GalerieS"/>
              <Button x:Name="BtnGalerieAjouter" Style="{StaticResource Secondaire}" Content="+ Ajouter des captures" HorizontalAlignment="Left" Margin="0,4,0,0"/>
              <TextBlock Style="{StaticResource Aide}" Text="Plusieurs images à la fois possibles. Elles défilent dans un carrousel sur la page du pack."/>

              <TextBlock Text="Impact sur les FPS" Style="{StaticResource Etiquette}"/>
              <Border CornerRadius="8" Background="#232838" Padding="2" HorizontalAlignment="Left">
                <StackPanel x:Name="SegPerf" Orientation="Horizontal">
                  <RadioButton Style="{StaticResource Segment}" GroupName="perf" Content="Non indiqué" Tag=""/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="perf" Content="Léger" Tag="leger"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="perf" Content="Moyen" Tag="moyen"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="perf" Content="Lourd" Tag="lourd"/>
                </StackPanel>
              </Border>
              <TextBlock Style="{StaticResource Aide}" Text="Badge affiché sur la page du pack. Si « Moyen » ou « Lourd » et que le joueur a une carte ancienne (GTX 10xx ou moins), l'appli le prévient."/>

              <TextBlock Text="Réglages graphiques du pack" Style="{StaticResource Etiquette}"/>
              <Border CornerRadius="8" Background="#232838" Padding="2" HorizontalAlignment="Left">
                <StackPanel x:Name="SegReglages" Orientation="Horizontal">
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Aucun" Tag=""/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Performance" Tag="Performance"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Équilibré" Tag="Équilibré"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Qualité" Tag="Qualité"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Ultra" Tag="Ultra"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="reglages" Content="Mes réglages" Tag="copie"/>
                </StackPanel>
              </Border>
              <TextBlock x:Name="TxtReglagesPack" Style="{StaticResource Aide}"/>

              <TextBlock Text="Couleur du pack" Style="{StaticResource Etiquette}"/>
              <StackPanel Orientation="Horizontal">
                <Border x:Name="ApercuCouleur" Width="40" Height="40" CornerRadius="10" Background="#232838"/>
                <TextBox x:Name="TxtCouleur" Style="{StaticResource Champ}" Width="130" Margin="10,0,0,0" VerticalAlignment="Center"/>
                <Button x:Name="BtnCouleurAuto" Style="{StaticResource Lien}" Content="Automatique" VerticalAlignment="Center" Margin="8,0,0,0"/>
              </StackPanel>
              <TextBlock Style="{StaticResource Aide}" Text="Vide = automatique (couleur de la couverture). Sinon un code comme #FF2D92 : boutons, barre et fond de la page prennent cette couleur."/>
            </StackPanel>
          </ScrollViewer>
        </Grid>

        <!-- ACTUALITÉS -->
        <Grid x:Name="PageActus" Margin="40,0,40,24" Visibility="Collapsed">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Grid.ColumnDefinitions><ColumnDefinition Width="260"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <StackPanel Grid.ColumnSpan="2" Margin="0,0,0,16">
            <TextBlock Text="Actualités" Style="{StaticResource Titre}"/>
          </StackPanel>
          <DockPanel Grid.Row="1" Margin="0,0,18,0">
            <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" Margin="0,10,0,0">
              <Button x:Name="BtnActuAjouter" Style="{StaticResource Pilule}" Content="+ Nouvelle" Padding="14,7"/>
              <Button x:Name="BtnActuHaut" Style="{StaticResource Icone}" Content="&#xE70E;" Margin="6,0,0,0"/>
              <Button x:Name="BtnActuBas" Style="{StaticResource Icone}" Content="&#xE70D;" Margin="6,0,0,0"/>
              <Button x:Name="BtnActuSuppr" Style="{StaticResource Icone}" Content="&#xE74D;" Margin="6,0,0,0"/>
            </StackPanel>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="6">
              <ListBox x:Name="LstActus" Background="Transparent" BorderThickness="0" ScrollViewer.HorizontalScrollBarVisibility="Disabled">
                <ListBox.ItemTemplate>
                  <DataTemplate>
                    <StackPanel>
                      <TextBlock Text="{Binding titre}" FontSize="14" FontWeight="SemiBold" Foreground="#F5F5F7" TextTrimming="CharacterEllipsis"/>
                      <StackPanel Orientation="Horizontal">
                        <TextBlock Text="{Binding date}" FontSize="11" Foreground="White" Opacity="0.55"/>
                        <TextBlock Text="{Binding _sortie}" FontSize="10" FontWeight="Bold" Foreground="#FFB340" Margin="8,1,0,0"/>
                      </StackPanel>
                    </StackPanel>
                  </DataTemplate>
                </ListBox.ItemTemplate>
              </ListBox>
            </Border>
          </DockPanel>
          <StackPanel x:Name="FormActu" Grid.Row="1" Grid.Column="1">
            <TextBlock Text="Titre" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
            <TextBox x:Name="TxtActuTitre" Style="{StaticResource Champ}"/>
            <TextBlock Text="Texte" Style="{StaticResource Etiquette}"/>
            <TextBox x:Name="TxtActuTexte" Style="{StaticResource Champ}" TextWrapping="Wrap" AcceptsReturn="True" Height="130" VerticalScrollBarVisibility="Auto"/>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="150"/><ColumnDefinition Width="16"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <StackPanel>
                <TextBlock Text="Date affichée" Style="{StaticResource Etiquette}"/>
                <TextBox x:Name="TxtActuDate" Style="{StaticResource Champ}"/>
              </StackPanel>
              <StackPanel Grid.Column="2">
                <TextBlock Text="Lien « En savoir plus » (facultatif)" Style="{StaticResource Etiquette}"/>
                <TextBox x:Name="TxtActuLien" Style="{StaticResource Champ}"/>
              </StackPanel>
            </Grid>
            <TextBlock Text="Sortie" Style="{StaticResource Etiquette}"/>
            <StackPanel Orientation="Horizontal">
              <Border CornerRadius="8" Background="#232838" Padding="2" VerticalAlignment="Center">
                <StackPanel x:Name="SegSortieActu" Orientation="Horizontal">
                  <RadioButton Style="{StaticResource Segment}" GroupName="sortieactu" Content="Maintenant" Tag="maintenant"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="sortieactu" Content="Brouillon" Tag="brouillon"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="sortieactu" Content="Programmée" Tag="date"/>
                </StackPanel>
              </Border>
              <TextBox x:Name="TxtDateSortieActu" Style="{StaticResource Champ}" Width="180" Margin="12,0,0,0" Visibility="Collapsed"/>
            </StackPanel>
            <TextBlock x:Name="TxtDateSortieActuInfo" Style="{StaticResource Aide}" Text="Programmée : l'actualité apparaît dans l'appli à la date choisie. Pratique pour annoncer un pack le jour de sa sortie."/>
            <TextBlock x:Name="TxtAucuneActuS" Style="{StaticResource Aide}" Text="Aucune actualité : cliquez sur « + Nouvelle »." Margin="2,16,0,0"/>
          </StackPanel>
        </Grid>

        <!-- CATALOGUE : les mods un par un, pour composer les packs (2.0) -->
        <Grid x:Name="PageCatalogue" Margin="40,0,40,24" Visibility="Collapsed">
          <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Grid.ColumnDefinitions><ColumnDefinition Width="290"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
          <StackPanel Grid.ColumnSpan="2" Margin="0,0,0,16">
            <TextBlock Text="Catalogue" Style="{StaticResource Titre}"/>
            <TextBlock x:Name="TxtCatResume" Text="Un mod par choix : chaque catégorie est une étape de « Créer votre pack » dans l'appli." FontSize="13" Foreground="{StaticResource Texte2}" Margin="0,3,0,0"/>
          </StackPanel>
          <DockPanel Grid.Row="1" Margin="0,0,18,0">
            <StackPanel DockPanel.Dock="Bottom" Orientation="Horizontal" Margin="0,10,0,0">
              <Button x:Name="BtnElAjouter" Style="{StaticResource Pilule}" Content="+ Nouveau mod" Padding="14,7"/>
              <Button x:Name="BtnElSuppr" Style="{StaticResource Icone}" Content="&#xE74D;" Margin="6,0,0,0"/>
            </StackPanel>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="6">
              <ListBox x:Name="LstElements" Background="Transparent" BorderThickness="0" ScrollViewer.HorizontalScrollBarVisibility="Disabled">
                <ListBox.ItemTemplate>
                  <DataTemplate>
                    <StackPanel Margin="0,1">
                      <TextBlock Text="{Binding _groupe}" FontSize="10.5" FontWeight="Bold" Foreground="#FF375F" Margin="0,6,0,3">
                        <TextBlock.Style>
                          <Style TargetType="TextBlock">
                            <Style.Triggers>
                              <DataTrigger Binding="{Binding _groupe}" Value=""><Setter Property="Visibility" Value="Collapsed"/></DataTrigger>
                              <DataTrigger Binding="{Binding IsSelected, RelativeSource={RelativeSource AncestorType=ListBoxItem}}" Value="True"><Setter Property="Foreground" Value="#D9FFFFFF"/></DataTrigger>
                            </Style.Triggers>
                          </Style>
                        </TextBlock.Style>
                      </TextBlock>
                      <TextBlock Text="{Binding nom}" FontSize="14" FontWeight="SemiBold" Foreground="#F5F5F7" TextTrimming="CharacterEllipsis"/>
                      <TextBlock Text="{Binding _sous}" FontSize="11" Foreground="White" Opacity="0.55" TextTrimming="CharacterEllipsis"/>
                    </StackPanel>
                  </DataTemplate>
                </ListBox.ItemTemplate>
              </ListBox>
            </Border>
          </DockPanel>
          <ScrollViewer Grid.Row="1" Grid.Column="1" VerticalScrollBarVisibility="Auto">
            <StackPanel x:Name="FormElement" Margin="0,0,12,0" MaxWidth="900" HorizontalAlignment="Left">
              <TextBlock Text="Nom" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
              <TextBox x:Name="TxtElNom" Style="{StaticResource Champ}"/>
              <TextBlock Text="Catégorie" Style="{StaticResource Etiquette}"/>
              <WrapPanel x:Name="PnlElCategories"/>
              <TextBox x:Name="TxtElCategorie" Style="{StaticResource Champ}" Width="280" HorizontalAlignment="Left"/>
              <TextBlock Style="{StaticResource Aide}" Text="Choisis une catégorie, ou écris-en une nouvelle."/>
              <TextBlock Text="Description courte" Style="{StaticResource Etiquette}"/>
              <TextBox x:Name="TxtElDesc" Style="{StaticResource Champ}" TextWrapping="Wrap" AcceptsReturn="True" Height="60" VerticalScrollBarVisibility="Auto"/>
              <TextBlock Text="Lien Google Drive du fichier (.rpf ou .zip)" Style="{StaticResource Etiquette}"/>
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                <TextBox x:Name="TxtElLien" Style="{StaticResource Champ}"/>
                <Button x:Name="BtnElVerifier" Grid.Column="1" Style="{StaticResource Secondaire}" Content="Vérifier" Margin="8,0,0,0"/>
              </Grid>
              <TextBlock x:Name="TxtElVerif" Style="{StaticResource Aide}"/>
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="Taille" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtElTaille" Style="{StaticResource Champ}"/>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <TextBlock Text="Version (facultatif)" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtElVersion" Style="{StaticResource Champ}"/>
                </StackPanel>
              </Grid>
              <TextBlock Text="Impact sur les FPS" Style="{StaticResource Etiquette}"/>
              <Border CornerRadius="8" Background="#232838" Padding="2" HorizontalAlignment="Left">
                <StackPanel x:Name="SegElImpact" Orientation="Horizontal">
                  <RadioButton Style="{StaticResource Segment}" GroupName="elimpact" Content="Non indiqué" Tag=""/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="elimpact" Content="Léger" Tag="leger"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="elimpact" Content="Moyen" Tag="moyen"/>
                  <RadioButton Style="{StaticResource Segment}" GroupName="elimpact" Content="Lourd" Tag="lourd"/>
                </StackPanel>
              </Border>
              <TextBlock Style="{StaticResource Aide}" Text="Sert à estimer les FPS d'un pack pendant que le joueur le compose."/>
              <TextBlock Text="Image" Style="{StaticResource Etiquette}"/>
              <StackPanel Width="190" HorizontalAlignment="Left">
                <Border x:Name="ImgEl" Height="110" CornerRadius="10" Style="{StaticResource Verre}"/>
                <StackPanel Orientation="Horizontal"><Button x:Name="BtnElImage" Style="{StaticResource Lien}" Content="Choisir…"/><Button x:Name="BtnElImageX" Style="{StaticResource Lien}" Foreground="#A3A9BD" Content="Retirer"/></StackPanel>
              </StackPanel>
              <TextBlock Text="Incompatible avec" Style="{StaticResource Etiquette}"/>
              <WrapPanel x:Name="PnlElIncompat"/>
              <TextBlock x:Name="TxtElIncompat" Style="{StaticResource Aide}" Text="L'appli empêchera de les mettre ensemble dans un même pack (ex. : QuantV et une neige au sol)."/>
            </StackPanel>
          </ScrollViewer>
          <TextBlock x:Name="TxtAucunElement" Grid.Row="1" Grid.Column="1" Style="{StaticResource Aide}" Text="Aucun mod pour l'instant : clique sur « + Nouveau mod »." Margin="2,0,0,0" VerticalAlignment="Top"/>
        </Grid>

        <!-- SONDAGE -->
        <ScrollViewer x:Name="PageSondage" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="28,0,28,24">
            <TextBlock Text="Sondage" Style="{StaticResource Titre}"/>

            <Border x:Name="CarteActuel" CornerRadius="14" Style="{StaticResource Verre}" Padding="18,14" Margin="0,18,0,0">
              <Grid>
                <StackPanel Margin="0,0,170,0">
                  <TextBlock x:Name="TxtSEtat" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Accent}"/>
                  <TextBlock x:Name="TxtSQuestion" FontSize="17" FontWeight="Bold" Foreground="{StaticResource Texte}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                  <TextBlock x:Name="TxtSOptions" FontSize="13" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                  <TextBlock x:Name="TxtSResultats" FontSize="13" Foreground="{StaticResource Texte}" TextWrapping="Wrap" Margin="0,8,0,0"/>
                </StackPanel>
                <StackPanel HorizontalAlignment="Right" VerticalAlignment="Center">
                  <Button x:Name="BtnVoirResultats" Style="{StaticResource Secondaire}" Content="Voir les résultats"/>
                  <Button x:Name="BtnFinSondage" Style="{StaticResource Lien}" Foreground="#FF453A" Content="Retirer le sondage" HorizontalAlignment="Center" Margin="0,6,0,0"/>
                </StackPanel>
              </Grid>
            </Border>

            <TextBlock Text="1. CRÉER LE FORMULAIRE" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,24,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,14">
              <Grid>
                <TextBlock Margin="0,0,190,0" TextWrapping="Wrap" FontSize="13" Foreground="{StaticResource Texte}" LineHeight="20"
                           Text="Créez un formulaire Google avec UNE question « Choix multiples » (ex. « Quel pack pour la suite ? » avec Tokyo, Dubaï, Paris). Puis : Envoyer &gt; icône lien &gt; Copier."/>
                <Button x:Name="BtnCreerForm" Style="{StaticResource Secondaire}" Content="Créer un formulaire" HorizontalAlignment="Right" VerticalAlignment="Center"/>
              </Grid>
            </Border>

            <TextBlock Text="2. COLLER SON LIEN" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,20,0,8"/>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBox x:Name="TxtLienForm" Style="{StaticResource Champ}"/>
              <Button x:Name="BtnLireForm" Grid.Column="1" Style="{StaticResource Pilule}" Content="Utiliser ce formulaire" Margin="8,0,0,0"/>
            </Grid>
            <TextBlock x:Name="TxtFormInfo" Style="{StaticResource Aide}" Text="Le Studio lit la question et les choix tout seul."/>

            <TextBlock Text="3. AFFICHER LES RÉSULTATS DANS L'APPLI (FACULTATIF)" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,20,0,8"/>
            <Grid>
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <TextBox x:Name="TxtLienCsv" Style="{StaticResource Champ}"/>
              <Button x:Name="BtnTesterCsv" Grid.Column="1" Style="{StaticResource Secondaire}" Content="Tester" Margin="8,0,0,0"/>
            </Grid>
            <TextBlock x:Name="TxtCsvInfo" Style="{StaticResource Aide}"
                       Text="Dans le formulaire : Réponses &gt; Associer à Sheets. Dans la feuille : Fichier &gt; Partager &gt; Publier sur le Web &gt; « Valeurs séparées par des virgules (.csv) » &gt; Publier. Collez ce lien ici : les joueurs verront les pourcentages après avoir voté."/>
          </StackPanel>
        </ScrollViewer>

        <!-- À LA UNE -->
        <ScrollViewer x:Name="PageUne" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="28,0,28,24">
            <TextBlock Text="À la une" Style="{StaticResource Titre}"/>

            <TextBlock Text="PACK DU MOIS" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,14">
              <StackPanel>
                <TextBlock Text="Pack mis en avant" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                <WrapPanel x:Name="ChoixUne"/>
                <TextBlock x:Name="TxtUneProgramme" Style="{StaticResource Aide}" Foreground="#FFB340" Visibility="Collapsed"/>
                <TextBlock Text="Étiquette" Style="{StaticResource Etiquette}"/>
                <TextBox x:Name="TxtUneLibelle" Style="{StaticResource Champ}"/>
                <TextBlock Style="{StaticResource Aide}" Text="Ex. « Pack de décembre ». Affichée en grand sur la page d'accueil."/>
              </StackPanel>
            </Border>

            <TextBlock Text="PROCHAIN PACK (COMPTE À REBOURS)" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,14">
              <Grid>
                <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="20"/><ColumnDefinition Width="200"/></Grid.ColumnDefinitions>
                <StackPanel>
                  <TextBlock Text="Titre" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                  <TextBox x:Name="TxtProTitre" Style="{StaticResource Champ}"/>
                  <TextBlock Text="Indice" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtProIndice" Style="{StaticResource Champ}"/>
                  <TextBlock Text="Date de sortie" Style="{StaticResource Etiquette}"/>
                  <TextBox x:Name="TxtProDate" Style="{StaticResource Champ}"/>
                  <TextBlock x:Name="TxtProDateInfo" Style="{StaticResource Aide}" Text="Format : 01/01/2027 18:00"/>
                  <Button x:Name="BtnProRetirer" Style="{StaticResource Lien}" Foreground="#FF453A" Content="Retirer le compte à rebours" HorizontalAlignment="Left" Margin="-6,10,0,0"/>
                </StackPanel>
                <StackPanel Grid.Column="2">
                  <TextBlock Text="Image teaser (floutée)" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                  <Border x:Name="ImgTeaser" Height="130" CornerRadius="10" Background="#0B0E17"/>
                  <StackPanel Orientation="Horizontal"><Button x:Name="BtnTeaser" Style="{StaticResource Lien}" Content="Choisir…"/><Button x:Name="BtnTeaserX" Style="{StaticResource Lien}" Foreground="#A3A9BD" Content="Retirer"/></StackPanel>
                  <TextBlock Style="{StaticResource Aide}" Text="Floutée dans l'appli : on devine l'ambiance sans tout dévoiler."/>
                </StackPanel>
              </Grid>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- STATISTIQUES -->
        <ScrollViewer x:Name="PageStats" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="28,0,28,24">
            <Grid>
              <StackPanel>
                <TextBlock Text="Statistiques" Style="{StaticResource Titre}"/>
              </StackPanel>
              <Button x:Name="BtnStatsActualiser" Style="{StaticResource Secondaire}" Content="Actualiser" HorizontalAlignment="Right" VerticalAlignment="Center"/>
            </Grid>
            <UniformGrid Columns="2" Margin="0,20,0,0">
              <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="20,16" Margin="0,0,9,0">
                <StackPanel>
                  <TextBlock Text="TÉLÉCHARGEMENTS DE L'APPLI" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}"/>
                  <TextBlock x:Name="TxtStatTotal" FontSize="40" FontWeight="Bold" Foreground="{StaticResource Texte}" Margin="0,4,0,0"/>
                  <TextBlock x:Name="TxtStatTotalSous" FontSize="12" Foreground="{StaticResource Texte2}"/>
                </StackPanel>
              </Border>
              <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="20,16" Margin="9,0,0,0">
                <StackPanel>
                  <TextBlock Text="VOTES AU SONDAGE" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}"/>
                  <TextBlock x:Name="TxtStatVotes" FontSize="40" FontWeight="Bold" Foreground="{StaticResource Texte}" Margin="0,4,0,0"/>
                  <TextBlock x:Name="TxtStatVotesSous" FontSize="12" Foreground="{StaticResource Texte2}" TextTrimming="CharacterEllipsis"/>
                </StackPanel>
              </Border>
            </UniformGrid>
            <TextBlock Text="PAR VERSION" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,14"><StackPanel x:Name="ListeStatsVersions"/></Border>
            <TextBlock Text="SONDAGE EN COURS" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,14"><StackPanel x:Name="ListeStatsSondage"/></Border>
            <TextBlock Text="INSTALLATIONS PAR PACK" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,14"><StackPanel x:Name="ListeStatsPacks"/></Border>
            <TextBlock Style="{StaticResource Aide}" Text="Joueurs connectés avec Discord qui ont installé le pack (chacun compte une fois). Affiché aussi dans l'appli."/>
          </StackPanel>
        </ScrollViewer>

        <!-- ACHATS (VIP et packs payants) -->
        <ScrollViewer x:Name="PageAchats" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="28,0,28,24">
            <Grid>
              <TextBlock Text="Achats" Style="{StaticResource Titre}"/>
              <Button x:Name="BtnAchatsActualiser" Style="{StaticResource Secondaire}" Content="Actualiser" HorizontalAlignment="Right" VerticalAlignment="Center"/>
            </Grid>
            <TextBlock x:Name="TxtAchatsInfo" Style="{StaticResource Aide}"/>
            <TextBlock Text="PAIEMENTS À VÉRIFIER" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,10"><StackPanel x:Name="ListeDemandes"/></Border>
            <Grid Margin="4,22,0,8">
              <TextBlock Text="VENTES PAYPAL" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}"/>
              <TextBlock x:Name="TxtVentesTotal" FontSize="11" Foreground="{StaticResource Texte2}" HorizontalAlignment="Right"/>
            </Grid>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,10"><StackPanel x:Name="ListeVentes"/></Border>
            <TextBlock Text="PACKS DÉBLOQUÉS" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,10"><StackPanel x:Name="ListeAchats"/></Border>
            <TextBlock Text="DÉBLOQUER À LA MAIN" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,22,0,8"/>
            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="18,14">
              <StackPanel>
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <StackPanel>
                    <TextBlock Text="ID Discord du joueur" Style="{StaticResource Etiquette}"/>
                    <TextBox x:Name="TxtAchatUid" Style="{StaticResource Champ}" MaxLength="22"/>
                  </StackPanel>
                  <StackPanel Grid.Column="2">
                    <TextBlock Text="Pack" Style="{StaticResource Etiquette}"/>
                    <TextBox x:Name="TxtAchatPack" Style="{StaticResource Champ}"/>
                  </StackPanel>
                  <Button x:Name="BtnAchatDebloquer" Grid.Column="3" Style="{StaticResource Secondaire}" Content="Débloquer" Margin="12,0,0,0" VerticalAlignment="Bottom"/>
                </Grid>
                <TextBlock x:Name="TxtAchatAide" Style="{StaticResource Aide}"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- RÉGLAGES -->
        <ScrollViewer x:Name="PageReglages" Visibility="Collapsed" VerticalScrollBarVisibility="Auto">
          <StackPanel Margin="28,0,28,24">
            <TextBlock Text="Réglages" Style="{StaticResource Titre}"/>
            <TextBlock Text="Discord" Style="{StaticResource Etiquette}" Margin="2,20,0,6"/>
            <TextBox x:Name="TxtDiscord" Style="{StaticResource Champ}"/>
            <TextBlock Style="{StaticResource Aide}" Text="Lien d'invitation permanent (Discord : Inviter des gens &gt; Modifier le lien &gt; Expire après : Jamais)."/>
            <TextBlock Text="Lien de paiement (packs payants)" Style="{StaticResource Etiquette}" Margin="2,20,0,6"/>
            <TextBox x:Name="TxtPaiement" Style="{StaticResource Champ}"/>
            <TextBlock Style="{StaticResource Aide}" Text="Invitation de ton Discord communauté (discord.gg/...) : le bouton du prix ouvre ce Discord et la demande arrive dans Achats. Ou un lien PayPal.me, Ko-fi... Vide = l'appli dit de te contacter sur Discord."/>

            <Border CornerRadius="12" Style="{StaticResource Verre}" Padding="16,12" Margin="0,22,0,0" Visibility="Collapsed">
              <Grid>
                <StackPanel>
                  <TextBlock Text="Décorations de Noël" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                  <TextBlock Text="Neige et guirlande dans l'appli, du 1er décembre au 6 janvier. Coupez-les ici puis Publier : effet chez les joueurs au prochain lancement." FontSize="11" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,2,60,0"/>
                </StackPanel>
                <CheckBox x:Name="ChkDecorations" Style="{StaticResource Interrupteur}" HorizontalAlignment="Right" VerticalAlignment="Center"/>
              </Grid>
            </Border>

            <TextBlock Text="PACKS PERSO (CONNEXION DISCORD)" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,30,0,8"/>
            <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="18,16">
              <StackPanel>
                <TextBlock Text="Adresse du serveur" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                <TextBox x:Name="TxtServeur" Style="{StaticResource Champ}"/>
                <TextBlock Style="{StaticResource Aide}" Text="Adresse du Worker Cloudflare (ex. https://7734-packs.ton-nom.workers.dev). Vide = pas de connexion Discord dans l'appli."/>
                <TextBlock Text="Clé admin" Style="{StaticResource Etiquette}"/>
                <Grid>
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
                  <PasswordBox x:Name="TxtCleAdmin" Background="#121624" Foreground="#F5F5F7" BorderThickness="0" Padding="12,9" FontSize="13"/>
                  <Button x:Name="BtnTesterServeur" Grid.Column="1" Style="{StaticResource Secondaire}" Content="Tester" Margin="10,0,0,0"/>
                </Grid>
                <TextBlock x:Name="TxtServeurInfo" Style="{StaticResource Aide}" Text="Gardée seulement sur ce PC (jamais publiée sur GitHub). C'est la valeur CLE_ADMIN du Worker."/>
              </StackPanel>
            </Border>

            <TextBlock Text="NOUVELLE VERSION DE L'APPLICATION" FontSize="11" FontWeight="SemiBold" Foreground="{StaticResource Texte2}" Margin="4,30,0,8"/>
            <Border CornerRadius="14" Style="{StaticResource Verre}" Padding="18,16">
              <StackPanel>
                <TextBlock x:Name="TxtVersionActuelle" FontSize="13" Foreground="{StaticResource Texte}"/>
                <TextBlock Text="Seulement si le code de l'appli a changé. Pour les packs, actus et sondages, « Publier » suffit." FontSize="12" Foreground="{StaticResource Texte2}" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <Grid Margin="0,12,0,0">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="130"/><ColumnDefinition Width="12"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
                  <StackPanel>
                    <TextBlock Text="Numéro" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                    <TextBox x:Name="TxtNouvelleVersion" Style="{StaticResource Champ}"/>
                  </StackPanel>
                  <StackPanel Grid.Column="2">
                    <TextBlock Text="Ce qui change (affiché aux joueurs)" Style="{StaticResource Etiquette}" Margin="2,0,0,6"/>
                    <TextBox x:Name="TxtNotesVersion" Style="{StaticResource Champ}" TextWrapping="Wrap" AcceptsReturn="True" Height="80"/>
                  </StackPanel>
                </Grid>
                <Button x:Name="BtnPublierVersion" Style="{StaticResource Pilule}" Content="Publier cette version" HorizontalAlignment="Right" Margin="0,12,0,0"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>
      </Grid>

      <!-- En-tête (design Cinéma) : logo à gauche, menu au centre, publication et boutons de fenêtre à droite -->
      <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Left" VerticalAlignment="Top" Margin="28,22,0,0">
        <Border x:Name="Logo" Width="46" Height="46" CornerRadius="12" Background="#121624" VerticalAlignment="Center"/>
        <TextBlock Text="Studio" FontFamily="Bahnschrift" FontSize="22" FontWeight="Bold" Foreground="{StaticResource Texte}" VerticalAlignment="Center" Margin="12,0,0,0"/>
      </StackPanel>
      <Border Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Top" Margin="0,24,0,0">
        <ListBox x:Name="Nav" Background="Transparent" BorderThickness="0" ItemContainerStyle="{StaticResource PiluleNav}" ScrollViewer.HorizontalScrollBarVisibility="Disabled" ScrollViewer.VerticalScrollBarVisibility="Disabled">
            <ListBox.ItemsPanel><ItemsPanelTemplate><StackPanel Orientation="Horizontal"/></ItemsPanelTemplate></ListBox.ItemsPanel>
            <ListBox.ItemTemplate>
              <DataTemplate>
                <TextBlock Text="{Binding Nom}" FontSize="15" FontWeight="SemiBold" Foreground="#F5F5F7" VerticalAlignment="Center">
                  <TextBlock.Effect><DropShadowEffect BlurRadius="12" ShadowDepth="0" Opacity="0.8" Color="Black"/></TextBlock.Effect>
                </TextBlock>
              </DataTemplate>
            </ListBox.ItemTemplate>
          </ListBox>
      </Border>
      <StackPanel Grid.Column="1" HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,25,22,0" Orientation="Horizontal">
        <Button x:Name="BtnReduire" Style="{StaticResource BoutonFenetre}" Content="&#xE921;" ToolTip="Réduire"/>
        <Button x:Name="BtnFermer" Style="{StaticResource BoutonFenetre}" Tag="fermer" Content="&#xE8BB;" ToolTip="Fermer" Margin="6,0,0,0"/>
      </StackPanel>
      <Border Grid.Column="1" HorizontalAlignment="Right" VerticalAlignment="Top">
        <Border HorizontalAlignment="Right" VerticalAlignment="Top" Margin="0,21,116,0" CornerRadius="24" Padding="16,5,5,5" Style="{StaticResource VerreFort}">
            <StackPanel Orientation="Horizontal">
              <Ellipse x:Name="PointEtat" Width="9" Height="9" Fill="#30D158" VerticalAlignment="Center"/>
              <StackPanel Margin="9,0,14,0" VerticalAlignment="Center">
                <TextBlock x:Name="TxtEtat" Text="Tout est en ligne" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}"/>
                <TextBlock x:Name="TxtEtatSous" Text="Les joueurs voient la même chose que vous." FontSize="10.5" Foreground="{StaticResource Texte2}" Visibility="Collapsed"/>
              </StackPanel>
              <Button x:Name="BtnPublier" Style="{StaticResource Pilule}" Content="Publier" IsEnabled="False" Padding="20,8"/>
            </StackPanel>
          </Border>
      </Border>

      <!-- Alerte -->
      <Border x:Name="Voile" Grid.ColumnSpan="2" Background="#B3000000" Visibility="Collapsed">
        <Border Width="380" CornerRadius="18" Style="{StaticResource VerreFort}" HorizontalAlignment="Center" VerticalAlignment="Center" Padding="24,24,24,20">
          <StackPanel>
            <TextBlock x:Name="AlerteTitre" FontSize="15" FontWeight="Bold" Foreground="{StaticResource Texte}" TextAlignment="Center" TextWrapping="Wrap"/>
            <TextBlock x:Name="AlerteMessage" FontSize="12.5" Foreground="{StaticResource Texte2}" TextAlignment="Center" TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="18"/>
            <Grid Margin="0,18,0,0">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="10"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
              <Button x:Name="AlerteNon" Style="{StaticResource Secondaire}" Content="Annuler"/>
              <Button x:Name="AlerteOui" Grid.Column="2" Style="{StaticResource Pilule}" Content="OK"/>
            </Grid>
          </StackPanel>
        </Border>
      </Border>
    </Grid>
  </Border>
</Window>
'@

function Show-Alerte([string]$Titre, [string]$Message, [bool]$Question = $false, [string]$Oui = 'OK', [string]$Non = 'Annuler') {
    $C = $Script:S
    $C.AlerteTitre.Text = $Titre; $C.AlerteMessage.Text = $Message
    $C.AlerteOui.Content = $Oui; $C.AlerteNon.Content = $Non
    if ($Question) {
        $C.AlerteNon.Visibility = 'Visible'
        [Windows.Controls.Grid]::SetColumn($C.AlerteOui, 2); [Windows.Controls.Grid]::SetColumnSpan($C.AlerteOui, 1)
    } else {
        $C.AlerteNon.Visibility = 'Collapsed'
        [Windows.Controls.Grid]::SetColumn($C.AlerteOui, 0); [Windows.Controls.Grid]::SetColumnSpan($C.AlerteOui, 3)
    }
    $C.Voile.Visibility = 'Visible'
    if (-not $Script:Fenetre.IsVisible) { return $true }
    $Script:Reponse = $false
    $Script:Cadre = New-Object Windows.Threading.DispatcherFrame
    [Windows.Threading.Dispatcher]::PushFrame($Script:Cadre)
    $C.Voile.Visibility = 'Collapsed'
    return $Script:Reponse
}

function Invoke-Rafraichir { $Script:Fenetre.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Background) }

function Set-Image($Bordure, [string]$Valeur) {
    $chemin = Get-CheminImageLocal $Valeur
    $Bordure.Background = if ($chemin) { New-ImageBrush $chemin 400 } else { New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#121624')) }
}

function Update-EtatPublication {
    $C = $Script:S
    if ($Script:Modifie) {
        $C.PointEtat.Fill = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#FF9F0A'))
        $C.TxtEtat.Text = 'Modifications non publiées'
        $C.TxtEtatSous.Text = 'Enregistrées sur ce PC. Cliquez sur Publier pour les envoyer aux joueurs.'
        $C.BtnPublier.IsEnabled = $true
    } else {
        $C.PointEtat.Fill = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#30D158'))
        $C.TxtEtat.Text = 'Tout est en ligne'
        $C.TxtEtatSous.Text = 'Les joueurs voient la même chose que vous.'
        $C.BtnPublier.IsEnabled = $false
    }
}

# ---- Packs

function Show-PackForm {
    $C = $Script:S
    $p = $C.LstPacks.SelectedItem
    $C.FormPack.IsEnabled = [bool]$p
    if (-not $p) { return }
    $Script:Chargement = $true
    $C.TxtNom.Text = [string]$p.nom
    $C.TxtDescription.Text = [string]$p.description
    $C.TxtLien.Text = [string]$p.lien
    $C.TxtTaille.Text = [string]$p.taille
    $C.TxtVersion.Text = [string]$p.version
    Update-ZoneNouveautes
    $C.TxtVersion.Text = [string]$p.version
    $C.ChkGta.IsChecked = [bool]$p.dossier_gta
    $C.TxtPrix.Text = [string]$p.prix
    $C.TxtPromoPrix.Text = [string]$p.promo_prix
    $finPromo = if ([string]$p.promo_fin) { try { ([DateTimeOffset]::Parse([string]$p.promo_fin, [Globalization.CultureInfo]::InvariantCulture)).LocalDateTime } catch { $null } } else { $null }
    $C.TxtPromoFin.Text = if ($finPromo) { $finPromo.ToString('dd/MM/yyyy HH:mm', [Globalization.CultureInfo]::InvariantCulture) } else { '' }
    Update-InfoPromo
    $C.ZonePrix.Visibility = if ($p.perso) { 'Collapsed' } else { 'Visible' }
    $C.ChkPerso.IsChecked = [bool]$p.perso
    $C.ZoneProprietaires.Visibility = if ($p.perso) { 'Visible' } else { 'Collapsed' }
    $C.ChkCustom.IsChecked = [bool]$p.custom
    $C.ZoneCustom.Visibility = if ($p.perso) { 'Collapsed' } else { 'Visible' }
    $C.TxtProprietaires.Text = (@($p.proprietaires | Where-Object { $_ }) -join ', ')
    $C.TxtVerif.Text = 'Collez le lien de partage du fichier, puis « Vérifier » : la taille se remplit toute seule.'
    Set-Image $C.ImgCouv ([string]$p.image)
    Show-ComparaisonsStudio
    foreach ($rb in $C.SegPerf.Children) { $rb.IsChecked = ([string]$rb.Tag -eq ([string]$p.performance).ToLower()) }
    Show-ReglagesPack $p
    $C.TxtCouleur.Text = [string]$p.couleur
    Update-ApercuCouleur
    Show-GalerieStudio
    # Sortie
    $mode = Get-ModeSortie $p
    foreach ($rb in $C.SegSortie.Children) { $rb.IsChecked = ([string]$rb.Tag -eq $mode) }
    $C.ZoneDateSortie.Visibility = if ($mode -eq 'date') { 'Visible' } else { 'Collapsed' }
    $d = Get-DateSortieObjet $p
    $C.TxtDateSortie.Text = if ($d) { $d.ToString('dd/MM/yyyy HH:mm') } else { '' }
    $C.TxtDateSortieInfo.Text = if ($mode -eq 'date') { Format-InfoSortie $d } else { '' }
    $C.ChkUneSortie.IsChecked = [bool]$p.une_a_sortie
    $C.ZoneUneSortie.Visibility = if ($p.perso) { 'Collapsed' } else { 'Visible' }   # un pack perso n'est jamais à la une
    $Script:Chargement = $false
}

function Set-ModeSortiePack([string]$Mode) {
    if ($Script:Chargement) { return }
    $C = $Script:S
    $p = $C.LstPacks.SelectedItem
    if (-not $p) { return }
    if ($Mode -eq 'date' -and -not $C.TxtDateSortie.Text.Trim()) {
        # Proposition : demain 18:00
        $Script:Chargement = $true
        $C.TxtDateSortie.Text = (Get-Date).Date.AddDays(1).AddHours(18).ToString('dd/MM/yyyy HH:mm')
        $Script:Chargement = $false
    }
    $C.ZoneDateSortie.Visibility = if ($Mode -eq 'date') { 'Visible' } else { 'Collapsed' }
    if ($Mode -eq 'date') {
        $d = Set-SortieObjet $p 'date' $C.TxtDateSortie.Text
        $C.TxtDateSortieInfo.Text = Format-InfoSortie $d
        if (-not $d) { return }
    } else {
        Set-SortieObjet $p $Mode ''
        $C.TxtDateSortieInfo.Text = ''
    }
    Set-Modifie
}

function Update-ListePacks([int]$Selection) {
    $C = $Script:S
    # Aperçu des affiches : image locale du dossier images\ (instantané, hors ligne). Jamais enregistré
    foreach ($p in $Script:ListePacks) { Set-Prop $p '_apercu' ([string](Get-CheminImageLocal ([string]$p.image))) }
    Update-LibellesSortie
    $C.LstPacks.ItemsSource = $null
    $C.LstPacks.ItemsSource = $Script:ListePacks
    if ($Script:ListePacks.Count -gt 0) { $C.LstPacks.SelectedIndex = [Math]::Max(0, [Math]::Min($Selection, $Script:ListePacks.Count - 1)) }
    Show-PackForm
}

function Update-ZoneNouveautes {
    $C = $Script:S
    $p = $C.LstPacks.SelectedItem
    if (-not $p) { return }
    $avant = $Script:Chargement
    $Script:Chargement = $true
    try {
        $v = [string]$p.version
        $e = @($p.historique | Where-Object { $_ -and [string]$_.version -eq $v }) | Select-Object -First 1
        $C.TxtNouveautes.IsEnabled = [bool]$v
        $C.TxtNouveautes.Text = if ($v -and $e) { [string]$e.texte } else { '' }
        $C.TxtNouveautesTitre.Text = if ($v) { "Nouveautés de la version $v" } else { 'Nouveautés de cette version' }
        $autres = @($p.historique | Where-Object { $_ -and [string]$_.version -ne $v } | ForEach-Object { [string]$_.version })
        $C.TxtHistorique.Text = if (-not $v) { 'Indique une version du pack pour écrire ce qui change : les joueurs le voient sur la page du pack et dans la notification de mise à jour.' }
            elseif ($autres.Count) { 'Affiché aux joueurs avec les versions précédentes : ' + ($autres -join ', ') + '.' }
            else { 'Affiché aux joueurs sur la page du pack et dans la notification de mise à jour.' }
    } finally { $Script:Chargement = $avant }
}

# ---- Réglages graphiques d'un pack : un préréglage de l'appli, ou les réglages de ce PC copiés
# (section graphics de %APPDATA%\CitizenFX\gta5_settings.xml). L'appli les propose au joueur après l'installation.

function Show-ReglagesPack($Pack) {
    $C = $Script:S
    $r = $Pack.reglages
    $tag = if (-not $r) { '' } elseif ($r -is [string]) { [string]$r } else { 'copie' }
    foreach ($rb in $C.SegReglages.Children) { $rb.IsChecked = ([string]$rb.Tag -eq $tag) }
    $C.TxtReglagesPack.Text = switch ($tag) {
        ''      { 'Aucun : à la fin de l''installation, le joueur garde ses réglages sans question.' }
        'copie' { "$(@($r.PSObject.Properties).Count) réglages copiés depuis ce PC. Le joueur choisit de les appliquer ou de garder les siens (les siens sont sauvegardés)." }
        default { "Préréglage « $tag » de l'appli. Le joueur choisit de l'appliquer ou de garder ses réglages (les siens sont sauvegardés)." }
    }
}

function Set-ReglagesPack([string]$Tag) {
    if ($Script:Chargement) { return }
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    if ($Tag -eq 'copie') {
        $f = Join-Path $env:APPDATA 'CitizenFX\gta5_settings.xml'
        $valeurs = [ordered]@{}
        try {
            $doc = New-Object Xml.XmlDocument
            $doc.Load($f)
            foreach ($n in @($doc.SelectNodes('/Settings/graphics/*'))) {
                if ($n.Name -eq 'DX_Version' -or -not $n.Attributes['value']) { continue }
                $valeurs[$n.Name] = [string]$n.Attributes['value'].Value
            }
        } catch { }
        if ($valeurs.Count -eq 0) {
            $null = Show-Alerte 'Réglages introuvables' "Impossible de lire $f. Lance FiveM une fois sur ce PC, règle les graphismes comme tu veux pour ce pack, ferme le jeu puis réessaie."
            Show-ReglagesPack $p
            return
        }
        Set-ChampPack 'reglages' ([pscustomobject]$valeurs)
    } elseif ($Tag) {
        Set-ChampPack 'reglages' $Tag
    } elseif ($p.PSObject.Properties['reglages']) {
        $p.PSObject.Properties.Remove('reglages'); Set-Modifie
    }
    Show-ReglagesPack $p
}

function Set-ChampPack([string]$Nom, $Valeur) {
    if ($Script:Chargement) { return }
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    Set-Prop $p $Nom $Valeur
    Set-Modifie
}

function Select-ImagePack([string]$Champ, [string]$Suffixe) {
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Choisir une image'
    $dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'
    if (-not $dlg.ShowDialog($Script:Fenetre)) { return }
    $ext = [IO.Path]::GetExtension($dlg.FileName).ToLower()
    $nom = (Get-Slug ([string]$p.nom)) + "-$Suffixe$ext"
    $dest = Join-Path $PSScriptRoot "images\$nom"
    [IO.Directory]::CreateDirectory((Split-Path $dest)) | Out-Null
    Copy-Item -LiteralPath $dlg.FileName -Destination $dest -Force
    Set-ChampPack $Champ (Get-UrlImage $nom)
    if ($Champ -eq 'image') { Set-Prop $p '_apercu' $dest; $Script:S.LstPacks.Items.Refresh() }
    Show-PackForm
}

# ---- Actualités

function Show-ActuForm {
    $C = $Script:S
    $a = $C.LstActus.SelectedItem
    $C.TxtAucuneActuS.Visibility = if ($Script:ListeActus.Count -eq 0) { 'Visible' } else { 'Collapsed' }
    foreach ($t in $C.TxtActuTitre, $C.TxtActuTexte, $C.TxtActuDate, $C.TxtActuLien) { $t.IsEnabled = [bool]$a }
    $Script:Chargement = $true
    $C.TxtActuTitre.Text = if ($a) { [string]$a.titre } else { '' }
    $C.TxtActuTexte.Text = if ($a) { [string]$a.texte } else { '' }
    $C.TxtActuDate.Text = if ($a) { [string]$a.date } else { '' }
    $C.TxtActuLien.Text = if ($a) { [string]$a.lien } else { '' }
    $C.SegSortieActu.IsEnabled = [bool]$a
    $mode = if ($a) { Get-ModeSortie $a } else { 'maintenant' }
    foreach ($rb in $C.SegSortieActu.Children) { $rb.IsChecked = ([string]$rb.Tag -eq $mode) }
    $C.TxtDateSortieActu.Visibility = if ($mode -eq 'date') { 'Visible' } else { 'Collapsed' }
    $d = if ($a) { Get-DateSortieObjet $a } else { $null }
    $C.TxtDateSortieActu.Text = if ($d) { $d.ToString('dd/MM/yyyy HH:mm') } else { '' }
    $C.TxtDateSortieActuInfo.Text = if ($mode -eq 'date') { Format-InfoSortie $d } else { 'Programmée : l''actualité apparaît dans l''appli à la date choisie. Pratique pour annoncer un pack le jour de sa sortie.' }
    $Script:Chargement = $false
}

function Set-ModeSortieActu([string]$Mode) {
    if ($Script:Chargement) { return }
    $C = $Script:S
    $a = $C.LstActus.SelectedItem
    if (-not $a) { return }
    if ($Mode -eq 'date' -and -not $C.TxtDateSortieActu.Text.Trim()) {
        $Script:Chargement = $true
        $C.TxtDateSortieActu.Text = (Get-Date).Date.AddDays(1).AddHours(18).ToString('dd/MM/yyyy HH:mm')
        $Script:Chargement = $false
    }
    $C.TxtDateSortieActu.Visibility = if ($Mode -eq 'date') { 'Visible' } else { 'Collapsed' }
    if ($Mode -eq 'date') {
        $d = Set-SortieObjet $a 'date' $C.TxtDateSortieActu.Text
        $C.TxtDateSortieActuInfo.Text = Format-InfoSortie $d
        if (-not $d) { return }
    } else {
        Set-SortieObjet $a $Mode ''
        $C.TxtDateSortieActuInfo.Text = ''
    }
    $C.LstActus.Items.Refresh()
    Set-Modifie
}

function Update-ListeActus([int]$Selection) {
    $C = $Script:S
    $C.LstActus.ItemsSource = $null
    $C.LstActus.ItemsSource = $Script:ListeActus
    if ($Script:ListeActus.Count -gt 0) { $C.LstActus.SelectedIndex = [Math]::Max(0, [Math]::Min($Selection, $Script:ListeActus.Count - 1)) }
    Show-ActuForm
}

function Set-ChampActu([string]$Nom, $Valeur) {
    if ($Script:Chargement) { return }
    $a = $Script:S.LstActus.SelectedItem
    if (-not $a) { return }
    Set-Prop $a $Nom $Valeur
    Set-Modifie
}

# ---- Catalogue

function Update-ListeElements($Choisi) {
    $C = $Script:S
    Update-AffichageElements
    $C.LstElements.ItemsSource = $null
    $C.LstElements.ItemsSource = $Script:ListeElements
    if ($Choisi -and $Script:ListeElements.Contains($Choisi)) { $C.LstElements.SelectedItem = $Choisi }
    elseif ($Script:ListeElements.Count) { $C.LstElements.SelectedIndex = 0 }
    $n = $Script:ListeElements.Count
    $nc = @($Script:ListeElements | ForEach-Object { ([string]$_.categorie).Trim().ToLower() } | Where-Object { $_ } | Sort-Object -Unique).Count
    $C.TxtCatResume.Text = if ($n) { "$n mod$(if ($n -gt 1) { 's' }) dans $nc catégorie$(if ($nc -gt 1) { 's' }). Chaque catégorie est une étape de « Créer votre pack »." } else { 'Un mod par choix : chaque catégorie est une étape de « Créer votre pack » dans l''appli.' }
    Show-ElementForm
}

function Show-ElementForm {
    $C = $Script:S
    $e = $C.LstElements.SelectedItem
    $C.FormElement.Visibility = if ($e) { 'Visible' } else { 'Collapsed' }
    $C.TxtAucunElement.Visibility = if ($e) { 'Collapsed' } else { 'Visible' }
    if (-not $e) { return }
    $Script:Chargement = $true
    try {
        $C.TxtElNom.Text = [string]$e.nom
        $C.TxtElCategorie.Text = [string]$e.categorie
        $C.TxtElDesc.Text = [string]$e.description
        $C.TxtElLien.Text = [string]$e.lien
        $C.TxtElTaille.Text = [string]$e.taille
        $C.TxtElVersion.Text = [string]$e.version
        $C.TxtElVerif.Text = if ($e.fichier) { "Fichier sur Drive : $($e.fichier)" } else { 'Colle le lien de partage du fichier, puis « Vérifier » : la taille se remplit toute seule.' }
        foreach ($rb in $C.SegElImpact.Children) { $rb.IsChecked = ([string]$rb.Tag -eq [string]$e.impact) }
        Set-Image $C.ImgEl ([string]$e.image)
        Update-PucesCategories
        Update-PucesIncompat
    } finally { $Script:Chargement = $false }
}

function Update-PucesCategories {
    $C = $Script:S
    $e = $C.LstElements.SelectedItem
    $C.PnlElCategories.Children.Clear()
    $style = $Script:Fenetre.FindResource('Puce')
    foreach ($cat in (Get-CategoriesElements)) {
        $rb = New-Object Windows.Controls.RadioButton
        $rb.Style = $style; $rb.Content = $cat; $rb.GroupName = 'elcat'
        $rb.IsChecked = [bool]($e -and ([string]$e.categorie).Trim() -ieq $cat)
        $rb.Add_Click({ param($s, $a) Set-CategorieElement ([string]$s.Content) })
        $null = $C.PnlElCategories.Children.Add($rb)
    }
}

function Set-CategorieElement([string]$Categorie) {
    if ($Script:Chargement) { return }
    $e = $Script:S.LstElements.SelectedItem
    if (-not $e) { return }
    Set-Prop $e 'categorie' $Categorie.Trim()
    Set-Modifie
    Update-ListeElements $e
}

function Update-PucesIncompat {
    $C = $Script:S
    $e = $C.LstElements.SelectedItem
    $C.PnlElIncompat.Children.Clear()
    $autres = @($Script:ListeElements | Where-Object { $_ -ne $e })
    if (-not $e -or $autres.Count -eq 0) {
        $C.TxtElIncompat.Text = 'Ajoute d''autres mods : tu pourras ensuite indiquer ceux qui ne vont pas ensemble.'
        return
    }
    $C.TxtElIncompat.Text = 'L''appli empêchera de les mettre ensemble dans un même pack (ex. : QuantV et une neige au sol). Marqué dans les deux sens.'
    $style = $Script:Fenetre.FindResource('PuceRouge')
    $mes = Get-IncompatiblesElement $e
    foreach ($o in $autres) {
        $tb = New-Object Windows.Controls.Primitives.ToggleButton
        $tb.Style = $style; $tb.Content = [string]$o.nom; $tb.Tag = $o
        $tb.IsChecked = [bool]([string]$o.id -and $mes -contains [string]$o.id)
        $tb.Add_Click({
            param($s, $a)
            $e = $Script:S.LstElements.SelectedItem
            if (-not $e) { return }
            Set-IncompatibiliteElements $e $s.Tag ([bool]$s.IsChecked)
            Update-SousElement $e; Update-SousElement $s.Tag
            $Script:S.LstElements.Items.Refresh()
            Set-Modifie
        })
        $null = $C.PnlElIncompat.Children.Add($tb)
    }
}

function Set-ChampElement([string]$Nom, $Valeur) {
    if ($Script:Chargement) { return }
    $e = $Script:S.LstElements.SelectedItem
    if (-not $e) { return }
    Set-Prop $e $Nom $Valeur
    Update-SousElement $e
    Set-Modifie
}

function Select-ImageElement {
    $e = $Script:S.LstElements.SelectedItem
    if (-not $e) { return }
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Choisir une image'
    $dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'
    if (-not $dlg.ShowDialog($Script:Fenetre)) { return }
    Set-IdElement $e
    $nom = [string]$e.id + '-image' + [IO.Path]::GetExtension($dlg.FileName).ToLower()
    $dest = Join-Path $PSScriptRoot "images\$nom"
    [IO.Directory]::CreateDirectory((Split-Path $dest)) | Out-Null
    Copy-Item -LiteralPath $dlg.FileName -Destination $dest -Force
    Set-ChampElement 'image' (Get-UrlImage $nom)
    Set-Image $Script:S.ImgEl ([string]$e.image)
}

# ---- Sondage

function Show-Sondage {
    $C = $Script:S
    $s = $Script:Cfg.sondage
    $Script:Chargement = $true
    if ($s -and $s.question) {
        $C.TxtSEtat.Text = 'SONDAGE EN COURS'
        $C.TxtSQuestion.Text = [string]$s.question
        $C.TxtSOptions.Text = 'Choix : ' + (@($s.options) -join '  ·  ')
        $C.TxtSResultats.Text = ''
        $C.BtnVoirResultats.Visibility = 'Visible'; $C.BtnFinSondage.Visibility = 'Visible'
        $C.TxtLienForm.Text = [string]$s.formulaire
        $C.TxtLienCsv.Text = [string]$s.resultats_csv
    } else {
        $C.TxtSEtat.Text = 'AUCUN SONDAGE'
        $C.TxtSQuestion.Text = 'Pas de sondage en cours'
        $C.TxtSOptions.Text = 'Suivez les étapes ci-dessous pour en lancer un.'
        $C.TxtSResultats.Text = ''
        $C.BtnVoirResultats.Visibility = 'Collapsed'; $C.BtnFinSondage.Visibility = 'Collapsed'
        $C.TxtLienCsv.Text = ''
    }
    $Script:Chargement = $false
}

# ---- Pack : galerie, couleur

function Update-ApercuCouleur {
    $C = $Script:S
    $t = $C.TxtCouleur.Text.Trim()
    $C.ApercuCouleur.Background = if ($t -match '^#[0-9A-Fa-f]{6}$') {
        New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString($t))
    } else { New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#232838')) }
}

function Show-GalerieStudio {
    $C = $Script:S
    $C.GalerieS.Children.Clear()
    $p = $C.LstPacks.SelectedItem
    if (-not $p) { return }
    $i = 0
    foreach ($url in @($p.galerie | Where-Object { $_ })) {
        $g = New-Object Windows.Controls.Grid
        $g.Width = 120; $g.Height = 74; $g.Margin = New-Object Windows.Thickness(0, 0, 8, 8)
        $b = New-Object Windows.Controls.Border
        $b.CornerRadius = 8
        $chemin = Get-CheminImageLocal ([string]$url)
        $b.Background = if ($chemin) { New-ImageBrush $chemin 240 } else { New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#121624')) }
        $x = New-Object Windows.Controls.Button
        $x.Style = $Script:Fenetre.FindResource('Icone')
        $x.Content = [string][char]0xE711
        $x.Padding = New-Object Windows.Thickness(7, 5, 7, 5)
        $x.FontSize = 9
        $x.HorizontalAlignment = 'Right'; $x.VerticalAlignment = 'Top'; $x.Margin = New-Object Windows.Thickness(0, 4, 4, 0)
        $x.ToolTip = 'Retirer'
        $x.Tag = $i
        $x.Add_Click({
            param($s, $e)
            $p = $Script:S.LstPacks.SelectedItem
            $liste = New-Object Collections.ArrayList
            foreach ($u in @($p.galerie | Where-Object { $_ })) { $null = $liste.Add($u) }
            $liste.RemoveAt([int]$s.Tag)
            Set-ChampPack 'galerie' @($liste.ToArray())
            Show-GalerieStudio
        })
        $null = $g.Children.Add($b); $null = $g.Children.Add($x)
        $null = $C.GalerieS.Children.Add($g)
        $i++
    }
}

function Add-CapturesGalerie {
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = 'Ajouter des captures en jeu'
    $dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'
    $dlg.Multiselect = $true
    if (-not $dlg.ShowDialog($Script:Fenetre)) { return }
    $liste = New-Object Collections.ArrayList
    foreach ($u in @($p.galerie | Where-Object { $_ })) { $null = $liste.Add($u) }
    $base = Get-Slug ([string]$p.nom)
    foreach ($f in $dlg.FileNames) {
        $n = 1
        do { $nom = "$base-galerie-$n" + [IO.Path]::GetExtension($f).ToLower(); $n++ } while (Test-Path (Join-Path $PSScriptRoot "images\$nom"))
        Copy-Item -LiteralPath $f -Destination (Join-Path $PSScriptRoot "images\$nom")
        $null = $liste.Add((Get-UrlImage $nom))
    }
    Set-ChampPack 'galerie' @($liste.ToArray())
    Show-GalerieStudio
}

# ---- Comparaisons avant / après (plusieurs par pack)

function Get-ComparaisonsStudio($Pack) {
    $liste = New-Object Collections.ArrayList
    foreach ($c in @($Pack.comparaisons | Where-Object { $_ })) {
        $null = $liste.Add([pscustomobject]@{ titre = [string]$c.titre; avant = [string]$c.avant; apres = [string]$c.apres })
    }
    # Ancien format : une seule paire avant / apres
    if ($liste.Count -eq 0 -and ($Pack.avant -or $Pack.apres)) {
        $null = $liste.Add([pscustomobject]@{ titre = ''; avant = [string]$Pack.avant; apres = [string]$Pack.apres })
    }
    return , $liste
}

function Save-ComparaisonsStudio($Liste) {
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p -or $Script:Chargement) { return }
    $tab = @($Liste | ForEach-Object { [pscustomobject]@{ titre = [string]$_.titre; avant = [string]$_.avant; apres = [string]$_.apres } })
    Set-Prop $p 'comparaisons' $tab
    # La première paire reste aussi dans avant / apres pour les joueurs qui ont encore une ancienne version de l'appli
    $premiere = $tab | Where-Object { $_.avant -and $_.apres } | Select-Object -First 1
    Set-Prop $p 'avant' $(if ($premiere) { $premiere.avant } else { '' })
    Set-Prop $p 'apres' $(if ($premiere) { $premiere.apres } else { '' })
    Set-Modifie
}

function Copy-ImageStudio([string]$Source, [string]$Prefixe) {
    $ext = [IO.Path]::GetExtension($Source).ToLower()
    $n = 1
    do { $nom = "$Prefixe-$n$ext"; $n++ } while (Test-Path (Join-Path $PSScriptRoot "images\$nom"))
    [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'images')) | Out-Null
    Copy-Item -LiteralPath $Source -Destination (Join-Path $PSScriptRoot "images\$nom")
    return (Get-UrlImage $nom)
}

function Select-FichierImage([string]$Titre) {
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Title = $Titre
    $dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'
    if (-not $dlg.ShowDialog($Script:Fenetre)) { return $null }
    return $dlg.FileName
}

function New-VignetteComparaison([string]$Url, [string]$Libelle, [string]$Tag) {
    $g = New-Object Windows.Controls.Grid
    $g.Width = 128; $g.Height = 72; $g.Cursor = 'Hand'; $g.Tag = $Tag
    $g.ToolTip = 'Cliquer pour remplacer'
    $b = New-Object Windows.Controls.Border
    $b.CornerRadius = 8
    $chemin = Get-CheminImageLocal $Url
    $b.Background = if ($chemin) { New-ImageBrush $chemin 260 } else { New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#232838')) }
    $pastille = New-Object Windows.Controls.Border
    $pastille.CornerRadius = 5; $pastille.Padding = New-Object Windows.Thickness(6, 2, 6, 2)
    $pastille.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#B3000000'))
    $pastille.HorizontalAlignment = 'Left'; $pastille.VerticalAlignment = 'Bottom'; $pastille.Margin = New-Object Windows.Thickness(5)
    $t = New-Object Windows.Controls.TextBlock
    $t.Text = $Libelle; $t.FontSize = 9.5; $t.FontWeight = 'Bold'; $t.Foreground = [Windows.Media.Brushes]::White
    $pastille.Child = $t
    $null = $g.Children.Add($b); $null = $g.Children.Add($pastille)
    # MouseLeftButtonDown (et Handled) : sinon la fenêtre démarre un déplacement et le clic est perdu
    $g.Add_MouseLeftButtonDown({
        param($s, $e)
        $e.Handled = $true
        $i, $cote = ([string]$s.Tag).Split('|')
        $p = $Script:S.LstPacks.SelectedItem
        $f = Select-FichierImage $(if ($cote -eq 'avant') { 'Capture AVANT (sans le pack)' } else { 'Capture APRÈS (avec le pack, même endroit)' })
        if (-not $f) { return }
        $liste = Get-ComparaisonsStudio $p
        $liste[[int]$i].$cote = Copy-ImageStudio $f ((Get-Slug ([string]$p.nom)) + "-$cote")
        Save-ComparaisonsStudio $liste
        Show-ComparaisonsStudio
    })
    return $g
}

function Show-ComparaisonsStudio {
    $C = $Script:S
    $C.CompS.Children.Clear()
    $p = $C.LstPacks.SelectedItem
    if (-not $p) { return }
    $liste = Get-ComparaisonsStudio $p
    for ($i = 0; $i -lt $liste.Count; $i++) {
        $scene = $liste[$i]
        $carte = New-Object Windows.Controls.Border
        $carte.CornerRadius = 10; $carte.Padding = New-Object Windows.Thickness(8); $carte.Margin = New-Object Windows.Thickness(0, 0, 0, 8)
        $carte.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#121624'))
        $g = New-Object Windows.Controls.Grid
        foreach ($w in '128', '8', '128', '12', '*', 'Auto') {
            $cd = New-Object Windows.Controls.ColumnDefinition
            $cd.Width = (New-Object Windows.GridLengthConverter).ConvertFromString($w)
            $g.ColumnDefinitions.Add($cd)
        }
        $va = New-VignetteComparaison $scene.avant 'AVANT' "$i|avant"
        $vp = New-VignetteComparaison $scene.apres 'APRÈS' "$i|apres"
        [Windows.Controls.Grid]::SetColumn($vp, 2)

        $infos = New-Object Windows.Controls.StackPanel
        $infos.VerticalAlignment = 'Center'
        [Windows.Controls.Grid]::SetColumn($infos, 4)
        $tb = New-Object Windows.Controls.TextBox
        $tb.Style = $Script:Fenetre.FindResource('Champ')
        $tb.Text = $scene.titre
        $tb.Tag = $i
        $tb.ToolTip = 'Nom de la scène (ex : Plage de jour)'
        $tb.Add_TextChanged({
            param($s, $e)
            $liste = Get-ComparaisonsStudio $Script:S.LstPacks.SelectedItem
            $liste[[int]$s.Tag].titre = $s.Text
            Save-ComparaisonsStudio $liste
        })
        $aide = New-Object Windows.Controls.TextBlock
        $aide.FontSize = 11; $aide.Margin = New-Object Windows.Thickness(2, 4, 0, 0)
        $aide.Foreground = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#A3A9BD'))
        $aide.Text = if (-not ($scene.avant -and $scene.apres)) { 'Il manque une des deux captures : cette comparaison est masquée.' } else { "Nom de l'onglet (vide = « Scène $($i + 1) »)" }
        $null = $infos.Children.Add($tb); $null = $infos.Children.Add($aide)

        $x = New-Object Windows.Controls.Button
        $x.Style = $Script:Fenetre.FindResource('Icone')
        $x.Content = [string][char]0xE711
        $x.FontSize = 10; $x.VerticalAlignment = 'Top'; $x.Margin = New-Object Windows.Thickness(6, 0, 0, 0)
        $x.ToolTip = 'Retirer cette comparaison'
        $x.Tag = $i
        [Windows.Controls.Grid]::SetColumn($x, 5)
        $x.Add_Click({
            param($s, $e)
            $liste = Get-ComparaisonsStudio $Script:S.LstPacks.SelectedItem
            $liste.RemoveAt([int]$s.Tag)
            Save-ComparaisonsStudio $liste
            Show-ComparaisonsStudio
        })
        foreach ($el in $va, $vp, $infos, $x) { $null = $g.Children.Add($el) }
        $carte.Child = $g
        $null = $C.CompS.Children.Add($carte)
    }
}

function Add-ComparaisonStudio {
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    $avant = Select-FichierImage '1/2 : capture AVANT (sans le pack)'
    if (-not $avant) { return }
    $apres = Select-FichierImage '2/2 : capture APRÈS (avec le pack, même endroit)'
    if (-not $apres) { return }
    $base = Get-Slug ([string]$p.nom)
    $liste = Get-ComparaisonsStudio $p
    $null = $liste.Add([pscustomobject]@{ titre = ''; avant = (Copy-ImageStudio $avant "$base-avant"); apres = (Copy-ImageStudio $apres "$base-apres") })
    Save-ComparaisonsStudio $liste
    Show-ComparaisonsStudio
}

# ---- À la une

function Show-Une {
    $C = $Script:S
    $Script:Chargement = $true
    $une = $Script:Cfg.a_la_une
    $C.ChoixUne.Children.Clear()
    $style = $Script:Fenetre.FindResource('Segment')
    foreach ($p in @($Script:ListePacks | Where-Object { -not $_.perso })) {   # un pack perso ne peut pas être « à la une »
        $rb = New-Object Windows.Controls.RadioButton
        $rb.Style = $style; $rb.GroupName = 'une'; $rb.Content = [string]$p.nom; $rb.Tag = [string]$p.nom
        $rb.Margin = New-Object Windows.Thickness(0, 0, 6, 6)
        $rb.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#232838'))
        $rb.IsChecked = ($une -and [string]$une.pack -eq [string]$p.nom)
        # Choix manuel daté : il l'emporte sur un pack « à la une à sa sortie » sorti avant ce choix
        $rb.Add_Checked({ param($s, $e) if (-not $Script:Chargement) { Set-ObjetCfg 'a_la_une' 'pack' ([string]$s.Tag); Set-ObjetCfg 'a_la_une' 'date' (ConvertTo-SortieIso (Get-Date)) } })
        $null = $C.ChoixUne.Children.Add($rb)
    }
    $auto = @($Script:ListePacks | Where-Object { -not $_.perso -and $_.une_a_sortie -and (Get-ModeSortie $_) -ne 'maintenant' })
    $lignes = @(foreach ($p in $auto) {
        $d = Get-DateSortieObjet $p
        if ($d -and $d -gt (Get-Date)) { "« $($p.nom) » passera à la une tout seul le $($d.ToString('dddd d MMMM à HH:mm', $Script:Fr))." }
        elseif ((Get-ModeSortie $p) -eq 'brouillon') { "« $($p.nom) » passera à la une dès sa sortie (pour l'instant en brouillon)." }
    })
    $C.TxtUneProgramme.Text = $lignes -join "`n"
    $C.TxtUneProgramme.Visibility = if ($lignes.Count -gt 0) { 'Visible' } else { 'Collapsed' }
    $C.TxtUneLibelle.Text = if ($une) { [string]$une.libelle } else { '' }
    $pr = $Script:Cfg.prochain_pack
    $C.TxtProTitre.Text = if ($pr) { [string]$pr.titre } else { '' }
    $C.TxtProIndice.Text = if ($pr) { [string]$pr.indice } else { '' }
    $C.TxtProDate.Text = if ($pr) { [string]$pr.date } else { '' }
    Set-Image $C.ImgTeaser $(if ($pr) { [string]$pr.teaser } else { '' })
    Update-InfoDate
    $Script:Chargement = $false
}

function Set-ObjetCfg([string]$Objet, [string]$Champ, $Valeur) {
    # Crée au besoin a_la_une / prochain_pack, puis renseigne le champ
    if ($Script:Chargement) { return }
    if (-not $Script:Cfg.$Objet) { Set-Prop $Script:Cfg $Objet ([pscustomobject]@{}) }
    Set-Prop $Script:Cfg.$Objet $Champ $Valeur
    Set-Modifie
}

function Update-InfoDate {
    $C = $Script:S
    $t = $C.TxtProDate.Text.Trim()
    if (-not $t) { $C.TxtProDateInfo.Text = 'Format : 01/01/2027 18:00 (sans date : pas de compte à rebours)'; return }
    $d = ConvertTo-DateSortie $t
    $C.TxtProDateInfo.Text = if ($d) { '✓ ' + $d.ToString('dddd d MMMM yyyy à HH:mm', $Script:Fr) } else { '✗ Date non reconnue. Format : 01/01/2027 18:00' }
}

# ---- Statistiques

function Show-Stats {
    $C = $Script:S
    $C.TxtStatTotal.Text = '…'; $C.TxtStatVotes.Text = '…'
    $C.ListeStatsVersions.Children.Clear(); $C.ListeStatsSondage.Children.Clear()
    Invoke-Rafraichir
    try {
        # ConvertFrom-Json (PowerShell 5) renvoie la liste d'un bloc : on la déroule version par version
        $json = Get-TexteWeb "https://api.github.com/repos/$($Script:Depot)/releases" 8000 | ConvertFrom-Json
        $rel = @($json | ForEach-Object { $_ })
        $lignes = foreach ($r in $rel) {
            $n = 0; foreach ($a in @($r.assets | Where-Object { $_.name -like '*Setup*.exe' })) { $n += [int]$a.download_count }
            [pscustomobject]@{ Version = [string]$r.tag_name; Date = ([datetime]$r.published_at).ToLocalTime(); N = $n }
        }
        $total = 0; foreach ($l in $lignes) { $total += $l.N }
        $C.TxtStatTotal.Text = [string]$total
        $C.TxtStatTotalSous.Text = "sur $(@($lignes).Count) version$(if (@($lignes).Count -gt 1) { 's' })"
        $max = [Math]::Max(1, (@($lignes | ForEach-Object { $_.N }) | Measure-Object -Maximum).Maximum)
        foreach ($l in $lignes) { $null = $C.ListeStatsVersions.Children.Add((New-BarreStat "$($l.Version)   ·   $($l.Date.ToString('d MMM yyyy', $Script:Fr))" $l.N $max '#FF375F')) }
    } catch {
        $C.TxtStatTotal.Text = '–'; $C.TxtStatTotalSous.Text = 'GitHub injoignable : ' + $_.Exception.Message
    }
    $s = $Script:Cfg.sondage
    if ($s -and $s.question) {
        try {
            $r = Get-ResultatsSondage $s
            if ($r) {
                $C.TxtStatVotes.Text = [string]$r.Total
                $C.TxtStatVotesSous.Text = [string]$s.question
                $max = [Math]::Max(1, ($r.Compte.Values | Measure-Object -Maximum).Maximum)
                foreach ($k in $r.Compte.Keys) { $null = $C.ListeStatsSondage.Children.Add((New-BarreStat $k $r.Compte[$k] $max '#30D158')) }
            } else {
                $C.TxtStatVotes.Text = '–'; $C.TxtStatVotesSous.Text = 'Ajoutez le lien des résultats (page Sondage, étape 3).'
            }
        } catch { $C.TxtStatVotes.Text = '–'; $C.TxtStatVotesSous.Text = 'Résultats illisibles : ' + $_.Exception.Message }
    } else {
        $C.TxtStatVotes.Text = '–'; $C.TxtStatVotesSous.Text = 'Pas de sondage en cours.'
    }
    # Installations de chacun de mes packs (compteur du serveur)
    $C.ListeStatsPacks.Children.Clear()
    $msg = $null
    if (Test-ServeurPerso) {
        try {
            $t = (Invoke-AdminServeur 'GET' $null '/admin/achats' | ConvertFrom-Json).telechargements
            $lignes = @(if ($t) { foreach ($pr in $t.PSObject.Properties) { [pscustomobject]@{ Nom = Get-NomPackId $pr.Name; N = [int]$pr.Value } } }) | Sort-Object N -Descending
            if ($lignes.Count) {
                $max = [Math]::Max(1, ($lignes | Measure-Object N -Maximum).Maximum)
                foreach ($l in $lignes) { $null = $C.ListeStatsPacks.Children.Add((New-BarreStat $l.Nom $l.N $max '#0A84FF')) }
            } else { $msg = 'Pas encore d''installation comptée (compteur ajouté en 2.2.0).' }
        } catch { $msg = [string]$_ }
    } else { $msg = 'Renseigne l''adresse du serveur et la clé admin dans Réglages.' }
    if ($msg) { $tb = New-Object Windows.Controls.TextBlock; $tb.Text = $msg; $tb.Foreground = [Windows.Media.Brushes]::Gray; $null = $C.ListeStatsPacks.Children.Add($tb) }
}

function New-BarreStat([string]$Libelle, [int]$N, [int]$Max, [string]$Couleur) {
    $sp = New-Object Windows.Controls.StackPanel
    $sp.Margin = New-Object Windows.Thickness(0, 0, 0, 12)
    $g = New-Object Windows.Controls.Grid
    $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = $Libelle; $t1.FontSize = 13; $t1.FontWeight = 'SemiBold'
    $t1.Foreground = [Windows.Media.Brushes]::WhiteSmoke
    $t2 = New-Object Windows.Controls.TextBlock; $t2.Text = [string]$N; $t2.FontSize = 13; $t2.FontWeight = 'Bold'; $t2.HorizontalAlignment = 'Right'
    $t2.Foreground = [Windows.Media.Brushes]::WhiteSmoke
    $null = $g.Children.Add($t1); $null = $g.Children.Add($t2)
    $barre = New-Object Windows.Controls.Grid; $barre.Height = 8; $barre.Margin = New-Object Windows.Thickness(0, 6, 0, 0)
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c1.Width = New-Object Windows.GridLength([Math]::Max(0.001, $N), 'Star')
    $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = New-Object Windows.GridLength([Math]::Max(0.001, $Max - $N), 'Star')
    $barre.ColumnDefinitions.Add($c1); $barre.ColumnDefinitions.Add($c2)
    $fond = New-Object Windows.Controls.Border; $fond.CornerRadius = 4; [Windows.Controls.Grid]::SetColumnSpan($fond, 2)
    $fond.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#232838'))
    $plein = New-Object Windows.Controls.Border; $plein.CornerRadius = 4
    $plein.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString($Couleur))
    $null = $barre.Children.Add($fond); if ($N -gt 0) { $null = $barre.Children.Add($plein) }
    $null = $sp.Children.Add($g); $null = $sp.Children.Add($barre)
    return $sp
}

# ---- Navigation

function Show-PageStudio([string]$Nom) {
    $C = $Script:S
    foreach ($p in 'PageUne', 'PagePacks', 'PageCatalogue', 'PageActus', 'PageSondage', 'PageStats', 'PageAchats', 'PageReglages') { $C[$p].Visibility = if ($p -eq $Nom) { 'Visible' } else { 'Collapsed' } }
    if ($Nom -eq 'PageUne') { Show-Une }
    if ($Nom -eq 'PageStats') { Show-Stats }
    if ($Nom -eq 'PageAchats') { Show-Achats }
}

# ---- Achats : VIP (rôle Discord) et packs payants débloqués à la main

function Update-InfoPromo {
    $C = $Script:S
    $prix = $C.TxtPromoPrix.Text.Trim(); $texte = $C.TxtPromoFin.Text.Trim()
    if (-not $prix -and -not $texte) { $C.TxtPromoInfo.Text = 'Ex. « 2,99 € » jusqu''au « 24/12/2026 23:59 ». L''appli affiche l''ancien prix barré et la date de fin.'; return }
    $d = ConvertTo-DateSortie $texte
    $C.TxtPromoInfo.Text = if (-not $prix) { 'Indique le prix promo.' } elseif (-not $d) { 'Date non reconnue. Format : 24/12/2026 23:59' } elseif ($d -le (Get-Date)) { 'Date passée : la promo est terminée, le prix normal s''applique.' } else { "Promo à $prix jusqu'au " + $d.ToString('dddd d MMMM à HH:mm', $Script:Fr) + '. Pris en compte à « Publier ».' }
}

function Set-PromoPack {
    # Champs promo du pack sélectionné : promo_prix + promo_fin (ISO) ; vides = pas de promo
    if ($Script:Chargement) { return }
    $p = $Script:S.LstPacks.SelectedItem
    if (-not $p) { return }
    $prix = $Script:S.TxtPromoPrix.Text.Trim()
    $d = ConvertTo-DateSortie $Script:S.TxtPromoFin.Text
    Set-ChampPack 'promo_prix' $prix
    Set-ChampPack 'promo_fin' $(if ($d) { ConvertTo-SortieIso $d } else { '' })
    Update-InfoPromo
}

function Get-NomPackId([string]$Id) {
    $p = @($Script:ListePacks | Where-Object { [string]$_.id -eq $Id }) | Select-Object -First 1
    if ($p) { return [string]$p.nom } else { return $Id }
}

function New-LigneAchat([string]$Titre, [string]$Sous, [object[]]$Boutons) {
    $g = New-Object Windows.Controls.Grid
    $g.Margin = New-Object Windows.Thickness(0, 6, 0, 6)
    $c1 = New-Object Windows.Controls.ColumnDefinition; $c2 = New-Object Windows.Controls.ColumnDefinition; $c2.Width = 'Auto'
    $g.ColumnDefinitions.Add($c1); $g.ColumnDefinitions.Add($c2)
    $sp = New-Object Windows.Controls.StackPanel
    $t1 = New-Object Windows.Controls.TextBlock; $t1.Text = $Titre; $t1.FontSize = 13; $t1.FontWeight = 'SemiBold'; $t1.Foreground = [Windows.Media.Brushes]::WhiteSmoke
    $t2 = New-Object Windows.Controls.TextBlock; $t2.Text = $Sous; $t2.FontSize = 11; $t2.TextWrapping = 'Wrap'
    $t2.Foreground = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#98989F'))
    $null = $sp.Children.Add($t1); $null = $sp.Children.Add($t2)
    $null = $g.Children.Add($sp)
    $bp = New-Object Windows.Controls.StackPanel; $bp.Orientation = 'Horizontal'; $bp.VerticalAlignment = 'Center'
    [Windows.Controls.Grid]::SetColumn($bp, 1)
    foreach ($b in $Boutons) { $b.Margin = New-Object Windows.Thickness(8, 0, 0, 0); $null = $bp.Children.Add($b) }
    $null = $g.Children.Add($bp)
    return $g
}

function New-BoutonAchat([string]$Texte, [hashtable]$Donnees, [scriptblock]$Action) {
    $b = New-Object Windows.Controls.Button
    $b.Content = $Texte
    $b.Style = $Script:Fenetre.FindResource('Secondaire')
    $b.Tag = $Donnees
    $b.Add_Click($Action)
    return $b
}

function Show-Achats {
    $C = $Script:S
    $C.ListeDemandes.Children.Clear(); $C.ListeAchats.Children.Clear(); $C.ListeVentes.Children.Clear(); $C.TxtVentesTotal.Text = ''
    $payants = @($Script:ListePacks | Where-Object { -not $_.perso -and [string]$_.prix -and [string]$_.id })
    $C.TxtAchatAide.Text = if ($payants.Count) { 'Packs payants : ' + (($payants | ForEach-Object { "$($_.id) ($($_.prix))" }) -join ', ') + '. ID Discord : clic droit sur le joueur > Copier l''identifiant (mode développeur).' } else { 'Aucun pack n''a de prix pour le moment (page Packs, champ Prix).' }
    if (-not (Test-ServeurPerso)) { $C.TxtAchatsInfo.Text = 'Renseigne l''adresse du serveur et la clé admin dans Réglages.'; return }
    $C.TxtAchatsInfo.Text = 'Chargement…'
    Invoke-Rafraichir
    try { $d = Invoke-AdminServeur 'GET' $null '/admin/achats' | ConvertFrom-Json }
    catch {
        $C.TxtAchatsInfo.Text = if ([string]$_ -match '404') { 'Le serveur n''a pas encore la mise à jour VIP : colle le nouveau worker.js dans Cloudflare puis Deploy (GUIDE.md, section VIP).' } else { [string]$_ }
        return
    }
    $C.TxtAchatsInfo.Text = if ($d.role_vip) { 'Rôle VIP actif : les membres qui l''ont reçoivent tous les packs, sans rien faire ici.' } else { 'Rôle VIP pas encore réglé sur le serveur (variable DISCORD_ROLE_VIP du Worker, voir GUIDE.md) : personne n''est VIP pour l''instant.' }
    $C.TxtAchatsInfo.Text += switch ([string]$d.paypal) {
        'live'    { ' PayPal actif (paiements réels) : le pack se débloque tout seul après paiement.' }
        'sandbox' { ' PayPal en mode test (sandbox) : aucun vrai paiement. Passe PAYPAL_MODE à live quand tout marche.' }
        default   { ' PayPal pas configuré (PAYPAL_CLIENT_ID et PAYPAL_SECRET, voir GUIDE.md) : les joueurs passent par le lien de paiement manuel.' }
    }

    $ventes = @($d.ventes | Where-Object { $_ })
    if (-not $ventes.Count) { $t = New-Object Windows.Controls.TextBlock; $t.Text = 'Aucune vente PayPal pour le moment.'; $t.Foreground = [Windows.Media.Brushes]::Gray; $t.Margin = '0,6'; $null = $C.ListeVentes.Children.Add($t) }
    $totaux = @{}
    foreach ($v in $ventes) {
        $m = 0.0
        if ([double]::TryParse([string]$v.montant, [Globalization.NumberStyles]::Number, [Globalization.CultureInfo]::InvariantCulture, [ref]$m)) { $totaux[[string]$v.devise] = [double]$totaux[[string]$v.devise] + $m }
        $quand = ([DateTimeOffset]::FromUnixTimeSeconds([long]$v.date)).LocalDateTime.ToString('d MMM HH:mm', $Script:Fr)
        $null = $C.ListeVentes.Children.Add((New-LigneAchat "$($v.nom)  ·  $(Get-NomPackId $v.pack)  ·  $($v.montant) $($v.devise)" "ID $($v.uid)  ·  le $quand  ·  commande $($v.commande)" @()))
    }
    if ($ventes.Count) { $C.TxtVentesTotal.Text = "$($ventes.Count) vente(s)  ·  " + (($totaux.GetEnumerator() | ForEach-Object { $_.Value.ToString('0.00', $Script:Fr) + ' ' + $_.Key }) -join ' + ') }

    $demandes = @($d.demandes | Where-Object { $_ })
    if (-not $demandes.Count) { $t = New-Object Windows.Controls.TextBlock; $t.Text = 'Aucun paiement en attente.'; $t.Foreground = [Windows.Media.Brushes]::Gray; $t.Margin = '0,6'; $null = $C.ListeDemandes.Children.Add($t) }
    foreach ($x in $demandes) {
        $info = @{ uid = [string]$x.uid; pack = [string]$x.pack; nom = [string]$x.nom }
        $quand = ([DateTimeOffset]::FromUnixTimeSeconds([long]$x.date)).LocalDateTime.ToString('d MMM HH:mm', $Script:Fr)
        $ok = New-BoutonAchat 'Débloquer' $info {
            $i = $this.Tag
            try { $null = Invoke-AdminServeur 'POST' (@{ uid = $i.uid; pack = $i.pack; nom = $i.nom } | ConvertTo-Json -Compress) '/admin/achats' }
            catch { Show-Alerte 'Déblocage impossible' ([string]$_); return }
            Show-Achats
        }
        $non = New-BoutonAchat 'Refuser' $info {
            $i = $this.Tag
            if (-not (Show-Alerte 'Refuser cette demande ?' "La demande de $($i.nom) pour « $(Get-NomPackId $i.pack) » sera retirée. Le joueur pourra en refaire une." $true 'Refuser')) { return }
            try { $null = Invoke-AdminServeur 'DELETE' $null "/admin/achats?uid=$($i.uid)&pack=$([Uri]::EscapeDataString($i.pack))&demande=1" }
            catch { Show-Alerte 'Refus impossible' ([string]$_); return }
            Show-Achats
        }
        $null = $C.ListeDemandes.Children.Add((New-LigneAchat "$($x.nom)  ·  $(Get-NomPackId $x.pack)" "ID $($x.uid)  ·  le $quand  ·  vérifie le paiement avant de débloquer" @($ok, $non)))
    }

    $n = 0
    if ($d.achats) {
        foreach ($pr in $d.achats.PSObject.Properties) {
            foreach ($pk in @($pr.Value.packs)) {
                $n++
                $info = @{ uid = [string]$pr.Name; pack = [string]$pk; nom = [string]$pr.Value.nom }
                $retirer = New-BoutonAchat 'Retirer' $info {
                    $i = $this.Tag
                    if (-not (Show-Alerte 'Retirer l''accès ?' "$($i.nom) ne pourra plus télécharger « $(Get-NomPackId $i.pack) » (ce qui est déjà installé chez lui reste en place)." $true 'Retirer')) { return }
                    try { $null = Invoke-AdminServeur 'DELETE' $null "/admin/achats?uid=$($i.uid)&pack=$([Uri]::EscapeDataString($i.pack))" }
                    catch { Show-Alerte 'Retrait impossible' ([string]$_); return }
                    Show-Achats
                }
                $null = $C.ListeAchats.Children.Add((New-LigneAchat "$($pr.Value.nom)  ·  $(Get-NomPackId $pk)" "ID $($pr.Name)" @($retirer)))
            }
        }
    }
    if (-not $n) { $t = New-Object Windows.Controls.TextBlock; $t.Text = 'Aucun pack débloqué pour le moment.'; $t.Foreground = [Windows.Media.Brushes]::Gray; $t.Margin = '0,6'; $null = $C.ListeAchats.Children.Add($t) }
}

function Invoke-Publication {
    # Enregistre packs.json et images\, puis publie sur GitHub (les applis lisent packs.json au lancement)
    $C = $Script:S
    if (-not (Save-ContenuProtege)) { return }   # rechargé depuis le fichier : rien à publier tel quel
    $C.BtnPublier.IsEnabled = $false
    $C.BtnPublier.Content = 'Publication…'
    Invoke-Rafraichir
    try {
        # Packs perso d'abord (serveur privé) : en cas d'échec, rien n'est publié sur GitHub
        $nbPerso = Send-PacksPerso
        $null = Invoke-Git @('add', 'packs.json', 'images')
        $enAttente = @(& git diff --cached --name-only 2>$null)
        if ($enAttente.Count -eq 0) {
            $Script:Modifie = $false; Update-EtatPublication
            if ($nbPerso -ge 0) { $null = Show-Alerte 'Serveur à jour' "Liens de tes packs et packs perso ($nbPerso) bien reçus par le serveur. Le reste du contenu était déjà en ligne." }
            else { $null = Show-Alerte 'Rien de nouveau' 'Le contenu en ligne est déjà à jour.' }
            return
        }
        $null = Invoke-Git @('commit', '-m', 'Mise à jour du contenu (packs, actualités, sondage)')
        $null = Invoke-Git @('push')
        $Script:Modifie = $false
        Update-EtatPublication
        $null = Show-Alerte 'Publié !' 'C''est en ligne. Les joueurs verront les changements à leur prochain lancement de 7734 (jusqu''à 5 minutes de délai côté GitHub).'
    } catch {
        $null = Show-Alerte 'Publication impossible' $_.Exception.Message
        Update-EtatPublication
    } finally {
        $C.BtnPublier.Content = 'Publier'
    }
}

function Start-Studio {
    Read-Contenu
    $dll = Join-Path $PSScriptRoot 'sortie\BarreDesTaches.dll'
    if (Test-Path -LiteralPath $dll) {
        # Chargée depuis une copie : l'original reste libre pour la construction de l'appli
        try {
            $copie = Join-Path $env:TEMP 'BarreDesTaches_studio.dll'
            Copy-Item -LiteralPath $dll -Destination $copie -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $copie)) { $copie = $dll }
            Add-Type -Path $copie; [BarreDesTaches]::DefinirIdentite('7734.Studio')
        } catch { }
    }

    $win = [Windows.Markup.XamlReader]::Parse($Script:Xaml)
    $Script:Fenetre = $win
    $Script:S = @{}
    $noms = 'BtnFermer', 'BtnReduire', 'Logo', 'PointEtat', 'TxtEtat', 'TxtEtatSous', 'BtnPublier', 'Nav',
            'PagePacks', 'BtnPackAjouter', 'BtnPackHaut', 'BtnPackBas', 'BtnPackSuppr', 'LstPacks', 'FormPack', 'TxtNom', 'TxtDescription',
            'TxtLien', 'BtnVerifier', 'TxtVerif', 'TxtTaille', 'TxtVersion', 'TxtNouveautesTitre', 'TxtNouveautes', 'TxtHistorique', 'ChkGta', 'ImgCouv', 'BtnCouv', 'BtnCouvX', 'CompS', 'BtnCompAjouter',
            'PageCatalogue', 'TxtCatResume', 'BtnElAjouter', 'BtnElSuppr', 'LstElements', 'FormElement', 'TxtElNom', 'PnlElCategories', 'TxtElCategorie', 'TxtElDesc', 'TxtElLien', 'BtnElVerifier', 'TxtElVerif', 'TxtElTaille', 'TxtElVersion', 'SegElImpact', 'ImgEl', 'BtnElImage', 'BtnElImageX', 'PnlElIncompat', 'TxtElIncompat', 'TxtAucunElement',
            'PageActus', 'BtnActuAjouter', 'BtnActuHaut', 'BtnActuBas', 'BtnActuSuppr', 'LstActus', 'FormActu', 'TxtActuTitre',
            'TxtActuTexte', 'TxtActuDate', 'TxtActuLien', 'TxtAucuneActuS',
            'PageSondage', 'CarteActuel', 'TxtSEtat', 'TxtSQuestion', 'TxtSOptions', 'TxtSResultats', 'BtnVoirResultats', 'BtnFinSondage',
            'BtnCreerForm', 'TxtLienForm', 'BtnLireForm', 'TxtFormInfo', 'TxtLienCsv', 'BtnTesterCsv', 'TxtCsvInfo',
            'PageReglages', 'TxtDiscord', 'ChkDecorations', 'CartePerso', 'TxtPersoAide', 'ChkPerso', 'ZoneProprietaires', 'TxtProprietaires', 'TxtServeur', 'TxtCleAdmin', 'BtnTesterServeur', 'TxtServeurInfo', 'TxtVersionActuelle', 'TxtNouvelleVersion', 'TxtNotesVersion', 'BtnPublierVersion',
            'Voile', 'AlerteTitre', 'AlerteMessage', 'AlerteNon', 'AlerteOui',
            'GalerieS', 'BtnGalerieAjouter', 'SegPerf', 'SegReglages', 'TxtReglagesPack', 'ApercuCouleur', 'TxtCouleur', 'BtnCouleurAuto',
            'PageUne', 'ChoixUne', 'TxtUneLibelle', 'TxtProTitre', 'TxtProIndice', 'TxtProDate', 'TxtProDateInfo', 'BtnProRetirer',
            'ImgTeaser', 'BtnTeaser', 'BtnTeaserX',
            'PageStats', 'BtnStatsActualiser', 'TxtStatTotal', 'TxtStatTotalSous', 'TxtStatVotes', 'TxtStatVotesSous', 'ListeStatsVersions', 'ListeStatsSondage', 'ListeStatsPacks',
            'PageAchats', 'BtnAchatsActualiser', 'TxtAchatsInfo', 'ListeDemandes', 'ListeAchats', 'TxtAchatUid', 'TxtAchatPack', 'BtnAchatDebloquer', 'TxtAchatAide',
            'ZonePrix', 'TxtPrix', 'TxtPaiement', 'TxtPromoPrix', 'TxtPromoFin', 'TxtPromoInfo', 'ListeVentes', 'TxtVentesTotal',
            'SegSortie', 'ZoneDateSortie', 'TxtDateSortie', 'TxtDateSortieInfo', 'ZoneUneSortie', 'ChkUneSortie', 'ZoneCustom', 'ChkCustom',
            'SegSortieActu', 'TxtDateSortieActu', 'TxtDateSortieActuInfo', 'TxtUneProgramme'
    foreach ($n in $noms) { $Script:S[$n] = $win.FindName($n) }
    $C = $Script:S

    $logo = Join-Path $PSScriptRoot 'logo.png'
    $b = New-ImageBrush $logo 160
    if ($b) { $C.Logo.Background = $b }
    try {
        $ico = New-Object Windows.Media.Imaging.BitmapImage
        $ico.BeginInit(); $ico.CacheOption = 'OnLoad'; $ico.DecodePixelWidth = 256; $ico.UriSource = New-Object Uri($logo); $ico.EndInit()
        $win.Icon = $ico
    } catch { }

    $Script:Pages = @(
        [pscustomobject]@{ Nom = 'À la une';    Icone = [string][char]0xE734; Page = 'PageUne' },
        [pscustomobject]@{ Nom = 'Packs';       Icone = [string][char]0xE8F1; Page = 'PagePacks' },
        [pscustomobject]@{ Nom = 'Catalogue';   Icone = [string][char]0xE7B8; Page = 'PageCatalogue' },
        [pscustomobject]@{ Nom = 'Actualités';  Icone = [string][char]0xE8BD; Page = 'PageActus' },
        [pscustomobject]@{ Nom = 'Sondage';     Icone = [string][char]0xE8FD; Page = 'PageSondage' },
        [pscustomobject]@{ Nom = 'Statistiques'; Icone = [string][char]0xE9D2; Page = 'PageStats' },
        [pscustomobject]@{ Nom = 'Achats';      Icone = [string][char]0xE8C7; Page = 'PageAchats' },
        [pscustomobject]@{ Nom = 'Réglages';    Icone = [string][char]0xE713; Page = 'PageReglages' }
    )
    $C.Nav.ItemsSource = $Script:Pages
    $C.Nav.Add_SelectionChanged({ $i = $Script:S.Nav.SelectedIndex; if ($i -ge 0) { Show-PageStudio $Script:Pages[$i].Page } })

    # Fenêtre
    $win.Add_MouseLeftButtonDown({ try { $Script:Fenetre.DragMove() } catch { } })
    $C.BtnReduire.Add_Click({ $Script:Fenetre.WindowState = 'Minimized' })
    $C.BtnFermer.Add_Click({ $Script:Fenetre.Close() })
    $C.AlerteOui.Add_Click({ $Script:Reponse = $true; if ($Script:Cadre) { $Script:Cadre.Continue = $false } })
    $C.AlerteNon.Add_Click({ $Script:Reponse = $false; if ($Script:Cadre) { $Script:Cadre.Continue = $false } })
    $win.Add_Closing({
        param($s, $e)
        if ($Script:Modifie) {
            $enregistre = $true
            try { $enregistre = Save-ContenuProtege } catch { }
            if (-not $enregistre) { $e.Cancel = $true; return }   # rechargé : on laisse le Studio ouvert sur la nouvelle version
            if (Show-Alerte 'Publier avant de quitter ?' 'Vos modifications sont enregistrées sur ce PC, mais les joueurs ne les voient pas encore.' $true 'Publier' 'Quitter') {
                $e.Cancel = $true
                Invoke-Publication
            }
        }
    })
    $C.BtnPublier.Add_Click({ Invoke-Publication })

    # Packs
    $C.LstPacks.Add_SelectionChanged({ Show-PackForm })
    $C.TxtNom.Add_TextChanged({ Set-ChampPack 'nom' $Script:S.TxtNom.Text; if (-not $Script:Chargement) { $Script:S.LstPacks.Items.Refresh() } })
    $C.TxtDescription.Add_TextChanged({ Set-ChampPack 'description' $Script:S.TxtDescription.Text })
    $C.TxtLien.Add_TextChanged({ Set-ChampPack 'lien' $Script:S.TxtLien.Text.Trim() })
    $C.TxtTaille.Add_TextChanged({ Set-ChampPack 'taille' $Script:S.TxtTaille.Text; if (-not $Script:Chargement) { $Script:S.LstPacks.Items.Refresh() } })
    $C.TxtPrix.Add_TextChanged({ Set-ChampPack 'prix' $Script:S.TxtPrix.Text.Trim() })
    $C.TxtPromoPrix.Add_TextChanged({ Set-PromoPack })
    $C.TxtPromoFin.Add_TextChanged({ Set-PromoPack })
    $C.TxtVersion.Add_TextChanged({ Set-ChampPack 'version' $Script:S.TxtVersion.Text.Trim(); if (-not $Script:Chargement) { Update-ZoneNouveautes } })
    $C.TxtNouveautes.Add_TextChanged({
        if ($Script:Chargement) { return }
        $p = $Script:S.LstPacks.SelectedItem
        if (-not $p) { return }
        Set-NouveautesPack $p $Script:S.TxtNouveautes.Text
        Set-Modifie
    })
    $C.ChkGta.Add_Click({ Set-ChampPack 'dossier_gta' ([bool]$Script:S.ChkGta.IsChecked) })
    $C.ChkPerso.Add_Click({
        $C = $Script:S
        $p = $C.LstPacks.SelectedItem
        if (-not $p) { return }
        if ($C.ChkPerso.IsChecked) {
            Set-ChampPack 'perso' $true
            if (-not $p.PSObject.Properties['proprietaires']) { Set-ChampPack 'proprietaires' @() }
            if (-not (Test-ServeurPerso)) { $null = Show-Alerte 'Serveur à configurer' 'Pour envoyer ce pack perso, renseigne l''adresse du serveur et la clé admin dans Réglages.' }
        } else {
            # Rendre public : seulement avec l'accord de la personne
            if (-not (Show-Alerte "Rendre « $($p.nom) » gratuit pour les membres ?" 'Il rejoindra ton catalogue : gratuit pour tous les membres du serveur Discord après publication. Vérifie d''abord que la personne pour qui il a été fait est d''accord.' $true 'Rendre gratuit')) {
                $C.ChkPerso.IsChecked = $true; return
            }
            Set-ChampPack 'perso' $false
        }
        $C.ZoneProprietaires.Visibility = if ($C.ChkPerso.IsChecked) { 'Visible' } else { 'Collapsed' }
        $C.ZoneCustom.Visibility = if ($C.ChkPerso.IsChecked) { 'Collapsed' } else { 'Visible' }
        $C.LstPacks.Items.Refresh()
    })
    $C.ChkCustom.Add_Click({ Set-ChampPack 'custom' ([bool]$Script:S.ChkCustom.IsChecked) })
    $C.TxtProprietaires.Add_TextChanged({
        # Identifiants Discord : uniquement des chiffres (17 à 20 en général), séparés par des virgules ou des espaces
        $ids = @([regex]::Matches($Script:S.TxtProprietaires.Text, '\d{5,25}') | ForEach-Object { $_.Value } | Select-Object -Unique)
        Set-ChampPack 'proprietaires' $ids
    })
    $C.BtnVerifier.Add_Click({
        $C = $Script:S
        $C.TxtVerif.Text = 'Vérification…'; Invoke-Rafraichir
        try {
            $r = Test-LienDrive $C.TxtLien.Text.Trim()
            $C.TxtTaille.Text = Format-TailleFr $r.Taille
            $C.TxtVerif.Text = "✓ Lien valide et public : $($r.Nom), $(Format-TailleFr $r.Taille)."
        } catch { $C.TxtVerif.Text = '✗ ' + $_.Exception.Message }
    })
    $C.BtnCouv.Add_Click({ Select-ImagePack 'image' 'couverture' })
    $C.BtnCouvX.Add_Click({ Set-ChampPack 'image' ''; Show-PackForm })
    $C.BtnCompAjouter.Add_Click({ Add-ComparaisonStudio })
    $C.BtnGalerieAjouter.Add_Click({ Add-CapturesGalerie })
    foreach ($rb in $C.SegPerf.Children) { $rb.Add_Click({ param($s, $e) Set-ChampPack 'performance' ([string]$s.Tag) }) }
    foreach ($rb in $C.SegReglages.Children) { $rb.Add_Click({ param($s, $e) Set-ReglagesPack ([string]$s.Tag) }) }

    # Sortie (packs et actualités)
    foreach ($rb in $C.SegSortie.Children) { $rb.Add_Click({ param($s, $e) Set-ModeSortiePack ([string]$s.Tag); $Script:S.LstPacks.Items.Refresh() }) }
    $C.TxtDateSortie.Add_TextChanged({ Set-ModeSortiePack 'date' })
    $C.TxtDateSortie.Add_LostFocus({ $Script:S.LstPacks.Items.Refresh() })
    $C.ChkUneSortie.Add_Click({ Set-ChampPack 'une_a_sortie' ([bool]$Script:S.ChkUneSortie.IsChecked) })
    foreach ($rb in $C.SegSortieActu.Children) { $rb.Add_Click({ param($s, $e) Set-ModeSortieActu ([string]$s.Tag) }) }
    $C.TxtDateSortieActu.Add_TextChanged({ Set-ModeSortieActu 'date' })
    $C.TxtCouleur.Add_TextChanged({ Update-ApercuCouleur; Set-ChampPack 'couleur' $Script:S.TxtCouleur.Text.Trim() })
    $C.BtnCouleurAuto.Add_Click({ $Script:S.TxtCouleur.Text = '' })

    # À la une
    $C.TxtUneLibelle.Add_TextChanged({ Set-ObjetCfg 'a_la_une' 'libelle' $Script:S.TxtUneLibelle.Text })
    $C.TxtProTitre.Add_TextChanged({ Set-ObjetCfg 'prochain_pack' 'titre' $Script:S.TxtProTitre.Text })
    $C.TxtProIndice.Add_TextChanged({ Set-ObjetCfg 'prochain_pack' 'indice' $Script:S.TxtProIndice.Text })
    $C.TxtProDate.Add_TextChanged({ Update-InfoDate; Set-ObjetCfg 'prochain_pack' 'date' $Script:S.TxtProDate.Text.Trim() })
    $C.BtnTeaser.Add_Click({
        $dlg = New-Object Microsoft.Win32.OpenFileDialog
        $dlg.Filter = 'Images (*.png;*.jpg;*.jpeg;*.webp)|*.png;*.jpg;*.jpeg;*.webp'
        if (-not $dlg.ShowDialog($Script:Fenetre)) { return }
        $nom = 'prochain-teaser-' + (Get-Date -Format 'yyyyMMddHHmmss') + [IO.Path]::GetExtension($dlg.FileName).ToLower()
        Copy-Item -LiteralPath $dlg.FileName -Destination (Join-Path $PSScriptRoot "images\$nom")
        Set-ObjetCfg 'prochain_pack' 'teaser' (Get-UrlImage $nom)
        Show-Une
    })
    $C.BtnTeaserX.Add_Click({ Set-ObjetCfg 'prochain_pack' 'teaser' ''; Show-Une })
    $C.BtnProRetirer.Add_Click({
        if (-not (Show-Alerte 'Retirer le compte à rebours ?' 'La carte « Prochain pack » disparaîtra de la page d''accueil après publication.' $true 'Retirer')) { return }
        $Script:Cfg.PSObject.Properties.Remove('prochain_pack'); Set-Modifie; Show-Une
    })
    $C.BtnStatsActualiser.Add_Click({ Show-Stats })
    $C.BtnAchatsActualiser.Add_Click({ Show-Achats })
    $C.BtnAchatDebloquer.Add_Click({
        $uid = $Script:S.TxtAchatUid.Text.Trim(); $pack = $Script:S.TxtAchatPack.Text.Trim().ToLower()
        if ($uid -notmatch '^\d{15,22}$') { Show-Alerte 'ID invalide' 'L''ID Discord est un nombre de 17 à 20 chiffres (clic droit sur le joueur > Copier l''identifiant).'; return }
        if (-not @($Script:ListePacks | Where-Object { [string]$_.id -eq $pack -and -not $_.perso })) { Show-Alerte 'Pack inconnu' 'Indique l''identifiant du pack (liste sous le formulaire).'; return }
        try { $null = Invoke-AdminServeur 'POST' (@{ uid = $uid; pack = $pack } | ConvertTo-Json -Compress) '/admin/achats' }
        catch { Show-Alerte 'Déblocage impossible' ([string]$_); return }
        $Script:S.TxtAchatUid.Text = ''; $Script:S.TxtAchatPack.Text = ''
        Show-Achats
    })
    $C.BtnPackAjouter.Add_Click({
        # Nouveau pack en brouillon : rien n'apparaît chez les joueurs tant qu'il n'est pas prêt
        $null = $Script:ListePacks.Add([pscustomobject]@{ nom = 'Nouveau pack'; version = ''; taille = ''; description = ''; lien = ''; image = ''; avant = ''; apres = ''; dossier_gta = $false; sortie = 'brouillon' })
        Set-Modifie
        Update-ListePacks ($Script:ListePacks.Count - 1)
        $Script:S.TxtNom.Focus(); $Script:S.TxtNom.SelectAll()
    })
    $C.BtnPackSuppr.Add_Click({
        $i = $Script:S.LstPacks.SelectedIndex
        if ($i -lt 0) { return }
        if (-not (Show-Alerte "Supprimer « $($Script:ListePacks[$i].nom) » ?" 'Il disparaîtra de l''appli après publication. Les joueurs qui l''ont installé le gardent.' $true 'Supprimer')) { return }
        $Script:ListePacks.RemoveAt($i); Set-Modifie; Update-ListePacks $i
    })
    $C.BtnPackHaut.Add_Click({ $i = $Script:S.LstPacks.SelectedIndex; if ($i -gt 0) { $o = $Script:ListePacks[$i]; $Script:ListePacks.RemoveAt($i); $Script:ListePacks.Insert($i - 1, $o); Set-Modifie; Update-ListePacks ($i - 1) } })
    $C.BtnPackBas.Add_Click({ $i = $Script:S.LstPacks.SelectedIndex; if ($i -ge 0 -and $i -lt $Script:ListePacks.Count - 1) { $o = $Script:ListePacks[$i]; $Script:ListePacks.RemoveAt($i); $Script:ListePacks.Insert($i + 1, $o); Set-Modifie; Update-ListePacks ($i + 1) } })

    # Actualités
    $C.LstActus.Add_SelectionChanged({ Show-ActuForm })
    $C.TxtActuTitre.Add_TextChanged({ Set-ChampActu 'titre' $Script:S.TxtActuTitre.Text; if (-not $Script:Chargement) { $Script:S.LstActus.Items.Refresh() } })
    $C.TxtActuTexte.Add_TextChanged({ Set-ChampActu 'texte' $Script:S.TxtActuTexte.Text })
    $C.TxtActuDate.Add_TextChanged({ Set-ChampActu 'date' $Script:S.TxtActuDate.Text; if (-not $Script:Chargement) { $Script:S.LstActus.Items.Refresh() } })
    $C.TxtActuLien.Add_TextChanged({ Set-ChampActu 'lien' $Script:S.TxtActuLien.Text.Trim() })
    $C.BtnActuAjouter.Add_Click({
        # Nouvelle actu en haut (la plus récente d'abord) ; son identifiant sert au badge « Nouveau »
        $Script:ListeActus.Insert(0, [pscustomobject]@{ id = (Get-Date -Format 'yyyyMMddHHmmss'); date = (Get-Date -Format 'dd/MM/yyyy'); titre = 'Nouvelle actualité'; texte = ''; lien = '' })
        Set-Modifie; Update-ListeActus 0
        $Script:S.TxtActuTitre.Focus(); $Script:S.TxtActuTitre.SelectAll()
    })
    $C.BtnActuSuppr.Add_Click({
        $i = $Script:S.LstActus.SelectedIndex
        if ($i -lt 0) { return }
        if (-not (Show-Alerte 'Supprimer cette actualité ?' ([string]$Script:ListeActus[$i].titre) $true 'Supprimer')) { return }
        $Script:ListeActus.RemoveAt($i); Set-Modifie; Update-ListeActus $i
    })
    $C.BtnActuHaut.Add_Click({ $i = $Script:S.LstActus.SelectedIndex; if ($i -gt 0) { $o = $Script:ListeActus[$i]; $Script:ListeActus.RemoveAt($i); $Script:ListeActus.Insert($i - 1, $o); Set-Modifie; Update-ListeActus ($i - 1) } })
    $C.BtnActuBas.Add_Click({ $i = $Script:S.LstActus.SelectedIndex; if ($i -ge 0 -and $i -lt $Script:ListeActus.Count - 1) { $o = $Script:ListeActus[$i]; $Script:ListeActus.RemoveAt($i); $Script:ListeActus.Insert($i + 1, $o); Set-Modifie; Update-ListeActus ($i + 1) } })

    # ---- Catalogue
    $C.LstElements.Add_SelectionChanged({ if (-not $Script:Chargement) { Show-ElementForm } })
    $C.TxtElNom.Add_TextChanged({ Set-ChampElement 'nom' $Script:S.TxtElNom.Text; if (-not $Script:Chargement) { $Script:S.LstElements.Items.Refresh() } })
    $C.TxtElNom.Add_LostFocus({ $e = $Script:S.LstElements.SelectedItem; if ($e) { Update-ListeElements $e } })
    $C.TxtElCategorie.Add_TextChanged({
        if ($Script:Chargement) { return }
        Set-ChampElement 'categorie' $Script:S.TxtElCategorie.Text.Trim()
        $v = $Script:S.TxtElCategorie.Text.Trim()
        foreach ($rb in $Script:S.PnlElCategories.Children) { $rb.IsChecked = ([string]$rb.Content -ieq $v) }
    })
    $C.TxtElCategorie.Add_LostFocus({ $e = $Script:S.LstElements.SelectedItem; if ($e) { Update-ListeElements $e } })
    $C.TxtElDesc.Add_TextChanged({ Set-ChampElement 'description' $Script:S.TxtElDesc.Text })
    $C.TxtElLien.Add_TextChanged({ Set-ChampElement 'lien' $Script:S.TxtElLien.Text.Trim(); if (-not $Script:Chargement) { $Script:S.LstElements.Items.Refresh() } })
    $C.TxtElTaille.Add_TextChanged({ Set-ChampElement 'taille' $Script:S.TxtElTaille.Text.Trim(); if (-not $Script:Chargement) { $Script:S.LstElements.Items.Refresh() } })
    $C.TxtElVersion.Add_TextChanged({ Set-ChampElement 'version' $Script:S.TxtElVersion.Text.Trim() })
    foreach ($rb in $C.SegElImpact.Children) { $rb.Add_Click({ param($s, $a) Set-ChampElement 'impact' ([string]$s.Tag); $Script:S.LstElements.Items.Refresh() }) }
    $C.BtnElVerifier.Add_Click({
        $C = $Script:S
        $e = $C.LstElements.SelectedItem
        if (-not $e) { return }
        $C.TxtElVerif.Text = 'Vérification…'; Invoke-Rafraichir
        try {
            $r = Test-LienDrive $C.TxtElLien.Text.Trim()
            $C.TxtElTaille.Text = Format-TailleFr $r.Taille
            if ($r.Nom) { Set-ChampElement 'fichier' $r.Nom }
            $C.TxtElVerif.Text = "✓ Lien valide et public : $($r.Nom), $(Format-TailleFr $r.Taille)."
        } catch { $C.TxtElVerif.Text = '✗ ' + $_.Exception.Message }
    })
    $C.BtnElImage.Add_Click({ Select-ImageElement })
    $C.BtnElImageX.Add_Click({ Set-ChampElement 'image' ''; Set-Image $Script:S.ImgEl '' })
    $C.BtnElAjouter.Add_Click({
        # Nouveau mod dans la catégorie de celui affiché (pratique pour en ajouter plusieurs à la suite)
        $cour = $Script:S.LstElements.SelectedItem
        $n = [pscustomobject]@{ nom = 'Nouveau mod'; categorie = $(if ($cour) { [string]$cour.categorie } else { '' }); description = ''; lien = ''; taille = '' }
        $null = $Script:ListeElements.Add($n)
        Set-Modifie; Update-ListeElements $n
        $Script:S.TxtElNom.Focus(); $Script:S.TxtElNom.SelectAll()
    })
    $C.BtnElSuppr.Add_Click({
        $e = $Script:S.LstElements.SelectedItem
        if (-not $e) { return }
        if (-not (Show-Alerte 'Supprimer ce mod du catalogue ?' ([string]$e.nom + ' disparaît du catalogue et de la liste des incompatibilités des autres mods. Le fichier sur Google Drive n''est pas touché.') $true 'Supprimer')) { return }
        Remove-Element $e; Set-Modifie; Update-ListeElements $null
    })

    # Sondage
    $C.BtnCreerForm.Add_Click({ Start-Process 'https://forms.new' })
    $C.BtnLireForm.Add_Click({
        $C = $Script:S
        $C.TxtFormInfo.Text = 'Lecture du formulaire…'; Invoke-Rafraichir
        try {
            $f = Read-FormulaireGoogle $C.TxtLienForm.Text.Trim()
            $ancien = $Script:Cfg.sondage
            $memeForm = $ancien -and ([string]$ancien.formulaire -eq $f.Formulaire)
            $s = [pscustomobject]@{
                # Nouveau formulaire = nouvel identifiant : tout le monde peut voter à nouveau
                id = if ($memeForm) { [string]$ancien.id } else { 's' + (Get-Date -Format 'yyyyMMddHHmmss') }
                question = $f.Question; options = @($f.Options); formulaire = $f.Formulaire; entree = $f.Entree
                resultats_csv = if ($memeForm) { [string]$ancien.resultats_csv } else { '' }
            }
            Set-Prop $Script:Cfg 'sondage' $s
            Set-Modifie; Show-Sondage
            $C.TxtFormInfo.Text = "✓ Formulaire lu : « $($f.Question) », $(@($f.Options).Count) choix. Cliquez sur Publier pour lancer le sondage."
        } catch { $C.TxtFormInfo.Text = '✗ ' + $_.Exception.Message }
    })
    $C.TxtLienCsv.Add_TextChanged({
        if ($Script:Chargement -or -not $Script:Cfg.sondage) { return }
        Set-Prop $Script:Cfg.sondage 'resultats_csv' $Script:S.TxtLienCsv.Text.Trim(); Set-Modifie
    })
    $tester = {
        $C = $Script:S
        $s = $Script:Cfg.sondage
        if (-not $s) { return }
        $cible = if ($C.PageSondage.IsVisible -and $C.TxtCsvInfo.IsVisible) { $C.TxtCsvInfo } else { $C.TxtSResultats }
        try {
            $r = Get-ResultatsSondage $s
            if (-not $r) { $C.TxtSResultats.Text = 'Ajoutez le lien des résultats (étape 3) pour les voir ici et dans l''appli.'; return }
            $txt = "$($r.Total) vote$(if ($r.Total -gt 1) { 's' }) : " + ((@($r.Compte.Keys) | ForEach-Object { "$_ $($r.Compte[$_])" }) -join '  ·  ')
            $C.TxtSResultats.Text = $txt
            $C.TxtCsvInfo.Text = "✓ Résultats lus : $txt"
        } catch { $C.TxtCsvInfo.Text = '✗ Lecture impossible : ' + $_.Exception.Message }
    }
    $C.BtnTesterCsv.Add_Click($tester)
    $C.BtnVoirResultats.Add_Click($tester)
    $C.BtnFinSondage.Add_Click({
        if (-not (Show-Alerte 'Retirer le sondage ?' 'Il disparaîtra de l''appli après publication. Les réponses restent dans votre formulaire Google.' $true 'Retirer')) { return }
        $Script:Cfg.PSObject.Properties.Remove('sondage'); Set-Modifie; Show-Sondage
        $Script:S.TxtLienForm.Text = ''
    })

    # Réglages
    $C.TxtDiscord.Text = [string]$Script:Cfg.discord
    $C.TxtDiscord.Add_TextChanged({ if (-not $Script:Chargement) { Set-Prop $Script:Cfg 'discord' $Script:S.TxtDiscord.Text.Trim(); Set-Modifie } })
    $C.TxtPaiement.Text = [string]$Script:Cfg.lien_paiement
    $C.TxtPaiement.Add_TextChanged({ if (-not $Script:Chargement) { Set-Prop $Script:Cfg 'lien_paiement' $Script:S.TxtPaiement.Text.Trim(); Set-Modifie } })
    # Absent ou vrai = décorations actives pendant les fêtes ; faux = coupées
    $C.ChkDecorations.IsChecked = -not ($Script:Cfg.PSObject.Properties['decorations'] -and $Script:Cfg.decorations -eq $false)
    $C.ChkDecorations.Add_Click({ Set-Prop $Script:Cfg 'decorations' ([bool]$Script:S.ChkDecorations.IsChecked); Set-Modifie })
    # Packs perso : adresse publique (packs.json) + clé admin locale (chiffrée, jamais publiée)
    $C.TxtServeur.Text = [string]$Script:Cfg.serveur
    $C.TxtServeur.Add_TextChanged({ if (-not $Script:Chargement) { Set-Prop $Script:Cfg 'serveur' $Script:S.TxtServeur.Text.Trim(); Set-Modifie } })
    $C.TxtCleAdmin.Password = Get-CleAdmin
    $C.TxtCleAdmin.Add_PasswordChanged({ Set-CleAdmin $Script:S.TxtCleAdmin.Password })
    if ($Script:ErreurPerso) { $C.TxtServeurInfo.Text = "Packs perso non chargés : $($Script:ErreurPerso)" }
    $C.BtnTesterServeur.Add_Click({
        $C = $Script:S
        $C.TxtServeurInfo.Text = 'Test…'; Invoke-Rafraichir
        try {
            $d = Invoke-AdminServeur 'GET' | ConvertFrom-Json; $n = @($d.packs | Where-Object { $_ }).Count
            $C.TxtServeurInfo.Text = "✓ Serveur joignable et clé admin acceptée : $n pack$(if ($n -gt 1) { 's' }) perso enregistré$(if ($n -gt 1) { 's' })."
            if (-not $Script:PersoCharges) {
                # Première connexion réussie : on charge les packs perso dans la liste
                Read-PacksPerso; Update-ListePacks 0
            }
        } catch { $C.TxtServeurInfo.Text = '✗ ' + [string]$_ }
    })
    $version = (Get-Content (Join-Path $PSScriptRoot 'version.txt') -Raw).Trim()
    $C.TxtVersionActuelle.Text = "Version actuelle : $version"
    $v = [version]$version
    $C.TxtNouvelleVersion.Text = "$($v.Major).$($v.Minor).$($v.Build + 1)"
    $C.BtnPublierVersion.Add_Click({
        $C = $Script:S
        $nv = $C.TxtNouvelleVersion.Text.Trim(); $notes = $C.TxtNotesVersion.Text.Trim()
        if (-not $notes) { $null = Show-Alerte 'Notes manquantes' 'Écrivez en quelques lignes ce qui change : les joueurs le verront dans la fenêtre de mise à jour.'; return }
        if (-not (Show-Alerte "Publier la version $nv ?" 'L''appli est reconstruite puis publiée sur GitHub. Tous les joueurs recevront la mise à jour à leur prochain lancement.' $true 'Publier')) { return }
        if (-not (Save-ContenuProtege)) { return }
        $C.BtnPublierVersion.IsEnabled = $false; $C.BtnPublierVersion.Content = 'Publication… (1 à 2 min)'; Invoke-Rafraichir
        $log = Join-Path $env:TEMP '7734-studio-publication.log'
        $proc = Start-Process powershell -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command',
            "& '$PSScriptRoot\Publier-MiseAJour.ps1' -Version '$nv' -Notes @'`n$notes`n'@ *> '$log'; exit `$LASTEXITCODE") -WindowStyle Hidden -PassThru
        while (-not $proc.HasExited) { Invoke-Rafraichir; Start-Sleep -Milliseconds 200 }
        $C.BtnPublierVersion.IsEnabled = $true; $C.BtnPublierVersion.Content = 'Publier cette version'
        if ($proc.ExitCode -eq 0) {
            $Script:Modifie = $false; Update-EtatPublication
            $C.TxtVersionActuelle.Text = "Version actuelle : $nv"
            $null = Show-Alerte "Version $nv publiée !" 'Les joueurs verront « Mise à jour disponible » à leur prochain lancement.'
        } else {
            $detail = (Get-Content $log -Tail 6 -ErrorAction SilentlyContinue) -join ' '
            $null = Show-Alerte 'Publication impossible' "La version n'a pas été publiée. Détail : $detail"
        }
    })

    # Démarrage
    $C.LstPacks.ItemsSource = $Script:ListePacks
    if ($Script:ListePacks.Count -gt 0) { $C.LstPacks.SelectedIndex = 0 }
    Show-PackForm
    $C.LstActus.ItemsSource = $Script:ListeActus
    if ($Script:ListeActus.Count -gt 0) { $C.LstActus.SelectedIndex = 0 }
    Show-ActuForm
    Update-ListeElements $null
    Show-Sondage
    $C.Nav.SelectedIndex = 0
    if ($CapturePage) { $i = [array]::IndexOf(@($Script:Pages | ForEach-Object { $_.Page }), $CapturePage); if ($i -ge 0) { $C.Nav.SelectedIndex = $i } }
    # Quelque chose à publier dès l'ouverture : liens encore dans packs.json alors que le serveur est configuré
    # (migration), ou packs.json modifié sur ce PC sans avoir été publié
    if (-not $Capture) {
        $migration = (Test-ServeurPerso) -and @($Script:Cfg.packs | Where-Object { $_.lien }).Count -gt 0
        $nonPublie = $false
        try { $nonPublie = @(& git -C $PSScriptRoot status --porcelain -- packs.json 2>$null).Count -gt 0 } catch { }
        if ($migration -or $nonPublie) { $Script:Modifie = $true }
    }
    Update-EtatPublication

    if ($Capture) {
        $win.Add_ContentRendered({
            $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap([int]$Script:Fenetre.ActualWidth, [int]$Script:Fenetre.ActualHeight, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($Script:Fenetre.Content)
            $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create($Capture); $enc.Save($fs); $fs.Close()
            $Script:Modifie = $false
            $Script:Fenetre.Close()
        })
    }
    [void]$win.ShowDialog()
}

try {
    Start-Studio
} catch {
    [void][Windows.MessageBox]::Show("Erreur au démarrage du Studio : $($_.Exception.Message)", '7734 Studio', 'OK', 'Error')
}
