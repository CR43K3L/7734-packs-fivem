# Génère Controles.g.cs : un accès typé à chaque élément nommé (x:Name) de Fenetre.xaml.
# À relancer après chaque modification de Fenetre.xaml (Construire-App.ps1 le fait).
$ErrorActionPreference = 'Stop'
$dossier = $PSScriptRoot
[xml]$x = [IO.File]::ReadAllText((Join-Path $dossier 'Fenetre.xaml'), [Text.Encoding]::UTF8)
$nsX = 'http://schemas.microsoft.com/winfx/2006/xaml'
$types = @{}
foreach ($n in $x.SelectNodes('//*')) {
    $nom = $n.GetAttribute('Name', $nsX)
    if (-not $nom) { $nom = $n.GetAttribute('x:Name') }
    if (-not $nom) { continue }
    # Pas d'éléments de modèles / styles : introuvables par FindName
    $p = $n.ParentNode; $dansModele = $false
    while ($p -and $p.LocalName) { if ($p.LocalName -match 'Template$|^Style$|^ResourceDictionary$|\.Resources$') { $dansModele = $true; break }; $p = $p.ParentNode }
    if ($dansModele) { continue }
    $t = switch ($n.LocalName) {
        { $_ -in 'Run', 'Hyperlink', 'Span', 'Bold', 'Italic' } { "System.Windows.Documents.$_"; break }
        { $_ -in 'Rectangle', 'Ellipse', 'Path', 'Line', 'Polygon', 'Polyline' } { "System.Windows.Shapes.$_"; break }
        { $_ -in 'Window' } { 'System.Windows.Window'; break }
        { $_ -in 'ColumnDefinition', 'RowDefinition' } { "System.Windows.Controls.$_"; break }
        { $_ -in 'ScaleTransform', 'TranslateTransform', 'RotateTransform', 'SkewTransform', 'TransformGroup' } { "System.Windows.Media.$_"; break }
        { $_ -in 'SolidColorBrush', 'LinearGradientBrush', 'RadialGradientBrush', 'ImageBrush', 'GradientStop' } { "System.Windows.Media.$_"; break }
        { $_ -in 'BlurEffect', 'DropShadowEffect' } { "System.Windows.Media.Effects.$_"; break }
        default {
            $ty = [Type]::GetType("System.Windows.Controls.$($n.LocalName), PresentationFramework, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35")
            if (-not $ty) { $ty = [Type]::GetType("System.Windows.Controls.Primitives.$($n.LocalName), PresentationFramework, Version=4.0.0.0, Culture=neutral, PublicKeyToken=31bf3856ad364e35") }
            if ($ty) { $ty.FullName } else { 'System.Windows.FrameworkElement' }
        }
    }
    if ($types.ContainsKey($nom)) { continue }
    $types[$nom] = $t
}
$sb = New-Object Text.StringBuilder
[void]$sb.AppendLine('// Généré par Generer-Controles.ps1 depuis Fenetre.xaml : ne pas modifier à la main.')
[void]$sb.AppendLine('namespace Sept734')
[void]$sb.AppendLine('{')
[void]$sb.AppendLine('    public static class C')
[void]$sb.AppendLine('    {')
[void]$sb.AppendLine('        static readonly System.Collections.Generic.Dictionary<string, object> cache = new System.Collections.Generic.Dictionary<string, object>();')
[void]$sb.AppendLine('        public static void Vider() => cache.Clear();')
[void]$sb.AppendLine('        public static T Trouver<T>(string nom) where T : class')
[void]$sb.AppendLine('        {')
[void]$sb.AppendLine('            if (!cache.TryGetValue(nom, out var o)) { o = Appli.Fenetre?.FindName(nom); if (o != null) cache[nom] = o; }')
[void]$sb.AppendLine('            return o as T;')
[void]$sb.AppendLine('        }')
foreach ($nom in ($types.Keys | Sort-Object)) {
    [void]$sb.AppendLine("        public static $($types[$nom]) $nom => Trouver<$($types[$nom])>(""$nom"");")
}
[void]$sb.AppendLine('    }')
[void]$sb.AppendLine('}')
[IO.File]::WriteAllText((Join-Path $dossier 'Controles.g.cs'), $sb.ToString(), (New-Object Text.UTF8Encoding $true))
"$($types.Count) éléments nommés"
