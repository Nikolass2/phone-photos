# Photos between Windows and a phone (iPhone or Android) over Wi-Fi, original quality.
#   PC -> phone: drag files onto the "Na telefon" shortcut (or Send to > Na telefon).
#   phone -> PC: run the "S telefona" shortcut (passes --receive).
# Starts a tiny local web server and opens a page with a QR code; scan it with the phone camera.
param([Parameter(ValueFromRemainingArguments = $true)][string[]]$Paths)

$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$port = 8765
$idleMinutes = 15
$receiveOnly = $Paths -contains '--receive'
# Received files go to Pictures\"S telefona" (Cyrillic, built from char codes to keep this file ASCII)
if ($false) {  # always English
    $folderName = -join ([char[]](0x0421, 0x20, 0x0442, 0x0435, 0x043B, 0x0435, 0x0444, 0x043E, 0x043D, 0x0430))
} else {
    $folderName = 'From phone'
}
$saveDir = Join-Path ([Environment]::GetFolderPath('MyPictures')) $folderName

# ---- collect files to send (folders are expanded one level) ----
$files = New-Object System.Collections.Generic.List[System.IO.FileInfo]
foreach ($p in $Paths) {
    if (-not $p -or $p -eq '--receive') { continue }
    if (Test-Path -LiteralPath $p -PathType Container) {
        Get-ChildItem -LiteralPath $p -File | Sort-Object Name | ForEach-Object { $files.Add($_) }
    } elseif (Test-Path -LiteralPath $p -PathType Leaf) {
        $files.Add((Get-Item -LiteralPath $p))
    }
}
if ($files.Count -eq 0 -and -not $receiveOnly) {
    Add-Type -AssemblyName System.Windows.Forms
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Multiselect = $true
    $dlg.Title = 'Photos for phone'
    $dlg.Filter = 'Photos and videos|*.jpg;*.jpeg;*.png;*.heic;*.heif;*.gif;*.webp;*.tif;*.tiff;*.mov;*.mp4;*.m4v|All files|*.*'
    if ($dlg.ShowDialog() -ne 'OK') { exit }
    $dlg.FileNames | ForEach-Object { $files.Add((Get-Item -LiteralPath $_)) }
}

# ---- LAN IP (skip VPN adapters) ----
$ip = Get-NetIPConfiguration |
    Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' -and
                   $_.InterfaceAlias -notmatch 'Radmin|Tailscale|VPN|vEthernet|ZeroTier|Hamachi|WireGuard|TAP' } |
    ForEach-Object { $_.IPv4Address.IPAddress } |
    Where-Object { $_ -match '^(192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)' } |
    Select-Object -First 1
if (-not $ip) {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show('Wi-Fi network not found. Connect the PC to the same Wi-Fi as the phone.') | Out-Null
    exit
}

$token = -join ((48..57) + (97..122) | Get-Random -Count 6 | ForEach-Object { [char]$_ })
$phoneUrl = "http://${ip}:${port}/$token/"

$mime = @{
    '.jpg'='image/jpeg'; '.jpeg'='image/jpeg'; '.png'='image/png'; '.gif'='image/gif'; '.webp'='image/webp'
    '.heic'='image/heic'; '.heif'='image/heif'; '.tif'='image/tiff'; '.tiff'='image/tiff'
    '.mov'='video/quicktime'; '.mp4'='video/mp4'; '.m4v'='video/x-m4v'
}
function Get-Mime([System.IO.FileInfo]$f) {
    $t = $mime[$f.Extension.ToLower()]
    if ($t) { return $t } else { return 'application/octet-stream' }
}

$items = foreach ($f in $files) {
    [ordered]@{ name = $f.Name; size = $f.Length; type = (Get-Mime $f) }
}
$itemsJson = if ($files.Count) { ConvertTo-Json -InputObject @($items) -Compress -Depth 3 } else { '[]' }
$mode = if ($receiveOnly) { 'receive' } else { 'send' }

$utf8 = New-Object System.Text.UTF8Encoding($false)
$phoneHtml = [IO.File]::ReadAllText((Join-Path $here 'phone.html'), $utf8).
    Replace('__ITEMS__', $itemsJson).Replace('__MODE__', $mode)
$pcHtml = [IO.File]::ReadAllText((Join-Path $here 'pc.html'), $utf8).
    Replace('__URL__', $phoneUrl).Replace('__ITEMS__', $itemsJson).Replace('__MODE__', $mode)

# ---- tiny HTTP server ----
try {
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $port)
    $listener.Start()
} catch {
    # port busy: an older window is probably still running, ask it to stop and retry
    try { Invoke-WebRequest "http://127.0.0.1:$port/stop" -UseBasicParsing -TimeoutSec 2 | Out-Null } catch {}
    Start-Sleep -Milliseconds 800
    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $port)
    $listener.Start()
}

Start-Process "http://127.0.0.1:$port/pc"

function Read-Head($stream) {
    # read request head byte by byte so the body stays in the stream
    $ms = New-Object System.IO.MemoryStream
    while ($ms.Length -lt 16384) {
        $b = $stream.ReadByte()
        if ($b -lt 0) { break }
        $ms.WriteByte([byte]$b)
        $n = $ms.Length
        if ($n -ge 4) {
            $buf = $ms.GetBuffer()
            if ($buf[$n-4] -eq 13 -and $buf[$n-3] -eq 10 -and $buf[$n-2] -eq 13 -and $buf[$n-1] -eq 10) { break }
        }
    }
    return [Text.Encoding]::ASCII.GetString($ms.ToArray())
}

function Send-Response($stream, [int]$code, [string]$status, [string]$type, [byte[]]$body, [string]$extra = '') {
    $head = "HTTP/1.1 $code $status`r`nContent-Type: $type`r`nContent-Length: $($body.Length)`r`nCache-Control: no-store`r`nConnection: close`r`n$extra`r`n"
    $hb = [Text.Encoding]::ASCII.GetBytes($head)
    $stream.Write($hb, 0, $hb.Length)
    if ($body.Length) { $stream.Write($body, 0, $body.Length) }
}

function Send-Text($stream, [int]$code, [string]$type, [string]$text) {
    $status = @{ 200 = 'OK'; 400 = 'Bad Request'; 404 = 'Not Found'; 500 = 'Server Error' }[$code]
    Send-Response $stream $code $status $type $utf8.GetBytes($text)
}

function Send-File($stream, [System.IO.FileInfo]$file, [string]$type, [string]$range, [bool]$download) {
    $len = $file.Length
    $start = 0; $end = $len - 1; $code = 200; $status = 'OK'; $extra = "Accept-Ranges: bytes`r`n"
    if ($range -match 'bytes=(\d*)-(\d*)') {
        if ($matches[1] -ne '') { $start = [int64]$matches[1]; if ($matches[2] -ne '') { $end = [Math]::Min([int64]$matches[2], $len - 1) } }
        elseif ($matches[2] -ne '') { $start = [Math]::Max(0, $len - [int64]$matches[2]) }
        $code = 206; $status = 'Partial Content'
        $extra += "Content-Range: bytes $start-$end/$len`r`n"
    }
    if ($download) {
        $enc = [Uri]::EscapeDataString($file.Name)
        $extra += "Content-Disposition: attachment; filename*=UTF-8''$enc`r`n"
    }
    $count = $end - $start + 1
    $head = "HTTP/1.1 $code $status`r`nContent-Type: $type`r`nContent-Length: $count`r`nConnection: close`r`n$extra`r`n"
    $hb = [Text.Encoding]::ASCII.GetBytes($head)
    $stream.Write($hb, 0, $hb.Length)
    $fs = [IO.File]::OpenRead($file.FullName)
    try {
        $null = $fs.Seek($start, 'Begin')
        $buf = New-Object byte[] 262144
        $left = $count
        while ($left -gt 0) {
            $n = $fs.Read($buf, 0, [int][Math]::Min($buf.Length, $left))
            if ($n -le 0) { break }
            $stream.Write($buf, 0, $n)
            $left -= $n
        }
    } finally { $fs.Dispose() }
}

function Get-FreePath([string]$dir, [string]$name) {
    $bad = [IO.Path]::GetInvalidFileNameChars()
    $clean = -join ([IO.Path]::GetFileName($name).ToCharArray() | ForEach-Object { if ($bad -contains $_) { '_' } else { $_ } })
    if (-not $clean.Trim('. ')) { $clean = 'photo.jpg' }
    $base = [IO.Path]::GetFileNameWithoutExtension($clean)
    $ext = [IO.Path]::GetExtension($clean)
    $target = Join-Path $dir $clean
    $i = 1
    while ((Test-Path -LiteralPath $target) -or (Test-Path -LiteralPath "$target.part")) {
        $target = Join-Path $dir "$base ($i)$ext"
        $i++
    }
    return $target
}

function Receive-Upload($stream, [int64]$len, [string]$name, [int64]$mtime) {
    if ($len -le 0) { return $null }
    New-Item -ItemType Directory -Force -Path $saveDir | Out-Null
    $target = Get-FreePath $saveDir $name
    $tmp = "$target.part"
    $fs = [IO.File]::Create($tmp)
    $got = 0
    try {
        $buf = New-Object byte[] 262144
        while ($got -lt $len) {
            $n = $stream.Read($buf, 0, [int][Math]::Min($buf.Length, $len - $got))
            if ($n -le 0) { break }
            $fs.Write($buf, 0, $n)
            $got += $n
        }
    } finally { $fs.Dispose() }
    if ($got -ne $len) { Remove-Item -LiteralPath $tmp -Force; return $null }
    Move-Item -LiteralPath $tmp -Destination $target
    if ($mtime -gt 0) {
        try {
            $dt = [DateTimeOffset]::FromUnixTimeMilliseconds($mtime).LocalDateTime
            $fi = Get-Item -LiteralPath $target
            $fi.LastWriteTime = $dt; $fi.CreationTime = $dt
        } catch {}
    }
    return (Split-Path -Leaf $target)
}

function Get-QueryValue([string]$query, [string]$key) {
    if ($query -match "(^|&)$key=([^&]*)") { return [Uri]::UnescapeDataString($matches[2].Replace('+', ' ')) }
    return ''
}

$received = New-Object System.Collections.Generic.List[string]
$lastHit = Get-Date
$running = $true
while ($running) {
    if (-not $listener.Pending()) {
        if (((Get-Date) - $lastHit).TotalMinutes -gt $idleMinutes) { break }
        Start-Sleep -Milliseconds 50
        continue
    }
    $client = $listener.AcceptTcpClient()
    $lastHit = Get-Date
    try {
        $client.ReceiveTimeout = 30000
        $client.SendTimeout = 30000
        $stream = $client.GetStream()
        $head = Read-Head $stream
        $lines = $head -split "`r`n"
        $parts = $lines[0] -split ' '
        if ($parts.Count -lt 2) { continue }
        $method = $parts[0]
        $url = $parts[1] -split '\?', 2
        $path = $url[0]
        $query = if ($url.Count -gt 1) { $url[1] } else { '' }
        $range = ''; $contentLength = 0
        foreach ($l in $lines) {
            if ($l -match '^Range:\s*(.+)$') { $range = $matches[1] }
            elseif ($l -match '^Content-Length:\s*(\d+)') { $contentLength = [int64]$matches[1] }
        }
        $isLocal = [System.Net.IPAddress]::IsLoopback($client.Client.RemoteEndPoint.Address)
        $html = 'text/html; charset=utf-8'
        $json = 'application/json; charset=utf-8'

        if ($isLocal -and $path -eq '/pc') {
            Send-Text $stream 200 $html $pcHtml
        } elseif ($isLocal -and $path -eq '/stop') {
            Send-Text $stream 200 'text/plain' 'ok'
            $running = $false
        } elseif ($isLocal -and $path -eq '/status') {
            $st = [ordered]@{ received = @($received); dir = $saveDir }
            Send-Text $stream 200 $json (ConvertTo-Json -InputObject $st -Compress)
        } elseif ($isLocal -and $path -eq '/open') {
            New-Item -ItemType Directory -Force -Path $saveDir | Out-Null
            Start-Process explorer.exe "`"$saveDir`""
            Send-Text $stream 200 'text/plain' 'ok'
        } elseif ($path -eq "/$token") {
            Send-Response $stream 302 'Found' 'text/plain' ([byte[]]@()) "Location: /$token/`r`n"
        } elseif ($path -eq "/$token/") {
            Send-Text $stream 200 $html $phoneHtml
        } elseif ($method -eq 'POST' -and $path -eq "/$token/up") {
            $name = Get-QueryValue $query 'name'
            $t = Get-QueryValue $query 't'
            $mt = 0; [void][int64]::TryParse($t, [ref]$mt)
            $saved = Receive-Upload $stream $contentLength $name $mt
            if ($saved) {
                $received.Add($saved)
                Send-Text $stream 200 $json (ConvertTo-Json -InputObject @{ saved = $saved } -Compress)
            } else {
                Send-Text $stream 400 'text/plain' 'upload failed'
            }
        } elseif ($path -match "^/$token/(f|d)/(\d+)$") {
            $idx = [int]$matches[2]
            if ($idx -lt $files.Count) {
                $f = $files[$idx]
                Send-File $stream $f (Get-Mime $f) $range ($matches[1] -eq 'd')
            } else {
                Send-Text $stream 404 'text/plain' 'not found'
            }
        } else {
            Send-Text $stream 404 'text/plain' 'not found'
        }
    } catch {
        # client went away mid-transfer: ignore
    } finally {
        $client.Close()
    }
}
$listener.Stop()
