#Requires -Version 5.1
<#
.SYNOPSIS
    Proves every reach check can fail. Builds a fixture, breaks one thing at a time, and requires
    the gate to go red for that check and green again afterwards.

.DESCRIPTION
    A check whose failure path has never been observed is decoration. That is easy to agree with and
    easy to skip, so it is a script rather than a habit: run this and the claim is measured instead
    of remembered.

    Two halves, and the second is the one that gets forgotten. Red when broken says the check can
    fire. Green when restored says it fires on the thing it names rather than on something ambient
    in the fixture -- without it, a check that failed on every run at all would pass this suite.

    A control also asserts WHICH check fired. A gate that goes red for the wrong reason is how a
    check gets believed for years while testing nothing: the suite was green, so nobody looked at
    which line produced the red.

.PARAMETER Keep
    Leave the fixture on disk afterwards, to poke at a control by hand.
#>
[CmdletBinding()]
param([switch]$Keep)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# For Get-PowerShellExe: this suite launches the gate in a child process, and hard-coding the
# launcher is what kept it from running anywhere but Windows.
. (Join-Path $PSScriptRoot 'lib/Common.ps1')

$ScriptRoot = $PSScriptRoot
$Gate = Join-Path $ScriptRoot 'Verify-Gate.ps1'
$Fixture = Join-Path ([System.IO.Path]::GetTempPath()) ("reach-prove-" + [guid]::NewGuid().ToString('N').Substring(0, 8))

# Beside the fixture rather than in it: evidence an overlay reads from the team's tree, at ../<tests>.
$Outside = $Fixture + '-tests'
$OutsideName = Split-Path -Leaf $Outside

function Write-File {
    param([string]$Relative, [string]$Content)
    $path = Join-Path $Fixture $Relative
    $dir = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }

    # Every fixture file ends in exactly one newline. A here-string does not, and the first control
    # that appended a line to one glued it onto the end of the last table row -- where the check read
    # it as part of the row rather than as a line of its own, reported nothing, and the suite blamed
    # the check. A malformed fixture and a decorative check look identical from the outside.
    if (-not $Content.EndsWith("`n")) { $Content += "`n" }
    [System.IO.File]::WriteAllText($path, $Content, (New-Object System.Text.UTF8Encoding($false)))
}

function Set-Config {
    # One more top-level field in the fixture's process.json, by text, so the rest stays as written.
    param([string]$Field)
    $path = Join-Path $Fixture 'process.json'
    Write-File 'process.json' ((Read-TextUtf8 $path) -replace '"checks":', ($Field + "`n  " + '"checks":'))
}

function Move-EvidenceOutside {
    # The fixture's one test file, moved out of the root and found through ../, which is how an overlay
    # reads the team's tests without a junction.
    param([string]$Content = "// scenario: widget-spins`nvoid Test() { }`n")
    New-Item -ItemType Directory -Path $Outside -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $Outside 'WidgetTests.cs'), $Content, (New-Object System.Text.UTF8Encoding($false)))
    Remove-Item -LiteralPath (Join-Path $Fixture 'Tests') -Recurse -Force
    Write-File 'process.json' ((Read-TextUtf8 (Join-Path $Fixture 'process.json')) -replace '"search": \["Tests"\]', ('"search": ["../' + $OutsideName + '"]'))
}

function New-Fixture {
    if (Test-Path -LiteralPath $Fixture) { Remove-Item -LiteralPath $Fixture -Recurse -Force }
    if (Test-Path -LiteralPath $Outside) { Remove-Item -LiteralPath $Outside -Recurse -Force }
    New-Item -ItemType Directory -Path $Fixture -Force | Out-Null

    Write-File 'process.json' @'
{
  "project": "fixture",
  "spine":    { "path": "Docs/ARCHITECTURE.md", "cap": 20 },
  "roster":   { "path": "Docs/roster.md", "cap": 10 },
  "unit":     { "noun": "system", "dir": "Docs/systems", "cap": 30 },
  "evidence": { "noun": "scenario", "mark": "// scenario:", "search": ["Tests"] },
  "human":    { "doc": "Docs/process/WALKTHROUGHS.md", "noun": "walkthrough" },
  "archive":  "Reference",
  "adoption": "Docs/process/ADOPTION.md",
  "source":   { "dirs": ["src"], "extensions": [".cs"], "cap": 30, "list": "Scripts/oversize-files.txt" },
  "findings": { "sarif": "artifacts/sarif", "baseline": "Scripts/findings-baseline.txt" },
  "checks":   "Scripts/gate-checks"
}
'@
    Write-File 'Docs/ARCHITECTURE.md' "# Spine`n`nThe frame.`n"
    Write-File 'Docs/roster.md' @'
# Roster

| Unit | What it owns | State |
|---|---|---|
| `widget` | spinning | built |
| `sprocket` | meshing | unbuilt |
'@
    Write-File 'Docs/systems/widget.md' @'
# widget

**State:** built

## Claims

- A widget spins.

## Scenarios

| Name | Proves |
|---|---|
| `widget-spins` | a widget spins |
'@
    Write-File 'Docs/systems/sprocket.md' @'
# sprocket

**State:** unbuilt

## Claims

- A sprocket meshes.

## Scenarios

| Name | Proves |
|---|---|
| `sprocket-meshes` | a sprocket meshes |

**Waiting:** the *a widget turns* walkthrough needs this, as the top walkthrough does, and the first
walkthrough that runs a game brings the rest. Every handle WalkthroughReferences allows is in that
sentence, so the baseline going green is that check's positive control.
'@
    Write-File 'Tests/WidgetTests.cs' "// scenario: widget-spins`nvoid Test() { }`n"
    Write-File 'Docs/process/WALKTHROUGHS.md' (@'
# Walkthroughs

## 1. A widget turns

**Turn the thing on and watch a widget spin.**

**Needs:** widget.

**Not working:** The widget does not spin.
{0} The claim is `widget-spins`, built and proven. What the owner has not seen
yet is the spinning itself, so this waits on a build rather than on the builder.
'@ -f [char]0x2192)
    Write-File 'Reference/old.md' "# Old`n`nArchived.`n"
    Write-File 'Docs/process/ADOPTION.md' @'
# Adoption

| Source | Lines | Goes to |
|---|---|---|
| [old.md](../../Reference/old.md) | 3 | widget |
'@
    New-Item -ItemType Directory -Path (Join-Path $Fixture 'Scripts/gate-checks') -Force | Out-Null
    Write-File 'src/Widget.cs' "class Widget`n{`n    void Spin() { }`n}`n"
    # Past the cap when it was set, and listed at its length: the list's positive control.
    Write-File 'src/Big.cs' ((1..40 | ForEach-Object { "// line $_" }) -join "`n")
    Write-File 'Scripts/oversize-files.txt' "# files past the cap when it was set`n40 src/Big.cs`n"

    Push-Location -LiteralPath $Fixture
    try {
        & git init -q 2>&1 | Out-Null
        & git config user.email 'fixture@example.invalid' | Out-Null
        & git config user.name 'Fixture' | Out-Null
        & git add -A 2>&1 | Out-Null
        & git commit -qm 'fixture' 2>&1 | Out-Null
    } finally { Pop-Location }
}

function Invoke-Gate {
    $launch = Get-PowerShellArgs
    $output = & (Get-PowerShellExe) @launch -File $Gate -Root $Fixture 2>&1 | Out-String
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}

# ------------------------------------------------------------------------------------ controls

$controls = @(
    @{ Check = 'DocumentCaps'; What = 'the spine outgrows its cap'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/ARCHITECTURE.md') -Value (1..40 | ForEach-Object { "line $_" }) } }

    @{ Check = 'DocumentCaps'; What = 'every document moves out from under its cap'
       Break = { Rename-Item -LiteralPath (Join-Path $Fixture 'Docs') -NewName 'Documents' } }

    @{ Check = 'DocumentCaps'; What = 'a cap was never set, and is not reported as a document to split'
       Says  = 'no cap is set'
       Break = { Write-File 'process.json' ((Get-Content -LiteralPath (Join-Path $Fixture 'process.json') -Raw) -replace '"cap": 20', '"cap": 0') } }

    @{ Check = 'DocumentCaps'; What = 'the roster outgrows its cap'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/roster.md') -Value (1..20 | ForEach-Object { "| ``unit$_`` | padding | unbuilt |" }) } }

    # Both halves of the move. The row is added to the roster document and NOT to the spine, so a
    # check still reading the spine sees nothing and stays green -- which is the silent failure the
    # `roster` field exists to prevent, and the reason this control names the roster rather than
    # simply naming a unit with no document.
    @{ Check = 'ContractIsDeclared'; What = 'the roster names a unit with no document'
       Says  = 'gizmo'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/roster.md') -Value '| `gizmo` | whirring | unbuilt |' } }

    @{ Check = 'ArchiveImmutable'; What = 'the archive is edited'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Reference/old.md') -Value 'tidied' } }

    @{ Check = 'ArchiveImmutable'; What = 'the archive is pruned'
       Break = { Remove-Item -LiteralPath (Join-Path $Fixture 'Reference/old.md') -Force } }

    @{ Check = 'ArchiveImmutable'; What = 'the archive is edited in a commit this branch carries'
       Break = { Push-Location -LiteralPath $Fixture
                 try {
                     # Committed, which is how it arrives for real: a lane edits, commits, and runs
                     # the gate before landing. `diff HEAD` is clean by then and saw nothing.
                     # The replacement keeps the line count so AdoptionCounts stays out of it.
                     & git branch develop 2>&1 | Out-Null
                     & git checkout -q -b working 2>&1 | Out-Null
                     Write-File 'Reference/old.md' "# Old`n`nTidied.`n"
                     & git add -A 2>&1 | Out-Null
                     & git commit -qm 'tidy the archive' 2>&1 | Out-Null
                 } finally { Pop-Location } } }

    @{ Check = 'ArchiveImmutable'; What = 'the archive is pruned in a commit, taking its directory with it'
       Break = { Push-Location -LiteralPath $Fixture
                 try {
                     # old.md is the only file in the archive, so committing its deletion removes the
                     # directory too -- and the check used to return early on exactly that.
                     & git branch develop 2>&1 | Out-Null
                     & git checkout -q -b working 2>&1 | Out-Null
                     & git rm -q 'Reference/old.md' 2>&1 | Out-Null
                     & git commit -qm 'prune the archive' 2>&1 | Out-Null
                 } finally { Pop-Location } } }

    @{ Check = 'ClaimsAreProven'; What = 'a built claim has no evidence'
       Break = { Write-File 'Tests/WidgetTests.cs' "void Test() { }`n" } }

    @{ Check = 'ClaimsAreProven'; What = 'evidence names a claim no document makes'
       Break = { Write-File 'Tests/WidgetTests.cs' "// scenario: widget-wobbles`nvoid Test() { }`n" } }

    @{ Check = 'ClaimsAreProven'; What = 'an owed mark sits on a claim evidence already proves'
       Break = { Write-File 'Docs/systems/widget.md' ((Get-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Raw) -replace '\| `widget-spins` \|', '| `widget-spins` | *(owed)*') } }

    @{ Check = 'ClaimsAreProven'; What = 'an unbuilt unit owes something'
       Break = { Write-File 'Docs/systems/sprocket.md' ((Get-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/sprocket.md') -Raw) -replace '\| `sprocket-meshes` \|', '| `sprocket-meshes` | *(owed)*') } }

    @{ Check = 'ClaimsAreProven'; What = 'a built unit holds a question it does not owe'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Value '  **Open:** how fast?' } }

    @{ Check = 'ClaimsAreProven'; What = 'evidence outside the root names a claim no document makes, and is named from the root'
       Says  = '\.\./reach-prove-[0-9a-f]+-tests/WidgetTests\.cs'
       Break = { Move-EvidenceOutside "// scenario: widget-spins`n// scenario: widget-wobbles`nvoid Test() { }`n" } }

    @{ Check = 'TriageLines'; What = 'a triage line still calls a built row owed'
       Break = { # Read-TextUtf8, not Get-Content: 5.1 decodes this un-BOMed UTF-8 file as CP1252, and
                 # round-tripping it through a control mangles the arrow the check keys on. The first
                 # version of this control did exactly that and reported the check as decoration.
                 Write-File 'Docs/process/WALKTHROUGHS.md' ((Read-TextUtf8 (Join-Path $Fixture 'Docs/process/WALKTHROUGHS.md')) -replace '`widget-spins`, built and proven', '`widget-spins`, *(owed)*') } }

    @{ Check = 'TriageLines'; What = 'a triage line calls an owed row built'
       Break = { # The mark goes onto the row and the line naming it still reads built, which is the
                 # direction that gets acted on: the lane is sent at work that is not there.
                 Write-File 'Docs/systems/widget.md' ((Get-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Raw) -replace '\| `widget-spins` \|', '| `widget-spins` | *(owed)*')
                 Write-File 'Tests/WidgetTests.cs' "void Test() { }`n" } }

    @{ Check = 'TriageLines'; What = 'a triage line names an owed row on a continuation line'
       Break = { # The same miss, with the name moved off the line the arrow opens. A check reading
                 # physical lines passes this one and fails the one above, which is how it would
                 # have shipped looking proven.
                 Write-File 'Docs/systems/widget.md' ((Get-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Raw) -replace '\| `widget-spins` \|', '| `widget-spins` | *(owed)*')
                 Write-File 'Tests/WidgetTests.cs' "void Test() { }`n"
                 Write-File 'Docs/process/WALKTHROUGHS.md' ((Read-TextUtf8 (Join-Path $Fixture 'Docs/process/WALKTHROUGHS.md')) -replace 'The claim is `widget-spins`, built and proven\.', ('The claim it waits on is written down,' + "`r`n" + 'and it is named here: `widget-spins`, built and proven.')) } }

    @{ Check = 'TriageLines'; What = 'a triage line names an owed row in a block another arrow follows'
       Break = { # The same miss a third time, with a second arrow opening straight after the first block.
                 # A gatherer closing a block on a blank line alone lets the opener overwrite the block it
                 # was building, so that block is gathered and then dropped -- read nowhere, while every
                 # message names the check that had just skipped it. It shipped that way and a row was
                 # drained under a green gate with the line still calling it owed.
                 Write-File 'Docs/systems/widget.md' ((Get-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Raw) -replace '\| `widget-spins` \|', '| `widget-spins` | *(owed)*')
                 Write-File 'Tests/WidgetTests.cs' "void Test() { }`n"
                 Write-File 'Docs/process/WALKTHROUGHS.md' ((Read-TextUtf8 (Join-Path $Fixture 'Docs/process/WALKTHROUGHS.md')).TrimEnd() + "`r`n" + [char]0x2192 + " And the look of it is the second half, which is this command's own.`r`n") } }

    @{ Check = 'WalkthroughReferences'; What = 'a unit document names a walkthrough by number'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Value 'Walkthrough 3 needs this.' }
       Says = 'names a walkthrough as' }

    @{ Check = 'WalkthroughReferences'; What = 'a unit document names one by a bare position'
       Break = { # Hard-wrapped across the phrase, which is the shape that survived the grep written
                 # to find these: a check reading physical lines passes this and fails the one above.
                 Add-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Value ("The first" + "`r`n" + "walkthrough brings this.") }
       Says = 'A position moves when an entry above it is confirmed' }

    @{ Check = 'WalkthroughReferences'; What = 'a sentence names an entry that is not in the list'
       Break = { # The handle that survives a renumber still has to resolve. This is the one arm that
                 # fires the day an entry is confirmed, which is the whole reason to prefer it.
                 Add-Content -LiteralPath (Join-Path $Fixture 'Docs/systems/widget.md') -Value 'The *a widget that never was* walkthrough needs this.' }
       Says = 'states no entry by that sentence' }

    @{ Check = 'SourceCaps'; What = 'a file nothing lists grows past the cap'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'src/Widget.cs') -Value (1..40 | ForEach-Object { "// more $_" }) } }

    @{ Check = 'SourceCaps'; What = 'a listed file grows past the length it is listed at'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'src/Big.cs') -Value '// one more' }
       Says = 'past the 40 it is listed at' }

    @{ Check = 'SourceCaps'; What = 'the list names a file that is gone'
       Break = { Remove-Item -LiteralPath (Join-Path $Fixture 'src/Big.cs') -Force }
       Says = 'no longer exists' }

    @{ Check = 'SourceCaps'; What = 'a listed file shrinks and its line stays where it stood'
       Break = { # Left at 40, the line is room to grow back into: a split undone would pass.
                 Write-File 'src/Big.cs' ((1..35 | ForEach-Object { "// line $_" }) -join "`n") }
       Says = 'Lower its line in Scripts/oversize-files.txt to 35' }

    @{ Check = 'SourceCaps'; What = 'a listed file is split under the cap and keeps its line'
       Break = { Write-File 'src/Big.cs' ((1..12 | ForEach-Object { "// line $_" }) -join "`n") }
       Says = 'under the cap of 30, and still listed at 40' }

    @{ Check = 'DocLinks'; What = 'a maintained document links to nothing'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Docs/ARCHITECTURE.md') -Value 'See [the plan](../Docs/plan.md).' } }

    @{ Check = 'PrimaryIsStale'; What = 'a lane lands while the primary checkout is not looking'
       Break = { Push-Location -LiteralPath $Fixture
                 try {
                     # Exactly how it happens for real: the integration ref is advanced from objects
                     # while the primary has its own branch checked out. No file here changes, and
                     # nothing in this tree says the documents moved -- which is the whole problem.
                     & git checkout -q -b working 2>&1 | Out-Null
                     $head = ([string](& git rev-parse HEAD)).Trim()
                     $tree = ([string](& git rev-parse 'HEAD^{tree}')).Trim()
                     $landed = ([string](& git commit-tree $tree -p $head -m 'a lane landed')).Trim()
                     & git branch -f develop $landed 2>&1 | Out-Null
                 } finally { Pop-Location } } }

    @{ Check = 'AdoptionCounts'; What = 'a recorded line count stops matching its file'
       Break = { Add-Content -LiteralPath (Join-Path $Fixture 'Reference/old.md') -Value 'a line'
                 Push-Location -LiteralPath $Fixture; try { & git add -A 2>&1 | Out-Null; & git commit -qm 'archive grows' 2>&1 | Out-Null } finally { Pop-Location } } }
)

# ---------------------------------------------------------------------------------------- run

Write-Host "Prove-Gate -- $($controls.Count) negative control(s)" -ForegroundColor Cyan
Write-Host "fixture: $Fixture" -ForegroundColor DarkGray

New-Fixture
$baseline = Invoke-Gate
if ($baseline.Code -ne 0) {
    Write-Host "REFUSED: the fixture is not green before anything is broken. Nothing below would mean anything." -ForegroundColor Red
    Write-Host $baseline.Output
    exit 2
}
Write-Host "  baseline green" -ForegroundColor DarkGray
Write-Host ""

$failures = New-Object System.Collections.Generic.List[string]

foreach ($control in $controls) {
    $name = "{0}: {1}" -f $control.Check, $control.What

    New-Fixture
    & $control.Break
    $broken = Invoke-Gate

    if ($broken.Code -eq 0) {
        $failures.Add("$name -- gate stayed GREEN. The check cannot see this, so it is not testing what it says.") | Out-Null
        Write-Host ("  DECORATION  {0}" -f $name) -ForegroundColor Red
        continue
    }
    if ($broken.Output -notmatch ("\[" + [regex]::Escape($control.Check) + "\]")) {
        $failures.Add("$name -- gate went red, but not from $($control.Check). A red for the wrong reason is how a check gets believed while testing nothing.") | Out-Null
        Write-Host ("  WRONG CHECK {0}" -f $name) -ForegroundColor Red
        continue
    }

    # Optional, and only where the diagnosis IS the thing being proven. A check that goes red for two
    # different causes with one message sends you to fix the wrong one, and the red alone cannot tell
    # those apart -- so a control about wording has to read the wording.
    if ($control.ContainsKey('Says') -and $broken.Output -notmatch $control.Says) {
        $failures.Add("$name -- $($control.Check) fired, but did not say it. Expected /$($control.Says)/ in the failure.") | Out-Null
        Write-Host ("  WRONG WHY   {0}" -f $name) -ForegroundColor Red
        continue
    }

    New-Fixture
    $restored = Invoke-Gate
    if ($restored.Code -ne 0) {
        $failures.Add("$name -- gate did not go green again after restoring. The red was ambient, not caused by the break.") | Out-Null
        Write-Host ("  AMBIENT     {0}" -f $name) -ForegroundColor Red
        continue
    }

    Write-Host ("  proven      {0}" -f $name) -ForegroundColor Green
}

# ------------------------------------------------------------------- what a green has to mean

# Two more kinds of control, neither of which a red can prove. A check the setup gives nothing to
# measure must SAY so rather than pass -- and must not say so on the fixture, where it measures
# something, or the N/A is noise. And evidence outside the root must count, or an overlay's every
# built unit reads unproven.
$greens = @(
    @{ Check = 'ArchiveImmutable'; What = 'is not applicable where the documents are not committed'
       NotApplicable = $true
       Set = { Set-Config '"documents": { "committed": false },' } }

    @{ Check = 'ArchiveImmutable'; What = 'is not applicable where no archive is declared'
       NotApplicable = $true
       Set = { Write-File 'process.json' ((Read-TextUtf8 (Join-Path $Fixture 'process.json')) -replace '"archive":\s*"Reference",', '') } }

    @{ Check = 'PrimaryIsStale'; What = 'is not applicable where the reviewers land'
       NotApplicable = $true
       Set = { Set-Config '"integration": { "mode": "push" },' } }

    @{ Check = 'SourceCaps'; What = 'reads a listed path with a space in it'
       NotApplicable = $false
       Set = { # A Unity project's folders hold spaces; a path read as one word failed every line naming one.
               Write-File 'src/My Dir/Spaced.cs' ((1..35 | ForEach-Object { "// line $_" }) -join "`n")
               Add-Content -LiteralPath (Join-Path $Fixture 'Scripts/oversize-files.txt') -Value '35 src/My Dir/Spaced.cs' } }

    @{ Check = 'SourceCaps'; What = 'is not applicable where no source is declared'
       NotApplicable = $true
       Set = { Write-File 'process.json' ((Read-TextUtf8 (Join-Path $Fixture 'process.json')) -replace '(?m)^\s*"source":.*\r?\n', '') } }

    @{ Check = 'ClaimsAreProven'; What = 'counts evidence found outside the root through ../'
       NotApplicable = $false
       Set = { Move-EvidenceOutside } }
)

foreach ($green in $greens) {
    $name = "{0}: {1}" -f $green.Check, $green.What
    $said = "N/A\s+" + [regex]::Escape($green.Check) + " -- "

    New-Fixture
    $before = Invoke-Gate
    if ($before.Output -match $said) {
        $failures.Add("$name -- the fixture already reports it not applicable, so this reads nothing.") | Out-Null
        Write-Host ("  NOISE       {0}" -f $name) -ForegroundColor Red
        continue
    }

    & $green.Set
    $after = Invoke-Gate
    if ($after.Code -ne 0) {
        $failures.Add("$name -- the gate went red: $($after.Output)") | Out-Null
        Write-Host ("  RED         {0}" -f $name) -ForegroundColor Red
        continue
    }
    if ($green.NotApplicable -and ($after.Output -notmatch $said -or $after.Output -notmatch 'not applicable here')) {
        $failures.Add("$name -- it passed in silence, which reads exactly like a check that measured something.") | Out-Null
        Write-Host ("  SILENT      {0}" -f $name) -ForegroundColor Red
        continue
    }
    Write-Host ("  proven      {0}" -f $name) -ForegroundColor Green
}

# ------------------------------------------------------------------- findings only shrink

# Not a gate check: the tier that runs the analyzers runs it. So it is driven directly -- seeded from one
# finding, then held to it, a second finding red, nothing to read refused rather than passed.
$FindingsScript = Join-Path $ScriptRoot 'Findings.ps1'
function Invoke-Findings {
    param([string[]]$Extra = @())
    $launch = Get-PowerShellArgs
    $output = & (Get-PowerShellExe) @launch -File $FindingsScript -Root $Fixture @Extra 2>&1 | Out-String
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}
function Write-Sarif {
    # $Count findings in $Path, the last $Suppressed of them carrying an in-source suppression, written under
    # $Tree's sarif folder -- the fixture's, or a stand-in lane's.
    param([int]$Count, [string]$Path = 'src/Widget.cs', [int]$Suppressed = 0, [string]$Tree = $Fixture)
    $uri = ([System.Uri](Join-Path $Tree $Path)).AbsoluteUri
    $results = @(1..$Count | ForEach-Object {
        $mark = ''
        if ($_ -gt ($Count - $Suppressed)) { $mark = ', "suppressions": [ { "kind": "inSource" } ]' }
        '{ "ruleId": "S3358", "level": "warning", "message": { "text": "nested ternary" }, "locations": [ { "physicalLocation": { "artifactLocation": { "uri": "' + $uri + '" } } } ]' + $mark + ' }' }) -join ', '
    $file = Join-Path $Tree 'artifacts/sarif/fixture.sarif'
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $file) | Out-Null
    [System.IO.File]::WriteAllText($file, ('{ "version": "2.1.0", "runs": [ { "results": [ ' + $results + ' ] } ] }'))
}
$LaneTree = $Fixture + '-lane'
$findingControls = @(
    @{ What = 'a finding past its baseline fails, naming the file and the rule'
       Run = { Write-Sarif 1; $null = Invoke-Findings @('-Seed'); Write-Sarif 2; Invoke-Findings }
       Code = 1; Says = 'src/Widget\.cs: S3358 2, listed at 1' }
    @{ What = 'the same finding, held at its baseline, passes'
       Run = { Write-Sarif 1; $null = Invoke-Findings @('-Seed'); Invoke-Findings }
       Code = 0; Says = 'PASS: 1 findings' }
    @{ What = 'no SARIF to read is refused, never passed'
       Run = { Invoke-Findings }
       Code = 2; Says = 'no \.sarif under' }
    @{ What = 'a seeded baseline is never seeded again'
       Run = { Write-Sarif 1; $null = Invoke-Findings @('-Seed'); Write-Sarif 3; Invoke-Findings @('-Seed') }
       Code = 2; Says = 'seeded once' }
    @{ What = '-Lower writes what fell and never raises a count'
       Run = { Write-Sarif 2; $null = Invoke-Findings @('-Seed'); Write-Sarif 1; $null = Invoke-Findings @('-Lower'); Write-Sarif 2; Invoke-Findings }
       Code = 1; Says = 'S3358 2, listed at 1' }
    @{ What = 'a count that fell fails until -Lower writes it'
       Run = { Write-Sarif 2; $null = Invoke-Findings @('-Seed'); Write-Sarif 1; Invoke-Findings }
       Code = 1; Says = 'fell below[\s\S]*src/Widget\.cs: S3358 1, listed at 2' }
    @{ What = 'a suppressed finding is still counted'
       Run = { Write-Sarif 2; $null = Invoke-Findings @('-Seed'); Write-Sarif 2 -Suppressed 1; $null = Invoke-Findings @('-Lower'); Write-Sarif 3 -Suppressed 2; Invoke-Findings }
       Code = 1; Says = 'S3358 3, listed at 2' }
    @{ What = 'a path with a space reads back from the baseline it seeded'
       Run = { Write-Sarif 1 -Path 'src/My Dir/Spaced.cs'; $null = Invoke-Findings @('-Seed'); Invoke-Findings }
       Code = 0; Says = 'PASS: 1 findings' }
    @{ What = 'a seed from several trees keeps the most each file and rule stood at'
       Run = { Write-Sarif 1; Write-Sarif 3 -Tree $LaneTree
               $null = Invoke-Findings @('-Seed', '-From', ($Fixture + ',' + $LaneTree))
               Write-Sarif 3; Invoke-Findings }
       Code = 0; Says = 'PASS: 3 findings' }
)
foreach ($fc in $findingControls) {
    $name = "Findings: {0}" -f $fc.What
    New-Fixture
    if (Test-Path -LiteralPath $LaneTree) { Remove-Item -LiteralPath $LaneTree -Recurse -Force }
    $got = & $fc.Run
    if ($got.Code -ne $fc.Code -or $got.Output -notmatch $fc.Says) {
        $failures.Add("$name -- exit $($got.Code), expected $($fc.Code) saying /$($fc.Says)/: $($got.Output)") | Out-Null
        Write-Host ("  WRONG       {0}" -f $name) -ForegroundColor Red
        continue
    }
    Write-Host ("  proven      {0}" -f $name) -ForegroundColor Green
}

foreach ($path in @($Fixture, $Outside, $LaneTree)) {
    if (-not $Keep -and (Test-Path -LiteralPath $path)) {
        Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
    }
}

$total = $controls.Count + $greens.Count + $findingControls.Count
Write-Host ""
if ($failures.Count -gt 0) {
    Write-Host ("FAIL -- {0} of {1} control(s) did not behave" -f $failures.Count, $total) -ForegroundColor Red
    foreach ($failure in $failures) { Write-Host ("  {0}" -f $failure) -ForegroundColor Red }
    exit 1
}
Write-Host ("PASS -- all {0} control(s): {1} went red for the right check and green again, {2} green for the right reason, {3} findings controls" -f $total, $controls.Count, $greens.Count, $findingControls.Count) -ForegroundColor Green
exit 0
