#Requires -Version 5.1
<#
.SYNOPSIS
    Reports what this repository's reach setup is missing, against the version installed now.

.DESCRIPTION
    Adoption happens once, but reach keeps changing. A repository adopted against an earlier version
    is missing whatever arrived since, and nothing about that is visible: the gate passes, the tiers
    run, and a mechanism that was never wired in simply never fires. A check nobody exercises is
    indistinguishable from a check that finds nothing.

    So the gap is measured rather than remembered. This is what /reach:adopt reads when it is run
    against a repository that has already adopted -- which turns filling in what is missing from a
    judgement call into a list.

    Exit 0 when nothing is missing, 1 when something is, 2 when it could not look.

.PARAMETER Root
    The repository. Defaults to the git root of the current directory.
#>
[CmdletBinding()]
param([string]$Root)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'lib/Common.ps1')

$RepoRoot = Resolve-RepoRoot $Root
if (-not $RepoRoot) { Write-Host 'REFUSED: not a git repository.' -ForegroundColor Red; exit 2 }

$Process = Read-ProcessConfig $RepoRoot
if (-not $Process) {
    Write-Host 'NOT ADOPTED: there is no process.json here. Run /reach:adopt.' -ForegroundColor Yellow
    exit 1
}

$installed = '0.0.0'
$pluginRoot = Split-Path -Parent $PSScriptRoot
$manifest = Join-Path $pluginRoot '.claude-plugin/plugin.json'
if (Test-Path -LiteralPath $manifest) {
    $installed = [string](Get-Field (Read-TextUtf8 $manifest | ConvertFrom-Json) 'version' '0.0.0')
}

$gaps = New-Object System.Collections.Generic.List[object]
function Add-Gap {
    param([string]$What, [string]$Why, [string]$Fix)
    $gaps.Add([pscustomobject]@{ What = $What; Why = $Why; Fix = $Fix }) | Out-Null
}

# ------------------------------------------------------------------------------------ the config

function ConvertTo-VersionOrNull {
    param([string]$Text)
    try { return [version]$Text } catch { return $null }
}

$adoptedAt = [string](Get-Field $Process 'reach' '')

# 0.0.0 is the template's placeholder, which means the field was copied rather than set. Reading it
# as a real version would make a fresh adoption look like the oldest possible one.
if ($adoptedAt -eq '0.0.0') { $adoptedAt = '' }

if (-not $adoptedAt) {
    Add-Gap 'process.json records no reach version' `
            'Nothing can tell what this repository was set up against, so nothing can tell what it is missing.' `
            ("set `"reach`": `"{0}`"" -f $installed)
}
else {
    # The field existed to make version drift visible and did not do it: a gap was added only when it
    # was absent, and the two numbers were printed side by side with no verdict. So the state it was
    # invented to catch -- a repository set up against an older reach, missing whatever arrived since
    # -- read exactly like a repository that was up to date.
    $recorded = ConvertTo-VersionOrNull $adoptedAt
    $running = ConvertTo-VersionOrNull $installed

    if (-not $recorded) {
        Add-Gap ("process.json records reach '{0}', which is not a version" -f $adoptedAt) `
                'Nothing can measure the distance between what this repository expects and what is installed.' `
                ("set it to `"{0}`"" -f $installed)
    }
    elseif ($running -and $installed -ne '0.0.0') {
        if ($recorded -lt $running) {
            Add-Gap ("this repository was set up against reach {0}, and {1} is installed" -f $adoptedAt, $installed) `
                    'Whatever arrived in between was never wired in here, and nothing about that is visible: the gate passes, the tiers run, and a mechanism that was never added simply never fires.' `
                    'run /reach:adopt, which reads this and asks before writing'
        }
        elseif ($recorded -gt $running) {
            Add-Gap ("this repository was set up against reach {0}, but only {1} is installed here" -f $adoptedAt, $installed) `
                    'This machine runs fewer guards than the repository itself records, so a green here covers less than a green run against the version it expects.' `
                    'claude plugin update reach@reach'
        }
    }
}

if (-not (Get-Field $Process 'spine' $null)) {
    Add-Gap 'no spine declared' 'The architecture document is what every other document is checked against, and its cap is unenforced without this.' 'add spine { path, cap }'
}
if (-not (Get-Field $Process 'unit' $null)) {
    Add-Gap 'no unit documents declared' 'The roster is the backlog. Without it the build command has nothing to read.' 'add unit { noun, dir, cap }'
}
if (-not (Get-Field $Process 'evidence' $null)) {
    Add-Gap 'no evidence declared' 'Nothing connects a claim to the test that proves it, so built means written.' 'add evidence { noun, mark, search }'
}
# An overlay replaces nothing -- the team's instructions stay where they are, read-only references --
# so there is no archive to declare, and git could not hold one immutable if there were.
$documents = Get-Documents $Process
if ($documents.Committed -and -not (Get-Field $Process 'archive' $null)) {
    Add-Gap 'no archive declared' 'Replacing is only safe because what it replaced is still there, read-only.' 'add archive'
}
if (-not $documents.Committed -and -not $documents.Backup) {
    Add-Gap 'the documents are not committed, and nothing backs them up' `
            'Git never holds them, so this disk is their only copy and nothing records how they changed.' `
            'set documents.backup to a folder outside the repository, and install templates/hooks/post-commit'
}

if (-not (Get-Field $Process 'source' $null)) {
    Add-Gap 'no source cap declared' 'Nothing holds a file to one responsibility, so the file every unit edits grows until every builder conflicts in it.' 'add source { dirs, extensions, cap, list }, listing the files already past the cap'
}
if (-not (Get-Field $Process 'findings' $null)) {
    Add-Gap 'no findings baseline declared' 'No detector holds code smells or duplication, or one reports and nothing makes its findings fall.' 'run the language''s analyzers in a tier writing SARIF, add findings { sarif, baseline }, and seed it with reach.ps1 findings -Seed'
}

$tiers = ConvertTo-Array (Get-Field $Process 'tiers' @())
if ($tiers.Count -eq 0) {
    Add-Gap 'no tiers declared' 'Verify-All has nothing to run, so a green verdict covers only the gate.' 'add tiers, cheapest first'
} else {
    $runnable = @($tiers | Where-Object { (Get-Field $_ 'run' '') -and -not (Get-Field $_ 'human' $false) })
    if ($runnable.Count -eq 0) {
        Add-Gap 'no tier has a command' 'Every tier is declared and none can run. That reports as skipped, which is honest, but nothing is being verified.' 'give each non-human tier a run command'
    }
}

# ---------------------------------------------------------------------------------- the lane model

$integration = Get-Field $Process 'integration' $null
$lanes = ConvertTo-Array (Get-Field $Process 'lanes' @())

if (-not $integration) {
    Add-Gap 'no integration branch declared' 'Landing has no target, so work cannot leave a lane by any route this understands.' 'add integration { branch, primary, mode }'
} else {
    $resolved = Get-Integration $Process
    if ($resolved.Mode -eq 'promote') {
        if (-not $resolved.Prefix) {
            Add-Gap 'promote mode names no prefix' `
                    'A task branch promotes to its own name less the prefix; with none, it would push itself.' `
                    'add integration.prefix, e.g. "<you>/"'
        }
        if (-not $resolved.Base) {
            Add-Gap 'promote mode names no base' `
                    'The tiers measure what changed from the merge base with it, and REACH_BASE reaches them empty.' `
                    'add integration.base -- the branch the team''s CI diffs against, e.g. "origin/main"'
        }

        # The hooks are what make "only a promoted commit reaches the team" true rather than a habit.
        # Each carries the marker, so a hook somebody else installed under the same name is not read
        # as this one.
        $hooks = Get-GitValue -Path $RepoRoot -Arguments @('rev-parse', '--path-format=absolute', '--git-path', 'hooks')
        $missing = @()
        foreach ($hook in @('pre-commit', 'pre-merge-commit', 'pre-push')) {
            $path = if ($hooks) { Join-Path $hooks $hook } else { '' }
            if (-not $path -or -not (Test-Path -LiteralPath $path) -or ((Read-TextUtf8 $path) -notmatch 'reach-overlay')) { $missing += $hook }
        }
        if ($missing.Count -gt 0) {
            Add-Gap ("the overlay hooks are not installed: {0}" -f ($missing -join ', ')) `
                    'Nothing stops a commit on a team branch, or a push of a commit no tier passed on.' `
                    'copy them from the plugin''s templates/hooks, set the prefix line in each, and make them executable'
        }
    }
    elseif ($resolved.Mode -eq 'objects') {
        $exists = Invoke-Git -Path $RepoRoot -Arguments @('rev-parse', '--verify', "refs/heads/$($resolved.Branch)")
        if ($exists.Code -ne 0) {
            Add-Gap ("the integration branch '{0}' does not exist" -f $resolved.Branch) 'Nothing can land.' ("git branch {0}" -f $resolved.Branch)
        } else {
            $checkedOut = Get-WorktreeFor -Path $RepoRoot -Branch $resolved.Branch
            if ($checkedOut) {
                Add-Gap ("'{0}' is checked out at {1}" -f $resolved.Branch, $checkedOut) `
                        'Landing advances it by ref; doing that to a branch some worktree has checked out leaves that worktree describing a commit that is no longer its HEAD.' `
                        ("move that checkout to '{0}'" -f $resolved.Primary)
            }
        }
    }
}

# `"lanes": []` is a decision -- one person, one checkout, the reviewers landing -- and is read as one,
# as `"disk": {}` is. Only a field that is absent is a gap.
if (-not $Process.PSObject.Properties.Match('lanes').Count) {
    Add-Gap 'no lanes declared' 'Commands run in the checkout you are working in, so two agents share one index and one working tree, and a run tests a tree other than the one that lands.' 'add lanes -- or "lanes": [] where one checkout is the whole of it'
} elseif ($lanes.Count -gt 0) {
    foreach ($lane in $lanes) {
        $name = Get-Field $lane 'name' '?'
        $config = Get-LaneConfig -Process $Process -RepoRoot $RepoRoot -Name $name
        if (-not $config) { continue }
        if (-not (Test-Path -LiteralPath $config.Worktree)) {
            Add-Gap ("lane '{0}' is declared but not seeded" -f $name) 'It cannot run.' ("Scripts/reach.ps1 lane seed {0}" -f $name)
        }
        if (-not $config.Command) {
            Add-Gap ("lane '{0}' names no command" -f $name) 'The supervisor has nothing to run in it.' 'add command'
        }
    }
    if (-not $Process.PSObject.Properties.Match('disk').Count) {
        Add-Gap 'nothing declares what a lane may delete' `
            'Every lane is a whole checkout with its own caches and outputs, and nothing removes them, so the disk fills unseen until a write fails as a broken build.' `
            'add disk { warnPercent, regenerable } -- or "disk": {} where nothing a lane writes rebuilds itself'
    }
}

# ------------------------------------------------------------------------------------ the files

$shim = Join-Path $RepoRoot 'Scripts/reach.ps1'
if (-not (Test-Path -LiteralPath $shim)) {
    Add-Gap 'no Scripts/reach.ps1' 'Every documented command names a path that moves with the plugin version.' 'copy templates/reach.ps1 from the plugin and commit it -- in an overlay, keep it uncommitted with the rest'
} else {
    # The shim is copied once, so a verb the plugin adds later is one it refuses with "say which",
    # which reads as a typo rather than an old copy.
    $template = Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/reach.ps1'
    if (Test-Path -LiteralPath $template) {
        $verbPattern = "(?m)^\s*'([a-z-]+)'\s*=\s*'[A-Za-z-]+\.ps1'"
        $have = @([regex]::Matches((Read-TextUtf8 $shim), $verbPattern) | ForEach-Object { $_.Groups[1].Value })
        $missing = @([regex]::Matches((Read-TextUtf8 $template), $verbPattern) | ForEach-Object { $_.Groups[1].Value } | Where-Object { $have -notcontains $_ })
        if ($missing.Count -gt 0) {
            Add-Gap ("Scripts/reach.ps1 does not route: {0}" -f ($missing -join ', ')) 'It was copied from an older plugin, and refuses those verbs as unknown.' 'copy templates/reach.ps1 from the plugin again -- and commit it, unless this is an overlay'
        }
    }
}

$spine = Get-Field $Process 'spine' $null
if ($spine) {
    $path = Join-Path $RepoRoot (Get-Field $spine 'path' '')
    if (-not (Test-Path -LiteralPath $path)) {
        Add-Gap ("the spine document does not exist at {0}" -f (Get-Field $spine 'path' '')) 'Everything else is checked against a document that is not there.' 'start it from templates/spine.md'
    } elseif ([int](Get-Field $spine 'cap' 0) -le 0) {
        Add-Gap 'the spine has no cap' 'A document with no ceiling grows, because adding is always cheaper than reconciling.' 'set it from the current size plus a small margin'
    }
}

$unit = Get-Field $Process 'unit' $null
if ($unit) {
    $dir = Join-Path $RepoRoot (Get-Field $unit 'dir' '')
    if (-not (Test-Path -LiteralPath $dir)) {
        Add-Gap ("the unit documents directory does not exist at {0}" -f (Get-Field $unit 'dir' '')) 'The backlog is empty because it is absent, which reads identically to being finished.' 'create it and start one from templates/unit.md'
    } else {
        $documents = @(Get-ChildItem -LiteralPath $dir -Filter *.md -File)
        if ($documents.Count -eq 0) {
            Add-Gap 'there are no unit documents' 'The build command has nothing to read, and the gate measures nothing.' 'write the first from templates/unit.md'
        }
    }
    if ([int](Get-Field $unit 'cap' 0) -le 0) {
        Add-Gap 'unit documents have no cap' 'Without one they grow, and a unit that outgrows its cap is the signal that it is two units.' 'set it'
    }
}

$human = Get-Field $Process 'human' $null
if ($human) {
    $doc = Join-Path $RepoRoot (Get-Field $human 'doc' '')
    if (-not (Test-Path -LiteralPath $doc)) {
        Add-Gap ("the walkthrough document does not exist at {0}" -f (Get-Field $human 'doc' '')) 'The milestone command has nothing to read.' 'start it from templates/walkthroughs.md'
    }
}

# A check that can never fire is the decoration this whole process condemns. AdoptionCounts reads the
# `adoption` field, so a repository with a corpus still to distil and no map gets a silent no-op.
$adoption = Get-Field $Process 'adoption' $null
if ($adoption -and -not (Test-Path -LiteralPath (Join-Path $RepoRoot $adoption))) {
    Add-Gap ("process.json names an adoption map at {0}, which does not exist" -f $adoption) `
            'AdoptionCounts reads that path and silently does nothing, so a stalled distillation stays invisible.' `
            'create it, or remove the field'
}

# --------------------------------------------------------------------------------------- report

Write-Host ("reach audit -- {0}" -f $RepoRoot) -ForegroundColor Cyan
Write-Host ("  installed {0}   this repository was set up against {1}" -f $installed, $(if ($adoptedAt) { $adoptedAt } else { 'an unrecorded version' })) -ForegroundColor DarkGray
# Which plugin answered. Scripts/reach.ps1 resolves the newest installed version silently, so when a
# verdict looks wrong this is the first thing worth knowing.
Write-Host ("  from      {0}" -f $pluginRoot) -ForegroundColor DarkGray
Write-Host ''

if ($gaps.Count -eq 0) {
    Write-Host 'COMPLETE -- nothing this version expects is missing.' -ForegroundColor Green
    exit 0
}

foreach ($gap in $gaps) {
    Write-Host ("  MISSING  {0}" -f $gap.What) -ForegroundColor Yellow
    Write-Host ("           {0}" -f $gap.Why) -ForegroundColor DarkGray
    Write-Host ("           -> {0}" -f $gap.Fix) -ForegroundColor DarkGray
}
Write-Host ''
Write-Host ("{0} gap(s). Run /reach:adopt to fill them -- it reads this and asks before writing." -f $gaps.Count) -ForegroundColor Yellow
exit 1
