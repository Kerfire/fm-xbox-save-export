<#
  Privacy check for the files staged in git. Run by the pre-commit hook; can also be run by hand.
  Blocks the commit if a staged file:
    - is a save / binary / large file
    - contains a Windows user path, an e-mail address or an Xbox user ID
    - contains any text listed in .git/info/private-patterns.txt (one per line, never committed)
#>
$ErrorActionPreference = 'Stop'
$root = git rev-parse --show-toplevel
$files = @(git diff --cached --name-only --diff-filter=ACMR)
$private = Join-Path $root '.git/info/private-patterns.txt'
$patterns = @(if (Test-Path $private) { Get-Content $private | Where-Object { $_.Trim() -and -not $_.StartsWith('#') } })

$generic = @(
    @{ Why = 'Windows user path'; Rx = '(?i)[a-z]:[\\/]+users[\\/]+(?!public\b)[^\\/<>"\s$%]+' },
    @{ Why = 'e-mail address';    Rx = '(?i)\b[a-z0-9._%+-]+@(?!users\.noreply\.github\.com|anthropic\.com)[a-z0-9.-]+\.[a-z]{2,}\b' },
    @{ Why = 'Xbox user ID';      Rx = '\b000[0-9A-F]{13}\b' }
)
$problems = @()
foreach ($f in $files) {
    $path = Join-Path $root $f
    if ($f -match '(?i)\.(fm|tmp|log|zip|rar|7z|exe|dll)$' -or $f -match '(?i)(^|/)(wgs|containers\.index|container\.\d+)') { $problems += "$f : file type not allowed"; continue }
    if ((Get-Item -LiteralPath $path).Length -gt 200KB) { $problems += "$f : larger than 200 KB"; continue }
    $text = git show ":$f" | Out-String
    foreach ($g in $generic) { foreach ($m in [regex]::Matches($text, $g.Rx)) { $problems += "$f : $($g.Why) -> $($m.Value)" } }
    foreach ($p in $patterns) { if ($text.IndexOf($p, [StringComparison]::OrdinalIgnoreCase) -ge 0) { $problems += "$f : private text (line from private-patterns.txt)" } }
}
if ($problems) {
    Write-Host 'COMMIT BLOCKED - private or unwanted content found:' -ForegroundColor Red
    $problems | Select-Object -Unique | ForEach-Object { Write-Host "  $_" -ForegroundColor Red }
    exit 1
}
Write-Host "Privacy check OK ($($files.Count) files)." -ForegroundColor Green
