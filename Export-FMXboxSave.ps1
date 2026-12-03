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
$KnownIndexVersion = 14   # containers.index format version this tool was tested with

$es = [Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'es'
function T([string]$en, [string]$sp) { if ($es) { $sp } else { $en } }

function Stop-Script([string]$msg, [string]$color = 'Red', [int]$code = 1) {
    if ($msg) { Write-Host $msg -ForegroundColor $color }
    if ($Pause) { Read-Host (T 'Press Enter to close' 'Pulsa Enter para cerrar') | Out-Null }
    exit $code
}

function Format-Ago([datetime]$when) {
    $m = [math]::Max(0, [math]::Round(((Get-Date) - $when).TotalMinutes))
    if ($m -lt 60) { return (T "$m min ago" "hace $m min") }
    $h = [math]::Round($m / 60)
    if ($h -lt 48) { return (T "$h h ago" "hace $h h") }
    $d = [math]::Round($h / 24)
    return (T "$d days ago" "hace $d días")
}

Write-Host "FM Xbox Save Export v$Version" -ForegroundColor Cyan

# --- Optional update check (notifies only, never downloads anything) -------------------------
if (-not $NoUpdateCheck) {
    $rel = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $rel = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest" -TimeoutSec 5 `
               -Headers @{ 'User-Agent' = 'fm-xbox-save-export' }
    } catch { }  # offline or GitHub unavailable: not important
    if ($rel -and -not $rel.prerelease -and "$($rel.tag_name)" -match '^v?(\d+\.\d+(?:\.\d+){0,2})$' -and
        [version]$Matches[1] -gt [version]$Version) {
        $newest = $Matches[1]
        $page = "https://github.com/$Repo/releases/latest"   # fixed URL, never one taken from the response
        Write-Host (T "A new version is available: v$newest (you have v$Version)" "Hay una versión nueva: v$newest (tienes la v$Version)") -ForegroundColor Yellow
        Write-Host "  $page"
        if (-not $Latest -and (Read-Host (T 'Open the download page? (y/n)' '¿Abrir la página de descarga? (s/n)')) -match '^[ysYS]') {
            try { Start-Process $page } catch { Write-Host (T 'Could not open the browser. Copy the link above.' 'No se pudo abrir el navegador. Copia el enlace de arriba.') -ForegroundColor Yellow }
        }
    }
}

# --- Xbox index readers (every read is bounds-checked; corrupt files throw a clear error) -----
# containers.index: list of saves (display name, folder GUID, last modified, total size)
function Read-ContainersIndex([string]$path) {
    $b = [IO.File]::ReadAllBytes($path); $s = @{ p = 0 }
    function Need([int64]$len) { if ($s.p + $len -gt $b.Length) { throw 'truncated file' } }
    function U32 { Need 4; $v = [BitConverter]::ToUInt32($b, $s.p); $s.p += 4; $v }
    function U64 { Need 8; $v = [BitConverter]::ToUInt64($b, $s.p); $s.p += 8; $v }
    function Str {
        $len = U32; if ($len -gt 4096) { throw 'invalid text length' }; Need ($len * 2)
        $v = [Text.Encoding]::Unicode.GetString($b, $s.p, $len * 2); $s.p += $len * 2; $v
    }
    function Gid { Need 16; $v = (New-Object Guid (, [byte[]]$b[$s.p..($s.p + 15)])).ToString('N').ToUpper(); $s.p += 16; $v }

    $version = U32; $count = U32
    if ($count -gt 100000) { throw 'invalid entry count' }
    $null = U32; $null = Str; $null = U64; $null = U32; $null = Str; $null = U64
    $list = New-Object System.Collections.Generic.List[object]
    for ($i = 0; $i -lt $count; $i++) {
        $null = Str; $name = Str; $null = Str; Need 1; $s.p += 1; $null = U32
        $guid = Gid; $fileTime = U64; $null = U64; $size = U64
        $modified = try { [DateTime]::FromFileTime([int64]$fileTime) } catch { [DateTime]::MinValue }
        $list.Add([pscustomobject]@{
            Name = $name; Folder = Join-Path (Split-Path $path) $guid; Modified = $modified
            Size = [int64]$size; Index = $path; IndexVersion = $version })
    }
    $list   # nothing is returned unless the whole file was read without errors
}

# container.N: maps blob names ("0", "1", ..., "metadata") to blob files.
# Returns the numbered data blobs in order, their total size and the size of all blobs.
function Get-Blobs([string]$folder) {
    $cf = Get-ChildItem -LiteralPath $folder -Force | Where-Object { $_.Name -match '^container\.\d+$' } |
          Sort-Object { [int64]$_.Name.Split('.')[1] } -Descending | Select-Object -First 1
    if (-not $cf) { throw (T 'the save has no container file' 'la partida no tiene archivo container') }
    $b = [IO.File]::ReadAllBytes($cf.FullName)
    if ($b.Length -lt 8) { throw (T 'the container file is truncated' 'el archivo container está incompleto') }
    $n = [BitConverter]::ToUInt32($b, 4)
    if ($n -gt 10000 -or $b.Length -lt 8 + [int64]$n * 160) { throw (T 'the container file is truncated' 'el archivo container está incompleto') }
    $data = @{}; $total = [int64]0
    for ($i = 0; $i -lt $n; $i++) {
        $o = 8 + $i * 160
        $name = [Text.Encoding]::Unicode.GetString($b, $o, 128).TrimEnd([char]0)
        $guid = (New-Object Guid (, [byte[]]$b[($o + 128)..($o + 143)])).ToString('N').ToUpper()
        $file = Join-Path $folder $guid
        if (-not (Test-Path -LiteralPath $file)) { throw (T 'Xbox is still writing this save (a data blob is missing)' 'Xbox todavía está escribiendo esta partida (falta un trozo)') }
        $len = (Get-Item -LiteralPath $file -Force).Length
        $total += $len
        if ($name -match '^\d+$') { $data[[int]$name] = [pscustomobject]@{ Path = $file; Length = $len } }
    }
    if ($data.Count -eq 0) { throw (T 'the save has no data blobs' 'la partida no tiene trozos de datos') }
    for ($i = 0; $i -lt $data.Count; $i++) {
        if (-not $data.ContainsKey($i)) { throw (T "data blob $i is missing" "falta el trozo $i") }
    }
    $ordered = @(0..($data.Count - 1) | ForEach-Object { $data[$_] })
    [pscustomobject]@{
        Container = $cf.Name
        Paths     = @($ordered | ForEach-Object { $_.Path })
        DataSize  = [int64]($ordered | Measure-Object Length -Sum).Sum
        TotalSize = $total
    }
}

# --- 1. The game must be closed ---------------------------------------------------------------
if (Get-Process fm -ErrorAction SilentlyContinue) {
    Stop-Script (T 'Football Manager is running. Save your game, close FM and run this again.' 'Football Manager está abierto. Guarda la partida, cierra FM y vuelve a ejecutar esto.')
}

# --- 2. Find installed Xbox versions of FM ----------------------------------------------------
$wgsRoots = @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'SportsInteractive.FootballManager*' -ErrorAction SilentlyContinue |
    ForEach-Object {
        $wgs = Join-Path $_.FullName 'SystemAppData\wgs'
        if (Test-Path -LiteralPath $wgs) {
            # FootballManager27_... -> FM27, FootballManager2024_... -> FM24
            $game = if ($_.Name -match 'FootballManager\D*\d*(\d{2})_') { "FM$($Matches[1])" } else { 'FM' }
            [pscustomobject]@{ Game = $game; Path = $wgs }
        }
    })
if (-not $wgsRoots) {
    Stop-Script (T 'No Xbox / Game Pass version of Football Manager with saves was found for this Windows user.' 'No encontré partidas de la versión Xbox / Game Pass de Football Manager para este usuario de Windows.')
}

# --- 3. Wait until Xbox has finished syncing (max 5 min) --------------------------------------
# Done when nothing was written in the last 30 s, or when nothing changed while we watched for 30 s
# (the second rule covers files with a future timestamp after a clock change).
$deadline = (Get-Date).AddMinutes(5); $prevSig = $null; $stable = 0; $waited = $false
while ($true) {
    $files = @($wgsRoots | ForEach-Object { Get-ChildItem -LiteralPath $_.Path -Recurse -File -Force -ErrorAction SilentlyContinue })
    $last = ($files | Measure-Object LastWriteTime -Maximum).Maximum
    $sig = '{0}|{1}|{2}' -f $files.Count, ($files | Measure-Object Length -Sum).Sum, $(if ($last) { $last.Ticks })
    if ($sig -eq $prevSig) { $stable += 10 } else { $stable = 0 }
    $prevSig = $sig
    $age = if ($last) { ((Get-Date) - $last).TotalSeconds } else { 999 }
    if ($age -ge 30 -or $stable -ge 30) { break }
    if ((Get-Date) -gt $deadline) {
        Stop-Script (T 'Xbox has been writing the saves for 5 minutes. Wait a bit and try again.' 'Xbox lleva 5 minutos escribiendo las partidas. Espera un poco y vuelve a intentarlo.')
    }
    if (-not $waited) { Write-Host (T 'Xbox is still syncing your saves, waiting...' 'Xbox está sincronizando las partidas, esperando...') -ForegroundColor Yellow; $waited = $true }
    Start-Sleep -Seconds 10
}

# --- 4. List saves and choose one -------------------------------------------------------------
$allSaves = foreach ($root in $wgsRoots) {
    Get-ChildItem -LiteralPath $root.Path -Directory -Force | ForEach-Object {
        $idx = Join-Path $_.FullName 'containers.index'
        if (Test-Path -LiteralPath $idx) {
            try {
                $entries = @(Read-ContainersIndex $idx)
                if ($entries.Count -and $entries[0].IndexVersion -ne $KnownIndexVersion) {
                    Write-Host (T "Warning: $($root.Game) uses an untested Xbox save format (version $($entries[0].IndexVersion)). The export will be verified, but it may fail." "Aviso: $($root.Game) usa un formato de Xbox no probado (versión $($entries[0].IndexVersion)). La exportación se verificará, pero podría fallar.") -ForegroundColor Yellow
                }
                $entries | ForEach-Object { $_ | Add-Member -NotePropertyName Game -NotePropertyValue $root.Game -PassThru }
            } catch {
                Write-Host (T "Warning: could not read a $($root.Game) save list ($($_.Exception.Message)). Some saves may be missing; the Xbox format may have changed." "Aviso: no se pudo leer una lista de partidas de $($root.Game) ($($_.Exception.Message)). Puede que falten partidas; quizá cambió el formato de Xbox.") -ForegroundColor Yellow
            }
        }
    }
}
$saves = @($allSaves | Where-Object { $_.Name -ne 'profiles' -and $_.Size -gt 0 -and (Test-Path -LiteralPath $_.Folder) } |
           Sort-Object Modified -Descending)
if (-not $saves) { Stop-Script (T 'No Football Manager saves were found.' 'No encontré ninguna partida de Football Manager.') }

if ($Latest -or $saves.Count -eq 1) {
    $save = $saves[0]
} else {
    Write-Host ''
    for ($i = 0; $i -lt $saves.Count; $i++) {
        $s = $saves[$i]
        Write-Host ('  [{0}] {1}  {2,-40} {3,-16} {4,7:N1} MB' -f ($i + 1), $s.Game, $s.Name, (Format-Ago $s.Modified), ($s.Size / 1MB))
    }
    Write-Host ''
    $answer = Read-Host (T 'Number of the save to export (Enter = 1, q = quit)' 'Número de la partida a exportar (Enter = 1, q = salir)')
    if ($answer -match '^[qQ]') { Stop-Script '' 'Gray' 0 }
    if (-not $answer) { $answer = '1' }
    if ($answer -notmatch '^\d+$' -or [int]$answer -lt 1 -or [int]$answer -gt $saves.Count) {
        Stop-Script (T 'Invalid number.' 'Número no válido.')
    }
    $save = $saves[[int]$answer - 1]
}
Write-Host (T "Exporting: $($save.Game) - $($save.Name) (saved $(Format-Ago $save.Modified))" "Exportando: $($save.Game) - $($save.Name) (guardada $(Format-Ago $save.Modified))") -ForegroundColor Cyan

# --- 5. Output folder, file name and free space -----------------------------------------------
try {
    # FullName is absolute, resolved the same way PowerShell resolves relative paths
    $OutputDir = (New-Item -ItemType Directory -Force -Path $OutputDir -ErrorAction Stop).FullName
} catch {
    Stop-Script (T "Cannot create the output folder: $OutputDir ($($_.Exception.Message))" "No se puede crear la carpeta de salida: $OutputDir ($($_.Exception.Message))")
}
# The game prefix keeps FM24 / FM27 saves with the same name apart (and can never be a reserved
# Windows name such as CON or NUL). Invalid and control characters become '_'.
$bad = '[' + [regex]::Escape(-join [IO.Path]::GetInvalidFileNameChars()) + ']'
$fileName = ("$($save.Game) - $($save.Name)" -replace $bad, '_').Trim(' ', '.')
$maxName = 240 - $OutputDir.Length - '\.fm.tmp'.Length           # stay below the 260-character path limit
if ($maxName -lt 20) { Stop-Script (T 'The output folder path is too long. Use -OutputDir with a shorter path.' 'La ruta de la carpeta de salida es demasiado larga. Usa -OutputDir con una ruta más corta.') }
if ($fileName.Length -gt $maxName) { $fileName = $fileName.Substring(0, $maxName).Trim(' ', '.') }
$target = Join-Path $OutputDir "$fileName.fm"
$tmp = "$target.tmp"

$root = [IO.Path]::GetPathRoot($OutputDir)
if ($root -match '^[A-Za-z]:\\$') {                                 # network paths (\\server\share) are not checked
    $need = $save.Size + 50MB
    if (([IO.DriveInfo]$root).AvailableFreeSpace -lt $need) {
        Stop-Script (T ('Not enough free space on {0} (need about {1:N0} MB).' -f $root, ($need / 1MB)) ('No hay espacio suficiente en {0} (hacen falta unos {1:N0} MB).' -f $root, ($need / 1MB)))
    }
}

# --- 6. Copy, verify and replace (up to 3 attempts) -------------------------------------------
$ok = $false
for ($attempt = 1; $attempt -le 3 -and -not $ok; $attempt++) {
    try {
        $before = Get-Blobs $save.Folder
        $fs = [IO.File]::Create($tmp)
        try {
            foreach ($blob in $before.Paths) { $in = [IO.File]::OpenRead($blob); try { $in.CopyTo($fs) } finally { $in.Close() } }
        } finally { $fs.Close() }

        $after = Get-Blobs $save.Folder
        if ($before.Container -ne $after.Container -or ($before.Paths -join '|') -ne ($after.Paths -join '|')) {
            throw (T 'Xbox changed the save while it was being copied' 'Xbox cambió la partida mientras se copiaba')
        }
        if ((Get-Item -LiteralPath $tmp).Length -ne $after.DataSize) { throw (T 'the copy is incomplete' 'la copia está incompleta') }
        # The Xbox index stores the exact total of all blobs (data + metadata). Re-read it in case
        # Xbox updated this save while the list was on screen.
        $current = @(Read-ContainersIndex $save.Index) | Where-Object { $_.Folder -eq $save.Folder } | Select-Object -First 1
        if (-not $current -or $current.Size -ne $after.TotalSize) { throw (T 'the copy does not match the Xbox index' 'la copia no coincide con el índice de Xbox') }
        $head = New-Object byte[] 5
        $r = [IO.File]::OpenRead($tmp); try { $null = $r.Read($head, 0, 5) } finally { $r.Close() }
        if ([Text.Encoding]::ASCII.GetString($head, 2, 3) -ne 'fmf') { throw (T 'the data is not a Football Manager save' 'los datos no son una partida de Football Manager') }

        Move-Item -LiteralPath $tmp -Destination $target -Force -ErrorAction Stop
        $ok = $true
    } catch {
        Write-Host (T "  Attempt $attempt failed: $($_.Exception.Message)" "  Intento $attempt fallido: $($_.Exception.Message)") -ForegroundColor Yellow
        Remove-Item -LiteralPath $tmp -ErrorAction SilentlyContinue
        if ($attempt -lt 3) { Start-Sleep -Seconds 10 }
    }
}
if (-not $ok) {
    Stop-Script (T 'The save could not be exported. Any previous export is untouched. Wait a minute and try again; if it keeps failing, close any program that may have the .fm file open.' 'No se pudo exportar la partida. La exportación anterior (si existía) sigue intacta. Espera un minuto y vuelve a intentarlo; si sigue fallando, cierra cualquier programa que tenga abierto el archivo .fm.')
}

Write-Host ''
$mb = (Get-Item -LiteralPath $target).Length / 1MB
Write-Host (T ('DONE: {0} ({1:N1} MB, verified)' -f $target, $mb) ('LISTO: {0} ({1:N1} MB, verificada)' -f $target, $mb)) -ForegroundColor Green
Stop-Script '' 'Gray' 0
