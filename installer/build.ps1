# Builds dist\PhonePhotos-Setup.exe with the C# compiler that ships with Windows.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$inst = Join-Path $root 'installer'
$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null

# ---- icon: blue rounded square with a phone and two arrows, PNG frames in an .ico ----
Add-Type -AssemblyName System.Drawing
function New-IconPng([int]$s) {
    $bmp = New-Object System.Drawing.Bitmap $s, $s
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::Transparent)
    $r = [single]($s * 0.22)
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $w = [single]($s - 1)
    $path.AddArc(0, 0, $r, $r, 180, 90); $path.AddArc($w - $r, 0, $r, $r, 270, 90)
    $path.AddArc($w - $r, $w - $r, $r, $r, 0, 90); $path.AddArc(0, $w - $r, $r, $r, 90, 90); $path.CloseFigure()
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush (New-Object System.Drawing.Point 0, 0), (New-Object System.Drawing.Point $s, $s), ([System.Drawing.Color]::FromArgb(255, 10, 132, 255)), ([System.Drawing.Color]::FromArgb(255, 48, 209, 88))
    $g.FillPath($bg, $path)
    $white = [System.Drawing.Brushes]::White
    # phone body
    $pw = $s * 0.30; $ph = $s * 0.52; $px = $s * 0.12; $py = $s * 0.24
    $g.FillRectangle($white, [single]$px, [single]$py, [single]$pw, [single]$ph)
    $g.FillRectangle($bg, [single]($px + $pw * 0.12), [single]($py + $ph * 0.10), [single]($pw * 0.76), [single]($ph * 0.72))
    # arrows
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), ([single]([Math]::Max(1.5, $s * 0.07)))
    $pen.EndCap = 'ArrowAnchor'
    $x1 = [single]($s * 0.50); $x2 = [single]($s * 0.88)
    $g.DrawLine($pen, $x1, [single]($s * 0.38), $x2, [single]($s * 0.38))
    $g.DrawLine($pen, $x2, [single]($s * 0.64), $x1, [single]($s * 0.64))
    $g.Dispose()
    $ms = New-Object System.IO.MemoryStream
    $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png)
    $bmp.Dispose()
    return ,$ms.ToArray()
}
$sizes = 16, 24, 32, 48, 64, 256
$pngs = foreach ($s in $sizes) { ,(New-IconPng $s) }
$ico = Join-Path $inst 'app.ico'
$fs = [IO.File]::Create($ico)
$bw = New-Object System.IO.BinaryWriter $fs
$bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $s = $sizes[$i]; $len = $pngs[$i].Length
    $bw.Write([byte]($s % 256)); $bw.Write([byte]($s % 256)); $bw.Write([byte]0); $bw.Write([byte]0)
    $bw.Write([uint16]1); $bw.Write([uint16]32); $bw.Write([uint32]$len); $bw.Write([uint32]$offset)
    $offset += $len
}
foreach ($p in $pngs) { $bw.Write($p) }
$bw.Dispose()

# ---- compile ----
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$out = Join-Path $dist 'PhonePhotos-Setup.exe'
& $csc /nologo /target:winexe /optimize+ /codepage:65001 "/out:$out" "/win32icon:$ico" `
    /r:System.Windows.Forms.dll /r:Microsoft.CSharp.dll /r:System.Core.dll `
    "/resource:$(Join-Path $root 'send.ps1'),send.ps1" `
    "/resource:$(Join-Path $root 'phone.html'),phone.html" `
    "/resource:$(Join-Path $root 'pc.html'),pc.html" `
    "/resource:$ico,app.ico" `
    (Join-Path $inst 'Setup.cs')
if ($LASTEXITCODE -ne 0) { throw "csc failed ($LASTEXITCODE)" }
Get-Item $out | Select-Object FullName, Length
