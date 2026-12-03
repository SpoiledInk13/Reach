#Requires -Version 5.1
<#
.SYNOPSIS
    Holds what the project's analyzers find -- code smells, duplication, complexity -- to a baseline that only
    shrinks.

.DESCRIPTION
    A detector that only reports is read for a while and then not at all: one project ran SonarQube's C# rules
    for months as an advisor, tuned the report carefully, and finished with as many findings as it started,
    because nothing made a new one cost anything. So the findings are counted per file and rule and held to a
    committed list. A count past its line fails, a file and rule the list does not hold may hold none, and a
    count below its line fails until -Lower writes it, so a finding fixed cannot come back unnoticed: the list
    may fall and never rise -- the shape the source caps take, for the same reason.

    The analyzers are the project's, chosen at adoption: Roslyn analyzers for C#, ESLint for JavaScript and
    TypeScript, ruff for Python, a clone detector for duplication. Nearly every one writes SARIF, and this reads
    nothing else, so it is the same comparator whatever the language. The tier that runs them writes SARIF into
    the folder `findings.sarif` names and then runs this; a stale folder is the tier's to clear first, since a
    file left from an earlier run would be counted as if it were found today.

    A finding is fixed by moving a responsibility into a named pattern, never by a suppression comment, so a
    suppressed result is counted as found: skipped, a suppression comment would be the one fix that passes. A
    rule wrong for the codebase is silenced in the analyzer's own configuration, for the whole of it, with its
    reason, and a rule silenced there emits no result at all.

    `findings`: { "sarif": "artifacts/sarif", "baseline": "Scripts/findings-baseline.txt", "skip": ["/Generated/"] }

.PARAMETER Seed
    Write the baseline from these findings. Refused when one exists: it is seeded once, at adoption.

.PARAMETER From
    With -Seed: the working trees to seed from, comma-separated -- the integration branch's and every lane's,
    each having run the tier into its own `sarif` folder. The baseline keeps the most each file and rule stood at in any of
    them, so no lane's held work fails the day it arrives. Without it, this tree alone.

.PARAMETER Lower
    Write every count that fell, deleting what reached zero. Never raises one. A file this tree does not hold
    keeps its line: it is a lane's, not yet landed.

.PARAMETER Root
    The repository. Defaults to the git root of the current directory.

    Exit 0 pass, 1 fail, 2 refused or nothing to read.
#>
[CmdletBinding()]
param([switch]$Seed, [switch]$Lower, [string[]]$From, [string]$Root)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

$RepoRoot = Resolve-RepoRoot $Root
if (-not $RepoRoot) { Write-Host 'REFUSED: not a git repository.' -ForegroundColor Red; exit 2 }
$Process = Read-ProcessConfig $RepoRoot
$config = Get-Field $Process 'findings' $null
if (-not $config) {
    Write-Host 'REFUSED: process.json declares no `findings`. /reach:adopt sets one: { sarif, baseline }.' -ForegroundColor Red
    exit 2
}
$sarifRel = [string](Get-Field $config 'sarif' '')
$baselineRel = [string](Get-Field $config 'baseline' '')
$skips = New-Object System.Collections.Generic.List[string]
foreach ($k in (ConvertTo-Array (Get-Field $config 'skip' @()))) { $skips.Add([string]$k) | Out-Null }
if (-not $sarifRel -or -not $baselineRel) {
    Write-Host 'REFUSED: `findings` needs both `sarif` (the folder the analyzers write) and `baseline` (the list).' -ForegroundColor Red
    exit 2
}
$baselinePath = Join-Path $RepoRoot $baselineRel

if ($From -and -not $Seed) {
    Write-Host 'REFUSED: -From names the trees a seed reads. A check reads this tree alone.' -ForegroundColor Red
    exit 2
}
$trees = @($RepoRoot)
if ($From) {
    $trees = @()
    # Comma-separated, since an array does not survive -File or the shim's pass-through as one.
    foreach ($t in @($From | ForEach-Object { $_ -split ',' } | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })) {
        if (-not (Test-Path -LiteralPath $t -PathType Container)) {
            Write-Host ("REFUSED: -From {0} is not a directory." -f $t) -ForegroundColor Red
            exit 2
        }
        $trees += (Resolve-Path -LiteralPath $t).Path
    }
}

function Get-Relative([string]$Uri, [string]$RootUri) {
    # SARIF names a file by an absolute URI, or by one relative to the tree the analyzers ran in; anything
    # outside that tree is not the project's.
    $u = $Uri
    if ($u -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*:') {
        return [System.Uri]::UnescapeDataString($u).Replace('\', '/').TrimStart('/')
    }
    if (-not $u.StartsWith($RootUri, [System.StringComparison]::OrdinalIgnoreCase)) { return $null }
    return [System.Uri]::UnescapeDataString($u.Substring($RootUri.Length)).Replace('\', '/')
}

$sample = @{}
function Read-Findings([string]$Tree) {
    # One tree's findings per file and rule, summed over every SARIF file its tier wrote.
    $dir = Join-Path $Tree $sarifRel
    $files = @(if (Test-Path -LiteralPath $dir) { Get-ChildItem -LiteralPath $dir -Recurse -Filter *.sarif -File })
    if ($files.Count -eq 0) {
        # Nothing to read is not nothing found: a tier whose analyzers wrote nowhere would otherwise pass forever.
        $where = $sarifRel
        if ($Tree -ne $RepoRoot) { $where = $dir }
        Write-Host ("REFUSED: no .sarif under {0}. The tier runs the analyzers first, writing SARIF there." -f $where) -ForegroundColor Red
        exit 2
    }
    $rootUri = ([System.Uri]($Tree.TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar)).AbsoluteUri
    $counts = @{}
    foreach ($file in $files) {
        $doc = Read-TextUtf8 $file.FullName | ConvertFrom-Json
        foreach ($run in (ConvertTo-Array (Get-Field $doc 'runs' @()))) {
            foreach ($r in (ConvertTo-Array (Get-Field $run 'results' @()))) {
                if ((Get-Field $r 'level' '') -eq 'none') { continue }
                # A suppressed result is counted, whatever its `suppressions` say: a suppression comment is the one
                # fix this list refuses, and skipped it would be the one that passes.
                $locations = ConvertTo-Array (Get-Field $r 'locations' @())
                if ($locations.Count -eq 0) { continue }
                $artifact = Get-Field (Get-Field $locations[0] 'physicalLocation' $null) 'artifactLocation' $null
                $uri = [string](Get-Field $artifact 'uri' '')
                if (-not $uri) { continue }
                $rel = Get-Relative $uri $rootUri
                if (-not $rel) { continue }
                if (@($skips | Where-Object { $rel.Contains($_) }).Count -gt 0) { continue }
                $rule = [string](Get-Field $r 'ruleId' 'unnamed')
                $key = "$rule $rel"
                if ($counts.ContainsKey($key)) { $counts[$key]++ } else { $counts[$key] = 1 }
                if (-not $sample.ContainsKey($rule)) { $sample[$rule] = [string](Get-Field (Get-Field $r 'message' $null) 'text' '') }
            }
        }
    }
    return $counts
}

# Over several trees, the most each file and rule stood at in any of them: summed, a finding every lane
# carries would count once per lane.
$found = @{}
foreach ($tree in $trees) {
    $counts = Read-Findings $tree
    foreach ($k in $counts.Keys) {
        if (-not $found.ContainsKey($k) -or $counts[$k] -gt $found[$k]) { $found[$k] = $counts[$k] }
    }
}
$total = 0; foreach ($v in $found.Values) { $total += $v }

$header = @(
    '# What the analyzers found per file and rule when detection was switched on, read by `reach.ps1 findings`.',
    '# A count may fall and may never rise, and a file and rule not listed may hold none: a finding is fixed by moving',
    '# a responsibility into a named pattern, never by a suppression comment. -Lower writes what fell. Nothing is added.',
    '# <count> <rule> <path>'
)
function Write-Baseline($Map) {
    $lines = @($Map.GetEnumerator() | Where-Object { $_.Value -gt 0 } |
        Sort-Object { $_.Key.Substring($_.Key.IndexOf(' ') + 1) }, { $_.Key } | ForEach-Object { "$($_.Value) $($_.Key)" })
    $dir = Split-Path -Parent $baselinePath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllLines($baselinePath, [string[]]($header + $lines), (New-Object System.Text.UTF8Encoding($false)))
}

if ($Seed) {
    if (Test-Path -LiteralPath $baselinePath) {
        Write-Host ("REFUSED: {0} exists, and a baseline is seeded once. It only shrinks." -f $baselineRel) -ForegroundColor Red
        exit 2
    }
    Write-Baseline $found
    $over = ''
    if ($trees.Count -gt 1) { $over = " (the most each stood at over $($trees.Count) trees)" }
    Write-Host ("SEEDED: {0} findings in {1} file-and-rule entries{2}, written to {3}" -f $total, $found.Count, $over, $baselineRel) -ForegroundColor Green
    exit 0
}

$listed = @{}
if (Test-Path -LiteralPath $baselinePath) {
    $n = 0
    foreach ($line in ((Read-TextUtf8 $baselinePath) -split "`r?`n")) {
        $n++
        if ($line -match '^\s*(#|$)') { continue }
        # Everything after the rule is the path, which may hold spaces: the seed writes it so.
        if ($line -notmatch '^\s*(\d+)\s+(\S+)\s+(\S.*?)\s*$') {
            Write-Host ("FAIL: {0}:{1} is not '<count> <rule> <path>': {2}" -f $baselineRel, $n, $line) -ForegroundColor Red
            exit 1
        }
        $listed["$($Matches[2]) $($Matches[3])"] = [int]$Matches[1]
    }
}

function Test-Held([string]$Key) { Test-Path -LiteralPath (Join-Path $RepoRoot $Key.Substring($Key.IndexOf(' ') + 1)) }

$over = New-Object System.Collections.Generic.List[string]
foreach ($k in $found.Keys) {
    $was = 0; if ($listed.ContainsKey($k)) { $was = $listed[$k] }
    if ($found[$k] -gt $was) {
        $rule = $k.Split(' ')[0]
        $over.Add(("  {0}: {1} {2}, listed at {3} -- {4}" -f $k.Substring($k.IndexOf(' ') + 1), $rule, $found[$k], $was, $sample[$rule])) | Out-Null
    }
}
$fell = @($listed.Keys | Where-Object { (Test-Held $_) -and ($(if ($found.ContainsKey($_)) { $found[$_] } else { 0 }) -lt $listed[$_]) })

if ($Lower) {
    $next = @{}
    foreach ($k in $listed.Keys) {
        $now = 0; if ($found.ContainsKey($k)) { $now = $found[$k] }
        if (Test-Held $k) { $next[$k] = [Math]::Min($listed[$k], $now) } else { $next[$k] = $listed[$k] }
    }
    Write-Baseline $next
    Write-Host ("LOWERED: {0} entries fell" -f $fell.Count) -ForegroundColor Green
}

$failed = $false
if ($over.Count -gt 0) {
    Write-Host ("FAIL: {0} file-and-rule counts past {1} ({2} findings)" -f $over.Count, $baselineRel, $total) -ForegroundColor Red
    $over | Sort-Object | ForEach-Object { Write-Host $_ }
    Write-Host '  A finding is fixed by moving a responsibility into a named pattern, never by a suppression comment.'
    $failed = $true
}
if ($fell.Count -gt 0 -and -not $Lower) {
    # A count left above what stands is room for a fixed finding to come back unnoticed.
    Write-Host ("FAIL: {0} file-and-rule counts fell below {1}. Run findings -Lower and commit what it writes: the list holds a count where it fell." -f $fell.Count, $baselineRel) -ForegroundColor Red
    $fell | Sort-Object | ForEach-Object {
        $now = 0; if ($found.ContainsKey($_)) { $now = $found[$_] }
        Write-Host ("  {0}: {1} {2}, listed at {3}" -f $_.Substring($_.IndexOf(' ') + 1), $_.Split(' ')[0], $now, $listed[$_])
    }
    $failed = $true
}
if ($failed) { exit 1 }
Write-Host ("PASS: {0} findings, none past {1}" -f $total, $baselineRel) -ForegroundColor Green
exit 0
