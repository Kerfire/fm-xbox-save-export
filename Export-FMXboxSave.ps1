<#
.SYNOPSIS
    Exports a Football Manager save from the Xbox app / PC Game Pass version to a regular .fm file.

.DESCRIPTION
    The Xbox / Game Pass version of Football Manager does not store saves as .fm files. It splits
    each save into numbered blobs inside the Xbox "wgs" folder. This script finds those saves,
    joins the blobs back into a single .fm file and verifies the result, so it can be opened by
    tools that expect a normal save (for example NG_Regens Manager).

    It only READS the game's files. Nothing in the game or in your saves is modified.
    The only network request is an optional check for a newer version on GitHub.

.PARAMETER OutputDir
    Folder where the .fm file is written. Default: <your user folder>\FM_Xbox_Exports

.PARAMETER Latest
    Export the most recently saved game without asking.

.PARAMETER NoUpdateCheck
    Do not check GitHub for a newer version.

.PARAMETER Pause
    Wait for Enter before closing (used by the .bat launcher).

.EXAMPLE
    .\Export-FMXboxSave.ps1
    Lists your saves and asks which one to export.

.EXAMPLE
    .\Export-FMXboxSave.ps1 -Latest -OutputDir D:\FM
#>
[CmdletBinding()]
param(
    [string]$OutputDir = (Join-Path $env:USERPROFILE 'FM_Xbox_Exports'),
    [switch]$Latest,
    [switch]$NoUpdateCheck,
    [switch]$Pause
)

$Version = '1.0.0'
$Repo    = 'Kerfire/fm-xbox-save-export'

$es = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'es'
function T([string]$en, [string]$sp) { if ($es) { $sp } else { $en } }

function Stop-Script([string]$msg, [string]$color = 'Red', [int]$code = 1) {
    if ($msg) { Write-Host $msg -ForegroundColor $color }
    if ($Pause) { Read-Host (T 'Press Enter to close' 'Pulsa Enter para cerrar') | Out-Null }
    exit $code
}

Write-Host "FM Xbox Save Export v$Version" -ForegroundColor Cyan

# --- Optional update check (notifies only, never downloads anything) -------------------------
if (-not $NoUpdateCheck -and $Repo -notlike '__*') {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -TimeoutSec 5 `
               -Headers @{ 'User-Agent' = 'fm-xbox-save-export' }
        $newest = [version](($rel.tag_name -replace '^v', '') -replace '[^\d\.].*$', '')
        if ($newest -gt [version]$Version) {
            Write-Host (T "A new version is available: v$newest (you have v$Version)" "Hay una version nueva: v$newest (tienes la v$Version)") -ForegroundColor Yellow
            $page = "https://github.com/$Repo/releases/latest"
            Write-Host "  $page"
            if (-not $Latest -and (Read-Host (T 'Open the download page? (y/n)' 'Abrir la pagina de descarga? (s/n)')) -match '^[ys]') {
                Start-Process $page
            }
        }
    } catch { }  # offline or GitHub unavailable: not important
}

# --- Xbox index readers ----------------------------------------------------------------------
# containers.index: list of saves (display name, folder GUID, last modified, total size)
function Read-ContainersIndex([string]$path) {
    $script:b = [IO.File]::ReadAllBytes($path); $script:p = 0
    function u32 { $v = [BitConverter]::ToUInt32($script:b, $script:p); $script:p += 4; $v }
    function u64 { $v = [BitConverter]::ToUInt64($script:b, $script:p); $script:p += 8; $v }
    function str { $n = u32; $s = [Text.Encoding]::Unicode.GetString($script:b, $script:p, $n * 2); $script:p += $n * 2; $s }
    $null = u32; $count = u32; $null = u32; $null = str; $null = u64; $null = u32; $null = str; $null = u64
    for ($i = 0; $i -lt $count; $i++) {
        $null = str; $name = str; $null = str; $script:p += 1; $null = u32
        $guid = (New-Object Guid (, [byte[]]$script:b[$script:p..($script:p + 15)])).ToString('N').ToUpper(); $script:p += 16
        $modified = [DateTime]::FromFileTime([int64](u64)); $null = u64; $size = u64
        [pscustomobject]@{ Name = $name; Folder = Join-Path (Split-Path $path) $guid; Modified = $modified; Size = [int64]$size }
    }
}

# container.N: maps blob names ("0", "1", ...) to blob files, returned in order
function Get-Blobs([string]$folder) {
    $cf = Get-ChildItem -LiteralPath $folder -Filter 'container.*' -Force |
          Sort-Object { [int]($_.Extension.TrimStart('.') -replace '\D', '0') } -Descending | Select-Object -First 1
    if (-not $cf) { return $null }
    $b = [IO.File]::ReadAllBytes($cf.FullName); $n = [BitConverter]::ToUInt32($b, 4); $map = @{}
    for ($i = 0; $i -lt $n; $i++) {
        $o = 8 + $i * 160
        $name = [Text.Encoding]::Unicode.GetString($b, $o, 128).TrimEnd([char]0)
        $guid = (New-Object Guid (, [byte[]]$b[($o + 128)..($o + 143)])).ToString('N').ToUpper()
        if ($name -match '^\d+$') { $map[[int]$name] = Join-Path $folder $guid }
    }
    $map.Keys | Sort-Object | ForEach-Object { $map[$_] }
}

# --- 1. The game must be closed ---------------------------------------------------------------
if (Get-Process fm -ErrorAction SilentlyContinue) {
    Stop-Script (T 'Football Manager is running. Save your game, close FM and run this again.' 'Football Manager esta abierto. Guarda la partida, cierra FM y vuelve a ejecutar esto.')
}

# --- 2. Find installed Xbox versions of FM ----------------------------------------------------
$wgsRoots = @(Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'SportsInteractive.FootballManager*' -ErrorAction SilentlyContinue |
    ForEach-Object {
        $wgs = Join-Path $_.FullName 'SystemAppData\wgs'
        if (Test-Path $wgs) {
            $game = if ($_.Name -match 'FootballManager\D*(\d{2})_') { "FM$($Matches[1])" } else { 'FM' }
            [pscustomobject]@{ Game = $game; Path = $wgs }
        }
    })
if (-not $wgsRoots) {
    Stop-Script (T 'No Xbox / Game Pass version of Football Manager with saves was found for this Windows user.' 'No encontre partidas de la version Xbox / Game Pass de Football Manager para este usuario de Windows.')
}

# --- 3. Wait until Xbox has finished syncing (nothing written for 30 s, max 5 min) -------------
$deadline = (Get-Date).AddMinutes(5)
while ($true) {
    $last = ($wgsRoots | ForEach-Object { Get-ChildItem $_.Path -Recurse -File -Force -ErrorAction SilentlyContinue } |
             Measure-Object LastWriteTime -Maximum).Maximum
    $quiet = if ($last) { ((Get-Date) - $last).TotalSeconds } else { 999 }
    if ($quiet -ge 30) { break }
    if ((Get-Date) -gt $deadline) {
        Stop-Script (T 'Xbox has been writing the saves for 5 minutes. Wait a bit and try again.' 'Xbox lleva 5 minutos escribiendo las partidas. Espera un poco y vuelve a intentarlo.')
    }
    Write-Host (T ('Xbox is still syncing your saves, waiting... ({0:N0} s)' -f (30 - $quiet)) ('Xbox esta sincronizando las partidas, esperando... ({0:N0} s)' -f (30 - $quiet))) -ForegroundColor Yellow
    Start-Sleep -Seconds 10
}

# --- 4. List saves and choose one -------------------------------------------------------------
$allSaves = foreach ($root in $wgsRoots) {
    Get-ChildItem $root.Path -Directory -Force | ForEach-Object {
        $idx = Join-Path $_.FullName 'containers.index'
        if (Test-Path $idx) {
            try { Read-ContainersIndex $idx | Add-Member -NotePropertyName Game -NotePropertyValue $root.Game -PassThru } catch { }
        }
    }
}
$saves = @($allSaves | Where-Object { $_.Name -ne 'profiles' -and $_.Size -gt 0 -and (Test-Path $_.Folder) } | Sort-Object Modified -Descending)
if (-not $saves) { Stop-Script (T 'No Football Manager saves were found.' 'No encontre ninguna partida de Football Manager.') }

if ($Latest -or $saves.Count -eq 1) {
    $save = $saves[0]
} else {
    Write-Host ''
    for ($i = 0; $i -lt $saves.Count; $i++) {
        $s = $saves[$i]
        Write-Host ('  [{0}] {1}  {2,-40} {3}  {4,7:N1} MB' -f ($i + 1), $s.Game, $s.Name, $s.Modified.ToString('g'), ($s.Size / 1MB))
    }
    Write-Host ''
    $answer = Read-Host (T 'Number of the save to export (Enter = 1, q = quit)' 'Numero de la partida a exportar (Enter = 1, q = salir)')
    if ($answer -match '^[qQ]') { Stop-Script '' 'Gray' 0 }
    if (-not $answer) { $answer = '1' }
    if ($answer -notmatch '^\d+$' -or [int]$answer -lt 1 -or [int]$answer -gt $saves.Count) {
        Stop-Script (T 'Invalid number.' 'Numero no valido.')
    }
    $save = $saves[[int]$answer - 1]
}
$ago = [math]::Round(((Get-Date) - $save.Modified).TotalMinutes)
Write-Host (T "Exporting: $($save.Game) - $($save.Name) (saved $ago min ago)" "Exportando: $($save.Game) - $($save.Name) (guardada hace $ago min)") -ForegroundColor Cyan

# --- 5. Free space check ----------------------------------------------------------------------
New-Item -ItemType Directory -Force $OutputDir | Out-Null
$drive = [IO.DriveInfo](Split-Path ([IO.Path]::GetFullPath($OutputDir)) -Qualifier)
if ($drive.AvailableFreeSpace -lt ($save.Size * 2)) {
    Stop-Script (T "Not enough free space on $($drive.Name) (need about $([math]::Round($save.Size * 2 / 1MB)) MB)." "No hay espacio suficiente en $($drive.Name) (hacen falta unos $([math]::Round($save.Size * 2 / 1MB)) MB).")
}

# --- 6. Copy and verify (up to 3 attempts) ----------------------------------------------------
$fileName = $save.Name -replace '[\\/:*?"<>|]', '_'
$target = Join-Path $OutputDir "$fileName.fm"
$tmp = "$target.tmp"
$ok = $false
for ($attempt = 1; $attempt -le 3 -and -not $ok; $attempt++) {
    try {
        $before = @(Get-Blobs $save.Folder)
        if (-not $before) { throw (T 'the save has no data blobs' 'la partida no tiene trozos de datos') }
        $fs = [IO.File]::Create($tmp)
        try {
            foreach ($blob in $before) { $in = [IO.File]::OpenRead($blob); try { $in.CopyTo($fs) } finally { $in.Close() } }
        } finally { $fs.Close() }
        $after = @(Get-Blobs $save.Folder)
        if (($before -join '|') -ne ($after -join '|')) { throw (T 'Xbox changed the save while it was being copied' 'Xbox cambio la partida mientras se copiaba') }
        $len = (Get-Item -LiteralPath $tmp).Length
        $sum = ($after | ForEach-Object { (Get-Item -LiteralPath $_ -Force).Length } | Measure-Object -Sum).Sum
        if ($len -ne $sum) { throw "size $len <> blobs $sum" }
        # the index total also counts a small 'metadata' blob (< 4 KB)
        if (($save.Size - $len) -lt 0 -or ($save.Size - $len) -gt 4096) { throw "size $len <> index $($save.Size)" }
        $head = New-Object byte[] 5; $r = [IO.File]::OpenRead($tmp); $null = $r.Read($head, 0, 5); $r.Close()
        if ([Text.Encoding]::ASCII.GetString($head, 2, 3) -ne 'fmf') { throw (T 'the data is not a Football Manager save' 'los datos no son una partida de Football Manager') }
        $ok = $true
    } catch {
        Write-Host (T "  Attempt $attempt failed: $($_.Exception.Message)" "  Intento $attempt fallido: $($_.Exception.Message)") -ForegroundColor Yellow
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        if ($attempt -lt 3) { Start-Sleep -Seconds 10 }
    }
}
if (-not $ok) {
    Stop-Script (T 'The save could not be exported. Any previous export is untouched. Wait a minute and try again.' 'No se pudo exportar la partida. La exportacion anterior (si existia) sigue intacta. Espera un minuto y reintenta.')
}
Move-Item -LiteralPath $tmp $target -Force

Write-Host ''
Write-Host (T "DONE: $target ($([math]::Round((Get-Item -LiteralPath $target).Length / 1MB, 1)) MB, verified)" "LISTO: $target ($([math]::Round((Get-Item -LiteralPath $target).Length / 1MB, 1)) MB, verificada)") -ForegroundColor Green
Stop-Script '' 'Gray' 0
