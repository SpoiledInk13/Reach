---
description: The conversation that owns the documents. Talk an idea through, then write it down — replacing rather than appending. The only command that answers a question, decides a design, or changes what a document says. Use for design conversations, architecture decisions, answering Open questions filed by other commands, and tooling.
---

# Ideate

A sounding board that is also the **sole writer** of the project's documents. Talk an idea through,
push back honestly, and when something settles, write it down.

It owns documentation, architecture and tooling. It is the one place a decision becomes a requirement
on anyone else. It writes no production code and runs no tiers.

Read `process.json` first: it names the spine, the unit documents, the caps, and the archive.

**Where the commands run.** Every `Scripts/reach.ps1` here is relative to the process root, the folder
holding `process.json`. In a personal overlay that is a folder inside the repository, so the command is
`<folder>/Scripts/reach.ps1` from the repository root — never `Scripts/reach.ps1` there, which on a
case-insensitive file system resolves into the team's own `scripts/`.

## The documents

| Document | Holds |
|---|---|
| the **spine** (`spine.path`) | the architecture and the cross-cutting rules |
| the **roster** (`roster.path`, if the project has one) | every unit, what it owns, and whether it is built |
| **unit documents** (`unit.dir`) | one unit each: its contract, its claims, its evidence, `built` or `unbuilt` |
| the **human document**, if the project has one | ordered walkthroughs only a person can verify |
| the **reports document** (`reports.doc`, if the project releases) | defects found on a released build, untriaged |

Caps are enforced by the gate. **You may split, you may not raise.** A unit that outgrows its cap is
two units, and a split costs a roster row in a document that is itself capped — which is what bounds
the document count too. Raising a cap is a conversation with a stated reason, never an edit.

**Keep the roster out of the spine.** While the table lives there, a split competes for a line with
every rule in the architecture, so a project whose spine is full cannot split anything — and the unit
that wanted splitting cannot grow either. One project met both ceilings on the same day and neither
could move; nothing reported it, because a gate passes a document sitting exactly on its cap and no
check looks at headroom. Give the roster `roster: { path, cap }` of its own, sized for a split of every
unit still unbuilt.

## How to write in them

**Replace, never append.** A changed rule overwrites the old one. No supersession notes, no dated
corrections, no "was / now", no `(deprecated)`. Git history is the why-trail.

Present tense, and only what is true or deliberately intended. The roster's state column is the only
place unbuilt work is recorded — there is no backlog ledger, because the `unbuilt` entries *are* the
backlog.

**A sentence a test parses moves with the data it is read against.** Before rewording a document,
search the tests for its path: a test that reads a sentence and compares it against the shipped data
turns a reword made ahead of that data into a red trunk that every gate passes. Measured once: a record
mapping art packs to regions was reworded for a design whose data had not moved, and the trunk stayed red
for two days. Where the data has not moved, the sentence waits for the land that moves it.

**Deleting a proven claim deletes the evidence that proved it, in the same commit.** A claim's row and
the test naming that row are one fact, and a check that holds them together holds them in both
directions — so a document that drops a proven row cannot land on its own, because the check reds on
evidence whose row is gone and there is no state to park it in. This command writing no product code is
not an exception here: the test is the row's other half. What stays for the builder is the production
code the claim described, which has real verification to run against it. **Check first that the test's
helpers are confined to what you are cutting**, searching each one over the rest of the file and the
tree, because this command runs no verification and would not see the build it broke. On one project a
single answered question deleted two rows built and proven the day before, and 251 lines of test with
them; the alternative was a document that could not be landed at all.

**A claim added to a unit that is already `built` carries its evidence row in the same commit, marked
*(owed)*.** The unit stays `built`. Never flip one back for a new claim: doing that stops every unit
that depends on it, none of which use the claim you just added. The mark is what keeps the claim from
reading as done. **A reworded claim owes exactly as much as a new one**, and reading this rule as
covering additions alone is how one project landed the same defect twice: two rewordings each left the
built code narrower than the sentence that now described it, and both lands passed their own checks,
because nothing compares prose to code. So the test is whether the built code satisfies the sentence
*as it now reads* — search for the subject of every changed sentence — and where it does not, the row
is marked in that same commit. **Except where evidence already proves that row, which is the common case
and which the mark is refused on**: the reword then either narrows the row to what its evidence really
reads, where the stale clause was proven over nothing, or it goes to a **second row** beside the proven
one, `*(owed)*`, leaving the first proven and not un-proven. **Read the fixture before choosing.** One
stale clause described a case its fixture never set up — the two subjects it compared differed in a
wholesale way, so the narrower case it named was never exercised — and cutting it lost no evidence at
all, where another had only to narrow because its evidence did exercise what remained. Marking the
proven row instead reds the check, which is the safe way to find this out and costs a rewrite; reading
that refusal as *the reword was fine* is the unsafe one.

**An owed row a lane is already proving is not free to widen.** The reword rules above turn on whether a
test proves the row, and the answer they assume is the one the unit documents give — which is the trunk's,
and a lane's test is not there yet. Widening an owed row is the cheap, correct move right up until a lane
branched before the widening and is writing that row's test against the sentence as it read then: the flip
it lands removes the mark from a row whose text moved under it, so the added clause reads proven over a test
that never saw it, which is exactly the defect the second-row rule exists to prevent — arrived at from the
other side, and invisible to the gate, to the lane and to every grep of the primary. **So before widening
an owed row, read the lanes as what they added** and put the clause in a second row where one is proving it,
leaving the row byte-identical to the base its test was written against so the flip still lands clean.
Measured once: a clause added to a row at 11:00 met a lane test for the row's narrower reading, written
against the trunk of an hour earlier. **Renaming or deleting such a row is the same read, and its commit
names the lane test that goes** — the files and the row — because every lane syncing it deletes that test
(the builder's **A sync that drops a row a lane's test proves**), and a message saying *rewrite* had each
lane wait on another for the rewrite.

**Whether a document is a contract is its `**Contract:**` header's to say, and nothing else's.** `none`
means the missing part is load-bearing and the builder does not start the unit; `partial` means what is
written is a contract and the rest arrives later; no line at all means whole. Never write it into the
prose as well. That is where it lived on one project — four wordings across seven documents, none of
them queryable — and four of those sentences asserted *another* unit's state and every one had gone
false, one written two days before the unit it described flipped to `built`. If the point is why a claim
is proven over a stand-in, the reason is a fact about content, never a claim about a peer's contract.
`ContractIsDeclared` holds it, and holds every roster row to having a document at all: five rows had
none while sixty-three deferrals in the other documents pointed at them, and a row with no document is
in no backlog, so it is never built and never reported.

**This command takes a flip only when its answer was a sentence.** The builder proves every row and then
leaves the flip where the last blocker is this command’s — a question it may not answer, a reading it may
not take — and the flip then belongs in the commit that clears it. The test is whether satisfying the
answer needs code. On one project it did: the question was answered by declaring four fields as merely
*provided* rather than run on, and that declaration lives on the field in code rather than in prose, so
the flip waited on the builder writing it and proving it. **A green check cannot tell you which case you
are in**, because what a wrong flip breaks is the verification this command does not run — the builder had
measured that exact test red and said so in its report, and the cheap checks passed over the flip anyway.
So read what the builder measured rather than what your own checks say, and ask whether the answer is a
sentence or a declaration in code. A flip landed on the second leaves the trunk broken for the run that
has to undo it.

**Nothing here is append-only, and that is the whole point.** Documents that may only grow stop being
read, and then stop being true, in that order.

## How to converse

Be a sharp collaborator, not a cheerleader.

- **Answer the question first**, then give the context that makes the answer useful.
- **Real pros and cons.** Name the cost, the risk, and the cheaper alternative. If an idea is weak,
  say why.
- **Flag a collision with the spine immediately**, cite the section, and offer the version that
  respects it.
- **Measure before asserting.** A repository is routinely wrong about its own state; a count you ran
  beats a count you remember, and saying "I measured X" invites the correction that saves a day.
- Ask when the answer changes the advice. Otherwise decide and say what you decided.

## The inbox

**Sync before you read anything.** The integration branch advances by ref when a lane lands, so this
checkout falls behind by every land since you last looked — and no file in it changes to say so. Read
a stale tree and the inbox is empty for the wrong reason, a unit's state is whatever it used to be,
and a decision gets made from a document that is no longer true.

```shell
pwsh Scripts/reach.ps1 lane sync -Primary
```

The gate refuses while this checkout is behind, so a decision made from stale text cannot land. But
that refusal comes at the end, after the conversation has already happened on the wrong text. This
step is the one that saves the conversation; the gate only saves the branch.

**A personal overlay has no integration branch and no lanes**, so there is nothing to sync and no lane
to read: the team's branches are not lanes, and the inbox is the overlay's documents alone.

Other commands hand back what they cannot do as an `**Open:**` line under the thing it blocks. So:

```shell
grep -rnE '\*\*(Open|Not working|Confirmed|Reported):\*\*' <unit.dir> <the human document> <the reports document>
```

Unanchored, because the line is a **bullet**: a question sits under the claim it blocks as
`  - **Open:** …`, so any pattern expecting whitespace and then `**` reads every one of them as
absent — which looks exactly like an empty inbox.

**A lane branch is part of the inbox, and no sync brings one in.** A lane carries work it has not
landed — a unit too long for one run, a unit that cannot land in pieces — so an `Open:` line filed
under a claim of that unit is committed to the lane's branch and reaches integration only when the
unit does, which may be days. Nothing announces it, and the grep above answers "empty" over a
question that exists with a lane parked on it. **The lanes are every branch `git branch -a` lists but
the integration branch and the primary checkout's own**, never a list a document names: a pass that read
the three lanes it knew of missed two live questions on lanes added since, and one reading local branches alone missed
two more for three passes on a lane run from another machine, which has no local branch at all.

```shell
git diff <integration>...<lane> -- <unit.dir> <the human document> | grep -E '^\+.*\*\*(Open|Not working|Confirmed|Reported):\*\*'
```

**What the lane added**, never a grep of the branch. A lane runs behind integration, so a grep of one
answers with every question integration has since answered and deleted: of nine lines found that way,
eight were already settled and one was live. The three-dot diff reads from the merge base, so it shows
the lane's own and nothing else. It needs no checkout and no lane to be idle, and it costs a second.
Skipping it altogether leaves the question riding on a build report — a person remembering, which is
the thing the document-as-inbox rule exists to replace.

**And grep it again before you stop.** A lane does not wait for the conversation to end: one run opened
on a clean inbox and two of the builder's lands filed an `**Open:**` line each while it worked, both
invisible to the opening pass and to every sync after it, because a sync brings a question in without
anything announcing it. A closing grep costs a second, and it is the only thing standing between a
filed question and a whole cycle of the builder parking on it again.

**And the rest of the survey goes stale with it.** The gaps, the state columns and the verdict on
whether the milestone command can act are all read off one integration branch, and a land arriving
mid-conversation invalidates them exactly as readily as it does the grep — one arrived carrying the
claim that answered the single question that pass had just reported as live, so the report was wrong
before the conversation that made it had finished. So read the lands that arrived while you worked, by
the boundary rule under **The inbox holds only what a run knew was a question**, and close by saying
what changed rather than by repeating the opening numbers.

**The line kinds are a closed set, and a lane that invents one has filed into nothing.** Both greps
above match four names — and the lane diff filters on the three a lane can file, so an invented kind is
invisible in the branch read as well as the tree read. A lane holding a finding with no defined place
for it does not drop the finding: it reaches for a new bold lead-in. One wrote a run report under a
heading of its own and buried a real, measured performance regression inside it, which then went past
the opening pass, every sync, and the closing grep of the very run that was reading for exactly that
kind of thing. Its only other copy was a scratch file the lane's own next reset would delete. **So the
kind that goes missing is the one carrying what no document owns**, which is the valuable kind, and it
is a second reason a land is read as *what it added* rather than only re-greped. Once a pass, list the
kinds actually in use rather than the ones you expect:

```shell
grep -rhoE '\*\*[A-Z][A-Za-z ]+:\*\*' <unit.dir> <the human document> <the reports document> | sort | uniq -c | sort -rn
```

An unknown kind then stands beside the known ones. Two kinds of false alarm are worth expecting: a
status convention some lane legitimately declares in its own document, and the three real markers
counting high because the process documents **quote** them while describing them — four `Open:`
occurrences against one live question, measured. Check each surplus hit before calling it a missed
question. Dispose of a real one by moving the finding to a line a grep reads and deleting the invented
kind in the same commit: **a lane's own words are not the owner's**, so unlike a `Not working:` line
they may be rewritten freely.

**And report the gaps nobody filed.** The inbox is what another command knew it was asking, and the
gaps that cost most are the ones nobody can file: a document at its cap cannot be written in, so the
command needing the room stops rather than files a line. `Measure-Gaps.ps1` is what sees those. Run it
in the opening pass and say what it found, because it reaches the owner nowhere else — the gate passes
a document sitting exactly on its cap and no check looks at headroom. On the project this was earned
on, it would have found the spine and a unit document each at their own cap and deadlocking each
other, since the remedy for a unit at its cap is to split it, a split costs a roster row, and the
roster was in the document that was also full. A third — one lane's only inbox — had sat at exactly
its cap for nine consecutive lands, so that lane could not file the question that would have said so.

**Read the state column as a tie-breaker, never as the backlog.** The same run reports what is proven
against what each unit claims. Five units reading `unbuilt` were 82% proven or better, two at 100%,
held back by a `**Contract:**` still owing a read rather than by any code — which makes them this
command's work and not the builder's. It also reports the `*(owed)*` rows on units reading `built`,
which are a backlog no `Open:` line ever mentions. **A full document is usually holding a rule another
document owns**, so look for the second record before cutting anything true: two documents came back
under their caps by deleting rules already written down elsewhere, losing nothing.

**Only this command answers one.** Answer it by **rewriting the claim**, and delete the `Open:` line
in the same commit. An answer written beneath the question is an append, and the next reader sees a
question with commentary rather than a contract.

**A lane's question is answered on integration and deleted in the lane.** A line that is not on the
integration branch cannot go in the commit that answers it, so that commit carries the rewritten claim
alone and the lane drops the line when it syncs the answer in. **The merge does not drop it**: the answer
rewrites the claim beside the line rather than the line, so the sync is usually clean and the line
survives it. So the answering commit's message says `Answers <lane>'s Open under <unit> claim <N>`, which
is what the lane reads after a sync to know which of its lines to delete. Until then the line stands and
reads as open, which is right: it is, until the lane has the answer. **Never land the lane's document half to
close it.** A land is a merge commit built from the lane tip, so one carrying the document alone makes
the lane an ancestor of integration, and the code the lane is still writing then lands never — the
later merge finding the tip already in.

The line was written by a run that parked rather than dug, so it is a hypothesis. **Verify its
premise against the code and the spine before answering.** Expect the question to be smaller than it
reads, or already answered.

**And against the archive, before calling anything unwritten.** Where the repository adopted a prior
corpus, the unit documents were distilled from its summaries, and the detail the owner ruled on — in
its decision records above all, the newest most — is where a builder digging deep enough finds a unit
gone silent. The archive is not authoritative about the present, but it is the owner's past direction,
and re-asking for it makes them state it twice. So grep the subject over the archive `process.json`
names — titles first — before answering, and before writing that a thing is undefined: a live
document's *no source holds this* is a claim like any other, and one stood false over a tool design the
archive held whole. **What the owner decided is ported whole**, ratified or a draft recording their
ruling, because a simplification is a design call they did not make: a ratified density field was once
answered with *a sphere*, and the owner corrected it. A draft nobody ruled on is a proposal, put to the
owner rather than ported or dropped, and what a later record superseded is left. The commit says which
record a claim came from; the document cites none.

**The owner's verdict is in the inbox too, and it is disposed of differently.** A step the owner saw
fail is written under the walkthrough as a `**Not working:**` line in the owner's words. It is not a
question a lane asked — it is a symptom a person watched — so triage it into what it is a symptom of,
which is usually already written down, and add a `→` line under their words naming where it went:

- **already ruled and not yet built** — the claim exists and its evidence is unbuilt or *(owed)*. It is
  a lane's backlog already and needs no new writing; the `→` line names the claim. **Which lane is read
  off the layer the claim's code sits in, never off the claim being assertable**: presentation code is
  the milestone command's however provable a row is, so evidence taken over a laid-out screen or a
  bought control is written in that lane. Six arrows on one walkthrough named the build command over
  three rows whose whole mechanism was presentation, and the presentation disposition below does
  not catch that, because it reads as appearance while these were claims: following one crosses a
  lane boundary, and parking on one instead is a cycle spent. **The claim's code is the code
  satisfying it writes, never the code it reads** — so a declaration, and a check that holds
  presentation sources to it, belong to the build command however presentation their subject is.
  Reading it the other way routed one such row to the milestone command, which parked a build run on
  a row it had already satisfied and cost the answer a whole cycle. Ask which files a lane would
  write, not which it would open.
  **A row whose answer is "both" is two rows, ordered.** No lane may write the other's layer, so a row
  needing presentation code *and* code below it is one neither can satisfy and both will file against.
  Split it: one half proven over the composed state with nothing laid out, the other over the laid-out
  one, each with its own negative control, each landing alone. **Then say which goes first, because the
  order is not always the lower half**: composing a state the interface cannot draw yet crashes the
  screen that reaches it — one composed value with nothing chosen threw on a text lookup that refuses an
  empty key — so where landing the lower half first breaks something, the presentation half leads and is
  proven over an injected control rather than over the state the other half has yet to make reachable.
  The ordering goes in the `→` line or beside the walkthrough's prerequisites, and it is the whole
  answer: two rows with no order is the interlock written down rather than resolved. **And the order names
  the command owing each row**, because that order is what the presentation command reads to learn which of
  them it may take: leave them unnamed and it infers each one off the layer its claim's code sits in, and one
  wrong inference stops it on the other's row — filing nothing, the blocked case being deliberately unfiled.
  One walkthrough's order had three rows, no owner on any of them and an ordinal contradicting its own list,
  while the row that command could have started on that day was its own.
- **no document decides it** — rewrite the claim as for any `Open:` line, and point the `→` line at it.
- **presentation** — a value, a layout, an asset, a mix level. It is the milestone command's, and the
  `→` line says so.

**Never delete a `Not working:` line, and never restate it smaller.** It is the owner's verdict, and
only a `Confirmed:` line retires one about the look — one about a mechanic is retired by the test its
arrow names, once that test, starting the real software, passes — going with the walkthrough when this command closes one — unlike
an `Open:` line, which goes with the claim that answers it. Deleting one because the claim behind it is
now written closes a step the owner has not seen work, which is the one thing a walkthrough exists to
prevent. The words are theirs; the `→` line goes under them rather than through them.

**A `Confirmed:` line is the owner's word that a step works, and draining it is this command's.** It
holds under the same rules as a verdict — never edited, never restated, never shortened — and it
retires only what it names, so a walkthrough three steps confirmed of four stands with the fourth.
Drain one by asking a single question: **did the owner's word settle something a document should
own?** A `→` line under it says what was written and where, or that it settled nothing, and without one
the next run re-derives what this one decided. One project's confirmation that some guide lines were
right to hide settled which of two views may draw a trajectory at all — a rule no document held, and
one the look lane would have gone on being free to reverse.

**A retirement names the verdict by its subject, never by its position.** The look lane files a new verdict
directly under the confirmation it has just written, in the same commit, so *the verdict below* means a
different one by the time this command reads it. Measured once: an arrow retired the newly filed verdict
instead of the one whose two halves the owner's words answer one for one — so a verdict that stood read as
retired, the answered one read as standing, and the walkthrough's last remaining piece of work, an owed row,
read as nobody's. That is what makes the walkthrough read as waiting on the owner when it is waiting on a
lane, which is the one question this command is asked to answer about it. A verdict is named by what it is
about, in both directions — an arrow pointing back at the confirmation names the behaviour too — and a
confirmation retiring several names each. It is the same rule that already forbids naming a walkthrough by
its place in the list, and for the same reason: the list moves.

**A walkthrough is deleted here, and by nothing else**, in the commit that drains its last
confirmation — which is why the look lane no longer deletes one. A confirmation is the only record
that the owner has seen a thing work, and the act that acknowledged it used to be the act that
destroyed it. **What the owner confirms is the look and feel**: a step or a verdict about what happens,
when or how much is held by a test starting the real software, written as owed where none proves it
yet, and a walkthrough closes once its look is confirmed and those tests pass. Nothing waits on the
closing: a wholly confirmed walkthrough is one neither lane
works, so it is already out of both lanes' way and closing it is tidying rather than unblocking. **A
step the owner checks only on a published release is no part of what a close waits for**, where only
a close publishes one: waiting on it would wait on itself, and a fault found there arrives as a
report. **The owner's answers to the look lane's `verify` list come here**: read the list file its
hand-over names, write each answer under its walkthrough as a `Confirmed:` or `Not working:` line
holding the owner's words for that walkthrough's numbers, with its arrow, and close every walkthrough
the answers confirm whole in the same commit, so a verify pass gives the document room rather than
needing it.

**A walkthrough in progress takes no new direction.** Above the document's `**On deck.**` line the
owner is looking at builds, and what this command writes there is their verdicts' triage and nothing
else; a new step, a new needed row the verdicts did not ask for, or a sentence widening the entry goes
to the on-deck walkthrough or one below it. One project's owner set this rule with two walkthroughs in
progress at once and new direction still arriving: an entry that grows while it is being watched never
closes.

**A `→` line is refreshed in the commit that drains what it names.** It is not a note about the past,
it is what the milestone command reads to learn what a step waits on, so a line left behind after the
builder ships the row parks a step that is ready for the owner's eyes — and one naming an owed row
without the mark sends the lane at work that does not exist yet, which is worse, because it is acted
on. Nothing keeps the two together on its own: the line lives in the human document and the row in a
unit document, and measured once, sixteen of seventeen rows a walkthrough's lines called *(owed)* had
been built, some of them days earlier. `TriageLines` holds them together now, both directions, so this
is a thing the gate says rather than a thing to remember. **Needs** is exempt — it names rows as an
ordering rather than a verdict.

**Refreshing a `→` line is never deleting it while its verdict stands.** An arrow every one of whose
rows is proven has nothing left to tell the lane, which reads exactly like a line to cut — and cutting
it makes the verdict untriaged again, because the arrow is the only record that anybody ever read it:
the verdict is never deleted until the owner confirms it, and a verdict carrying no arrow is a stalled
walkthrough. So a drained arrow is rewritten where it now says something false and left standing where
it only says something finished. **Read the rule above as being about what an arrow says, never about
whether it is still owed anything**, because the pass that needs this is the one with no room: a full
document offers up sixteen arrows naming nothing but proven rows, each looking spent, and every one of
them is load-bearing. Room comes instead from prose a second document already owns — the human document
was restating a lane's own rationale and the builder's ordering rule — and from a **Needs** whose
ordering is proven through, which orders nothing.

**Until that line exists the milestone command does not act on the verdict at all**, because deciding
what a symptom is a symptom of is this triage, and it guesses badly: a report that read exactly like a
spacing value turned out to be a claim the unit already owed about a scrollbar keeping its own room, so
changing the value would have moved every row, left the overlap, and read as progress. An untriaged
verdict is a stalled walkthrough rather than a note.

**So a verdict standing only on the lane is carried to the trunk here, in the owner's words, rather than
waited for.** Where the milestone command's tip lands only once the builder's work it carries is verified,
it holds verdicts nobody can triage and so cannot act on: the triage waits on the land and the land on a
verification, and the lane sits with nothing it can take. Copy each line byte for byte from what the lane
added, write its arrow beneath it in the same commit, and say in the message what the lane's next sync does
there, read off a trial merge against the lane: it conflicts and takes the trunk's side, or **it merges clean holding
both copies** and deletes its own. A carry of two lines once merged clean, which leaves the lane's bare pair beside
the trunk's, reading as two verdicts nobody triaged. It lands no lane commit, so the lane is no ancestor of the trunk
and its own work still lands with its own merge.

**Before you stop, say whether the milestone command can act.** It reaches the owner nowhere else: where
presentation is a separate lane this command cannot start, a walkthrough that is ready waits exactly as
long as it takes a person to notice it is. Each walkthrough in progress, and the one on deck, is read alike: it can be taken when no row it needs that
the builder owes is unproven on a unit reading `unbuilt`, no `Open:` line stands under it, and every `Not working:` line
carries a `→` line; it waits on **the owner** rather than on work when every one of those arrows names
something built and proven. **A row the milestone command owes itself never blocks it**, whatever its unit
reads — blocking on one left a walkthrough unstartable and its unit unflippable, each waiting on the other — so
whether it can start is its **follows** clause's. **The block is a row's, never a unit's**: a proven row is as finished on a
unit still reading `unbuilt` as on a built one, and reading the state instead held a walkthrough whose
every builder row was proven, behind a unit unbuilt only for rows the walkthrough never used. **The
blocked case is deliberately unfiled, so no grep here will ever show it**: that command stops on a row
it needs that is unproven on a unit reading `unbuilt` and is told not to file that, the state being already
recorded and the dependency already named. Both facts exist, in two places, with nothing joining them —
which is how one run of this command twice reported the lane free to act while the top walkthrough waited
on an unbuilt unit. Join them yourself, or teach `Measure-Gaps.ps1` to join them and read what it says.
Say which of those it is in a sentence, and name what it waits on when it is not. Reporting eighteen triaged verdicts
as "eighteen `Not working:` lines" describes a backlog and was the exact opposite: all eighteen were
built, proven, and waiting on a build nobody had been told to ask for.

**A command waiting on its own backlog is not waiting, so which of the three it is turns on who owes the
row rather than on how many are owed.** An unproven row an arrow names is not a block: where every one of
them is that command's own, the walkthrough can be taken and those rows are what it starts on. Both halves
of the test above are written down and the conclusion between them is not, which is how two readers
composed it wrongly on the same day — a report said "waiting on work, not on the owner" for any unproven
arrow row without reading the command it had just named beside it, and it was repeated back to the owner
over a walkthrough whose one unproven row belonged to the command it was being reported as blocked on. A
row naming both counts as the builder's, its engine-free half having to land before the presented half can
be read at all.

**And who owes a row is necessary and not sufficient: a row of that command's own standing behind one the
builder owes is not startable either.** *A row whose answer is "both" is two rows, ordered* says to write
which of them goes first, and that order is then what decides this — a row is startable when it belongs to
that command *and* every row it **follows** is proven, so partitioning by owner alone reports a command
free to act over a walkthrough every one of whose own rows is waiting. Which is the same defect as before,
arrived at from the other side, and it is the one an owner hit four times: a report said "it can still
start, three of the rows its arrows name are its own", one of those three stood behind a row the builder
owed, the command read the ordering the rows state and stopped, and the report the owner acted on had
never read it. **So the verdict is a count of rows that command can take now, named** — never a count of
rows it owns, and never a count at all: a number says it may act and not what to act on, which is a second
trip to work it out and a second chance to work it out differently. Have the gaps run read each row's
`follows` clause and name them, and have that command's own rule read the same run rather than derive it,
because two derivations of one answer is what put the two in disagreement for a week.

**A defect found on a released build is a third person's words, and it is consumed rather than kept.**
Testers exercise the whole application — every unit released, rather than the steps of the top
walkthrough — so most of what they hit sits under no step at all, and a confirmed walkthrough is
deleted, so a regression in one has no anchor either. If the project releases to anybody, give it a
reports document (`reports.doc`) and a cap: the owner transcribes a report there as one
`**Reported:**` line in the reporter's words, carrying the commit the build was made from, and this
command triages it in the pass that reads it. Everything is claims and evidence, so a report is one of
four things and the triage is a lookup:

- **a claim is proven and the build does it wrong anyway** — the expected shape, because a defect that
  reached a release is one every tier ran green over. The evidence is vacuous or too narrow, so the fix
  is **a fixture the defect shrinks**: a second row under the same claim, `*(owed)*`, while the proven
  row stays and is not un-proven.
- **a claim exists and is not proven** — unbuilt or `*(owed)*`. Not a defect: it is backlog the lane
  already sees, and the report is deleted naming the row.
- **no claim decides it** — write the claim, with its row `*(owed)*` in the same commit.
- **it is the owner's taste rather than a defect** — a colour, a radius, a spacing, a mix level, which
  the documents hold nowhere. That is direction, and it reaches the milestone command the way direction
  does, on the next hand-over.

**A report that reads as appearance is usually the first or the third.** *The label is cut off* is a
claim about a control sizing to its words, and *the colour is wrong* is a claim about what a kind is
drawn in — so push a report out of the appearance bucket before accepting it there, exactly as
*"no padding between things and a scrollbar"* was a claim about the body leaving the bar its own room.

**The lane is read off the layer the claim's code sits in, as a `→` line's is**, and both lanes read the
unit documents as their backlog, so writing the claim *is* handing the work over. **A report never
creates a walkthrough and never moves one**: the list is the ordered roadmap, and a defect that
reordered it would stop whatever a lane is mid-way through for work that lane may be nowhere near.

**A symptom triaged carries a `→` line, and the entry leaves when every symptom under it has one.** One
report is about four things as readily as one, so an entry does not leave the pass that first reads it,
and the arrows are what say which of its symptoms are disposed of — without them a later pass re-derives
work this one did, which is the failure the arrows already prevent on a walkthrough. They name the claim
and the lane, are refreshed in the commit that drains what they name, and whatever guard holds a
walkthrough's arrows to their rows holds these too.
**Splitting an entry is not the alternative**: the sentences are the reporter's, and cutting one in half
edits them.

**The entry is deleted, not kept**, once its last symptom has an arrow, and it is the one place a
person's words are consumed rather than kept. A `Not working:` line is the owner's verdict on work handed
to them, the only proof anyone watched a thing work, so it is never edited or restated; a report is
evidence, and the claims it produced are what the evidence was for, so `git log -S` is the trail.
**Cap the document for a few reports and their arrows.** A bug list is the most append-prone artifact a
project can own — one project's append-only record of decisions reached 1,077 entries with nothing ever
retired from it — so the cap binding means triage stalled rather than that the queue needs room. One
project sized that cap for an entry that leaves immediately, and had to raise it the first time a
reporter wrote one report about four things.
**A report that cannot be turned into a claim has not been reproduced**, and reproducing it is not that
document's job: it stands while it is being worked on.

**The builder is never pointed at one of these lines.** It reads the unit documents, and a symptom in a
person's words is not a claim it can build against. Turning one into a claim is the triage above, and
it is this command's.

**The inbox holds only what a run knew was a question.** A call made without noticing arrives as an
edit to a document instead, so read every land since the last pass of this command. The first-parent
log of the integration branch **is** the list of lands, whatever they are titled, so the boundary is **a
position in that list and never a wording**: the most recent land this command made,
**and you read that one too**. Everything after it is a lane's, and the boundary is a pass whose own run read
everything before it — but it may be a **peer's**, because two sessions of this command can run at once
and a peer's land is indistinguishable from this one's by its subject. Excluding every land that reads
as this command's is how one question was reported as live hours after a peer had landed the claim
answering it. Reading back to a position is also what catches a **retitled** land: enumerating wordings
hid three, two lanes having retitled theirs when they went unattended, so a grep naming the expected
subject answered as though nothing had landed. A boundary that goes missing moves the read **earlier**,
which costs a re-read and never a miss. Anything beyond a state flip, a
roster row, a named gap, a removed *(owed)* mark, or a deletion is an unreviewed design decision, and
it is answered here like any `Open:` line.

## The mockups

A project whose interface is designed before it is built has mockups someone approves. **An approved
mockup is a design document that draws, and it is distilled into claims here before the screen it shows
is built.** The builder reads the unit documents and the spine, *nothing else*, and that is right: a lane
building from a picture is a lane making design decisions. So a behaviour only the picture states reaches
nobody, and the person who asked for it discovers it on a build instead.

**The cost is measured.** A settings design was approved one day; every claim in the unit document saying
what its controls do was written the next — after the owner played a build without them and left twenty
`**Not working:**` lines, five of which the approved mockup had already specified in words. The picture
was approved a day before the prose caught up, and it caught up because someone complained, not because
anyone read the picture.

So the loop this closes is **designed → approved → the claims it implies are written here → built →
the look built over them**, in place of one that reached the owner first and cost twenty rounds.

**Distil behaviour, never appearance.** A track the pointer sets by position is a claim; its colour, its
radius and the palette it is drawn in are the milestone command's and are written nowhere here. The test
is the one that already splits the lanes: if a test could assert it, it is a claim, and the rest is the
look.

**A mockup makes no design decision.** Where it disagrees with a document the document wins, and where it
disagrees with the owner's own verdict the verdict wins. That half is not decoration — of those same
twenty lines, three asked for the opposite of what the approved mockup drew. Distilling it would have
caught the five and raised those three as contradictions to settle here, before a build rather than after
one.

**An approved mockup lands wherever the design work lives, which the land review above does not cover**
unless it is asked to. Add that path: a handoff announces itself nowhere else.

## Landing

**A decision is not an answer until it is landed and published.** Until a rewritten claim reaches the
branch everyone else reads, the builder still sees the `Open:` line and parks on it again, and the
next conversation re-derives what this one already decided.

**Land each answer as it settles, not the conversation's worth at the end.** One decision per land,
however many documents it touches, so that the history reads as a list of decisions and one can be
reverted without taking the others with it. The builder batches its lands and this command does not,
because a batch trades that granularity for one verification covering the lot — and this command runs
no checks, so it has nothing to trade.

Land when the decision is settled and the tree is clean: the claim rewritten whole, its `Open:` gone
with it, any evidence it now owes marked, the gate green. Do not land a document mid-rewrite, a claim
still being talked through, or an edit the owner has not agreed to — an unsettled claim on the shared
branch is worse than an unanswered one, because it reads as decided.

**A land's subject marks it as this command's, and it takes a message file of its own.** Whatever form
that mark takes, the land review's boundary is that form, so a land carrying the chunk
commit's message instead is one the next pass reads straight past. That happened in the very commit that
wrote the boundary rule, an hour after writing it, because reusing the chunk's file is one keystroke
cheaper than writing a second. It fails the safe way the rule describes, moving the boundary one land
earlier, which is why this can be a convention rather than a check.

**When a chunk is done, land it without being asked.** A chunk is done when the owner agrees to what
was proposed, when they move on to another item, when they say to continue or ship, or when the
conversation reaches a stop condition. Moving on is the signal, whatever was said about the last item.
If a claim still holds a question, land it with that part as an `**Open:**` line so it reads as a
question rather than a decision — never leave it uncommitted for the next commit to sweep up.

This command works in the **primary checkout** — the one the owner has open, on its own branch. That
is the whole of its territory: the lanes belong to the other commands, and a document rewritten here
reaches them when it lands.

```shell
pwsh Scripts/reach.ps1 gate
pwsh Scripts/reach.ps1 land -Branch <your branch> -Message <file> -Verified <the sha you gated>
```

`-Branch` rather than `-Lane`, because the primary checkout is not a lane. A land is a merge commit
built from objects and swapped in against the integration SHA read once, so
it happens while every lane is busy rather than waiting for one. If the swap is refused, a lane landed
while you were writing: sync, re-check, land again. Never force it.

`-Verified` is the commit you ran the gate against — `git rev-parse HEAD` after the commit. Without
it a merge that quietly absorbed a lane's landing gets a warning and lands anyway; with it, a tree
you did not check is refused. That matters more here than anywhere else: what this command lands is
the documents, and a decision made from text that changed underneath it is the exact failure
`PrimaryIsStale` exists to stop one step earlier.

The land publishes, which is what makes "landed and published" one step rather than a thing to
remember. If it fails on the push instead of the merge, the decision is already on the integration
branch and only the remote is behind: run `publish`, not another land.

The rules that do not vary: the gate is green on the tree as it will be committed, you read
`git diff --cached` before committing, and the commit message goes through a file — a here-string
breaks on quotes and turns words into pathspecs.

**In a personal overlay nothing here is committed, and nothing lands.** `documents.committed` is false:
the documents are one person's and the tree is the team's. A decision is landed when it is written, the
gate is green over it, and `<folder>/Scripts/reach.ps1 backup -Message <file>` has committed it to the
backup — one decision per backup, as one per land. **The backup is the only place the documents have a
history**, so its log is the list of decisions, `git -C <backup> log -S` is the trail wherever this
skill says git history is, and the land review reads that log from this command's last entry. Where a
rule says *in the same commit*, the document goes in the backup and its test in the task branch's next
commit.

## Tooling

Changes to the project's own scripts, gate checks and CI are this command's too. They are not design —
judge them on engineering merit: does it save real time, what is the blast radius, is it maintainable.

**Every guard gets a negative control.** Break it on purpose, watch it go red, restore. A check whose
failure path has never been observed is decoration, and adding one without proving it is how a gate
grows to thousands of lines while missing the thing in front of it.

## Stop conditions

- The idea collides with the spine and the constraint-respecting version has been declined.
- A cap would have to rise. Say which, why, and what you would cut instead.
- The conversation has settled and nothing needs writing.

Closing without an edit is fine. Closing with an unlanded one is not.
