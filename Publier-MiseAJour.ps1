# Publie une nouvelle version de 7734 pour la communauté.
#
#   Nouvelle version de l'application (les joueurs la reçoivent au prochain lancement) :
#     .\Publier-MiseAJour.ps1 -Version 1.0.1 -Notes "Ajout du pack Tokyo"
#
#   Seulement la liste des packs (liens Drive, descriptions, nouveaux packs) - pas de nouvelle version :
#     .\Publier-MiseAJour.ps1 -PacksSeulement
#     Les applications déjà installées lisent packs.json sur GitHub au démarrage (quelques minutes de délai).

param(
    [string]$Version,
    [string]$Notes,
    [switch]$PacksSeulement
)

$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

function Invoke-Commande([string]$Exe, [string[]]$Arguments) {
    # git/gh écrivent leur progression sur la sortie d'erreur même quand tout va bien :
    # seul le code de retour indique un échec (sinon PowerShell 5 s'arrête à tort quand la sortie est redirigée)
    $ancien = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $Exe @Arguments 2>&1 | ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $ancien }
    if ($code -ne 0) { throw "$Exe $($Arguments -join ' ') a échoué (code $code)." }
}

$null = Get-Content 'packs.json' -Raw -Encoding UTF8 | ConvertFrom-Json   # packs.json doit être valide

if ($PacksSeulement) {
    Invoke-Commande git @('add', 'packs.json', 'images')
    Invoke-Commande git @('commit', '-m', 'Mise à jour de la liste des packs')
    Invoke-Commande git @('push')
    Write-Host 'Liste des packs publiée. Les joueurs la verront au prochain lancement de 7734.'
    return
}

if ($Version -notmatch '^\d+\.\d+\.\d+$') { throw 'Indiquez une version du type 1.0.1 avec -Version.' }
$actuelle = (Get-Content 'version.txt' -Raw).Trim()
if ([version]$Version -le [version]$actuelle) { throw "La nouvelle version ($Version) doit être plus grande que l'actuelle ($actuelle)." }
if (git tag --list "v$Version") { throw "La version v$Version existe déjà." }

Set-Content 'version.txt' $Version -Encoding ASCII
& (Join-Path $PSScriptRoot 'Construire-App.ps1')

Invoke-Commande git @('add', '-A')
Invoke-Commande git @('commit', '-m', "Version $Version")
Invoke-Commande git @('tag', "v$Version")
Invoke-Commande git @('push')
Invoke-Commande git @('push', 'origin', "v$Version")   # tag léger : --follow-tags ne l'envoie pas

if (-not $Notes) { $Notes = "Version $Version" }
# Notes passées par fichier : texte sur plusieurs lignes ou commençant par « - » sans souci
$fichierNotes = Join-Path $env:TEMP "notes-7734-$Version.md"
[IO.File]::WriteAllText($fichierNotes, $Notes, (New-Object Text.UTF8Encoding $false))
Invoke-Commande gh @('release', 'create', "v$Version", 'sortie\7734 Setup.exe', '--title', "7734 v$Version", '--notes-file', $fichierNotes)
Write-Host "Version $Version publiée. Les joueurs verront « Mise à jour disponible » au prochain lancement."
