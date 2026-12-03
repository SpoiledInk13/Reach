# Reach

**A process for building software with coding agents, packaged as a Claude Code plugin.**

Agents are fast enough that the bottleneck stops being *writing* and becomes *knowing what is true*.
Which claims in your docs are still accurate. Which were ever implemented. Which of your guards would
actually catch anything. Reach is a small set of mechanisms that keep those answerable as a project
grows, and a gate that fails the build when they stop being.

---

## The problem it was built for

One project accumulated 1,077 decision records, 662,000 lines of documentation, 218 scripts and an
8,275-line verification gate — around software whose active milestone was still *"click a character
and walk them somewhere."*

Nothing in it was wrong when it was written. The generative defect was that **nothing was ever allowed
to delete anything**, so every artifact was append-only, including the ones written to consolidate the
others. The domain model ran to 9,067 lines; one entry in it was seventy lines long, carried
twenty-five citations, described four retired mechanisms, and contained a dated correction to itself.
The gate, meanwhile, could not see a core file grow 85% under its own watch, because most of its
checks had never been observed failing.

Reach is what survived rebuilding that from scratch. It is deliberately small, and it stays small
because deleting is built into it.

## The four rules

Everything else here is an implementation of these.

1. **Split work by who verifies it**, not by what it touches — your judgement, the machine, or your
   own eyes. Then nothing falls between the roles.
2. **The document is the record, and it is capped.** Caps are what force deletion. Git history is the
   why-trail: no decision records, no supersession notes, no dated corrections, no `(deprecated)`.
3. **No lane addresses another.** Anyone blocked files a question in the document whoever answers it
   already reads. That is the whole coordination protocol, and it needs no scheduler.
4. **Every guard has an observed failure path.** Break it on purpose, watch it go red, restore. A
   check whose failure has never been seen is decoration.

### Rule 2 also applies to the agent's own memory

Worth stating separately, because this is where the defect grows back quietly. An agent that keeps
notes across sessions builds the same shape of artifact the rules above are about: an index loaded
every session, with a hard size limit, that every session may add to and nothing ever removes from.

Compacting such an index is not a smaller version of the fix. It is a different act, and it reduces
by the wrong criterion: length is not the bar, usefulness is. So it cuts the trailing detail and
keeps the leading label and filename, which is backwards — the detail is why the note was loaded,
and the address is only how to find it again. It also raises the share that is irreducible
*address*, so each pass leaves less to compress and the next one falls due sooner. One index ran
through four compactions in six days and came out two-thirds address, with about thirty entries of
headroom left. **Give bytes back by deleting whole lines, never by shortening one.**

The fix is the same one caps force on documents, and it costs nothing here because **the index is a
working set, not the archive** — every note stays on disk and stays greppable, and the index lists
only what you would get wrong without it:

> **A note graduates out of the index once its lesson is stated in a document or enforced by a
> guard.** The document binds every session; the index binds only the sessions that load it. So
> writing the lesson where it binds is the better fix, and evicting the note then loses nothing.

**A line the session itself wrote is not exempt**, and this is the loophole the rule leaks through.
Trimming notes you added an hour earlier does not feel like compaction; it feels like editing your
own draft. It is also the cheapest way to give bytes back, because every other line in the index
would have to be read and judged first. One agent broke this rule the same day it was written, in a
commit titled *tighten this session's index lines*. A note that stops clearing the bar is deleted
whole, and a note that has gone stale is corrected — which is neither, and is always right.

Two things make this safe to do in bulk. Check by concept in the *document's* vocabulary, never the
note's phrasing — searching for the words the note happens to use reports absences that are not
there, and that is the failure mode, because it reads as confirmation. And leave in place anything
you cannot actually locate; the cost of keeping a duplicate is bytes, the cost of evicting something
undocumented is the lesson. Applied once to an index of 224 entries, 24 had already graduated into
documents and were being carried twice.

Reach does not enforce this — it is a property of your agent's memory, not of your repository — but
the same reasoning that caps your documents is what keeps that index from becoming the next
append-only artifact.

## Is this for you?

Honest answer, because the fit is uneven:

| | |
|---|---|
| **Good fit** | One owner, greenfield or actively growing, a backlog of fairly independent pieces, and enough agent throughput that you have stopped being able to verify everything by reading it |
| **Partial fit** | A team repository. Take the gate and the tier contract; skip the document governance — pull requests and review already coordinate humans, and they do it better |
| **Your own corner of one** | A team repository where you want the whole process over your own tasks. A [personal overlay](#a-personal-overlay-on-a-team-repository) runs it from a folder git never sees, and only code, tests and evidence marks reach the team |
| **Bad fit** | A small utility, or a repository that is mostly maintenance. The roster has nothing to say and the ceremony costs more than it returns |

It makes no assumptions about your language, your test framework, or your branching model.

## How to use it

**Requirements:** git, and PowerShell — Windows PowerShell 5.1 or `pwsh` on any platform. The scripts
are written to the 5.1 subset on purpose, so the same commands run locally and in CI.

### 1. Install the plugin — once, in a terminal

```shell
claude plugin marketplace add SpoiledInk13/Reach
claude plugin install reach@reach
```

The first command registers the catalogue and installs nothing; the second installs from it. The
default scope is **user**, so `reach` is then available in every project you open. Use
`--scope project` to commit it to one repository's `.claude/settings.json` for collaborators, or
`--scope local` for yourself in one repository only.

```shell
claude plugin list                  # what is installed, and whether it is enabled
claude plugin details reach         # its components and what they cost in context
claude plugin update reach@reach    # after a new release -- see Upgrading
claude plugin uninstall reach@reach
```

### 2. Adopt a repository — once per project, inside Claude Code

```
/reach:adopt
```

Plugin skills are namespaced, so it is always `/reach:adopt` and never `/adopt` — which means it can
never shadow a command your project already has. If a skill does not appear, run `/reload-plugins`.

This is the conversation described below. It ends with `process.json`, a `Scripts/reach.ps1` you
commit, and a gate you have watched fail.

### 3. Work — the loop, inside Claude Code

Three commands, split by **who verifies the work**. That split is the whole design: it is why nothing
falls between them, and why none of them can quietly do another's job.

```
/reach:ideate        decide, and write it down
/reach:build         implement it, and prove it
/reach:milestone     make it look and sound right, and hand it over
```

| | Owns | Reads | Verified by |
|---|---|---|---|
| `/reach:ideate` | the documents, the architecture, the tooling | everything | **your judgement**, in conversation |
| `/reach:build` | code outside the configured presentation layer | the unit documents | **the machine** — every tier |
| `/reach:milestone` | the presentation layer, including its assertable behavior and tests | the walkthroughs and their unit documents | **the machine** for assertable claims; **your eyes and ears** for the experience |

Code ownership follows `human.layer`; verification follows the claim. A defect in that layer is
milestone's to repair even when a test can catch it. Without `human.layer`, build owns all code and
milestone composes and tunes the experience.

A normal week: **`/reach:ideate`** to decide what a piece of the system *is* and write the contract;
**`/reach:build`** to implement it until nothing is left that it can build without an answer;
**`/reach:milestone`** when there is something a person has to look at. Then back to ideate with
whatever the other two could not answer.

**Only `/reach:ideate` ever answers a question.** When build or milestone hits something it cannot do —
a claim contradicted by the code, a choice no document makes — it does not guess, and it does not ask
you mid-run. It writes one line into the document that blocks it:

```markdown
- Rooms reheat from the corridor they open onto.
  **Open:** `Thermal.cs:88` mixes across every shared edge, not just open ones. Which is the contract?
```

That line is the entire coordination protocol. There is no queue, no ticket system and no scheduler.
`/reach:ideate` finds them with one grep, answers by **rewriting the claim**, and deletes the line in
the same commit — so the answer lands where the next run already reads, rather than in a thread nobody
opens again.

A question filed on a lane is the one exception to "same commit": the line is not on the integration
branch, so the answer cannot delete it. The answering commit says `Answers <lane>'s Open under <unit>
claim <N>`, and the lane deletes the line itself after it syncs the answer in — the merge alone would
not, because the answer rewrites the claim beside the line and leaves the line standing. Every branch git
lists counts as a lane here, so a lane added since the last session is not missed.

Before answering, or before writing that something is undefined, `/reach:ideate` also greps the
**archive** adoption left behind. Unit documents distilled from an older corpus go quiet exactly where
the owner's detailed rulings live, and asking the owner again makes them state it twice. What the owner
ruled is ported whole; a draft nobody ruled on is put to them as a proposal.

**`/reach:milestone` is optional.** If everything your project produces can be asserted, `/reach:build`
owns all of it and walkthroughs would be ceremony. You need it when there is an outcome only a person
can judge.

### 4. Lanes — where the work actually happens

A lane is a persistent **worktree** on its own branch, with its own build cache. `/reach:build` and
`/reach:milestone` each work in one, and never in the checkout you have open.

```shell
pwsh Scripts/reach.ps1 lane seed build     # create the worktree and branch, and warm it
pwsh Scripts/reach.ps1 lane status         # every lane: branch, lock, dirt, how far ahead or behind
pwsh Scripts/reach.ps1 lane sync build     # bring the integration branch in
pwsh Scripts/reach.ps1 lane sync -Primary  # and into your own checkout, which nothing else syncs
pwsh Scripts/reach.ps1 land -Lane build -Message msg.txt -Verified <sha>
pwsh Scripts/reach.ps1 publish              # push those refs again, after one was refused
pwsh Scripts/reach.ps1 lane remove build   # delete a lane this machine no longer runs; its branch stays
pwsh Scripts/reach.ps1 clean               # delete what the checkouts rebuild, and warn when the disk is low
```

Every lane verb runs the same from your checkout or from inside any lane: lane paths resolve against
the main worktree, never the one running the command.

Lanes remove the two collisions that come from two agents sharing one checkout — one index they both
stage into, and one working tree one edits while the other is mid-task. They also mean a command runs
its tiers against **exactly the tree that lands**, where a lane that merely mirrored your source would
be testing something else.

That requires one thing of the repository, and `/reach:adopt` sets it up:

- the **integration branch is checked out nowhere**, so a land advances it by ref while every lane is
  busy — this is the difference between landing and queueing;
- your checkout sits on **its own branch**;
- each lane is a **worktree** on its own long-lived branch.

Landing by ref has one cost and it falls on you: **your own checkout goes stale silently.** Nothing in
a working tree changes when a ref it does not hold moves, so after a lane lands you are reading the
documents as they were before it — an inbox reads empty, a unit's state is whatever it used to be, and
a decision gets made from a document that is no longer true. `lane sync -Primary` is the fix.
`PrimaryIsStale` is the backstop: the gate refuses while your checkout is behind, so such a decision
cannot land even when nobody remembered the first step.

A land is always a merge commit built from objects and swapped in with a **compare-and-swap** against
the integration SHA read once. Read it twice — once to merge, once to swap — and the swap can succeed
against a commit you never merged, silently discarding whatever landed in between. Pass `-Verified`
with the commit you actually ran the tiers against and the land is refused outright if the merge would
produce a different tree.

A land then **publishes**: the integration branch goes to `integration.remote` first, and its push
determines success. Your checkout's branch and the configured lanes' branches are backed up in a
separate atomic push; a refused backup warns without failing the land. A land whose integration
push is refused is not finished — the branch everyone else reads does not carry it, so the next
agent parks on the question this one
answered and the one after re-derives it, while from the disk that holds the merge everything looks
published. If the integration push is refused the land fails with it. The merge is not rolled back,
so nothing needs re-landing: `publish` retries the push alone. A repository with no remote lands anyway and says
it published nothing. Set `integration.publish` to `false` to turn it off, or
`integration.publishAll` to `true` to take every other local branch along best-effort.

On a repository you do not own, set `integration.mode` to `push`: lanes still isolate the work, and
landing stays with the reviewers.

**Lanes cost disk, and nothing in git gives it back.** Each lane is a whole checkout with its own build
cache and its own outputs, so lanes multiply whatever the toolchain writes. Measured on the project
this was built in: one lane at 161 GB, 118 GB of it caches nobody would open again, found only when a
write failed — which reads as a broken build, not a full disk. Two commands give it back:

- `lane remove <lane>` deletes a lane's worktree and keeps its branch. It refuses while anything holds
  the lane, while a running process has it open, and while it has commits only a detached HEAD holds.
  Uncommitted and untracked work refuses too, and is listed; `-Force` saves it to the stash — which
  every worktree shares — before deleting, so nothing but ignored files is ever lost. It reports how
  many of the branch's commits are on no remote, because the branch is now their only copy.
- `clean` deletes what the repository declares regenerable in `disk.regenerable`: a cache once nothing
  has written to it for `idleDays`, outputs past the newest `keep`. It sweeps your checkout and every
  lane, never a worktree reach did not make, and deletes nothing git does not ignore, nothing in a held
  lane, and nothing a running process names on its command line — an editor started on a project has
  every cache under it open. Then it reports each volume and warns below `disk.warnPercent`, as
  `lane status` does too. `clean -WhatIf` deletes nothing; `clean -Install` schedules a daily run that
  warns in a dialog.

**Builders, when one harness is the bottleneck.** If your slow tier needs something only one checkout
can hold — an editor, an emulator, a device — while most of your evidence needs none of it, the build
lane can declare `"builders": {}` and mark each tier that needs the harness `"builders": false`. Then
`lane seed build-1` (and `build-2`, …) makes **builders**: lanes of their own, not warmed with the
harness, that prove every other tier and mark the tip they proved ready. The build lane becomes the
**integrator** — it merges the ready tips, sweeps every tier once over the batch, and lands; a builder
never lands, and `land` refuses one.

```shell
pwsh Scripts/reach.ps1 builders take combat      # one lane per unit, taken before writing in it
pwsh Scripts/reach.ps1 builders ready            # inside a builder: mark its proven HEAD ready
pwsh Scripts/reach.ps1 builders pending          # what the integrator has to merge
pwsh Scripts/reach.ps1 builders reject build-1 -Reason "tier B red: ..."
```

Measured on the project this was built in: proven rows per day rose from about 65 in the week before
two builders to about 240 in their first two days. Not all of that is the split's — the day before it
already reached 156 — but most of what landed came in through the builders' ready tips. Leave builders
out where every tier runs anywhere: a second lane buys the same parallelism without the merge step.

### 5. Unattended — one lane, running itself

```shell
pwsh Scripts/reach.ps1 run build            # until a run commits nothing
pwsh Scripts/reach.ps1 run build -Status -Follow    # from another terminal
pwsh Scripts/reach.ps1 run build -Check     # is anything holding the lane? exit 1 if so
pwsh Scripts/reach.ps1 run build -Watch     # what each run landed, as short events
pwsh Scripts/reach.ps1 run build -Stop      # finishes the run in flight, then stops
pwsh Scripts/reach.ps1 run build-1          # a builder: runs the build command as a builder
```

With builders, the integrator says `IDLE` rather than halting while a builder still runs, and a builder
says `WAITING` while its ready tip is with the integrator; each starts its next run when its cue
arrives — for a builder, its tip merged into the integrator's lane, landed, or sent back.

Or from inside Claude Code: **`/reach:iterate`** checks nothing holds the lane, launches the supervisor
in its own window, and follows it — relaying what each run lands and stopping it when you ask. That
window never builds; every run is still its own process. Whether the supervisor is there is read from
the lane lock rather than from how long ago it last wrote its status, because one long silent tool
call — a whole verification sweep — would otherwise read as a dead supervisor. A build started by hand
holds the same lock (`lane claim build`, which `/reach:build` runs first and releases when it stops), so
the supervisor will not start beside a session and `-Check` sees either.

Each run is a **new agent process**, not another turn in one session. That is the point: several of
`/reach:build`'s stop conditions are *"this session has run long enough to stop trusting its own
memory of the documents"*, and only a fresh process answers them. It halts when a run succeeds and
commits nothing, which means everything buildable is blocked on a question for `/reach:ideate`.

A run that commits nothing is not always a blocked lane, so the supervisor reads how the run ended
first. A run the API failed — a 429 or any 5xx, read from the result's typed status — is retried after
a backoff that doubles with each failure in a row (`-ServerRetryMinutes`, capped by
`-RetryCapMinutes`). A run that failed any other way halts naming the failure, which is nobody's
design question. Each run also starts with background tasks disabled and a two-hour foreground limit,
because `claude -p` kills whatever it left running when its turn ends: a verification sweep sent to the
background is a sweep thrown away. A task killed that way is logged `KILLED AT EXIT`.

> **This runs the agent with permission prompts disabled**, which is the only way an unattended loop
> gets past its first tool call. It is **off unless you ask for it** — set `"unattended": true` on the
> lane — and the setting is printed in the ledger on every run. Use it on a lane whose worktree you
> own, and read `Logs/reach-lane/<lane>/` afterwards.

`-SelfTest` checks the decision, the guards and the renderer in seconds. `-DryRun` runs one whole
iteration against the real lane with a trivial prompt in place of the command — it exists because the
self-test cannot see the loop, and in the original every guard passed on the first real invocation
before it died three lines into the loop body.

### 6. Check it is still complete

```shell
pwsh Scripts/reach.ps1 audit
```

**You do not have to run this yourself.** `/reach:adopt` runs it as its first step on a repository
that has already adopted, shows you the list, and fills what you agree to. Run it directly when you
want the answer without a conversation — a quick check, a sweep across several repositories, or a
step in CI.

Adoption happens once; reach keeps changing. A repository set up against an earlier version is missing
whatever arrived since, and **nothing about that is visible** — the gate passes, the tiers run, and a
mechanism that was never wired in simply never fires. The audit names every gap, why it matters, and
the fix.

Running `/reach:adopt` again on an already-adopted repository reads that list and fills what you agree
to. It does not re-archive or re-classify anything: those steps replace a workflow, and yours has
already been replaced.

### 7. Verify — any time, in a terminal or from CI

```shell
pwsh Scripts/reach.ps1 gate         # the gate alone      0 clean · 1 blocking · 2 refused to start
pwsh Scripts/reach.ps1 all          # gate + every tier   0 pass · 1 fail · 3 something was skipped
pwsh Scripts/reach.ps1 prove        # the plugin's own negative controls
```

Anything after the verb passes straight through:

```shell
pwsh Scripts/reach.ps1 gate -List               # name every check and where it came from
pwsh Scripts/reach.ps1 gate -Check DocumentCaps # run one
pwsh Scripts/reach.ps1 all -Tier A              # run one tier
```

`Scripts/reach.ps1` is written into your repository by `/reach:adopt`, and it exists because the
plugin's scripts live at a path carrying its version number — that path moves every time the plugin
updates, so nothing may hard-code it. The file resolves the installed plugin at run time. Set
`REACH_ROOT` to a checkout of this repository to run a change before publishing it.

### 8. Upgrading — when a new version lands

```shell
claude plugin update reach@reach     # then restart, or /reload-plugins in an open session
```

Then, in each repository that has adopted, run `/reach:adopt`. It audits first, shows what the new
version expects that the repository does not have, and fills what you agree to — including
`Scripts/reach.ps1` itself, which a repository that adopted early may not have at all.

**The marketplace-qualified name is required.** `claude plugin update reach` reports
`Plugin "reach" not found`; `reach@reach` is plugin-name@marketplace-name and works. Naming the
marketplace also refreshes it first, so there is no separate `marketplace update` step.

The second line is the one that is easy to miss and the reason upgrading is not just a plugin command.
A new version can expect things a repository adopted earlier does not have — a config field, a
document, a seeded lane — and **none of that is visible**: the gate passes, the tiers run, and a
mechanism that was never wired in simply never fires. `audit` names every gap and its fix, and
`/reach:adopt` fills what you agree to without re-archiving anything.

Two details worth knowing. Old versions stay in the plugin cache and `Scripts/reach.ps1` resolves the
newest one, so your scripts are current from the next invocation. The **skills** in an already-open
session are not, until you reload — so a session left open across an upgrade can be running new
scripts against old instructions.

### Working on the plugin itself

```shell
claude --plugin-dir ./Reach
```

That reads the directory live with no install, and `/reload-plugins` applies edits mid-session.
Install is for *using* reach; `--plugin-dir` is for *changing* it — an installed copy is a snapshot
pinned to a version and will not see your edits.

## What `/reach:adopt` does

A repository adopts this because the setup it has is not working. So adoption **replaces** what is
there rather than adding beside it — two workflows in one repository means the failed one is still
being read, and "we never deleted anything" is usually why the first one failed.

Replacement is safe because nothing is lost. It is a distillation, not a rewrite:

1. **Read and measure** what exists — instructions, commands, docs, how the project is really built.
2. **Decide how much applies.** On a repository you do not own, it replaces how the *agent* is
   instructed and verified, and leaves the team's own workflow alone — or, for your own tasks only,
   sets up a [personal overlay](#a-personal-overlay-on-a-team-repository) and skips steps 3 and 7.
3. **Tag, then archive.** Every file being replaced is `git mv`'d into an archive directory, whole.
4. **Classify every claim to a named destination — and show you the table before writing anything.**
   Platform gotchas become traps; behaviour rules become claims with evidence attached; build
   invocations become tiers; boilerplate the model already follows is dropped. Anything that cannot
   be placed **stays, flagged** — a claim you cannot classify is one you do not understand well
   enough to delete.
5. **Write `process.json`** — the parameters below.
6. **Prove it**, with the control suite and a real negative control on your repository.
7. **Finish the replacement**, and report what was dropped.

It is a conversation with a sign-off step, not a scaffolder. It will not run unattended, by design:
the judgement is made dozens of times, and a lesson deleted by mistake looks exactly like one that
was never there.

The uncomfortable part is step 4. A document full of confident prose becomes a roster where most rows
have nothing proving them. That is not adoption going wrong — that was already true, and is most of
the value.

## A personal overlay on a team repository

The governance layer assumes one owner who answers every question, which is why a team takes the
universal layer alone. But one contributor can run **all** of it over **their own tasks**, because then
the assumption holds exactly: the owner is the only person who ever reads these documents. Asked *the
universal layer for the team, or a personal overlay for your own tasks?*, `/reach:adopt` sets up the
second like this:

- **One folder, `<you>/`, at the repository root, is the process root.** `process.json`, the documents
  and the shim live there, kept out of git by `.git/info/exclude` — never `.gitignore`, which is the
  team's. A root `CLAUDE.md` (or `CLAUDE.local.md`, where the team tracks one) imports
  `<you>/CLAUDE.md`, which lists the team's instructions as references to read and never move.
- **Every command is `pwsh <you>/Scripts/reach.ps1 <verb>`.** A plugin script run with no `-Root`
  finds the overlay too: when the repository root holds no `process.json`, the one folder directly under
  it holding both `process.json` and `Scripts/reach.ps1` is the root.
- **Evidence is the team's tests**, read from outside the root: `"search": ["../tests"]`.
- **Nothing reach writes is committed** — `"documents": { "committed": false, "backup": "<folder>" }`.
  `backup` mirrors the folder there and commits the mirror, so a deleted document is still in its
  history and `git -C <backup> log -S` is the why-trail. The `post-commit` hook runs it; ideate runs it
  with the decision as the message.
- **There are no lanes and no land** — `"lanes": []`, and `integration` is
  `{ "mode": "promote", "prefix": "<you>/", "base": "origin/main" }`. Work is done on `<you>/<name>`,
  where `<name>` is the branch the team's tracker made, and `promote` replaces land and publish:

```shell
pwsh <you>/Scripts/reach.ps1 promote   # every tier on this exact commit, then push it to <name>, never forced
pwsh <you>/Scripts/reach.ps1 backup    # mirror the overlay, and commit the mirror
```

`promote` refuses a dirty tree, any tier that fails **or is skipped**, and a HEAD that moved while the
tiers ran; it records the commit, then pushes it. The merge request is opened by hand, and merging stays
the reviewers'.

- **The hooks make that the only route.** `templates/hooks/` holds `pre-commit` and `pre-merge-commit`,
  refusing a commit off `<you>/*`; `pre-push`, refusing any push of `<you>/*` and of a commit `promote`
  did not record; and `post-commit`, the backup. `audit` names any that are missing.
- **A tier reads `REACH_BASE`** — `integration.base`, or the integration branch when there is none — so
  a linter on changed lines diffs against what CI diffs against without naming a branch.
- **A check the setup gives nothing to measure says so.** With no committed documents the archive has
  no history to compare, and with nothing advanced under the checkout nothing can be stale; the gate
  prints those `N/A` rather than counting them clean.

## What you get

### `Verify-Gate.ps1` — the blocking gate

A driver that **finds** its checks instead of listing them: one `.ps1` per check, defining one
function named for the file, discovered by reading two directories — the ten that ship here, and
your own. Adding a check never edits the driver. A check the declared setup gives nothing to measure
reports **N/A** and why, rather than passing in silence: a pass that measured nothing reads exactly like
one that measured something.

| Check | Fails when |
|---|---|
| `DocumentCaps` | a document outgrows its line cap, a cap was never set, or nothing was measured at all |
| `SourceCaps` | a source file grows past the cap `source` sets, or a file listed as past it when the cap was set grows past its listed length, stands shorter than it without its line lowered, falls under the cap without its line deleted, or no longer exists. N/A with no `source` |
| `ArchiveImmutable` | the archive is edited, renamed or pruned — in the working tree or in a commit this branch carries, and additions are fine. N/A with no archive, or with documents git does not hold |
| `ClaimsAreProven` | a unit is marked built with claims nothing proves; evidence names a claim no document makes; an `*(owed)*` mark sits where it should not; a built unit holds a question it does not owe |
| `ContractIsDeclared` | a roster row has no unit document, a document's `**Contract:**` header is neither `none` nor `partial`, or prose asserts a unit's contract state that only its header may state |
| `DocLinks` | a maintained document links to something that no longer exists |
| `AdoptionCounts` | a recorded line count stops matching its file, so a stalled adoption stays visible |
| `TriageLines` | a walkthrough's arrow line disagrees with the row it names — calling a built row owed, which parks a ready step, or naming an owed row without the mark, which sends the lane at work that is not there |
| `WalkthroughReferences` | a document names a walkthrough by number or by position, both of which move when a confirmed entry is deleted, or by a sentence the list no longer states |
| `PrimaryIsStale` | the primary checkout is behind the integration branch, so its documents are not the ones the next reader sees. N/A where the reviewers land |

```shell
pwsh Scripts/reach.ps1 gate
pwsh Scripts/reach.ps1 gate -List
pwsh Scripts/reach.ps1 gate -Check DocumentCaps
```

### `Verify-All.ps1` — the gate plus every tier, one verdict

Your tiers are yours. The **contract** between them is not:

- cheapest first, so red arrives in seconds rather than minutes;
- a non-zero exit is never a pass — and neither is every zero, so a tier that has been bitten by a
  tool reporting success having recompiled nothing declares a `proves` pattern its output must match;
- a tier that **could not run** is reported `SKIPPED` and the run exits **3**. It is never folded
  into a pass: a green that quietly covers less than yesterday is worse than a failure, because it is
  a failure you will not go looking for;
- a tier marked `human` is never run. If an outcome can only be verified by looking at it or
  listening to it, nothing that runs may claim otherwise;
- a change **no tier reads** runs the gate alone. `unread` in `process.json` lists the path prefixes
  no tier reads, and when every path changed since the tree met the integration branch starts with one,
  the verdict says so instead of running the tiers; `-Plan` prints that decision and runs nothing. It is
  empty until you measure what your tiers read — a document a test parses is not unread, however
  document-like it looks;
- every tier runs from the process root with `REACH_BASE` set to what "changed" is measured from —
  `integration.base`, or the integration branch — so a tier that diffs never names a branch itself.

### `Findings.ps1` — what the analyzers find, held so it only shrinks

A code-smell or duplication detector that only reports gets read for a while and then not at all: one
project ran SonarQube's C# rules as an advisor for months, tuned the report with care, and ended with as
many findings as it began. So reach does not ship a detector — they are per language — but holds whatever
yours finds. The tier that runs the analyzers writes SARIF into the folder `findings.sarif` names, which Roslyn analyzers,
ESLint, ruff, Semgrep and jscpd all can, and then runs:

```shell
pwsh Scripts/reach.ps1 findings          # fail on a count past the baseline, a file and rule it does not list, or a count that fell
pwsh Scripts/reach.ps1 findings -Lower   # write what fell; never raises a count
pwsh Scripts/reach.ps1 findings -Seed -From <tree>,<tree>   # once, at adoption: the most each count stood at over every tree
```

Findings are counted per file and rule, never by line, so moving code does not churn the list. A finding
is fixed by moving a responsibility into a named pattern, never by a suppression comment, so a suppressed
finding is still counted; a rule wrong for the codebase is silenced in the analyzer's own configuration, for
all of it, with its reason. A count that fell fails until `-Lower` writes it, so a fixed finding cannot come
back unnoticed. Nothing to read is refused rather than passed, since a tier whose analyzers wrote nowhere
would otherwise pass forever.

### `Prove-Gate.ps1` and `Prove-Lanes.ps1` — evidence none of it is decoration

A hundred and twenty-seven controls across two suites, run together:

```shell
pwsh Scripts/reach.ps1 prove
```

**Forty-five gate and findings controls.** Thirty each break one thing, require the gate to go red **for
that specific check**, restore it, and require green again. Six require a green to mean what it says: a check
with nothing to measure says `N/A` rather than passing in silence, evidence outside the root counts, and a
listed path may hold a space. Nine drive `findings`: a finding past its baseline fails naming the file and the
rule, one held at it passes, no SARIF to read is refused rather than passed, a baseline is never seeded twice,
`-Lower` never raises a count, a count that fell fails until it is written, a suppressed finding is still
counted, a path with a space reads back, and a seed over several trees keeps the most each count stood at.

**Eighty-two lane, landing, supervisor, audit, disk and overlay controls.** Each breaks one assumption landing depends
on and requires the refusal to come from the guard it names — the integration branch being checked out,
a tree nobody verified, a lane on the wrong branch, a supervisor driving a lane from inside itself, a
second holder of the lock, a builder trying to land, a lane removed with unsaved work or a process open in
it, a cache deleted that git does not ignore, a promotion over a skipped tier or a reviewer's commit, a push
the overlay hooks should refuse.
Landing advances a shared ref from objects while other work may be arriving, so it is the most
dangerous code here and gets the most controls.

All three conditions matter. Red proves the check can fire; *red from the named check* stops a check
being believed for years because something else was failing; green-after-restore proves the red was
caused by the break rather than by something ambient.

## `process.json`

One file at the process root — your repository root, or an overlay's folder. Everything reads it, and
every path in it is relative to it.

| Field | Means |
|---|---|
| `spine` | `{ path, cap }` — the one architecture document and its line cap |
| `roster` | `{ path, cap }` — the roster of units, when it is its own document rather than part of the spine. Keep it separate: a split costs a roster row, and a row competing with the architecture for a line means a full spine blocks every split |
| `unit` | `{ noun, dir, cap }` — what you call a unit of the system, where its documents live, their cap |
| `evidence` | `{ noun, mark, search, files, heading }` — what proves a claim, and how it is marked. `search` may reach outside the root: an overlay reads the team's tests at `../tests` |
| `caps` | any other document → its cap |
| `archive` | the read-only directory replaced files move into. An overlay replaces nothing and declares none |
| `documents` | `{ committed, backup }` — `committed: false` says git never holds the documents, as in an overlay, and `backup` is the folder `backup` mirrors them into and commits |
| `checks` | where your own gate checks live (default `Scripts/gate-checks`) |
| `source` | `{ dirs, extensions, cap, list, skip }` — the code held to a size: a file past `cap` lines holds more than one responsibility, and `list` names the files already past it at their lengths, which only shrink |
| `findings` | `{ sarif, baseline, skip }` — where the tier running the project's analyzers writes SARIF, and the committed list of findings per file and rule that `findings` holds them to, which only shrinks |
| `human` | `{ doc, noun, layer }` — the walkthrough document `/reach:milestone` reads, and the presentation layer it owns outright. Omit `layer` and it owns no code; omit the key entirely if nothing needs a person to judge it |
| `adoption` | the adoption work list, while one exists |
| `unmaintained` | directories no link check should read |
| `tiers` | ordered, cheapest first: `{ id, what, run, requires, proves, cost, human, builders }` — `builders: false` leaves a tier to the integrator |
| `integration` | `{ branch, primary, mode, remote, base, prefix }` — where lanes land. `mode` is `objects`, `push`, or `promote` for an overlay, which has no `branch` and promotes `<prefix><name>` to `<name>`. `base` is what tiers diff against as `REACH_BASE` (default `branch`) |
| `lanes` | `[{ name, branch, worktree, command, warm, unattended, builders }]` — `warm` takes `{ run }` or `{ copy }`; `builders` takes `{ worktree, warm }`, the worktree a pattern with `{n}` (default: the lane's, plus `-<n>`). `[]` says one checkout is the whole of it |
| `disk` | `{ warnPercent, regenerable }` — the free space under which `clean` and `lane status` warn (default 15), and what `clean` may delete in every checkout: `[{ path, idleDays, keep }]`, `path` relative and wildcarded, e.g. `{ "path": "node_modules/.cache", "idleDays": 1 }` or `{ "path": "dist/*", "keep": 2 }`. `"disk": {}` says nothing a lane writes rebuilds itself |
| `reach` | the plugin version this repository was set up against, so `audit` can measure the gap |

```json
{
  "project": "example",
  "spine":    { "path": "Docs/ARCHITECTURE.md", "cap": 600 },
  "roster":   { "path": "Docs/roster.md", "cap": 80 },
  "unit":     { "noun": "system", "dir": "Docs/systems", "cap": 500 },
  "evidence": { "noun": "scenario", "mark": "// scenario:", "search": ["Tests"] },
  "archive":  "Reference",
  "checks":   "Scripts/gate-checks",
  "tiers": [
    { "id": "A", "what": "pure logic",       "run": "npm test",        "cost": "~2s" },
    { "id": "B", "what": "integration",      "run": "npm run e2e",     "requires": "docker info", "cost": "~40s" },
    { "id": "C", "what": "the real artifact","run": "npm run build",   "proves": "compiled \\d+ modules" },
    { "id": "D", "what": "the owner's eyes and ears", "human": true }
  ]
}
```

**Set every cap from the document's own size plus a small margin.** Never inherit a number from
another project — a cap only does its work while it pinches, and raising one is a conversation with a
stated reason, never an edit.

## Writing your own checks

Drop a `.ps1` into the directory `checks` names. The filename is the check name and it defines one
function called `Test-<filename>`:

```powershell
# Scripts/gate-checks/MigrationsAreOrdered.ps1
function Test-MigrationsAreOrdered {
    # $RepoRoot, $Process, Get-Field, Read-TextUtf8, Get-LineCount are all in scope.
    Add-Failure "0042 runs before 0041. Renumber it, or the deploy applies them out of order."
}
```

Two rules keep this from becoming the eight-thousand-line gate it replaced:

- **Add a check when a real defect proves one is wanted**, never pre-emptively.
- **Prove its failure path before you trust it**, then delete it if it never catches anything again.

## Status

Early, and honest about which parts have been through a fire.

**Proven:** the gate and its ten checks, the findings baseline, the tier contract, the lane and landing guards, the
builder split, the supervisor's decision about whether a run did anything, and an overlay's promotion,
hooks and backup — a hundred and twenty-seven controls, each watched to fail for its own named reason and pass again, by a script you can run.

**Weathered on one project:** the commands, lanes, builders and the unattended supervisor drive one
downstream project daily, and most recent fixes are seams it found — a lane verb that only worked from
the primary checkout, a session that could not release its own claim, an API outage read as a blocked
lane. Each became a control that was watched red first.

**Not yet:** a second adoption. One project's seams are not every project's, and that is what a 0.x is.

## Licence

MIT.
