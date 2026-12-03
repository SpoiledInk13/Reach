#Requires -Version 5.1
<#
.SYNOPSIS
    Proves the lane and landing guards refuse what they claim to refuse.

.DESCRIPTION
    Landing is the most dangerous thing in this plugin: it advances a shared ref from objects, while
    other work may be arriving. Every guard around it is therefore broken on purpose here and watched
    to refuse, and each control also checks the refusal came from the guard it names -- a script that
    exits non-zero for the wrong reason is a script whose guard is untested.

    Each control builds its own throwaway repository. Nothing here touches your work.

.PARAMETER Keep
    Leave the fixtures on disk.

.PARAMETER Only
    Run only the controls whose names carry this text -- for watching a mutant redden the controls
    meant for it without paying for the whole suite. A suite run with it is not a proof of the rest.
#>
[CmdletBinding()]
param([switch]$Keep, [string]$Only)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'lib/Common.ps1')

$Lane = Join-Path $PSScriptRoot 'Lane.ps1'
$Land = Join-Path $PSScriptRoot 'Land.ps1'
$Run  = Join-Path $PSScriptRoot 'Run-Lane.ps1'
$Publish = Join-Path $PSScriptRoot 'Publish.ps1'
$Builders = Join-Path $PSScriptRoot 'Builders.ps1'
$VerifyAll = Join-Path $PSScriptRoot 'Verify-All.ps1'
$Made = New-Object System.Collections.Generic.List[string]

function Add-Remote {
    # A bare repository beside the fixture, wired as origin. It returns the bare path so a control can
    # look at what actually arrived instead of trusting the push's own exit code.
    param([string]$Repo)
    $bare = Join-Path (Split-Path -Parent $Repo) 'remote.git'
    Invoke-Git -Path (Split-Path -Parent $Repo) -Arguments @('init', '-q', '--bare', $bare) | Out-Null
    Invoke-Git -Path $Repo -Arguments @('remote', 'add', 'origin', $bare) | Out-Null
    return $bare
}

function New-Fixture {
    param([string]$Mode = 'objects', [string]$LaneDir = 'build', [switch]$PublishAll, [switch]$Builders)
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("reach-lane-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $repo = Join-Path $root 'repo'
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    $Made.Add($root) | Out-Null

    Invoke-Git -Path $repo -Arguments @('init', '-q', '-b', 'working') | Out-Null
    Invoke-Git -Path $repo -Arguments @('config', 'user.email', 'f@example.invalid') | Out-Null
    Invoke-Git -Path $repo -Arguments @('config', 'user.name', 'Fixture') | Out-Null

    $integration = @{ branch = 'develop'; primary = 'working'; mode = $Mode; remote = 'origin' }
    if ($PublishAll) { $integration['publishAll'] = $true }
    $lane = @{ name = 'build'; branch = 'build'; worktree = "../lanes/$LaneDir"; command = '/reach:build' }
    $config = @{
        project     = 'fixture'
        integration = $integration
        lanes       = @($lane)
    }
    if ($Builders) {
        # The integrator's harness is a file its warm step writes, so a builder seeded with it shows.
        $lane['builders'] = @{}
        $lane['warm'] = @{ run = 'echo warm> warmed.txt' }
        $config['unit'] = @{ noun = 'system'; dir = 'Docs/units' }
        $config['tiers'] = @(
            @{ id = 'A'; what = 'pure logic'; run = 'exit 0' },
            @{ id = 'B'; what = 'needs the harness'; run = 'exit 1'; builders = $false }
        )
        New-Item -ItemType Directory -Path (Join-Path $repo 'Docs/units') -Force | Out-Null
        foreach ($unit in @('combat', 'vessel', 'hull')) {
            [System.IO.File]::WriteAllText((Join-Path $repo "Docs/units/$unit.md"), "# $unit`n", (New-Object System.Text.UTF8Encoding($false)))
        }
        [System.IO.File]::WriteAllText((Join-Path $repo '.gitignore'), "warmed.txt`n", (New-Object System.Text.UTF8Encoding($false)))
    }
    $config = $config | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText((Join-Path $repo 'process.json'), $config, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText((Join-Path $repo 'a.txt'), "one`n", (New-Object System.Text.UTF8Encoding($false)))
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'base') | Out-Null
    Invoke-Git -Path $repo -Arguments @('branch', 'develop') | Out-Null
    return $repo
}

function Invoke-Script {
    param([string]$Script, [string[]]$Arguments)
    $launch = Get-PowerShellArgs
    $output = & (Get-PowerShellExe) @launch -File $Script @Arguments 2>&1 | Out-String
    return [pscustomobject]@{ Code = $LASTEXITCODE; Output = $output }
}

function New-Message {
    param([string]$Repo, [string]$Text = 'land')
    $path = Join-Path (Split-Path -Parent $Repo) 'msg.txt'
    [System.IO.File]::WriteAllText($path, "$Text`n", (New-Object System.Text.UTF8Encoding($false)))
    return $path
}

function Set-ProcessField {
    # One top-level field in a fixture's process.json, leaving everything else as it was.
    param([string]$Repo, [string]$Name, $Value)
    $path = Join-Path $Repo 'process.json'
    $config = Read-TextUtf8 $path | ConvertFrom-Json
    if ($config.PSObject.Properties.Match($Name).Count) { $config.$Name = $Value }
    else { $config | Add-Member -NotePropertyName $Name -NotePropertyValue $Value }
    [System.IO.File]::WriteAllText($path, ($config | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
}

$results = New-Object System.Collections.Generic.List[object]

function Test-Control {
    param([string]$Name, [scriptblock]$Body)
    if ($Only -and $Name -notlike "*$Only*") { return }
    try {
        $verdict = & $Body
        if ($verdict -eq $true) {
            Write-Host ("  proven      {0}" -f $Name) -ForegroundColor Green
            $results.Add([pscustomobject]@{ Name = $Name; Ok = $true }) | Out-Null
        } else {
            Write-Host ("  DID NOT     {0}   ({1})" -f $Name, $verdict) -ForegroundColor Red
            $results.Add([pscustomobject]@{ Name = $Name; Ok = $false }) | Out-Null
        }
    } catch {
        Write-Host ("  ERRORED     {0}   ({1})" -f $Name, $_.Exception.Message) -ForegroundColor Red
        $results.Add([pscustomobject]@{ Name = $Name; Ok = $false }) | Out-Null
    }
}

Write-Host 'Prove-Lanes' -ForegroundColor Cyan

# ------------------------------------------------------------------------------------ the lane

Test-Control 'seed creates the worktree and its branch' {
    $repo = New-Fixture
    $seed = Invoke-Script $Lane @('seed', 'build', '-Root', $repo)
    if ($seed.Code -ne 0) { return "seed exited $($seed.Code)" }
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    if (-not (Test-Path -LiteralPath $worktree)) { return 'no worktree' }
    if ((Get-GitValue -Path $worktree -Arguments @('rev-parse', '--abbrev-ref', 'HEAD')) -ne 'build') { return 'wrong branch' }
    return $true
}

Test-Control 'seed refuses a lane directory long enough to break MAX_PATH' {
    $repo = New-Fixture -LaneDir 'a-really-long-lane-directory-name'
    $seed = Invoke-Script $Lane @('seed', 'build', '-Root', $repo)
    if ($seed.Code -eq 0) { return 'it was allowed' }
    if ($seed.Output -notmatch 'characters') { return 'refused for another reason' }
    return $true
}

Test-Control 'sync refuses a lane with uncommitted work' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'dirty.txt'), 'x')
    # develop must have moved, or sync short-circuits as up to date before reaching the guard.
    Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'develop') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'b.txt'), 'b')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'on develop') | Out-Null
    Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'working') | Out-Null

    $sync = Invoke-Script $Lane @('sync', 'build', '-Root', $repo)
    if ($sync.Code -eq 0) { return 'it was allowed' }
    if ($sync.Output -notmatch 'uncommitted') { return 'refused for another reason' }
    return $true
}

Test-Control 'the lock refuses a second holder and releases on exit' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $first = Enter-LaneLock -LaneWorktree $worktree -Owner 'first'
    if (-not $first.Ok) { return 'the first holder could not take it' }
    $second = Enter-LaneLock -LaneWorktree $worktree -Owner 'second'
    if ($second.Ok) { return 'a second holder took it' }
    Exit-LaneLock -LaneWorktree $worktree
    $third = Enter-LaneLock -LaneWorktree $worktree -Owner 'third'
    if (-not $third.Ok) { return 'it stayed locked after release' }
    Exit-LaneLock -LaneWorktree $worktree
    return $true
}

Test-Control 'sync does not call a lane''s own lock uncommitted work' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    # A supervisor holding its lane is the ordinary state, not an unusual one -- and it used to make
    # the lane unsyncable, because the lock file is untracked and sat in the way of the guard.
    $held = Enter-LaneLock -LaneWorktree $worktree -Owner 'supervisor'
    if (-not $held.Ok) { return 'could not take the lock' }
    try {
        # develop must have moved, or sync short-circuits as up to date before reaching the guard.
        Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'develop') | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $repo 'b.txt'), 'b')
        Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
        Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'on develop') | Out-Null
        Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'working') | Out-Null

        $sync = Invoke-Script $Lane @('sync', 'build', '-Root', $repo)
        if ($sync.Code -ne 0) { return "sync refused a lane holding only its own lock: $($sync.Output)" }
    } finally {
        Exit-LaneLock -LaneWorktree $worktree
    }
    return $true
}

Test-Control 'status does not count reach''s own files as uncommitted, and still counts everything else' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    $held = Enter-LaneLock -LaneWorktree $worktree -Owner 'supervisor'
    if (-not $held.Ok) { return 'could not take the lock' }
    try {
        # Where Run-Lane writes them: inside the primary checkout's working tree.
        New-Item -ItemType Directory -Path (Join-Path $repo 'Logs/reach-lane/build') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $repo 'Logs/reach-lane/build/status.txt'), "running`n")

        $quiet = Invoke-Script $Lane @('status', '-Root', $repo)
        if ($quiet.Output -match 'uncommitted') { return "reach's own files were counted: $($quiet.Output)" }

        # The other half: a filter that swallowed everything would have passed the line above. Real
        # work in the same trees must still be reported, or the guard has been turned off rather
        # than corrected.
        [System.IO.File]::WriteAllText((Join-Path $repo 'mine.txt'), "mine`n")
        [System.IO.File]::WriteAllText((Join-Path $worktree 'theirs.txt'), "theirs`n")
        $loud = Invoke-Script $Lane @('status', '-Root', $repo)
        if ($loud.Output -notmatch 'uncommitted') { return "real uncommitted work went unreported: $($loud.Output)" }
    } finally {
        Exit-LaneLock -LaneWorktree $worktree
    }
    return $true
}

Test-Control 'lane verbs run inside a lane find every lane where the primary does' {
    # Every other control here runs from the primary, which is how resolving a lane's path against
    # whichever checkout ran the verb passed them all: from inside a lane, `../lanes/build` is one
    # level too deep, every lane reads not seeded, and a builder told to sync from its lane re-seeds.
    $repo = New-Fixture -Builders
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    Invoke-Script $Lane @('seed', 'build-1', '-Root', $repo) | Out-Null
    $builder = Join-Path (Split-Path -Parent $repo) 'lanes/build-1'
    if (-not (Test-Path -LiteralPath $builder)) { return 'the builder was not seeded from the primary' }

    $status = Invoke-Script $Lane @('status', '-Root', $builder)
    if ($status.Output -match 'not seeded') { return "a seeded lane read as not seeded from inside a lane: $($status.Output)" }
    if ($status.Output -notmatch 'build-1\s+build-1') { return "the builder running the verb was not listed: $($status.Output)" }
    $sync = Invoke-Script $Lane @('sync', 'build-1', '-Root', $builder)
    if ($sync.Code -ne 0) { return "sync from inside the lane exited $($sync.Code): $($sync.Output)" }

    # The default path, which names the repository by its folder: from a lane, that is the lane's.
    $named = New-Fixture
    $config = Read-TextUtf8 (Join-Path $named 'process.json') | ConvertFrom-Json
    $config.lanes[0].PSObject.Properties.Remove('worktree')
    [System.IO.File]::WriteAllText((Join-Path $named 'process.json'), ($config | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    Invoke-Git -Path $named -Arguments @('commit', '-qam', 'default lane path') | Out-Null
    Invoke-Git -Path $named -Arguments @('branch', '-f', 'develop', 'working') | Out-Null
    Invoke-Script $Lane @('seed', 'build', '-Root', $named) | Out-Null
    $inside = Join-Path (Split-Path -Parent $named) 'repo-lanes/build'
    if (-not (Test-Path -LiteralPath $inside)) { return 'the default lane path was not seeded from the primary' }
    $defaulted = Invoke-Script $Lane @('status', '-Root', $inside)
    if ($defaulted.Output -match 'not seeded') { return "the default lane path read as not seeded from inside it: $($defaulted.Output)" }
    return $true
}

# --------------------------------------------------------------------------------- the landing

Test-Control 'land refuses while the integration branch is checked out' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'b.txt'), 'b')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'lane work') | Out-Null

    # The thing that makes the object-merge unsafe: somebody has develop checked out.
    Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'develop') | Out-Null

    $land = Invoke-Script $Land @('-Lane', 'build', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -eq 0) { return 'it landed anyway' }
    if ($land.Output -notmatch 'checked out') { return 'refused for another reason' }
    return $true
}

Test-Control 'a clean land is a merge commit on first-parent history' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'b.txt'), 'b')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'lane work') | Out-Null

    $land = Invoke-Script $Land @('-Lane', 'build', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "land exited $($land.Code): $($land.Output)" }

    $head = Get-GitValue -Path $repo -Arguments @('rev-parse', 'develop')
    $parents = Get-GitValue -Path $repo -Arguments @('rev-list', '--parents', '-n', '1', $head)
    if (($parents -split ' ').Count -ne 3) { return 'not a merge commit' }
    return $true
}

Test-Control 'land refuses a tree the lane did not verify' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'b.txt'), 'b')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'lane work') | Out-Null
    $verified = Get-GitValue -Path $worktree -Arguments @('rev-parse', 'HEAD')

    # Something else lands on develop after the lane ran its tiers. The merge now produces a tree
    # nobody has tested, which is exactly the case a green run must not be allowed to claim.
    Invoke-Git -Path $repo -Arguments @('worktree', 'add', '-q', (Join-Path (Split-Path -Parent $repo) 'other'), 'develop') | Out-Null
    $other = Join-Path (Split-Path -Parent $repo) 'other'
    [System.IO.File]::WriteAllText((Join-Path $other 'c.txt'), 'c')
    Invoke-Git -Path $other -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $other -Arguments @('commit', '-qm', 'someone else') | Out-Null
    Invoke-Git -Path $other -Arguments @('checkout', '-q', '--detach') | Out-Null

    $land = Invoke-Script $Land @('-Lane', 'build', '-Message', (New-Message $repo), '-Verified', $verified, '-Root', $repo)
    if ($land.Code -eq 0) { return 'it landed a tree nobody tested' }
    if ($land.Output -notmatch 'did not verify') { return 'refused for another reason' }
    return $true
}

Test-Control 'landing twice reports nothing to land rather than an empty merge' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'b.txt'), 'b')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'lane work') | Out-Null

    Invoke-Script $Land @('-Lane', 'build', '-Message', (New-Message $repo), '-Root', $repo) | Out-Null
    $again = Invoke-Script $Land @('-Lane', 'build', '-Message', (New-Message $repo), '-Root', $repo)
    if ($again.Code -ne 0) { return "second land exited $($again.Code)" }
    if ($again.Output -notmatch 'NOTHING TO LAND') { return 'it did something' }
    return $true
}

Test-Control 'push mode pushes the lane branch and merges nothing locally' {
    $repo = New-Fixture -Mode 'push'
    $bare = Join-Path (Split-Path -Parent $repo) 'remote.git'
    Invoke-Git -Path (Split-Path -Parent $repo) -Arguments @('init', '-q', '--bare', $bare) | Out-Null
    Invoke-Git -Path $repo -Arguments @('remote', 'add', 'origin', $bare) | Out-Null
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    [System.IO.File]::WriteAllText((Join-Path $worktree 'b.txt'), 'b')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'lane work') | Out-Null

    $before = Get-GitValue -Path $repo -Arguments @('rev-parse', 'develop')
    $land = Invoke-Script $Land @('-Lane', 'build', '-Root', $repo)
    if ($land.Code -ne 0) { return "push exited $($land.Code): $($land.Output)" }
    if ((Get-GitValue -Path $repo -Arguments @('rev-parse', 'develop')) -ne $before) { return 'it merged locally in push mode' }
    if (-not (Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/build'))) { return 'nothing reached the remote' }
    return $true
}

# --------------------------------------------------------------------------------- publishing

Test-Control 'a land publishes the integration branch without being asked' {
    $repo = New-Fixture
    $bare = Add-Remote $repo
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "land exited $($land.Code): $($land.Output)" }
    $there = Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/develop')
    if (-not $there) { return 'the integration branch never reached the remote' }
    if ($there -ne (Get-GitValue -Path $repo -Arguments @('rev-parse', 'develop'))) { return 'the remote is at a different commit' }
    return $true
}

Test-Control 'a diverged lane branch does not block publication of the integration branch' {
    $repo = New-Fixture
    $bare = Add-Remote $repo
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    # The lane goes one way and the remote's copy of it goes another, so pushing 'build' can only be
    # refused. This used to be one --atomic push of develop, working and build together, so an
    # abandoned lane branch held the integration branch hostage -- and `publish` recomputed the same
    # doomed list every time it was run.
    [System.IO.File]::WriteAllText((Join-Path $worktree 'lane.md'), 'lane work')
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'in the lane') | Out-Null

    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null
    Invoke-Git -Path $repo -Arguments @('push', 'origin', 'working:build') | Out-Null

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "a diverged lane branch failed the whole land: $($land.Output)" }

    $there = Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/develop')
    if (-not $there) { return 'the integration branch never reached the remote' }
    if ($there -ne (Get-GitValue -Path $repo -Arguments @('rev-parse', 'develop'))) { return 'the remote is at a different commit' }

    # And it must say so rather than passing in silence: that branch really did not publish.
    if ($land.Output -notmatch 'WARNING') { return "it published nothing for the lane and said nothing: $($land.Output)" }
    return $true
}

Test-Control 'a land whose publish is refused fails, and keeps the merge it already made' {
    $repo = New-Fixture
    # A remote that resolves to nothing. The merge is local and succeeds; only the push can fail,
    # which is the one ordering that makes "landed" and "published" come apart.
    Invoke-Git -Path $repo -Arguments @('remote', 'add', 'origin', (Join-Path (Split-Path -Parent $repo) 'not-a-repository.git')) | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null
    $tip = Get-GitValue -Path $repo -Arguments @('rev-parse', 'working')

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -eq 0) { return 'it reported a clean land with nothing published' }
    if ($land.Output -notmatch 'FAILED: publishing') { return 'it failed for another reason' }
    # The merge is not rolled back -- only the publish is owed, and `publish` is what pays it. Without
    # this line the control would pass just as happily on a land that threw the work away.
    $contains = Invoke-Git -Path $repo -Arguments @('merge-base', '--is-ancestor', $tip, 'develop')
    if ($contains.Code -ne 0) { return 'it lost the merge as well' }
    return $true
}

Test-Control 'publish pays the debt a failed land left' {
    $repo = New-Fixture
    Invoke-Git -Path $repo -Arguments @('remote', 'add', 'origin', (Join-Path (Split-Path -Parent $repo) 'not-a-repository.git')) | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null
    Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo) | Out-Null

    # The remote comes back. Nothing needs re-landing; the publish is retried on its own.
    $bare = Join-Path (Split-Path -Parent $repo) 'remote.git'
    Invoke-Git -Path (Split-Path -Parent $repo) -Arguments @('init', '-q', '--bare', $bare) | Out-Null
    Invoke-Git -Path $repo -Arguments @('remote', 'set-url', 'origin', $bare) | Out-Null

    # $paid, not $publish -- see the shadowing note below; the same casing trap applies to $Publish.
    $paid = Invoke-Script $Publish @('-Root', $repo)
    if ($paid.Code -ne 0) { return "publish exited $($paid.Code): $($paid.Output)" }
    if (-not (Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/develop'))) { return 'still unpublished' }
    return $true
}

Test-Control 'landing again after a refused publish publishes, rather than reporting a clean no-op' {
    $repo = New-Fixture
    Invoke-Git -Path $repo -Arguments @('remote', 'add', 'origin', (Join-Path (Split-Path -Parent $repo) 'not-a-repository.git')) | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null
    $first = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($first.Code -eq 0) { return 'the first land did not fail' }

    $bare = Join-Path (Split-Path -Parent $repo) 'remote.git'
    Invoke-Git -Path (Split-Path -Parent $repo) -Arguments @('init', '-q', '--bare', $bare) | Out-Null
    Invoke-Git -Path $repo -Arguments @('remote', 'set-url', 'origin', $bare) | Out-Null

    # The merge is already on the integration branch, so this is the NOTHING TO LAND path. Exiting
    # green there without retrying the push would confirm the exact state that went wrong.
    $again = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($again.Code -ne 0) { return "second land exited $($again.Code): $($again.Output)" }
    if (-not (Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/develop'))) { return 'it reported no-op and left it unpublished' }
    return $true
}

Test-Control 'a lane declared but never seeded does not block the publish' {
    $repo = New-Fixture
    $bare = Add-Remote $repo
    # Naming a ref that does not exist makes git refuse the whole atomic push, so an unseeded lane
    # would take every other ref down with it rather than being skipped.
    $config = Read-TextUtf8 (Join-Path $repo 'process.json') | ConvertFrom-Json
    $config.lanes = @($config.lanes) + @([pscustomobject]@{ name = 'ghost'; branch = 'never-seeded'; worktree = '../lanes/ghost'; command = '/reach:build' })
    [System.IO.File]::WriteAllText((Join-Path $repo 'process.json'), ($config | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'declare a lane nobody seeded') | Out-Null

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "land exited $($land.Code): $($land.Output)" }
    if ($land.Output -notmatch 'PUBLISHED') { return 'nothing was published' }
    if (Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/never-seeded')) { return 'it invented the branch' }
    return $true
}

Test-Control 'a repository with no remote still lands, and says it published nothing' {
    $repo = New-Fixture
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "land exited $($land.Code): $($land.Output)" }
    # Silence here would read exactly like a successful publish, which is the failure this whole
    # mechanism exists to stop.
    if ($land.Output -notmatch 'NOT PUBLISHED') { return 'it did not say so' }
    return $true
}

Test-Control 'a branch carrying no part of the process is left alone, until publishAll' {
    $repo = New-Fixture
    $bare = Add-Remote $repo
    Invoke-Git -Path $repo -Arguments @('branch', 'scratch') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null
    # Not $land: PowerShell variables are case-insensitive, so assigning $land here would shadow the
    # $Land script path for the second Invoke-Script below and run the result object as a file.
    $plain = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($plain.Code -ne 0) { return "land exited $($plain.Code): $($plain.Output)" }
    if (Get-GitValue -Path $bare -Arguments @('rev-parse', '--verify', 'refs/heads/scratch')) { return 'it published a branch nobody asked it to' }

    $opted = New-Fixture -PublishAll
    $optedBare = Add-Remote $opted
    Invoke-Git -Path $opted -Arguments @('branch', 'scratch') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $opted 'note.md'), 'a decision')
    Invoke-Git -Path $opted -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $opted -Arguments @('commit', '-qm', 'a decision') | Out-Null
    $second = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $opted), '-Root', $opted)
    if ($second.Code -ne 0) { return "opted-in land exited $($second.Code): $($second.Output)" }
    if (-not (Get-GitValue -Path $optedBare -Arguments @('rev-parse', '--verify', 'refs/heads/scratch'))) { return 'publishAll took nothing extra' }
    return $true
}

# ----------------------------------------------------------------------------- the primary tree

function Update-Integration {
    # A land, in miniature: the integration ref moves from objects while the primary keeps its own
    # branch checked out, so no file in that working tree changes to say the documents moved.
    param([string]$Repo, [string]$Branch = 'develop')
    $head = Get-GitValue -Path $Repo -Arguments @('rev-parse', $Branch)
    $tree = Get-GitValue -Path $Repo -Arguments @('rev-parse', ($Branch + '^{tree}'))
    $landed = Get-GitValue -Path $Repo -Arguments @('commit-tree', $tree, '-p', $head, '-m', 'a lane landed')
    Invoke-Git -Path $Repo -Arguments @('branch', '-f', $Branch, $landed) | Out-Null
}

Test-Control 'sync -Primary brings the primary checkout up to the integration branch' {
    $repo = New-Fixture
    Update-Integration $repo
    $behind = Invoke-Git -Path $repo -Arguments @('merge-base', '--is-ancestor', 'develop', 'HEAD')
    if ($behind.Code -eq 0) { return 'the fixture was not stale to begin with' }

    $sync = Invoke-Script $Lane @('sync', '-Primary', '-Root', $repo)
    if ($sync.Code -ne 0) { return "sync exited $($sync.Code): $($sync.Output)" }
    $contains = Invoke-Git -Path $repo -Arguments @('merge-base', '--is-ancestor', 'develop', 'HEAD')
    if ($contains.Code -ne 0) { return 'the primary still does not contain the integration branch' }
    return $true
}

Test-Control 'sync -Primary refuses to write the integration delta over uncommitted work' {
    $repo = New-Fixture
    Update-Integration $repo
    [System.IO.File]::WriteAllText((Join-Path $repo 'dirty.txt'), 'half a decision')

    $sync = Invoke-Script $Lane @('sync', '-Primary', '-Root', $repo)
    if ($sync.Code -eq 0) { return 'it synced over them' }
    if ($sync.Output -notmatch 'uncommitted') { return 'refused for another reason' }
    return $true
}

Test-Control 'status gives the primary a row, and calls it stale' {
    $repo = New-Fixture
    Update-Integration $repo
    $status = Invoke-Script $Lane @('status', '-Root', $repo)
    if ($status.Code -ne 0) { return "status exited $($status.Code): $($status.Output)" }
    # Without a row of its own the primary's drift is invisible in the one command an agent runs to
    # see where everything stands, which is how it stayed invisible.
    if ($status.Output -notmatch 'primary') { return 'no primary row' }
    if ($status.Output -notmatch 'STALE') { return 'it did not say the primary was stale' }
    return $true
}

Test-Control 'sync refuses -Primary and a lane name together' {
    $repo = New-Fixture
    $sync = Invoke-Script $Lane @('sync', 'build', '-Primary', '-Root', $repo)
    if ($sync.Code -eq 0) { return 'it picked one silently' }
    if ($sync.Output -notmatch 'two different things') { return 'refused for another reason' }
    return $true
}

Test-Control 'land -Branch publishes a branch that is not a lane' {
    $repo = New-Fixture
    # The primary's own branch, which is how the ideate command publishes. It is not a lane, and
    # -Lane would refuse it -- which is exactly the hole this closes.
    [System.IO.File]::WriteAllText((Join-Path $repo 'note.md'), 'a decision')
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'a decision') | Out-Null

    $land = Invoke-Script $Land @('-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -ne 0) { return "land exited $($land.Code): $($land.Output)" }
    $contains = Invoke-Git -Path $repo -Arguments @('merge-base', '--is-ancestor', 'working', 'develop')
    if ($contains.Code -ne 0) { return 'develop does not contain it' }
    return $true
}

Test-Control 'land refuses the integration branch as its own tip' {
    $repo = New-Fixture
    $land = Invoke-Script $Land @('-Branch', 'develop', '-Message', (New-Message $repo), '-Root', $repo)
    if ($land.Code -eq 0) { return 'it tried' }
    if ($land.Output -notmatch 'integration branch') { return 'refused for another reason' }
    return $true
}

Test-Control 'land refuses naming both a lane and a branch, or neither' {
    $repo = New-Fixture
    $both = Invoke-Script $Land @('-Lane', 'build', '-Branch', 'working', '-Message', (New-Message $repo), '-Root', $repo)
    if ($both.Code -eq 0) { return 'both was allowed' }
    $neither = Invoke-Script $Land @('-Message', (New-Message $repo), '-Root', $repo)
    if ($neither.Code -eq 0) { return 'neither was allowed' }
    return $true
}

# ------------------------------------------------------------------------------------ the audit

Test-Control 'audit names a verb an old shim does not route, and nothing for a current one' {
    $repo = New-Fixture
    $scripts = Join-Path $repo 'Scripts'
    New-Item -ItemType Directory -Path $scripts -Force | Out-Null
    $template = Read-TextUtf8 (Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/reach.ps1')
    [System.IO.File]::WriteAllText((Join-Path $scripts 'reach.ps1'), $template, (New-Object System.Text.UTF8Encoding($false)))
    $current = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($current.Output -match 'does not route') { return "a current shim was reported: $($current.Output)" }
    $old = $template -replace "(?m)^\s*'builders'\s*=\s*'Builders\.ps1'\r?\n", ''
    if ($old -eq $template) { return 'the fixture could not remove a verb, so the control reads nothing' }
    [System.IO.File]::WriteAllText((Join-Path $scripts 'reach.ps1'), $old, (New-Object System.Text.UTF8Encoding($false)))
    $stale = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($stale.Output -notmatch 'does not route: builders') { return "an old shim was not named: $($stale.Output)" }
    return $true
}

Test-Control 'audit reports an unseeded lane and a missing shim' {
    $repo = New-Fixture
    $audit = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($audit.Code -eq 0) { return 'it reported complete on a bare fixture' }
    if ($audit.Output -notmatch 'not seeded') { return 'it did not notice the unseeded lane' }
    if ($audit.Output -notmatch 'reach.ps1') { return 'it did not notice the missing shim' }
    return $true
}

Test-Control 'audit names a missing source cap and findings baseline, and neither once declared' {
    $repo = New-Fixture
    $bare = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($bare.Output -notmatch 'no source cap declared') { return "a repository with no source cap was not told: $($bare.Output)" }
    if ($bare.Output -notmatch 'no findings baseline declared') { return "a repository with no findings baseline was not told: $($bare.Output)" }
    Set-ProcessField -Repo $repo -Name 'source' -Value ([pscustomobject]@{ dirs = @('src'); cap = 600 })
    Set-ProcessField -Repo $repo -Name 'findings' -Value ([pscustomobject]@{ sarif = 'artifacts/sarif'; baseline = 'Scripts/findings-baseline.txt' })
    $set = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($set.Output -match 'no source cap declared|no findings baseline declared') { return "a declared one was still reported: $($set.Output)" }
    return $true
}

Test-Control 'audit notices the integration branch being checked out' {
    $repo = New-Fixture
    Invoke-Git -Path $repo -Arguments @('checkout', '-q', 'develop') | Out-Null
    $audit = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($audit.Output -notmatch 'checked out') { return 'it did not notice' }
    return $true
}

Test-Control 'audit measures the reach version a repository records against the one installed' {
    # The field exists to make version drift visible. It used to gap only on absence and print the two
    # numbers with no verdict, so the state it was invented to catch read as up to date.
    $installed = [string](Get-Field (Read-TextUtf8 (Join-Path (Split-Path -Parent $PSScriptRoot) '.claude-plugin/plugin.json') | ConvertFrom-Json) 'version' '0.0.0')

    $behind = New-Fixture
    Set-ProcessField -Repo $behind -Name 'reach' -Value '0.0.1'
    $old = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $behind)
    if ($old.Code -eq 0) { return 'a repository set up against an older reach reported complete' }
    if ($old.Output -notmatch 'set up against reach 0\.0\.1') { return "it did not name the drift: $($old.Output)" }

    $ahead = New-Fixture
    Set-ProcessField -Repo $ahead -Name 'reach' -Value '99.0.0'
    $new = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $ahead)
    if ($new.Output -notmatch 'only .* is installed here') { return "it did not notice this clone is behind: $($new.Output)" }

    # And the other half: a matching version must not be reported as drift, or the check is just noise.
    $same = New-Fixture
    Set-ProcessField -Repo $same -Name 'reach' -Value $installed
    $match = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $same)
    if ($match.Output -match 'set up against reach') { return "it reported drift against its own version: $($match.Output)" }
    return $true
}

Test-Control 'audit says not adopted when there is no process.json' {
    $repo = New-Fixture
    Remove-Item -LiteralPath (Join-Path $repo 'process.json') -Force
    $audit = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($audit.Code -eq 0) { return 'it reported complete' }
    if ($audit.Output -notmatch 'NOT ADOPTED') { return 'it said something else' }
    return $true
}

# ------------------------------------------------------------------------------- the supervisor

Test-Control 'a lane whose reflog was expired is not reported as reflogs being off' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    # What gc does after gc.reflogExpire, and what a clone does for a branch it never checked out.
    # The branch is healthy and logging is on; only the entries are gone.
    Invoke-Git -Path $worktree -Arguments @('reflog', 'expire', '--expire=all', '--all') | Out-Null

    $count = Get-LaneWorkCount -Path $worktree -Branch 'build' -Since (Get-Date)
    if ($count -ne 0) { return "it counted $count commits from an empty reflog" }
    return $true
}

Test-Control 'a lane with reflogs actually turned off still says so' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    # The other half. Counting zero here would be the false halt the reflog approach replaced, so
    # the cause that genuinely cannot be counted must still refuse.
    Invoke-Git -Path $worktree -Arguments @('config', 'core.logAllRefUpdates', 'false') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('reflog', 'expire', '--expire=all', '--all') | Out-Null

    $threw = $null
    try { Get-LaneWorkCount -Path $worktree -Branch 'build' -Since (Get-Date) | Out-Null }
    catch { $threw = $_.Exception.Message }
    if (-not $threw) { return 'it counted instead of refusing' }
    if ($threw -notmatch 'logAllRefUpdates') { return "refused for another reason: $threw" }
    return $true
}

Test-Control 'the supervisor refuses a lane on the wrong branch' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    Invoke-Git -Path $worktree -Arguments @('checkout', '-q', '-b', 'somewhere-else') | Out-Null

    $supervise = Invoke-Script $Run @('build', '-Root', $repo, '-DryRun')
    if ($supervise.Code -eq 0) { return 'it ran anyway' }
    if ($supervise.Output -notmatch 'not .build.') { return 'refused for another reason' }
    return $true
}

Test-Control 'the supervisor refuses to drive a lane from inside itself' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    # Started from inside the lane with the lane's own process.json, untouched -- where a sync would
    # rewrite the scripts running the loop. This control once set the lane's worktree to '.' to get
    # there, which only named the lane while paths resolved against whichever checkout ran the verb;
    # the real case then resolved to a folder that did not exist, and the guard never fired.
    $supervise = Invoke-Script $Run @('build', '-Root', $worktree, '-DryRun')
    if ($supervise.Code -eq 0) { return 'it ran anyway' }
    if ($supervise.Output -notmatch 'from inside itself') { return 'refused for another reason' }
    return $true
}

Test-Control 'the supervisor refuses a lane command no installed plugin defines' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null

    # A plugin name nothing could have installed. The lane is healthy in every other respect, so every
    # earlier guard passes and this is the one that has to speak -- otherwise the agent is handed a
    # slash command that resolves to nothing and left to improvise.
    Set-ProcessField -Repo $repo -Name 'lanes' -Value @(@{
        name = 'build'; branch = 'build'; worktree = '../lanes/build'; command = '/reach-not-installed:build'
    })

    $supervise = Invoke-Script $Run @('build', '-Root', $repo, '-DryRun')
    if ($supervise.Code -eq 0) { return 'it started anyway' }
    if ($supervise.Output -notmatch 'no plugin') { return "refused for another reason: $($supervise.Output)" }
    return $true
}

# ------------------------------------------------------------------------------ check and watch

function Start-Helper {
    # A child PowerShell running a command, hidden where hiding exists: -WindowStyle is Windows-only,
    # and pwsh elsewhere refuses it rather than ignoring it.
    param([string]$Command, [switch]$Wait)
    $splat = @{ FilePath = (Get-PowerShellExe); ArgumentList = @('-NoProfile', '-Command', $Command); PassThru = $true }
    if ((-not (Test-Path variable:IsWindows)) -or $IsWindows) { $splat['WindowStyle'] = 'Hidden' }
    if ($Wait) { $splat['Wait'] = $true }
    return Start-Process @splat
}

function Invoke-AsAgent {
    # Runs a script as though from the agent session with that process id.
    param([int]$AgentPid, [string]$Script, [string[]]$Arguments)
    $saved = $env:REACH_AGENT_PID
    $env:REACH_AGENT_PID = [string]$AgentPid
    try { return Invoke-Script $Script $Arguments } finally { $env:REACH_AGENT_PID = $saved }
}

function Read-LockPid {
    param([string]$Worktree)
    $path = Get-LockPath $Worktree
    if (-not (Test-Path -LiteralPath $path)) { return 0 }
    return [int](Get-Field (Read-TextUtf8 $path | ConvertFrom-Json) 'pid' 0)
}

function Set-LaneLock {
    # The lock the supervisor writes, held by whichever process the control names.
    param([string]$Worktree, [int]$HolderPid)
    $payload = @{ pid = $HolderPid; owner = 'Run-Lane'; since = (Get-Date).ToString('o') } | ConvertTo-Json -Compress
    [System.IO.File]::WriteAllText((Get-LockPath $Worktree), $payload, (New-Object System.Text.UTF8Encoding($false)))
}

function New-WatchLedger {
    # A run in flight as the supervisor leaves it on disk: a ledger with no last line, and a status
    # older than the stale threshold, which is what one long silent tool call produces.
    param([string]$Repo)
    $runDir = Join-Path $Repo ('Logs/reach-lane/build/' + (Get-Date -Format 'yyyy-MM-dd_HHmmss'))
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    $ledger = Join-Path $runDir 'ledger.txt'
    [System.IO.File]::WriteAllText($ledger, "[10:00:00] lane supervisor -- build -- started`r`n[10:00:01] === run 1 ===`r`n[10:00:02]   tool  Bash`r`n")
    $status = Join-Path $Repo 'Logs/reach-lane/build/status.txt'
    [System.IO.File]::WriteAllText($status, 'lane=build run=1 :: tool  Bash')
    (Get-Item -LiteralPath $status).LastWriteTime = (Get-Date).AddMinutes(-45)
    return $ledger
}

Test-Control 'the check reads a live lock as running and a dead one as not' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    Set-LaneLock -Worktree $worktree -HolderPid $PID
    $held = Invoke-Script $Run @('build', '-Root', $repo, '-Check')
    if ($held.Code -ne 1 -or $held.Output -notmatch 'verdict: RUNNING') { return "a live holder read as exit $($held.Code): $($held.Output)" }

    # A pid that existed and is gone -- what a crashed supervisor leaves behind.
    $gone = Start-Helper -Command 'exit' -Wait
    Set-LaneLock -Worktree $worktree -HolderPid $gone.Id
    $dead = Invoke-Script $Run @('build', '-Root', $repo, '-Check')
    if ($dead.Code -ne 0 -or $dead.Output -notmatch 'NOT RUNNING') { return "a dead holder read as exit $($dead.Code): $($dead.Output)" }
    return $true
}

Test-Control 'a watch follows a quiet supervisor that still holds the lane to its finish' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $ledger = New-WatchLedger -Repo $repo

    # A real process standing in for the supervisor: it holds the lane in silence, then finishes.
    $finish = "Start-Sleep -Seconds 8; Add-Content -LiteralPath '$ledger' -Value '[10:45:00] lane supervisor -- build -- finished after 1 run(s)'"
    $holder = Start-Helper -Command $finish
    Set-LaneLock -Worktree $worktree -HolderPid $holder.Id

    $watch = Invoke-Script $Run @('build', '-Root', $repo, '-Watch')
    $holder.WaitForExit()
    if ($watch.Code -ne 0) { return "exited $($watch.Code): $($watch.Output)" }
    if ($watch.Output -notmatch 'quiet:') { return 'the quiet was not reported' }
    if ($watch.Output -match 'STALE') { return 'a supervisor holding the lane was called stale' }
    if ($watch.Output -match 'tool  Bash') { return 'the per-tool lines were not left out' }
    return $true
}

Test-Control 'a watch calls a supervisor gone without its last line stale' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    New-WatchLedger -Repo $repo | Out-Null

    $watch = Invoke-Script $Run @('build', '-Root', $repo, '-Watch')
    if ($watch.Code -ne 2) { return "exited $($watch.Code), not 2: $($watch.Output)" }
    if ($watch.Output -notmatch 'STALE') { return 'exited 2 for another reason' }
    return $true
}

# --------------------------------------------------------------------------- a session's claim

Test-Control 'a claimed lane refuses a second session, and only its holder releases it' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $first = Start-Helper -Command 'Start-Sleep -Seconds 120'
    $second = Start-Helper -Command 'Start-Sleep -Seconds 120'
    try {
        $claim = Invoke-AsAgent -AgentPid $first.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
        if ($claim.Code -ne 0) { return "the first claim exited $($claim.Code): $($claim.Output)" }
        if ((Read-LockPid $worktree) -ne $first.Id) { return 'the lock does not name the session that claimed it' }

        $check = Invoke-Script $Run @('build', '-Root', $repo, '-Check')
        if ($check.Code -ne 1) { return "run -Check did not see the session: exit $($check.Code)" }

        $rival = Invoke-AsAgent -AgentPid $second.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
        if ($rival.Code -eq 0) { return 'a second session claimed a held lane' }
        if ($rival.Output -notmatch 'held by session') { return "the second claim refused for another reason: $($rival.Output)" }

        $steal = Invoke-AsAgent -AgentPid $second.Id -Script $Lane -Arguments @('release', 'build', '-Root', $repo)
        if ($steal.Code -eq 0 -or (Read-LockPid $worktree) -ne $first.Id) { return 'another session released a lane it did not hold' }

        $release = Invoke-AsAgent -AgentPid $first.Id -Script $Lane -Arguments @('release', 'build', '-Root', $repo)
        if ($release.Code -ne 0 -or (Read-LockPid $worktree) -ne 0) { return "the holder's release did not free the lane: $($release.Output)" }
    } finally {
        Stop-Process -Id $first.Id, $second.Id -Force -ErrorAction SilentlyContinue
    }
    return $true
}

Test-Control 'a session releases its own claim, though it is above the release' {
    # The control above stands each session in with a process beside the prover, so neither is an
    # ancestor of the release -- and a session's agent always is, because every tool call it makes is
    # its descendant. Asking "is the holder above me?" first then reads the session's own claim as a
    # supervisor's, and release leaves it held until the agent exits. The prover is the stand-in here,
    # being above the scripts it runs exactly as an agent is above its tool calls.
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $claim = Invoke-AsAgent -AgentPid $PID -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
    if ($claim.Code -ne 0 -or (Read-LockPid $worktree) -ne $PID) { return "the claim did not take the lock: $($claim.Output)" }
    try {
        $again = Invoke-AsAgent -AgentPid $PID -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
        if ($again.Output -notmatch "already this session's") { return "a second claim did not say the lane was already this session's: $($again.Output)" }
        $release = Invoke-AsAgent -AgentPid $PID -Script $Lane -Arguments @('release', 'build', '-Root', $repo)
        if ($release.Code -ne 0 -or $release.Output -notmatch 'RELEASED') { return "the session's release did not say RELEASED: $($release.Output)" }
        if ((Read-LockPid $worktree) -ne 0) { return 'the lock is still there' }
    } finally {
        Exit-LaneLock -LaneWorktree $worktree
    }
    return $true
}

Test-Control 'a session that ends without releasing frees the lane' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $first = Start-Helper -Command 'Start-Sleep -Seconds 120'
    $second = Start-Helper -Command 'Start-Sleep -Seconds 120'
    try {
        Invoke-AsAgent -AgentPid $first.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo) | Out-Null
        Stop-Process -Id $first.Id -Force
        $first.WaitForExit()
        $claim = Invoke-AsAgent -AgentPid $second.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
        if ($claim.Code -ne 0) { return "a lane whose session died stayed held: $($claim.Output)" }
        if ((Read-LockPid $worktree) -ne $second.Id) { return 'the new claim did not take the lock' }
    } finally {
        Stop-Process -Id $second.Id -Force -ErrorAction SilentlyContinue
    }
    return $true
}

Test-Control 'a run under the supervisor finds its claim made, and leaves the supervisor its lock' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    # A run whose agent the walk cannot find -- a gone pid stands in, as a wrapper breaking the chain
    # leaves one. Its supervisor holding the lane must be answer enough without it.
    $agent = Start-Helper -Command 'exit' -Wait
    try {
        # A real process chain: the stand-in supervisor holds the lane and runs the claim and the
        # release beneath it, as the supervisor runs an agent whose tool calls run them.
        $launch = (Get-PowerShellArgs) -join ' '
        $supervisor = @'
[System.IO.File]::WriteAllText('@LOCK@', ('{"pid":' + $PID + ',"owner":"Run-Lane","since":"x"}'))
$env:REACH_AGENT_PID = '@AGENT@'
& '@PSEXE@' @LAUNCH@ -File '@LANE@' claim build -Root '@REPO@'
"CLAIM=$LASTEXITCODE"
& '@PSEXE@' @LAUNCH@ -File '@LANE@' release build -Root '@REPO@'
"RELEASE=$LASTEXITCODE"
"ME=$PID"
'@
        $supervisor = $supervisor.Replace('@LOCK@', (Get-LockPath $worktree)).Replace('@AGENT@', [string]$agent.Id).
            Replace('@PSEXE@', (Get-Command (Get-PowerShellExe)).Source).Replace('@LAUNCH@', $launch).
            Replace('@LANE@', $Lane).Replace('@REPO@', $repo)
        # A file rather than -Command: Windows strips the double quotes from a command-line argument.
        $file = Join-Path (Split-Path -Parent $repo) 'supervisor.ps1'
        [System.IO.File]::WriteAllText($file, $supervisor, (New-Object System.Text.UTF8Encoding($false)))
        $launchArgs = Get-PowerShellArgs
        $said = (& (Get-PowerShellExe) @launchArgs -File $file 2>&1 | Out-String)
        $me = if ($said -match 'ME=(\d+)') { [int]$Matches[1] } else { -1 }
        if ($said -notmatch 'CLAIM=0') { return "the run's claim was refused under its own supervisor: $said" }
        if ($said -notmatch 'RELEASE=0') { return "the run's release failed: $said" }
        if ((Read-LockPid $worktree) -ne $me) { return "the run's release took the supervisor's lock: $said" }
    } finally {
        Stop-Process -Id $agent.Id -Force -ErrorAction SilentlyContinue
    }
    return $true
}

Test-Control 'a claim finds the agent above it through the shells between' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'

    # A stand-in agent the walk recognises by name: the PowerShell binary, copied or linked as
    # `claude`. Nothing names it in the environment, so only the walk can find it.
    $shell = (Get-Command (Get-PowerShellExe)).Source
    if ((-not (Test-Path variable:IsWindows)) -or $IsWindows) {
        $stand = Join-Path (Split-Path -Parent $repo) 'claude.exe'
        Copy-Item -LiteralPath $shell -Destination $stand
    } else {
        $stand = Join-Path (Split-Path -Parent $repo) 'claude'
        New-Item -ItemType SymbolicLink -Path $stand -Target $shell | Out-Null
    }
    # A shell between the agent and the claim, as a tool call always has one: with the agent as the
    # claim's direct parent, a walk that took the first ancestor whatever it was would pass.
    $launch = (Get-PowerShellArgs) -join ' '
    $dir = Split-Path -Parent $repo
    $between = Join-Path $dir 'between.ps1'
    $outer = Join-Path $dir 'agent.ps1'
    [System.IO.File]::WriteAllText($between, "& '$shell' $launch -File '$Lane' claim build -Root '$repo' | Out-Null; exit `$LASTEXITCODE")
    [System.IO.File]::WriteAllText($outer, "`$PID; & '$shell' $launch -File '$between'; exit `$LASTEXITCODE")
    $saved = $env:REACH_AGENT_PID
    Remove-Item Env:REACH_AGENT_PID -ErrorAction SilentlyContinue
    try { $launchArgs = Get-PowerShellArgs; $said = @(& $stand @launchArgs -File $outer 2>&1); $code = $LASTEXITCODE }
    finally { if ($saved) { $env:REACH_AGENT_PID = $saved } }

    if ($code -ne 0) { return "the claim exited $code under a stand-in agent: $($said -join ' ')" }
    $standPid = [int]([string]$said[0]).Trim()
    if ((Read-LockPid $worktree) -ne $standPid) { return "the lock names pid $(Read-LockPid $worktree), not the agent $standPid above the claim" }
    return $true
}

Test-Control 'a claim with no live agent above it refuses rather than hold the lane for nothing' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Join-Path (Split-Path -Parent $repo) 'lanes/build'
    $gone = Start-Helper -Command 'exit' -Wait
    $claim = Invoke-AsAgent -AgentPid $gone.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo)
    if ($claim.Code -eq 0) { return 'it claimed for a process that is gone' }
    if ($claim.Output -notmatch 'no agent session') { return "refused for another reason: $($claim.Output)" }
    if ((Read-LockPid $worktree) -ne 0) { return 'a lock was left behind anyway' }
    return $true
}

Test-Control 'the supervisor refuses a lane a session holds' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    # A command no plugin is asked for, so the plugin guard passes and the lock is the one to speak.
    Set-ProcessField -Repo $repo -Name 'lanes' -Value @(@{ name = 'build'; branch = 'build'; worktree = '../lanes/build'; command = '/build' })
    $session = Start-Helper -Command 'Start-Sleep -Seconds 120'
    try {
        Invoke-AsAgent -AgentPid $session.Id -Script $Lane -Arguments @('claim', 'build', '-Root', $repo) | Out-Null
        $supervise = Invoke-Script $Run @('build', '-Root', $repo, '-DryRun')
        if ($supervise.Code -eq 0) { return 'it ran beside the session' }
        if ($supervise.Output -notmatch 'already held') { return "refused for another reason: $($supervise.Output)" }
    } finally {
        Stop-Process -Id $session.Id -Force -ErrorAction SilentlyContinue
    }
    return $true
}

# ------------------------------------------------------------------------------------- builders

function New-BuilderFixture {
    # An integrator declaring builders, with it and two builders seeded. Returns the paths.
    $repo = New-Fixture -Builders
    foreach ($name in @('build', 'build-1', 'build-2')) { Invoke-Script $Lane @('seed', $name, '-Root', $repo) | Out-Null }
    $lanes = Join-Path (Split-Path -Parent $repo) 'lanes'
    return [pscustomobject]@{ Repo = $repo; Integrator = (Join-Path $lanes 'build'); One = (Join-Path $lanes 'build-1'); Two = (Join-Path $lanes 'build-2') }
}

function Add-Work {
    param([string]$Worktree, [string]$File, [string]$Message = 'work')
    [System.IO.File]::WriteAllText((Join-Path $Worktree $File), "$File`n", (New-Object System.Text.UTF8Encoding($false)))
    Invoke-Git -Path $Worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $Worktree -Arguments @('commit', '-qm', $Message) | Out-Null
}

Test-Control 'a builder is seeded on a branch of its own, without the integrator''s harness' {
    $f = New-BuilderFixture
    if ((Get-GitValue -Path $f.One -Arguments @('rev-parse', '--abbrev-ref', 'HEAD')) -ne 'build-1') { return 'the builder is not on build-1' }
    if (-not (Test-Path -LiteralPath (Join-Path $f.Integrator 'warmed.txt'))) { return 'the integrator was not warmed, so the control reads nothing' }
    if (Test-Path -LiteralPath (Join-Path $f.One 'warmed.txt')) { return 'the builder was warmed with the integrator''s harness' }
    return $true
}

Test-Control 'a builder of a lane that declares none is refused' {
    $repo = New-Fixture
    $seed = Invoke-Script $Lane @('seed', 'build-1', '-Root', $repo)
    if ($seed.Code -eq 0) { return 'it seeded a builder nobody declared' }
    if ($seed.Output -notmatch "no lane named 'build-1'") { return "refused for another reason: $($seed.Output)" }
    return $true
}

Test-Control 'status lists a seeded builder under its integrator' {
    $f = New-BuilderFixture
    $status = Invoke-Script $Lane @('status', '-Root', $f.Repo)
    if ($status.Output -notmatch 'build-1\s+build-1') { return "build-1 is not listed: $($status.Output)" }
    return $true
}

Test-Control 'a unit is taken by one lane, refused to another, and dropped only by its holder' {
    $f = New-BuilderFixture
    if ((Invoke-Script $Builders @('take', 'combat', '-Root', $f.One)).Code -ne 0) { return 'a free unit was not taken' }
    $second = Invoke-Script $Builders @('take', 'combat', '-Root', $f.Two)
    if ($second.Code -eq 0) { return 'a held unit was taken by another lane' }
    if ($second.Output -notmatch 'held by build-1') { return "refused for another reason: $($second.Output)" }
    $steal = Invoke-Script $Builders @('drop', 'combat', '-Root', $f.Two)
    if ($steal.Code -eq 0) { return 'a lane dropped a unit it does not hold' }
    if ((Invoke-Script $Builders @('drop', 'combat', '-Root', $f.One)).Code -ne 0) { return 'the holder could not drop it' }
    if ((Invoke-Script $Builders @('take', 'combat', '-Root', $f.Two)).Code -ne 0) { return 'a dropped unit was not takeable' }
    $none = Invoke-Script $Builders @('take', 'nosuch', '-Root', $f.One)
    if ($none.Code -eq 0 -or $none.Output -notmatch 'no unit document') { return 'a unit with no document was taken' }
    return $true
}

Test-Control 'a builder holds two units at most' {
    $f = New-BuilderFixture
    if ((Invoke-Script $Builders @('take', 'combat', '-Root', $f.One)).Code -ne 0) { return 'a free unit was not taken' }
    if ((Invoke-Script $Builders @('take', 'vessel', '-Root', $f.One)).Code -ne 0) { return 'a builder holding one unit could not take a second' }
    $third = Invoke-Script $Builders @('take', 'hull', '-Root', $f.One)
    if ($third.Code -eq 0) { return 'a builder holding two units took a third' }
    if ($third.Output -notmatch 'holds 2 unit') { return "refused for another reason: $($third.Output)" }
    if ((Invoke-Script $Builders @('take', 'vessel', '-Root', $f.One)).Code -ne 0) { return 'a builder at the cap was refused a unit it already holds' }
    return $true
}

Test-Control 'ready marks only a builder''s clean tip, and a clean tip is pending' {
    $f = New-BuilderFixture
    Add-Work -Worktree $f.One -File 'one.txt'
    [System.IO.File]::AppendAllText((Join-Path $f.One 'one.txt'), "dirty`n")
    $dirty = Invoke-Script $Builders @('ready', '-Root', $f.One)
    if ($dirty.Code -eq 0 -or $dirty.Output -notmatch 'uncommitted') { return 'a dirty tree was marked ready' }
    Invoke-Git -Path $f.One -Arguments @('checkout', '--', 'one.txt') | Out-Null
    $integrator = Invoke-Script $Builders @('ready', '-Root', $f.Integrator)
    if ($integrator.Code -eq 0 -or $integrator.Output -notmatch 'only a builder') { return 'the integrator marked its own tip ready' }
    if ((Invoke-Script $Builders @('ready', '-Root', $f.One)).Code -ne 0) { return 'a clean builder tip was not marked' }
    $pending = Invoke-Script $Builders @('pending', '-Root', $f.Repo)
    if ($pending.Output -notmatch 'build-1') { return 'a ready tip was not pending' }
    if ((Invoke-Script $Builders @('state', '-Root', $f.One)).Output.Trim() -ne 'pending') { return 'a ready tip the integrator has not merged did not read pending' }
    # Merged into the integrator's lane and not landed: still pending to the integrator, merged to its builder.
    $build = Get-GitValue -Path $f.Repo -Arguments @('rev-parse', 'refs/heads/build')
    Invoke-Git -Path $f.Repo -Arguments @('update-ref', 'refs/heads/build', (Get-GitValue -Path $f.Repo -Arguments @('rev-parse', 'refs/ready/build-1'))) | Out-Null
    if ((Invoke-Script $Builders @('state', '-Root', $f.One)).Output.Trim() -ne 'merged') { return 'a tip merged into the integrator''s lane did not read merged' }
    if ((Invoke-Script $Builders @('pending', '-Root', $f.Repo)).Output -notmatch 'build-1') { return 'a merged tip left the integrator''s pending list' }
    Invoke-Git -Path $f.Repo -Arguments @('update-ref', 'refs/heads/build', $build) | Out-Null
    # A tip already on integration has nothing left to merge.
    Invoke-Git -Path $f.Repo -Arguments @('update-ref', 'refs/ready/build-2', 'develop') | Out-Null
    $pending = Invoke-Script $Builders @('pending', '-Root', $f.Repo)
    if ($pending.Output -match 'build-2') { return 'a tip already on integration was pending' }
    return $true
}

Test-Control 'a rejection needs a reason, hides the tip, stands for the builder, and the next ready tip supersedes it' {
    $f = New-BuilderFixture
    Add-Work -Worktree $f.One -File 'one.txt'
    Invoke-Script $Builders @('ready', '-Root', $f.One) | Out-Null
    $bare = Invoke-Script $Builders @('reject', 'build-1', '-Root', $f.Repo)
    if ($bare.Code -eq 0 -or $bare.Output -notmatch 'says why') { return 'a rejection without a reason was taken' }
    if ((Invoke-Script $Builders @('reject', 'build-1', '-Reason', 'tier B red', '-Root', $f.Repo)).Code -ne 0) { return 'a ready tip could not be sent back' }
    if ((Invoke-Script $Builders @('pending', '-Root', $f.Repo)).Output -match 'build-1') { return 'a sent-back tip was still pending' }
    $standing = Invoke-Script $Builders @('rejection', '-Root', $f.One)
    if ($standing.Code -ne 1 -or $standing.Output -notmatch 'tier B red') { return 'the builder could not read its rejection' }
    if ((Invoke-Script $Builders @('state', '-Root', $f.One)).Output.Trim() -ne 'rejected') { return 'a sent-back tip did not read rejected' }
    Add-Work -Worktree $f.One -File 'fix.txt' -Message 'fix'
    Invoke-Script $Builders @('ready', '-Root', $f.One) | Out-Null
    if ((Invoke-Script $Builders @('rejection', '-Root', $f.One)).Code -ne 0) { return 'a rejection outlived the tip it named' }
    if ((Invoke-Script $Builders @('state', '-Root', $f.One)).Output.Trim() -ne 'pending') { return 'the fixed tip did not read pending' }
    return $true
}

Test-Control 'land refuses a builder, by lane name and by branch' {
    $f = New-BuilderFixture
    Add-Work -Worktree $f.One -File 'one.txt'
    $byLane = Invoke-Script $Land @('-Lane', 'build-1', '-Message', (New-Message $f.Repo), '-Root', $f.Repo)
    if ($byLane.Code -eq 0) { return 'a builder landed by its lane name' }
    if ($byLane.Output -notmatch 'never lands') { return "refused for another reason: $($byLane.Output)" }
    $byBranch = Invoke-Script $Land @('-Branch', 'build-1', '-Message', (New-Message $f.Repo), '-Root', $f.Repo)
    if ($byBranch.Code -eq 0) { return 'a builder landed by its branch' }
    if ($byBranch.Output -notmatch 'never lands') { return "refused for another reason: $($byBranch.Output)" }
    return $true
}

Test-Control 'verify-all in a builder leaves an integrator-only tier to the integrator, and runs it there' {
    $f = New-BuilderFixture
    $inBuilder = Invoke-Script $VerifyAll @('-Root', $f.One, '-SkipGate')
    if ($inBuilder.Code -ne 0) { return "the builder's run did not pass: $($inBuilder.Output)" }
    if ($inBuilder.Output -notmatch 'INTEGRATOR') { return 'the integrator-only tier was not named as the integrator''s' }
    # The control: the same tier, in the integrator, runs -- and its declared failure is a failure.
    $inIntegrator = Invoke-Script $VerifyAll @('-Root', $f.Integrator, '-SkipGate')
    if ($inIntegrator.Code -ne 1) { return "the integrator did not run the tier it owns (exit $($inIntegrator.Code))" }
    return $true
}

Test-Control 'merging a ready tip is the integrator''s work, and a sync of integration is not' {
    $f = New-BuilderFixture
    Add-Work -Worktree $f.One -File 'one.txt'
    Invoke-Script $Builders @('ready', '-Root', $f.One) | Out-Null
    $since = Get-Date
    Start-Sleep -Seconds 1
    Invoke-Git -Path $f.Repo -Arguments @('checkout', '-q', 'develop') | Out-Null
    Add-Work -Worktree $f.Repo -File 'moved.txt' -Message 'integration moved'
    Invoke-Git -Path $f.Repo -Arguments @('checkout', '-q', 'working') | Out-Null
    Invoke-Git -Path $f.Integrator -Arguments @('merge', '--no-ff', '--no-edit', 'develop') | Out-Null
    if ((Get-LaneWorkCount -Path $f.Integrator -Branch 'build' -Since $since) -ne 0) { return 'a sync of integration counted as work' }
    Invoke-Git -Path $f.Integrator -Arguments @('merge', '--no-ff', '--no-edit', 'refs/ready/build-1') | Out-Null
    if ((Get-LaneWorkCount -Path $f.Integrator -Branch 'build' -Since $since) -ne 1) { return 'merging a ready tip did not count as work' }
    return $true
}

function Start-Supervisor {
    # The real supervisor over a stand-in `claude` that succeeds and does nothing -- a run that
    # committed nothing -- so the loop after that run is what is exercised, not the agent.
    param([string]$Repo, [string]$LaneName)
    $bin = Join-Path (Split-Path -Parent $Repo) 'fake-claude'
    New-Item -ItemType Directory -Path $bin -Force | Out-Null
    $result = '{"type":"result","subtype":"success","is_error":false,"result":"nothing to build"}'
    [System.IO.File]::WriteAllText((Join-Path $bin 'claude.cmd'), "@echo off`r`necho $result`r`n", (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText((Join-Path $bin 'claude'), "#!/bin/sh`necho '$result'`n", (New-Object System.Text.UTF8Encoding($false)))
    if (-not ((-not (Test-Path variable:IsWindows)) -or $IsWindows)) { & chmod +x (Join-Path $bin 'claude') }
    $savedPath = $env:PATH
    $env:PATH = $bin + [System.IO.Path]::PathSeparator + $env:PATH
    try {
        $splat = @{ FilePath = (Get-PowerShellExe); ArgumentList = @((Get-PowerShellArgs) + @('-File', $Run, $LaneName, '-Root', $Repo)); PassThru = $true }
        if ((-not (Test-Path variable:IsWindows)) -or $IsWindows) { $splat['WindowStyle'] = 'Hidden' }
        return Start-Process @splat
    } finally { $env:PATH = $savedPath }
}

function Read-Ledger {
    param([string]$Repo, [string]$LaneName)
    $ledger = Get-ChildItem -LiteralPath (Join-Path $Repo "Logs/reach-lane/$LaneName") -Recurse -Filter 'ledger.txt' -ErrorAction SilentlyContinue | Select-Object -Last 1
    if (-not $ledger) { return '' }
    return (Read-TextUtf8 $ledger.FullName)
}

function Wait-ForText {
    param([string]$Repo, [string]$LaneName, [string]$Pattern, [int]$Seconds)
    $until = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $until) {
        if ((Read-Ledger $Repo $LaneName) -match $Pattern) { return $true }
        Start-Sleep -Milliseconds 500
    }
    return $false
}

Test-Control 'the integrator idles while a builder holds its lane, and stops on request while waiting' {
    $f = New-BuilderFixture
    Set-ProcessField -Repo $f.Repo -Name 'lanes' -Value @(@{ name = 'build'; branch = 'build'; worktree = '../lanes/build'; command = '/build'; builders = @{} })
    $holder = Start-Helper -Command 'Start-Sleep -Seconds 180'
    $supervisor = $null
    try {
        if (-not (Enter-LaneLock -LaneWorktree $f.One -Owner 'test' -HolderPid $holder.Id).Ok) { return 'the fixture could not hold the builder lane' }
        $supervisor = Start-Supervisor -Repo $f.Repo -LaneName 'build'
        if (-not (Wait-ForText $f.Repo 'build' 'verdict: IDLE' 90)) { return "it did not idle: $(Read-Ledger $f.Repo 'build')" }
        if ((Read-Ledger $f.Repo 'build') -match 'halting:') { return 'it halted beside a running builder' }
        [System.IO.File]::WriteAllText((Join-Path $f.Repo 'Logs/reach-lane/build/STOP'), 'stop')
        if (-not (Wait-ForText $f.Repo 'build' 'stopped on request .* while waiting' 90)) { return "it did not stop while waiting: $(Read-Ledger $f.Repo 'build')" }
    } finally {
        foreach ($p in @($supervisor, $holder)) { if ($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
    }
    return $true
}

Test-Control 'the integrator with no builder running halts after a run that committed nothing' {
    $f = New-BuilderFixture
    Set-ProcessField -Repo $f.Repo -Name 'lanes' -Value @(@{ name = 'build'; branch = 'build'; worktree = '../lanes/build'; command = '/build'; builders = @{} })
    $supervisor = Start-Supervisor -Repo $f.Repo -LaneName 'build'
    try {
        if (-not (Wait-ForText $f.Repo 'build' 'halting: run 1 committed nothing' 90)) { return "it did not halt: $(Read-Ledger $f.Repo 'build')" }
        if ((Read-Ledger $f.Repo 'build') -match 'IDLE') { return 'it idled with nothing to wait for' }
    } finally {
        if ($supervisor) { Stop-Process -Id $supervisor.Id -Force -ErrorAction SilentlyContinue }
    }
    return $true
}

Test-Control 'a builder waits while its tip is pending, runs again when it lands, and then halts' {
    $f = New-BuilderFixture
    Set-ProcessField -Repo $f.Repo -Name 'lanes' -Value @(@{ name = 'build'; branch = 'build'; worktree = '../lanes/build'; command = '/build'; builders = @{} })
    Add-Work -Worktree $f.One -File 'one.txt'
    Invoke-Script $Builders @('ready', '-Root', $f.One) | Out-Null
    $supervisor = Start-Supervisor -Repo $f.Repo -LaneName 'build-1'
    try {
        if (-not (Wait-ForText $f.Repo 'build-1' 'verdict: WAITING' 90)) { return "it did not wait on its tip: $(Read-Ledger $f.Repo 'build-1')" }
        # The integrator lands it: integration now contains the tip, so nothing is pending.
        $tip = Get-GitValue -Path $f.Repo -Arguments @('rev-parse', 'refs/ready/build-1')
        Invoke-Git -Path $f.Repo -Arguments @('update-ref', 'refs/heads/develop', $tip) | Out-Null
        if (-not (Wait-ForText $f.Repo 'build-1' 'its tip landed' 90)) { return "it did not see its tip land: $(Read-Ledger $f.Repo 'build-1')" }
        if (-not (Wait-ForText $f.Repo 'build-1' 'halting: run 2 committed nothing' 90)) { return "it did not run again and halt: $(Read-Ledger $f.Repo 'build-1')" }
    } finally {
        if ($supervisor) { Stop-Process -Id $supervisor.Id -Force -ErrorAction SilentlyContinue }
    }
    return $true
}

# -------------------------------------------------------------------------- removing and cleaning

$CleanDisk = Join-Path $PSScriptRoot 'Clean-Disk.ps1'

function Get-LanePath {
    # The build lane's worktree, spelt as reach resolves it, so a command line naming it matches.
    param([string]$Repo)
    return [System.IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $Repo) 'lanes/build'))
}

function Start-Holder {
    # A process whose command line names $Path, as an editor or toolchain started on a project does.
    param([string]$Path)
    return Start-Helper -Command ("Start-Sleep -Seconds 120 # `"{0}`"" -f $Path)
}

function New-Aged {
    # A directory with a file in it, last written $Days days ago.
    param([string]$Path, [int]$Days)
    New-Item -ItemType Directory -Path $Path -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $Path 'x.bin'), 'x')
    (Get-Item -LiteralPath $Path).LastWriteTime = (Get-Date).AddDays(-$Days)
}

function New-DiskFixture {
    # Checkouts that ignore cache/ and out/, a disk declaration, and the build lane seeded. The warning
    # defaults to 0% so a control is never reddened by the free space of the machine running it.
    param($Regenerable = @(@{ path = 'cache'; idleDays = 1 }), [double]$WarnPercent = 0)
    $repo = New-Fixture
    [System.IO.File]::WriteAllText((Join-Path $repo '.gitignore'), "cache/`nout/`n", (New-Object System.Text.UTF8Encoding($false)))
    Set-ProcessField -Repo $repo -Name 'disk' -Value @{ warnPercent = $WarnPercent; regenerable = @($Regenerable) }
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'disk') | Out-Null
    Invoke-Git -Path $repo -Arguments @('branch', '-f', 'develop', 'working') | Out-Null
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    return $repo
}

Test-Control 'remove refuses a lane with uncommitted work, names it, and leaves it there' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Get-LanePath $repo
    [System.IO.File]::WriteAllText((Join-Path $worktree 'draft.txt'), 'the only copy')
    $remove = Invoke-Script $Lane @('remove', 'build', '-Root', $repo)
    if ($remove.Code -eq 0) { return 'it was allowed' }
    if ($remove.Output -notmatch 'draft\.txt') { return "the work was not named: $($remove.Output)" }
    if (-not (Test-Path -LiteralPath (Join-Path $worktree 'draft.txt'))) { return 'the work is gone' }
    return $true
}

Test-Control 'remove -Force saves tracked and untracked work to the stash, then removes the lane and keeps its branch' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Get-LanePath $repo
    [System.IO.File]::WriteAllText((Join-Path $worktree 'draft.txt'), "the only copy`n")
    [System.IO.File]::WriteAllText((Join-Path $worktree 'a.txt'), "edited`n")
    $remove = Invoke-Script $Lane @('remove', 'build', '-Root', $repo, '-Force')
    if ($remove.Code -ne 0) { return "remove -Force exited $($remove.Code): $($remove.Output)" }
    if (Test-Path -LiteralPath $worktree) { return 'the lane is still there' }
    $subject = Get-GitValue -Path $repo -Arguments @('stash', 'list', '-1', '--format=%gs')
    if ($subject -notmatch 'lane build removed') { return "no stash names the lane: '$subject'" }
    # An untracked file is saved in the stash's third parent, a tracked edit in the stash itself.
    $draft = Get-GitValue -Path $repo -Arguments @('show', 'stash@{0}^3:draft.txt')
    $edit = Get-GitValue -Path $repo -Arguments @('show', 'stash@{0}:a.txt')
    if ($draft -ne 'the only copy') { return "the untracked file was not saved: '$draft'" }
    if ($edit -ne 'edited') { return "the tracked edit was not saved: '$edit'" }
    if (Get-WorktreeFor -Path $repo -Branch 'build') { return 'git still lists the lane as checked out' }
    if (-not (Get-GitValue -Path $repo -Arguments @('rev-parse', '--verify', '--quiet', 'refs/heads/build'))) { return 'the branch went with it' }
    return $true
}

Test-Control 'remove reports a branch''s unlanded commits, and refuses commits only a detached HEAD holds' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Get-LanePath $repo
    [System.IO.File]::WriteAllText((Join-Path $worktree 'c.txt'), "c`n")
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'unlanded') | Out-Null
    $remove = Invoke-Script $Lane @('remove', 'build', '-Root', $repo)
    if ($remove.Code -ne 0) { return "a clean lane on its branch was refused: $($remove.Output)" }
    if ($remove.Output -notmatch '1 commit\(s\) not on') { return "the unlanded commit was not reported: $($remove.Output)" }

    # The other half: a commit on a detached HEAD is on no branch, so the branch staying keeps nothing.
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    Invoke-Git -Path $worktree -Arguments @('checkout', '-q', '--detach') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $worktree 'd.txt'), "d`n")
    Invoke-Git -Path $worktree -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $worktree -Arguments @('commit', '-qm', 'detached') | Out-Null
    $detached = Invoke-Script $Lane @('remove', 'build', '-Root', $repo, '-Force')
    if ($detached.Code -eq 0) { return 'a commit no branch holds was deleted with the lane' }
    if ($detached.Output -notmatch 'no branch, tag or remote') { return "refused for another reason: $($detached.Output)" }
    return $true
}

Test-Control 'remove refuses a lane something holds' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Get-LanePath $repo
    $held = Enter-LaneLock -LaneWorktree $worktree -Owner 'supervisor'
    if (-not $held.Ok) { return 'could not take the lock' }
    try {
        $remove = Invoke-Script $Lane @('remove', 'build', '-Root', $repo, '-Force')
        if ($remove.Code -eq 0) { return 'it was allowed' }
        if ($remove.Output -notmatch 'held by supervisor') { return "refused for another reason: $($remove.Output)" }
        if (-not (Test-Path -LiteralPath $worktree)) { return 'the lane was deleted anyway' }
    } finally {
        Exit-LaneLock -LaneWorktree $worktree
    }
    return $true
}

Test-Control 'remove refuses a lane a running process has open, and not for a sibling whose name starts the same' {
    $repo = New-Fixture
    Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
    $worktree = Get-LanePath $repo
    $sibling = Start-Holder "$worktree-1"
    $holder = $null
    try {
        $free = Invoke-Script $Lane @('remove', 'build', '-Root', $repo)
        if ($free.Code -ne 0) { return "a process open on a sibling lane refused this one: $($free.Output)" }

        Invoke-Script $Lane @('seed', 'build', '-Root', $repo) | Out-Null
        $holder = Start-Holder $worktree
        $open = Invoke-Script $Lane @('remove', 'build', '-Root', $repo, '-Force')
        if ($open.Code -eq 0) { return 'a lane a process has open was deleted' }
        if ($open.Output -notmatch ("pid {0}\b" -f $holder.Id)) { return "the holding process was not named: $($open.Output)" }
        if (-not (Test-Path -LiteralPath $worktree)) { return 'the lane was deleted anyway' }
    } finally {
        foreach ($p in @($sibling, $holder)) { if ($p) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } }
    }
    return $true
}

Test-Control 'clean deletes an idle cache and keeps one written to recently' {
    $repo = New-DiskFixture
    $worktree = Get-LanePath $repo
    New-Aged (Join-Path $worktree 'cache') 3
    New-Aged (Join-Path $repo 'cache') 0
    $clean = Invoke-Script $CleanDisk @('-Root', $repo)
    if ($clean.Code -ne 0) { return "clean exited $($clean.Code): $($clean.Output)" }
    if (Test-Path -LiteralPath (Join-Path $worktree 'cache')) { return "the idle cache was kept: $($clean.Output)" }
    if (-not (Test-Path -LiteralPath (Join-Path $repo 'cache'))) { return 'the fresh cache was deleted' }
    return $true
}

Test-Control 'clean keeps the newest outputs and deletes the rest' {
    $repo = New-DiskFixture -Regenerable @(@{ path = 'out/*'; keep = 2 })
    foreach ($n in 1..3) { New-Aged (Join-Path $repo "out/$n") (10 - $n) }
    $clean = Invoke-Script $CleanDisk @('-Root', $repo)
    if ($clean.Code -ne 0) { return "clean exited $($clean.Code): $($clean.Output)" }
    if (Test-Path -LiteralPath (Join-Path $repo 'out/1')) { return "the oldest output was kept: $($clean.Output)" }
    foreach ($n in 2, 3) { if (-not (Test-Path -LiteralPath (Join-Path $repo "out/$n"))) { return "one of the newest two, out/$n, was deleted" } }
    return $true
}

Test-Control 'clean refuses a declared path git does not ignore, or that holds a tracked file, and deletes neither' {
    $repo = New-DiskFixture -Regenerable @(@{ path = 'notes'; idleDays = 0 })
    New-Aged (Join-Path $repo 'notes') 3
    $clean = Invoke-Script $CleanDisk @('-Root', $repo)
    if ($clean.Code -eq 0) { return 'it reported success over an entry naming what may be source' }
    if ($clean.Output -notmatch 'does not ignore') { return "refused for another reason: $($clean.Output)" }
    if (-not (Test-Path -LiteralPath (Join-Path $repo 'notes/x.bin'))) { return 'the unignored directory was deleted' }

    $forced = New-DiskFixture
    New-Aged (Join-Path $forced 'cache') 3
    Invoke-Git -Path $forced -Arguments @('add', '-f', 'cache/x.bin') | Out-Null
    Invoke-Git -Path $forced -Arguments @('commit', '-qm', 'a file force-added under an ignored directory') | Out-Null
    (Get-Item -LiteralPath (Join-Path $forced 'cache')).LastWriteTime = (Get-Date).AddDays(-3)
    $tracked = Invoke-Script $CleanDisk @('-Root', $forced)
    if ($tracked.Code -eq 0) { return 'it reported success over a cache holding a tracked file' }
    if ($tracked.Output -notmatch 'tracks 1 file') { return "refused for another reason: $($tracked.Output)" }
    if (-not (Test-Path -LiteralPath (Join-Path $forced 'cache/x.bin'))) { return 'the tracked file was deleted' }
    return $true
}

Test-Control 'clean keeps what a running process has open and what a held lane holds, and deletes both once free' {
    $repo = New-DiskFixture
    $worktree = Get-LanePath $repo
    New-Aged (Join-Path $worktree 'cache') 3
    New-Aged (Join-Path $repo 'cache') 3
    # An editor started on the primary has every cache under it open.
    $holder = Start-Holder ([System.IO.Path]::GetFullPath($repo))
    $held = Enter-LaneLock -LaneWorktree $worktree -Owner 'supervisor'
    try {
        if (-not $held.Ok) { return 'could not take the lock' }
        $busy = Invoke-Script $CleanDisk @('-Root', $repo)
        if (-not (Test-Path -LiteralPath (Join-Path $repo 'cache'))) { return 'a cache under an open project was deleted' }
        if (-not (Test-Path -LiteralPath (Join-Path $worktree 'cache'))) { return 'a cache in a held lane was deleted' }
        if ($busy.Output -notmatch 'open in') { return "the open project was not reported: $($busy.Output)" }
        if ($busy.Output -notmatch 'held by supervisor') { return "the held lane was not reported: $($busy.Output)" }
    } finally {
        if ($holder) { Stop-Process -Id $holder.Id -Force -ErrorAction SilentlyContinue }
        Exit-LaneLock -LaneWorktree $worktree
    }
    # The other half: guards that kept everything would have passed the lines above.
    Start-Sleep -Milliseconds 500
    $free = Invoke-Script $CleanDisk @('-Root', $repo)
    if ((Test-Path -LiteralPath (Join-Path $repo 'cache')) -or (Test-Path -LiteralPath (Join-Path $worktree 'cache'))) { return "nothing was deleted once both were free: $($free.Output)" }
    return $true
}

Test-Control 'clean -WhatIf deletes nothing' {
    $repo = New-DiskFixture
    New-Aged (Join-Path (Get-LanePath $repo) 'cache') 3
    $clean = Invoke-Script $CleanDisk @('-Root', $repo, '-WhatIf')
    if (-not (Test-Path -LiteralPath (Join-Path (Get-LanePath $repo) 'cache'))) { return 'it deleted under -WhatIf' }
    if ($clean.Output -notmatch 'What if') { return "it did not say what it would delete: $($clean.Output)" }
    return $true
}

Test-Control 'clean and lane status warn under the disk threshold, and stay quiet over it' {
    $low = New-DiskFixture -WarnPercent 100
    $clean = Invoke-Script $CleanDisk @('-Root', $low)
    if ($clean.Code -eq 0 -or $clean.Output -notmatch 'WARNING') { return "clean did not warn under 100%: $($clean.Output)" }
    $status = Invoke-Script $Lane @('status', '-Root', $low)
    if ($status.Output -notmatch 'under the 100% warning') { return "status did not warn under 100%: $($status.Output)" }

    $fine = New-DiskFixture -WarnPercent 0
    $quiet = Invoke-Script $CleanDisk @('-Root', $fine)
    if ($quiet.Code -ne 0 -or $quiet.Output -match 'WARNING') { return "clean warned at 0%: $($quiet.Output)" }
    $calm = Invoke-Script $Lane @('status', '-Root', $fine)
    if ($calm.Output -notmatch 'disk\s+\S+ [\d,.]+ GB free') { return "status did not report the disk: $($calm.Output)" }
    if ($calm.Output -match 'warning') { return "status warned at 0%: $($calm.Output)" }
    return $true
}

Test-Control 'audit names lanes with no disk declaration, and nothing once one is declared' {
    $repo = New-Fixture
    $audit = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($audit.Output -notmatch 'nothing declares what a lane may delete') { return "it was not named: $($audit.Output)" }
    Set-ProcessField -Repo $repo -Name 'disk' -Value @{}
    $declared = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($declared.Output -match 'nothing declares what a lane may delete') { return "an explicit empty declaration was still named: $($declared.Output)" }
    return $true
}

# ------------------------------------------------------------------------------------ the overlay

$Promote = Join-Path $PSScriptRoot 'Promote.ps1'
$Backup = Join-Path $PSScriptRoot 'Backup.ps1'

function New-Overlay {
    # A team's repository with a personal overlay in it: the team's history on `main`, pushed to a
    # bare remote, and `me/` holding the process -- excluded through .git/info/exclude, never
    # committed -- with the work on the task branch `me/task`.
    param([object[]]$Tiers = @(@{ id = 'A'; what = 'pure logic'; run = 'exit 0' }), [switch]$Hooks)
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("reach-overlay-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $repo = Join-Path $root 'repo'
    New-Item -ItemType Directory -Path $repo -Force | Out-Null
    $Made.Add($root) | Out-Null
    $utf8 = New-Object System.Text.UTF8Encoding($false)

    Invoke-Git -Path $repo -Arguments @('init', '-q', '-b', 'main') | Out-Null
    Invoke-Git -Path $repo -Arguments @('config', 'user.email', 'f@example.invalid') | Out-Null
    Invoke-Git -Path $repo -Arguments @('config', 'user.name', 'Fixture') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $repo 'team.txt'), "the team's`n", $utf8)
    Invoke-Git -Path $repo -Arguments @('add', '-A') | Out-Null
    Invoke-Git -Path $repo -Arguments @('commit', '-qm', 'team') | Out-Null
    $bare = Add-Remote $repo
    Invoke-Git -Path $repo -Arguments @('push', '-q', 'origin', 'main') | Out-Null

    $overlay = Join-Path $repo 'me'
    New-Item -ItemType Directory -Path (Join-Path $overlay 'Scripts') -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $overlay 'Docs') -Force | Out-Null
    $template = Read-TextUtf8 (Join-Path (Split-Path -Parent $PSScriptRoot) 'templates/reach.ps1')
    [System.IO.File]::WriteAllText((Join-Path $overlay 'Scripts/reach.ps1'), $template, $utf8)
    [System.IO.File]::WriteAllText((Join-Path $overlay 'Docs/ARCHITECTURE.md'), "# Spine`n`nMine.`n", $utf8)
    $config = @{
        project     = 'overlay'
        spine       = @{ path = 'Docs/ARCHITECTURE.md'; cap = 20 }
        documents   = @{ committed = $false; backup = '../../backup' }
        integration = @{ mode = 'promote'; prefix = 'me/'; base = 'main'; remote = 'origin' }
        lanes       = @()
        tiers       = $Tiers
    } | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText((Join-Path $overlay 'process.json'), $config, $utf8)
    Add-Content -LiteralPath (Join-Path $repo '.git/info/exclude') -Value '/me/'

    Invoke-Git -Path $repo -Arguments @('checkout', '-q', '-b', 'me/task') | Out-Null

    if ($Hooks) {
        # $hookDir and never $hooks: names are case-insensitive, and that one is the -Hooks switch.
        $hookDir = Join-Path $repo '.git/hooks'
        foreach ($hook in @('pre-commit', 'pre-merge-commit', 'pre-push', 'post-commit')) {
            $text = (Read-TextUtf8 (Join-Path (Split-Path -Parent $PSScriptRoot) "templates/hooks/$hook")) -replace "'<you>/'", "'me/'" -replace "'<you>'", "'me'"
            [System.IO.File]::WriteAllText((Join-Path $hookDir $hook), $text.Replace("`r`n", "`n"), $utf8)
            if ((Test-Path variable:IsWindows) -and -not $IsWindows) { & chmod +x (Join-Path $hookDir $hook) }
        }
    }
    return [pscustomobject]@{ Repo = $repo; Overlay = $overlay; Bare = $bare; Root = $root }
}

function Add-TaskWork {
    param($Overlay, [string]$File = 'work.txt')
    [System.IO.File]::WriteAllText((Join-Path $Overlay.Repo $File), "work`n", (New-Object System.Text.UTF8Encoding($false)))
    Invoke-Git -Path $Overlay.Repo -Arguments @('add', '--', $File) | Out-Null
    return (Invoke-Git -Path $Overlay.Repo -Arguments @('commit', '-qm', 'task work'))
}

function Test-RemoteHas {
    param([string]$Bare, [string]$Branch)
    return (Invoke-Git -Path $Bare -Arguments @('show-ref', '--verify', '--quiet', "refs/heads/$Branch")).Code -eq 0
}

Test-Control 'overlay: a script with no -Root finds the one overlay, and only one with a shim' {
    $o = New-Overlay
    Push-Location -LiteralPath $o.Repo
    try {
        $found = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @()
        if ($found.Output -match 'NOT ADOPTED') { return "the overlay was not found from the repository root: $($found.Output)" }
        if ($found.Output -notmatch 'audit -- .*[\\/]me\s') { return "it audited somewhere else: $($found.Output)" }
        Remove-Item -LiteralPath (Join-Path $o.Overlay 'Scripts/reach.ps1') -Force
        $stray = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @()
        if ($stray.Output -notmatch 'NOT ADOPTED') { return "a process.json with no shim beside it was read as a project: $($stray.Output)" }
    } finally { Pop-Location }
    return $true
}

Test-Control 'overlay: promote refuses outside promote mode, off a task branch, and over an uncommitted tree' {
    $repo = New-Fixture
    $objects = Invoke-Script $Promote @('-Root', $repo)
    if ($objects.Code -ne 2 -or $objects.Output -notmatch "integration.mode is 'objects'") { return "objects mode was not refused: $($objects.Output)" }

    $o = New-Overlay
    Invoke-Git -Path $o.Repo -Arguments @('checkout', '-q', 'main') | Out-Null
    $team = Invoke-Script $Promote @('-Root', $o.Overlay)
    if ($team.Code -ne 2 -or $team.Output -notmatch 'not a task branch') { return "a team branch was not refused: $($team.Output)" }

    Invoke-Git -Path $o.Repo -Arguments @('checkout', '-q', 'me/task') | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $o.Repo 'loose.txt'), 'loose')
    $dirty = Invoke-Script $Promote @('-Root', $o.Overlay)
    if ($dirty.Code -ne 2 -or $dirty.Output -notmatch 'uncommitted') { return "an uncommitted tree was not refused: $($dirty.Output)" }
    if (Test-RemoteHas $o.Bare 'task') { return 'something was pushed anyway' }
    return $true
}

Test-Control 'overlay: promote pushes nothing over a failed tier or a skipped one' {
    $failed = New-Overlay -Tiers @(@{ id = 'A'; what = 'fails'; run = 'exit 1' })
    Add-TaskWork $failed | Out-Null
    $red = Invoke-Script $Promote @('-Root', $failed.Overlay)
    if ($red.Code -ne 1 -or $red.Output -notmatch 'NOT PROMOTED: a tier failed') { return "a failed tier did not refuse: $($red.Output)" }
    if (Test-RemoteHas $failed.Bare 'task') { return 'a failed commit was pushed' }
    if (Test-Path -LiteralPath (Join-Path $failed.Repo '.git/reach-promoted')) { return 'a failed commit was recorded as promoted' }

    $skipped = New-Overlay -Tiers @(@{ id = 'A'; what = 'cannot run here'; run = 'exit 0'; requires = 'exit 1' })
    Add-TaskWork $skipped | Out-Null
    $skip = Invoke-Script $Promote @('-Root', $skipped.Overlay)
    if ($skip.Code -ne 1 -or $skip.Output -notmatch 'NOT PROMOTED: a tier was skipped') { return "a skipped tier did not refuse: $($skip.Output)" }
    if (Test-RemoteHas $skipped.Bare 'task') { return 'a skipped commit was pushed' }
    return $true
}

Test-Control 'overlay: promote pushes what passed to the name less the prefix, records it, and never forces' {
    $o = New-Overlay
    Add-TaskWork $o | Out-Null
    $sha = Get-GitValue -Path $o.Repo -Arguments @('rev-parse', 'HEAD')
    $first = Invoke-Script $Promote @('-Root', $o.Overlay)
    if ($first.Code -ne 0) { return "a passing commit was not promoted: $($first.Output)" }
    if ((Get-GitValue -Path $o.Bare -Arguments @('rev-parse', 'refs/heads/task')) -ne $sha) { return 'the remote task branch is not the verified commit' }
    if (Test-RemoteHas $o.Bare 'me/task') { return 'the own branch was pushed' }
    if ((Read-TextUtf8 (Join-Path $o.Repo '.git/reach-promoted')) -notmatch ("(?m)^{0} task$" -f $sha)) { return 'the promotion was not recorded' }

    # A reviewer's commit arrives on the remote branch; promoting over it would discard it.
    $other = Join-Path $o.Root 'reviewer'
    Invoke-Git -Path $o.Root -Arguments @('clone', '-q', '-b', 'task', $o.Bare, $other) | Out-Null
    Invoke-Git -Path $other -Arguments @('-c', 'user.email=r@example.invalid', '-c', 'user.name=R', 'commit', '-q', '--allow-empty', '-m', 'reviewer fixup') | Out-Null
    Invoke-Git -Path $other -Arguments @('push', '-q', 'origin', 'task') | Out-Null
    $theirs = Get-GitValue -Path $o.Bare -Arguments @('rev-parse', 'refs/heads/task')
    if ($theirs -eq $sha) { return 'the reviewer commit never reached the remote, so the control reads nothing' }

    Add-TaskWork $o 'more.txt' | Out-Null
    $second = Invoke-Script $Promote @('-Root', $o.Overlay)
    if ($second.Code -ne 1 -or $second.Output -notmatch 'Never force') { return "a moved remote branch was not refused: $($second.Output)" }
    if ((Get-GitValue -Path $o.Bare -Arguments @('rev-parse', 'refs/heads/task')) -ne $theirs) { return "the reviewer's commit was overwritten" }
    return $true
}

Test-Control 'overlay: the hooks refuse a team-branch commit and every push promote did not make' {
    $o = New-Overlay -Hooks

    Invoke-Git -Path $o.Repo -Arguments @('checkout', '-q', 'main') | Out-Null
    $onTeam = Add-TaskWork $o 'team-work.txt'
    if ($onTeam.Code -eq 0) { return 'a commit on a team branch was accepted' }
    if (($onTeam.Lines -join "`n") -notmatch 'reach-overlay') { return "it was refused, but not by the hook: $($onTeam.Lines -join ' ')" }
    Invoke-Git -Path $o.Repo -Arguments @('reset', '-q', '--hard') | Out-Null
    Invoke-Git -Path $o.Repo -Arguments @('checkout', '-q', 'me/task') | Out-Null

    $mine = Add-TaskWork $o
    if ($mine.Code -ne 0) { return "a commit on the task branch was refused: $($mine.Lines -join ' ')" }

    $unpromoted = Invoke-Git -Path $o.Repo -Arguments @('push', 'origin', 'me/task:task')
    if ($unpromoted.Code -eq 0) { return 'an unpromoted commit was pushed' }
    if (($unpromoted.Lines -join "`n") -notmatch 'no promotion passed') { return "refused, but not for being unpromoted: $($unpromoted.Lines -join ' ')" }

    $own = Invoke-Git -Path $o.Repo -Arguments @('push', 'origin', 'me/task')
    if ($own.Code -eq 0) { return 'the own branch was pushed' }
    if (($own.Lines -join "`n") -notmatch 'Your own branches stay here') { return "refused, but not as an own branch: $($own.Lines -join ' ')" }

    # And the positive half: the hook lets through exactly what promote recorded.
    $promoted = Invoke-Script $Promote @('-Root', $o.Overlay)
    if ($promoted.Code -ne 0) { return "the hook refused a promoted commit: $($promoted.Output)" }
    return $true
}

Test-Control 'overlay: backup mirrors the overlay outside the repository and keeps what it deletes in history' {
    $o = New-Overlay
    $mirror = Join-Path $o.Root 'backup'
    $first = Invoke-Script $Backup @('-Root', $o.Overlay)
    if ($first.Code -ne 0) { return "the backup failed: $($first.Output)" }
    if (-not (Test-Path -LiteralPath (Join-Path $mirror 'Docs/ARCHITECTURE.md'))) { return 'a document was not mirrored' }

    Remove-Item -LiteralPath (Join-Path $o.Overlay 'Docs/ARCHITECTURE.md') -Force
    $decision = New-Message $o.Repo 'the spine is retired'
    $second = Invoke-Script $Backup @('-Message', $decision, '-Root', $o.Overlay)
    if ($second.Code -ne 0) { return "the second backup failed: $($second.Output)" }
    if (Test-Path -LiteralPath (Join-Path $mirror 'Docs/ARCHITECTURE.md')) { return 'a deleted document survived in the mirror' }
    $trail = Invoke-Git -Path $mirror -Arguments @('log', '--format=%s', '--', 'Docs/ARCHITECTURE.md')
    if (@($trail.Lines | Where-Object { $_ }).Count -lt 2) { return 'the history does not hold the deleted document' }
    if ($trail.Lines[0] -ne 'the spine is retired') { return "the decision is not what the history says: $($trail.Lines[0])" }

    Set-ProcessField -Repo $o.Overlay -Name 'documents' -Value @{ committed = $false; backup = '../backup-in-the-tree' }
    $inside = Invoke-Script $Backup @('-Root', $o.Overlay)
    if ($inside.Code -ne 2 -or $inside.Output -notmatch 'inside the repository') { return "a backup inside the repository was not refused: $($inside.Output)" }
    return $true
}

Test-Control 'overlay: audit reads an empty lanes array as declared, and an absent one as a gap' {
    $repo = New-Fixture
    Set-ProcessField -Repo $repo -Name 'lanes' -Value @()
    $declared = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($declared.Output -match 'no lanes declared') { return "an explicit empty array was named: $($declared.Output)" }
    $path = Join-Path $repo 'process.json'
    $config = Read-TextUtf8 $path | ConvertFrom-Json
    $config.PSObject.Properties.Remove('lanes')
    [System.IO.File]::WriteAllText($path, ($config | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
    $absent = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $repo)
    if ($absent.Output -notmatch 'no lanes declared') { return "an absent field was not named: $($absent.Output)" }
    return $true
}

Test-Control 'overlay: audit names missing hooks, backup and base, and nothing once they are there' {
    $bare = New-Overlay
    Set-ProcessField -Repo $bare.Overlay -Name 'documents' -Value @{ committed = $false }
    Set-ProcessField -Repo $bare.Overlay -Name 'integration' -Value @{ mode = 'promote'; prefix = 'me/'; remote = 'origin' }
    $gaps = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $bare.Overlay)
    foreach ($expected in @('hooks are not installed', 'nothing backs them up', 'names no base')) {
        if ($gaps.Output -notmatch $expected) { return "'$expected' was not named: $($gaps.Output)" }
    }
    if ($gaps.Output -match 'no archive declared') { return "an overlay was asked for an archive: $($gaps.Output)" }

    $full = New-Overlay -Hooks
    $none = Invoke-Script (Join-Path $PSScriptRoot 'Audit.ps1') @('-Root', $full.Overlay)
    foreach ($unexpected in @('hooks are not installed', 'nothing backs them up', 'names no base', 'no lanes declared')) {
        if ($none.Output -match $unexpected) { return "'$unexpected' was named on a complete overlay: $($none.Output)" }
    }
    return $true
}

Test-Control 'overlay: every tier is handed REACH_BASE from integration.base' {
    $echo = if ((Test-Path variable:IsWindows) -and -not $IsWindows) { 'echo base=$REACH_BASE' } else { 'echo base=%REACH_BASE%' }
    $o = New-Overlay -Tiers @(@{ id = 'A'; what = 'reads the base'; run = $echo; proves = 'base=main' })
    $all = Invoke-Script $VerifyAll @('-Root', $o.Overlay, '-SkipGate')
    if ($all.Code -ne 0) { return "the tier did not see REACH_BASE=main: $($all.Output)" }
    Set-ProcessField -Repo $o.Overlay -Name 'integration' -Value @{ mode = 'promote'; prefix = 'me/'; base = 'elsewhere'; remote = 'origin' }
    $moved = Invoke-Script $VerifyAll @('-Root', $o.Overlay, '-SkipGate')
    if ($moved.Code -eq 0) { return 'the tier passed on a base it was not given, so the control reads nothing' }
    return $true
}

# ---------------------------------------------------------------------------------------- done

if (-not $Keep) {
    foreach ($path in $Made) { Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue }
}

$failed = @($results | Where-Object { -not $_.Ok })
Write-Host ''
if ($failed.Count -gt 0) {
    Write-Host ("FAIL -- {0} of {1} control(s) did not behave" -f $failed.Count, $results.Count) -ForegroundColor Red
    exit 1
}
Write-Host ("PASS -- all {0} lane control(s) refused what they claim to refuse" -f $results.Count) -ForegroundColor Green
if ($Only) { Write-Host ("  (only those naming '{0}' ran -- the rest are unproven by this run)" -f $Only) -ForegroundColor Yellow }
exit 0
