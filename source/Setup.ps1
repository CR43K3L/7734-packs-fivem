# Programme d'installation de 7734 (installation, mise à jour, désinstallation)
# Lancé par "7734 Setup.exe" (ou "Desinstaller 7734.exe /uninstall"). Aucun droit administrateur nécessaire.

param(
    [switch]$Desinstaller,
    [switch]$Silencieux,
    [string]$Capture,
    [string]$CaptureEtat
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

$Script:Version   = (Get-Content -LiteralPath (Join-Path $PSScriptRoot 'version.txt') -Raw).Trim()
$Script:Dossier   = Join-Path $env:LOCALAPPDATA 'Programs\7734'
$Script:Exe       = Join-Path $Script:Dossier '7734.exe'
$Script:Desinst   = Join-Path $Script:Dossier 'Desinstaller 7734.exe'
$Script:CleReg    = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\7734PacksFiveM'
$Script:LnkBureau = Join-Path ([Environment]::GetFolderPath('Desktop')) '7734.lnk'
$Script:LnkMenu   = Join-Path ([Environment]::GetFolderPath('Programs')) '7734.lnk'
$Script:Payload   = Join-Path $PSScriptRoot '7734.exe'
$Script:Logo      = Join-Path $PSScriptRoot 'logo.png'
$Script:Fenetre   = $null

# ---------------------------------------------------------------- Installation

function Invoke-Rafraichir {
    if ($Script:Fenetre) { $Script:Fenetre.Dispatcher.Invoke([Action]{ }, [Windows.Threading.DispatcherPriority]::Background) }
}

function Set-Etape([double]$Pourcent, [string]$Texte) {
    if ($Script:C) { $Script:C.Barre.Value = $Pourcent; $Script:C.TxtStatut.Text = $Texte }
    Invoke-Rafraichir
}

function Get-VersionInstallee {
    try { return (Get-ItemProperty -LiteralPath $Script:CleReg -ErrorAction Stop).DisplayVersion } catch { return $null }
}

function Send-CommandeApp([string]$Commande) {
    # 7734 reste ouvert dans la zone de notification : on lui demande de quitter par son tube nommé
    try {
        $t = New-Object IO.Pipes.NamedPipeClientStream('.', 'Installateur7734PacksGFX', [IO.Pipes.PipeDirection]::Out)
        try {
            $t.Connect(1500)
            $b = [Text.Encoding]::UTF8.GetBytes($Commande)
            $t.Write($b, 0, $b.Length); $t.Flush()
        } finally { $t.Dispose() }
    } catch { }
}

function Wait-AppFermee([int]$Secondes, [string]$Commande = 'quitter') {
    # L'application doit être fermée pour remplacer ses fichiers
    if (Get-Process -Name '7734' -ErrorAction SilentlyContinue) { Send-CommandeApp $Commande }
    $fin = (Get-Date).AddSeconds($Secondes)
    while ((Get-Process -Name '7734' -ErrorAction SilentlyContinue) -and (Get-Date) -lt $fin) {
        Start-Sleep -Milliseconds 300
        Invoke-Rafraichir
    }
    return -not (Get-Process -Name '7734' -ErrorAction SilentlyContinue)
}

function New-Raccourci([string]$Chemin) {
    $sh = New-Object -ComObject WScript.Shell
    $l = $sh.CreateShortcut($Chemin)
    $l.TargetPath = $Script:Exe
    $l.WorkingDirectory = $Script:Dossier
    $l.IconLocation = "$($Script:Exe),0"
    $l.Description = '7734 - Packs graphiques FiveM'
    $l.Save()
}

function Install-App([bool]$Bureau) {
    Set-Etape 5 'Fermeture de 7734…'
    if (-not (Wait-AppFermee 20)) { throw '7734 est encore ouvert. Quittez-le (clic droit sur son icône près de l''horloge > Quitter) puis réessayez.' }

    Set-Etape 25 'Copie des fichiers…'
    [IO.Directory]::CreateDirectory($Script:Dossier) | Out-Null
    Copy-Item -LiteralPath $Script:Payload -Destination $Script:Exe -Force
    if ($env:PACKGFX_SETUP -and (Test-Path -LiteralPath $env:PACKGFX_SETUP)) {
        Copy-Item -LiteralPath $env:PACKGFX_SETUP -Destination $Script:Desinst -Force
    }

    Set-Etape 60 'Création des raccourcis…'
    New-Raccourci $Script:LnkMenu
    if ($Bureau) { New-Raccourci $Script:LnkBureau }

    Set-Etape 80 'Enregistrement dans Windows…'
    $taille = [int]((Get-ChildItem -LiteralPath $Script:Dossier -File | Measure-Object Length -Sum).Sum / 1KB)
    New-Item -Path $Script:CleReg -Force | Out-Null
    $valeurs = [ordered]@{
        DisplayName          = '7734 - Packs graphiques FiveM'
        DisplayVersion       = $Script:Version
        Publisher            = '7734'
        DisplayIcon          = "$($Script:Exe),0"
        InstallLocation      = $Script:Dossier
        UninstallString      = "`"$($Script:Desinst)`" /uninstall"
        QuietUninstallString = "`"$($Script:Desinst)`" /uninstall /silent"
        InstallDate          = (Get-Date -Format 'yyyyMMdd')
    }
    foreach ($k in $valeurs.Keys) { New-ItemProperty -Path $Script:CleReg -Name $k -Value $valeurs[$k] -PropertyType String -Force | Out-Null }
    foreach ($k in 'NoModify', 'NoRepair') { New-ItemProperty -Path $Script:CleReg -Name $k -Value 1 -PropertyType DWord -Force | Out-Null }
    New-ItemProperty -Path $Script:CleReg -Name 'EstimatedSize' -Value $taille -PropertyType DWord -Force | Out-Null
    Set-Etape 100 'Terminé.'
}

function Uninstall-App {
    Set-Etape 10 'Fermeture de 7734…'
    if (-not (Wait-AppFermee 20 'desinstaller')) { throw '7734 est encore ouvert. Quittez-le (clic droit sur son icône près de l''horloge > Quitter) puis réessayez.' }
    # Lancement au démarrage : déjà retiré par l'appli si elle était ouverte, sinon on essaie ici (sans droits, peut échouer)
    try { & schtasks.exe /Delete /F /TN '7734 Packs' 2>$null | Out-Null } catch { }
    Set-Etape 40 'Suppression des raccourcis…'
    foreach ($l in $Script:LnkBureau, $Script:LnkMenu) { if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force } }
    Set-Etape 60 'Suppression des fichiers…'
    if (Test-Path -LiteralPath $Script:Dossier) { Remove-Item -LiteralPath $Script:Dossier -Recurse -Force }
    Set-Etape 90 'Retrait de la liste des applications…'
    if (Test-Path -LiteralPath $Script:CleReg) { Remove-Item -LiteralPath $Script:CleReg -Recurse -Force }
    Set-Etape 100 'Terminé.'
}

# ---------------------------------------------------------------- Interface

$Script:Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Installation de 7734" Width="560" Height="520"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="CanMinimize" WindowStartupLocation="CenterScreen"
        FontFamily="Segoe UI Variable Display, Segoe UI" UseLayoutRounding="True" TextOptions.TextFormattingMode="Ideal">
  <Window.Resources>
    <SolidColorBrush x:Key="Accent" Color="#FF375F"/>
    <SolidColorBrush x:Key="Texte" Color="#F5F5F7"/>
    <SolidColorBrush x:Key="Texte2" Color="#98989F"/>
    <Style x:Key="Pilule" TargetType="Button">
      <Setter Property="Foreground" Value="White"/>
      <Setter Property="Background" Value="{StaticResource Accent}"/>
      <Setter Property="FontSize" Value="14"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Padding" Value="30,10"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="19" Padding="{TemplateBinding Padding}">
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
    <Style x:Key="Lien" TargetType="Button">
      <Setter Property="Foreground" Value="#98989F"/>
      <Setter Property="FontSize" Value="13"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FocusVisualStyle" Value="{x:Null}"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="b" Background="Transparent" Padding="8,6"><ContentPresenter/></Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="b" Property="Opacity" Value="0.7"/></Trigger>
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
    <Style x:Key="Feu" TargetType="Button">
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Ellipse Width="12" Height="12" Fill="{TemplateBinding Background}"/>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style TargetType="ProgressBar">
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" CornerRadius="3" Background="#3A3A3C"/>
              <Border x:Name="PART_Indicator" CornerRadius="3" Background="{StaticResource Accent}" HorizontalAlignment="Left"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>

  <Border Margin="18" CornerRadius="14" Background="#1C1C1E" BorderBrush="#3A3A3C" BorderThickness="1">
    <Border.Effect><DropShadowEffect BlurRadius="30" ShadowDepth="8" Direction="270" Opacity="0.55"/></Border.Effect>
    <Grid>
      <StackPanel Orientation="Horizontal" Margin="16,14,0,0" VerticalAlignment="Top" HorizontalAlignment="Left">
        <Button x:Name="BtnFermer" Style="{StaticResource Feu}" Background="#FF5F57"/>
        <Button x:Name="BtnReduire" Style="{StaticResource Feu}" Background="#FEBC2E" Margin="8,0,0,0"/>
        <Button Style="{StaticResource Feu}" Background="#48484A" Margin="8,0,0,0"/>
      </StackPanel>

      <StackPanel VerticalAlignment="Center" Margin="44,30,44,24">
        <Border x:Name="Logo" Width="96" Height="96" CornerRadius="22" HorizontalAlignment="Center" Background="#2C2C2E">
          <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="6" Direction="270" Opacity="0.5"/></Border.Effect>
        </Border>
        <Grid x:Name="Coche" Width="96" Height="96" HorizontalAlignment="Center" Visibility="Collapsed">
          <Ellipse Fill="#30D158"/>
          <TextBlock Text="&#xE73E;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="44" Foreground="White"
                     HorizontalAlignment="Center" VerticalAlignment="Center"/>
        </Grid>
        <TextBlock x:Name="Titre" FontSize="26" FontWeight="Bold" Foreground="{StaticResource Texte}" HorizontalAlignment="Center" Margin="0,18,0,0"/>
        <TextBlock x:Name="SousTitre" FontSize="13" Foreground="{StaticResource Texte2}" HorizontalAlignment="Center" TextAlignment="Center"
                   TextWrapping="Wrap" Margin="0,6,0,0" LineHeight="19"/>

        <Border x:Name="CarteOptions" CornerRadius="12" Background="#2C2C2E" Margin="0,22,0,0">
          <StackPanel>
            <Grid Margin="16,10,12,10">
              <TextBlock Text="Raccourci sur le Bureau" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" VerticalAlignment="Center"/>
              <CheckBox x:Name="ChkBureau" Style="{StaticResource Interrupteur}" IsChecked="True" HorizontalAlignment="Right"/>
            </Grid>
            <Border Height="1" Background="#3A3A3C" Margin="16,0,0,0"/>
            <Grid Margin="16,10,12,10">
              <TextBlock Text="Ouvrir 7734 à la fin" FontSize="13" FontWeight="SemiBold" Foreground="{StaticResource Texte}" VerticalAlignment="Center"/>
              <CheckBox x:Name="ChkLancer" Style="{StaticResource Interrupteur}" IsChecked="True" HorizontalAlignment="Right"/>
            </Grid>
          </StackPanel>
        </Border>

        <StackPanel x:Name="ZoneProgression" Margin="0,26,0,0" Visibility="Collapsed">
          <ProgressBar x:Name="Barre" Height="6" Maximum="100"/>
          <TextBlock x:Name="TxtStatut" FontSize="12" Foreground="{StaticResource Texte2}" HorizontalAlignment="Center" Margin="0,8,0,0"/>
        </StackPanel>

        <StackPanel x:Name="ZoneBoutons" Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,24,0,0">
          <Button x:Name="BtnSecondaire" Style="{StaticResource Lien}" Content="Annuler" Margin="0,0,12,0" VerticalAlignment="Center"/>
          <Button x:Name="BtnPrincipal" Style="{StaticResource Pilule}" Content="Installer" MinWidth="150"/>
        </StackPanel>
        <TextBlock x:Name="TxtDossier" FontSize="11" Foreground="#636366" HorizontalAlignment="Center" Margin="0,14,0,0" TextTrimming="CharacterEllipsis"/>
      </StackPanel>
    </Grid>
  </Border>
</Window>
'@

function Show-Fin([string]$Titre, [string]$Texte, [string]$Bouton) {
    $C = $Script:C
    $C.Logo.Visibility = 'Collapsed'; $C.Coche.Visibility = 'Visible'
    $C.Titre.Text = $Titre; $C.SousTitre.Text = $Texte
    $C.CarteOptions.Visibility = 'Collapsed'; $C.ZoneProgression.Visibility = 'Collapsed'
    $C.ZoneBoutons.Visibility = 'Visible'
    $C.BtnSecondaire.Visibility = 'Collapsed'
    $C.BtnPrincipal.Content = $Bouton
    $C.TxtDossier.Visibility = 'Collapsed'
}

function Show-Erreur([string]$Message) {
    $C = $Script:C
    $C.ZoneProgression.Visibility = 'Collapsed'
    $C.ZoneBoutons.Visibility = 'Visible'
    $C.Titre.Text = 'Un problème est survenu'
    $C.SousTitre.Text = $Message
    $C.BtnPrincipal.Content = 'Réessayer'
    $C.BtnSecondaire.Content = 'Fermer'; $C.BtnSecondaire.Visibility = 'Visible'
}

function Start-Operation {
    $C = $Script:C
    $Script:Occupe = $true
    $C.CarteOptions.Visibility = 'Collapsed'
    $C.ZoneBoutons.Visibility = 'Collapsed'
    $C.ZoneProgression.Visibility = 'Visible'
    try {
        if ($Desinstaller) {
            $C.Titre.Text = 'Désinstallation…'
            Uninstall-App
            $Script:Etat = 'fin'
            if ($Silencieux) { $Script:Occupe = $false; $Script:Fenetre.Close(); return }
            Show-Fin '7734 a été désinstallé' 'L''application, ses raccourcis et son entrée dans Windows ont été retirés. Les packs installés dans FiveM restent en place.' 'Fermer'
        } else {
            $C.Titre.Text = if ($Script:Mode -eq 'maj') { 'Mise à jour…' } else { 'Installation…' }
            $Script:Lancer = [bool]$C.ChkLancer.IsChecked
            Install-App ([bool]$C.ChkBureau.IsChecked)
            $Script:Etat = 'fin'
            # Le lancement de 7734 est fait par "7734 Setup.exe" après la fermeture (code de sortie 10)
            if ($Silencieux) { $Script:CodeSortie = 10; $Script:Occupe = $false; $Script:Fenetre.Close(); return }
            $t = if ($Script:Mode -eq 'maj') { '7734 est à jour' } else { '7734 est installé' }
            Show-Fin $t "Version $($Script:Version). Retrouvez 7734 dans le menu Démarrer$(if ($C.ChkBureau.IsChecked) { ' et sur le Bureau' })." $(if ($Script:Lancer) { 'Ouvrir 7734' } else { 'Fermer' })
        }
    } catch {
        $Script:Etat = 'erreur'
        Show-Erreur $_.Exception.Message
    } finally { $Script:Occupe = $false }
}

function Start-Interface {
    # Icône propre dans la barre des tâches (sinon celle de PowerShell)
    $dll = Join-Path $PSScriptRoot 'BarreDesTaches.dll'
    if (Test-Path -LiteralPath $dll) { try { Add-Type -Path $dll; [BarreDesTaches]::DefinirIdentite('7734.Setup') } catch { } }

    $win = [Windows.Markup.XamlReader]::Parse($Script:Xaml)
    $Script:Fenetre = $win
    $Script:C = @{}
    foreach ($n in 'BtnFermer', 'BtnReduire', 'Logo', 'Coche', 'Titre', 'SousTitre', 'CarteOptions', 'ChkBureau', 'ChkLancer',
                   'ZoneProgression', 'Barre', 'TxtStatut', 'ZoneBoutons', 'BtnSecondaire', 'BtnPrincipal', 'TxtDossier') {
        $Script:C[$n] = $win.FindName($n)
    }
    $C = $Script:C

    if (Test-Path -LiteralPath $Script:Logo) {
        $bi = New-Object Windows.Media.Imaging.BitmapImage
        $bi.BeginInit(); $bi.CacheOption = 'OnLoad'; $bi.DecodePixelWidth = 256; $bi.UriSource = New-Object Uri($Script:Logo); $bi.EndInit(); $bi.Freeze()
        $b = New-Object Windows.Media.ImageBrush($bi); $b.Stretch = 'UniformToFill'
        $C.Logo.Background = $b
        $win.Icon = $bi
    }

    $installee = Get-VersionInstallee
    $Script:Etat = 'accueil'
    if ($Desinstaller) {
        $win.Title = 'Désinstaller 7734'
        $C.Titre.Text = 'Désinstaller 7734 ?'
        $C.SousTitre.Text = 'L''application, ses raccourcis et son entrée dans Windows seront retirés. Les packs installés restent en place : pour revenir aux graphismes d''origine, utilisez d''abord « Tout restaurer » dans l''application.'
        $C.CarteOptions.Visibility = 'Collapsed'
        $C.BtnPrincipal.Content = 'Désinstaller'
        $C.BtnPrincipal.Background = New-Object Windows.Media.SolidColorBrush([Windows.Media.ColorConverter]::ConvertFromString('#FF453A'))
    } else {
        $C.Titre.Text = '7734'
        if ($installee) {
            $Script:Mode = if ($installee -eq $Script:Version) { 'reinstall' } else { 'maj' }
            $C.SousTitre.Text = if ($Script:Mode -eq 'maj') { "Mise à jour de la version $installee vers la version $($Script:Version)." } else { "Version $($Script:Version), déjà installée sur ce PC." }
            $C.BtnPrincipal.Content = if ($Script:Mode -eq 'maj') { 'Mettre à jour' } else { 'Réinstaller' }
            $C.ChkBureau.IsChecked = Test-Path -LiteralPath $Script:LnkBureau
        } else {
            $Script:Mode = 'install'
            $C.SousTitre.Text = "Packs graphiques FiveM  ·  version $($Script:Version)`nInstallez mes packs en un clic, sans toucher à un seul fichier."
            $C.BtnPrincipal.Content = 'Installer'
        }
        $C.TxtDossier.Text = 'Installé dans AppData\Local\Programs\7734  ·  sans droits administrateur'
    }

    $win.Add_MouseLeftButtonDown({ try { $Script:Fenetre.DragMove() } catch { } })
    $win.Add_Closing({ param($s, $e) if ($Script:Occupe) { $e.Cancel = $true } })
    $C.BtnFermer.Add_Click({ $Script:Fenetre.Close() })
    $C.BtnReduire.Add_Click({ $Script:Fenetre.WindowState = 'Minimized' })
    $C.BtnSecondaire.Add_Click({ $Script:Fenetre.Close() })
    $C.BtnPrincipal.Add_Click({
        if ($Script:Etat -eq 'fin') {
            if (-not $Desinstaller -and $Script:Lancer -and (Test-Path -LiteralPath $Script:Exe)) { $Script:CodeSortie = 10 }
            $Script:Fenetre.Close()
        } else {
            Start-Operation
        }
    })

    if ($Silencieux) { $win.Add_ContentRendered({ Start-Operation }) }

    if ($Capture) {
        $win.Add_ContentRendered({
            if ($CaptureEtat -eq 'fin') { Show-Fin '7734 est installé' "Version $($Script:Version). Retrouvez 7734 dans le menu Démarrer et sur le Bureau." 'Ouvrir 7734' }
            if ($CaptureEtat -eq 'progression') { $Script:C.CarteOptions.Visibility = 'Collapsed'; $Script:C.ZoneBoutons.Visibility = 'Collapsed'; $Script:C.ZoneProgression.Visibility = 'Visible'; $Script:C.Titre.Text = 'Installation…'; Set-Etape 60 'Création des raccourcis…' }
            $Script:Fenetre.UpdateLayout()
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

$Script:CodeSortie = 0
try {
    Start-Interface
} catch {
    [void][Windows.MessageBox]::Show("Erreur : $($_.Exception.Message)", '7734', 'OK', 'Error')
}
exit $Script:CodeSortie
