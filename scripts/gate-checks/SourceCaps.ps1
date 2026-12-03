<#
    A source file past the size the spine sets holds more than one responsibility, and a list of the
    files already past it only shrinks.

    The document caps bound the record; this bounds the code the same way and for the same reason:
    adding to a file is always cheaper than splitting one, so a file nothing holds grows until every
    unit edits it. Measured once: one boot method held every one of 106 startup steps in 4,829 lines,
    every builder edited it, and a unit was built, proven and never started, because admitting one
    meant remembering to edit that one file. 129 files stood past 600 lines the day a cap was set.

    So a cap is set in process.json's `source`, and the files already past it when it was set are
    listed at the length each stood at, so nobody's held work fails on the day the cap arrives. A
    listed file may shrink and may never grow, and its line moves with it: one shorter than its line
    fails until the line is lowered to it, one brought under the cap fails until its line is deleted,
    and one that no longer exists fails until its line goes. A line left high is room to grow back
    into unnoticed: a file split from 30 lines to 12 grew back to 30 and passed. The gate counts lines,
    and a path may hold spaces, since everything after the count is the path.
    Whether a split followed a responsibility into a named pattern -- an installer, a strategy
    registry, a record beside its owner, a rule chain, a value type -- rather than moving lines into a
    second file is review's to judge, and the build skill says which.

    `source`: { "dirs": ["src"], "extensions": [".cs"], "cap": 600, "list": "Scripts/oversize-files.txt",
                "skip": ["/Generated/"] } -- `skip` holds substrings of a relative path never held to it.
#>
function Test-SourceCaps {
    $source = Get-Field $Process 'source' $null
    if (-not $source) {
        Set-NotApplicable 'process.json declares no `source`, so no file is held to a size. /reach:adopt sets one.'
        return
    }
    $cap = [int](Get-Field $source 'cap' 0)
    if ($cap -le 0) {
        Add-Failure 'process.json `source` sets no cap -- 0 is the placeholder rather than a ceiling. Set it at adoption, and list the files already past it.'
        return
    }
    # foreach rather than a pipeline: ConvertTo-Array hands back one array, which a pipeline passes whole.
    $extensions = New-Object System.Collections.Generic.List[string]
    foreach ($e in (ConvertTo-Array (Get-Field $source 'extensions' @()))) { $extensions.Add(([string]$e).ToLowerInvariant()) | Out-Null }
    $skips = New-Object System.Collections.Generic.List[string]
    foreach ($k in (ConvertTo-Array (Get-Field $source 'skip' @()))) { $skips.Add([string]$k) | Out-Null }
    $listRel = [string](Get-Field $source 'list' '')

    $listed = @{}
    if ($listRel) {
        $listPath = Join-Path $RepoRoot $listRel
        if (Test-Path -LiteralPath $listPath) {
            $n = 0
            foreach ($line in ((Read-TextUtf8 $listPath) -split "`r?`n")) {
                $n++
                if ($line -match '^\s*(#|$)') { continue }
                if ($line -notmatch '^\s*(\d+)\s+(\S.*?)\s*$') {
                    Add-Failure ("{0}:{1} is not '<lines> <path>': {2}" -f $listRel, $n, $line)
                    continue
                }
                $listed[$Matches[2]] = [int]$Matches[1]
            }
        }
    }

    $checked = 0
    foreach ($dirRel in (ConvertTo-Array (Get-Field $source 'dirs' @()))) {
        $dir = Join-Path $RepoRoot ([string]$dirRel)
        if (-not (Test-Path -LiteralPath $dir)) {
            Add-Failure ("process.json `source` names {0}, which does not exist." -f $dirRel)
            continue
        }
        foreach ($file in (Get-ChildItem -LiteralPath $dir -Recurse -File)) {
            if ($extensions.Count -gt 0 -and -not $extensions.Contains($file.Extension.ToLowerInvariant())) { continue }
            $rel = $file.FullName.Substring($RepoRoot.Length).TrimStart('\', '/').Replace('\', '/')
            if (@($skips | Where-Object { $rel.Contains($_) }).Count -gt 0) { continue }
            $checked++
            $lines = Get-LineCount $file.FullName
            if ($listed.ContainsKey($rel)) {
                if ($lines -gt $listed[$rel]) {
                    Add-Failure ("{0} is {1} lines, past the {2} it is listed at. A listed file only shrinks: split a responsibility out of it into a named pattern to make room for what you are adding." -f $rel, $lines, $listed[$rel])
                }
                elseif ($lines -le $cap) {
                    Add-Failure ("{0} is {1} lines, under the cap of {2}, and still listed at {3}. Delete its line in {4}: listed, it could grow back past the cap unnoticed." -f $rel, $lines, $cap, $listed[$rel], $listRel)
                }
                elseif ($lines -lt $listed[$rel]) {
                    Add-Failure ("{0} is {1} lines and listed at {2}. Lower its line in {3} to {1}: a listed file only shrinks, and its line is what holds it there." -f $rel, $lines, $listed[$rel], $listRel)
                }
            }
            elseif ($lines -gt $cap) {
                Add-Failure ("{0} is {1} lines, cap {2}. A file past the cap holds more than one responsibility: split one out into a named pattern. The list holds only files that were past it when the cap was set." -f $rel, $lines, $cap)
            }
        }
    }

    foreach ($rel in @($listed.Keys)) {
        if (-not (Test-Path -LiteralPath (Join-Path $RepoRoot $rel))) {
            Add-Failure ("{0} lists {1}, which no longer exists. Delete its line." -f $listRel, $rel)
        }
    }
    if ($checked -eq 0) {
        Add-Failure 'process.json `source` matched no file at all, so nothing was held to the cap. Check its dirs and extensions.'
    }
}
