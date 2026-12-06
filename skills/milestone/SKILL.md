---
argument-hint: "[verify]"
description: Build the layer only a person can verify — how the software looks, sounds and feels — one walkthrough at a time, hand the owner a real build, and delete the walkthrough when they confirm it. Use for UI, visual and audio work whose verdict is the owner's eyes and ears.
---

# Milestone

Takes the walkthroughs in progress in the project's human-verified document, then the one on deck,
builds the presentation each needs, hands the owner a real build, and records what they confirm of it.

It owns the presentation layer — `process.json`'s `human.layer`: the look, and the code that draws it.

> **If an outcome can only be verified by looking at it or listening to it, it is presentation by
> definition.**

That rule says what a **claim** is, and so what a unit document states and a tier proves. It does not
say who writes the code. **Everything in that layer is this command's to write and to repair** — the
controls, the render, input and audio backends, the host — and a defect in one of them is this
command's to fix however assertable it is, never a blocker and never handed back to the build command.
A project naming no `human.layer` gives this command no code at all: it composes and tunes, and the
build command writes everything.

**A decision is not a defect, and the layer is not what tells them apart.** A defect is this layer
doing badly what a claim already rules; a decision is this layer filling a blank no claim rules at
all, and laying out a surface is a thousand of those. Both sit in the same layer, so reading
ownership off the layer answers for the first and silently takes the second — which is a design
call, and this command makes none. Measured on one project: of twenty-four verdicts the owner wrote
on a single walkthrough, sixteen turned on a behaviour no document had ruled and two were the look,
while the questions this command filed fell from thirty-three across twenty-five lands to seven
across the twenty-five that followed. Every one of those sixteen reached the owner as a surprise
rather than as a line they could have answered in a sentence. **So what a claim says about it
decides, never where its code lives**, and what to do with a decision is under **Blockers**.

The work is real, not a thin shell: layout, type, colour, motion, light, effects, and how every cue
sounds in the mix.

**What a tier can prove, this command proves.** A claim whose code sits in that layer — a control's
focus order, a rebinding that takes effect, what a screen offers — carries its test or its scenario,
written here, in the commit that satisfies it. The owner's eyes and ears are the verdict on the rest,
which is the part no tier can reach.

**A project with no `human: true` tier does not need this command.** If everything it produces can be
asserted, the build command owns all of it, and adding walkthroughs would be ceremony.

## What a walkthrough is

**One sentence describing a cold start, whose definition of done is that sentence happening on a real
build with no developer shortcuts.** If a piece of work cannot be stated that way, it is not a
walkthrough — it is a unit, and it belongs in the unit documents.

That shape exists because per-bullet proof cannot see an assembly failure. A milestone can close with
a dozen green bullets over a feature wired at one of its two start-up sites, or over thousands of
green cases with the mechanism broken four ways. One sentence, end to end, on the real artifact, is
what catches that.

**The owner's eyes are on how it looks and feels, never on how it works.** How a thing is drawn, moves
and sounds, and how the controls answer, is the owner's verdict; what happens, when and how much is a
mechanic, held by a test that starts the real software over its real data and proves it, because the
assembly failures above pass every test of the parts. **Smoothness is both**: an automated check holds
its budget, and lag the owner notices, which a check may miss, is a verdict like any other.

## What it reads

The human-verified document — an ordered list, capped, **split by an `**On deck.**` line**. Every entry
above the line is **in progress**: this lane has handed the owner a build of it, and it takes their verdicts
and the fixes those need, never new direction. The first below it is **on deck**, where new direction goes.
The lane works the entries in progress in order, and **moves the line past the on-deck entry in the commit
that hands the owner that entry's first build**, which is the one way an entry comes to be in progress, so
the line always says which walkthroughs the owner is looking at. There is no roadmap and no archive: a
confirmed walkthrough is **deleted** by the ideate command, not moved, and one waiting to be closed is
never what this lane is working on.

Also the documents of the units the entry needs, and the spine. They say what exists and what it does;
this command decides only how it presents, directed by whatever mockups or direction the owner has
given.

## Where it works

In its own lane if the project declares one — its own worktree, on its own branch, with its own build
cache — never in the primary checkout, and never in the build command's lane. The artifact you hand
over is produced there, from exactly the tree that lands.

```shell
pwsh Scripts/reach.ps1 lane sync milestone
pwsh Scripts/reach.ps1 all
pwsh Scripts/reach.ps1 land -Lane milestone -Message <file> -Verified <sha>
```

One agent per lane. Two in one share its index and its cache, which is the collision lanes exist to
remove — and it is why this command does not work in the same units the build command is working in,
even when the walkthrough needs them.

A land also publishes. If it fails on the push rather than on the merge, the merge already happened:
run `publish` to retry the push, not another land.

**In a personal overlay** — `integration.mode` is `promote` — there is no lane and no land: work in
the one checkout on the task branch, stop at a green `all`, and leave promotion to the owner, as the
build command does.

**Where the commands run.** Every `Scripts/reach.ps1` here is relative to the process root, the folder
holding `process.json`. In a personal overlay that is a folder inside the repository, so the command is
`<folder>/Scripts/reach.ps1` from the repository root — never `Scripts/reach.ps1` there, which on a
case-insensitive file system resolves into the team's own `scripts/`.

## What it decides, and what it never does

**It builds presentation, and sets the values that tune it.** Styles, layout, effects, lighting, token
values, a cue's loudness and the mix, which existing asset a row names, and the value of an existing
setting's default. A new row, key or mechanism is never a value. Presentation draws state and holds
nothing the rest of the system does not, so the look is built over what the units already publish.

**It takes direction from the owner's mockups.** What works in a mockup is taken. Where one
contradicts a document — an option a screen offers that no row provides, a control the kit lacks —
the document wins and the conflict is a blocker, never built from the picture. A mockup makes no
design call, however clearly it draws one. **Which framework or component system the software is
built on is among what it never decides** — that is a unit's claim — so a mockup drawn before a unit
moved is how a lane reaches for the framework it left, and a set of drawings that states a contract
of its own is worth catching before it is read. A surface the mockups have not drawn is not a
blocker: how a surface looks is this command's to decide, and one no drawing covers is that same
decision taken without one. A drawing is the owner's cheaper review, never a surface's permission
to be built — blocking on an absent one turns an accelerator into a gate, and where the same lane
draws and builds it is a gate on itself. An older set of drawings is still never read for it.

**Everything else goes back as a question.** It never builds what it finds missing and never makes a
design call. Each of these is a blocker — none of which is a defect in this command's own layer, which
it fixes rather than files:

- a `built` unit missing a behaviour or a quantity the look needs;
- a choice no document makes — what a screen offers, what a press does, what a conflict resolves to;
- a job no approved dependency covers, or one that cannot work for a stated, evidenced reason.

A blocker is not worked around, stubbed, restated smaller, or decided because the answer seems
obvious — not even with an answer the owner gives mid-run, which gets no pass against the spine.

## Blockers

A blocker is something no document decides, or a sentence that cannot happen as written — never a
dependency the entry already names among what it needs.

File each as one `**Open:**` line directly under the walkthrough it blocks, stating what is missing
and the fact that shows it — the unit, the claim, a file and line. **No options and no
recommendation.** It goes under the walkthrough rather than under a unit's claim because a `built`
unit cannot carry an `Open:` line, and because answering one means writing the missing claim, which
returns the work to the build command's backlog.

**A decision is filed or listed, and what decides is whether learning the answer late costs a rebuild.**
A blocker stops the work: build on a guess and the answer arriving later means building it again, so
it is one `Open:` line and this command carries on elsewhere. A decision cheap to
reverse — which word a label reads, whether a panel keeps its selection, which of two shapes an
entry is drawn as — is not worth stopping for and not worth hiding either: it goes in the
hand-over's list of what this command decided (step 8), where the owner reads it beside the artifact
that shows it. Filing every one would stop the command on every surface; filing none is what put
sixteen of one walkthrough's twenty-four verdicts into the owner's words instead, each costing a
build, a triage, a row and a relayout where the list costs a line.

**A finding with no obvious home is still an `Open:` line, never a heading of your own** — provided it
is a question. The inbox matches a closed set of markers, so a new bold lead-in — however apt it reads
— files into nothing and no grep will ever surface it. One run wrote a measured performance regression
under an invented heading; it survived the opening pass, every sync and the closing grep, and its only
other copy was a scratch file the next reset would have deleted. The lesson is that the invented kind
was wrong, not that the numbers belonged in the inbox.

**A measurement is not a question, so a reading is not filed at all.** The design command is the only
one that answers an `Open:` line and it cannot answer a number: a reading either says nothing worth
acting on, or it says something is wrong, and finding out what is work rather than a question. Either
way the disposition is this lane's, **and it is taken when the reading flags, landed or not**: an
instrument that needs several runs to tell a rise from noise flags after the edit has usually landed, so
waiting for the land to happen first is no rule at all. What keeps a reading diagnosable is the lane
keeping its instrument's state — the recorded baseline, and which run measured which revision — where it
can read them, and tracing the step to a revision from there. Several readings flagging
at once are one cause and not each one's own, and a measure normalized against a set is blind to a rise
confined to part of that set, so how many flagged is a reading in itself. Seven landed as `Open:` lines
on one walkthrough under a wording this paragraph used to carry, each with its figures to ten places;
they asked nothing any command could answer, their baselines were gone, and what they found had to be
re-measured from nothing. A run report belongs in the commit message and this lane's own record — the
walkthrough document is not a log.

Then carry on with any part of the walkthrough that does not depend on it. When nothing left can be
built without an answer, land what was built, with the blockers, and stop. **The document is the only
place a blocker goes** — never memory, never the report alone.

## Running one

1. **Sync the lane before reading anything.** Every document the next step reads is the lane's copy, so
   a lane left where the last run stopped hands this one that run's tree — the blockers it filed
   included, which have since been answered and built. Nothing runs this command on a loop, so this is
   the lane that goes stale unattended, and it does: one was found 23 lands behind, sitting on the commit
   that filed two blockers long since answered.
2. **Read the walkthrough as written**, and the documents of what it needs, off disk. Never restate it
   smaller because part of it is hard; a sentence that cannot happen as written is a blocker.
3. Check what it needs, and then every row its arrows name. A row it needs that the builder owes, unproven on
   a unit reading `unbuilt`, or one carrying an `Open:` line the entry depends on, means the entry cannot start;
   a row of this command's own never does, whatever its unit reads, its **follows** clause deciding instead —
   a unit half logic and half presentation is otherwise unstartable here and unfinishable there, each waiting
   on the other.
   **A proven row is not held by its unit's state**: it is as finished on a unit still reading `unbuilt`
   as on a built one, and stopping on the state once held a walkthrough behind a unit that was unbuilt
   only for rows the walkthrough never used, with every builder row it needed proven. Where the entry
   cannot start, say so in the report and move to the
   next entry in progress you can build, then to the one on deck, stopping when there is none, rather than working in the same units as
   the build command. **That is not a blocker and it is never filed as one.** The state is already
   recorded and the dependency is already named, so the line says nothing new, and it cannot be answered
   by writing a claim — building the unit is the build command's and is already its backlog.
   **An unproven row is not that, and reading it as that is how this command stopped on its own backlog.**
   An owed row sits on a unit reading `built`, so a need naming one orders the work rather than
   withholding it, and a row the builder owes bounds what this entry can *finish*, never what it can
   *start*. The entry cannot start only when no row left is one this command can take, and **owning a row
   is not enough to take it**: a row is startable when it is this command's *and* every row it **follows**
   is proven. One walkthrough's own row stood behind an owed builder row and was unstartable while two
   others of the same entry were free the whole time — which is the shape of this mistake, and it has cost
   a start four times. The gaps run joins the three facts that answer it — who each arrow names, the state
   each row is in, and the ordering each row states — and **names the startable rows** rather than
   counting them. Read what it says rather than deriving it: the owner is told the same answer from the
   same run, so reading it elsewhere is what makes the two disagree. Start on the rows it names, and say
   in the report which the entry could not reach and what each waits on.
4. Build the presentation. Compose existing components rather than hand-rolling primitives, name
   tokens rather than literals, and use an approved dependency before making what it already provides.
5. **What its own code does that can be asserted, it asserts**, in the same commit, at whatever tiers
   the project declares for it. Something assertable missing in a layer *below* this one is a blocker,
   not a test to write here; something assertable wrong *in* this layer is this command's own defect
   and its own fix.
   **While working, run only what the change reaches** — the evidence over the surface being changed, by
   name — **and the whole set once per land, over the tip that lands, with the integration branch synced
   in before it rather than after.** Measured once: forty whole runs of about an hour in six days against
   nineteen lands that changed code, the extra ones started after a sync bringing in work the integration
   branch had already verified, or over an attempt the named evidence would have answered first. A land
   that only records the owner's words changes nothing a tier reads and runs the gate alone, where
   `process.json` lists what is unread.
6. Produce the real artifact — the project's most expensive tier, the one that builds what ships.
7. **Drive it first.** Take the build through the walkthrough's sentence the way a user would, with no
   developer shortcuts, and capture what it looks like at each step. Read every capture against the
   sentence and the mockups, and fix and rebuild what is wrong. Name anything you could not drive, and
   name what no capture shows — how it sounds is the owner's to hear.
8. **Hand it over and stop**, opening with the checklist of what the owner is to verify, then the
   list of what this command decided that no document ruled (below). The owner runs the build. Verification happens on the real artifact or
   not at all: the development environment is not what ships, and a walkthrough that only works there
   has not happened. **A capture never closes this gate, and neither does a description of what you
   saw.**

**The hand-over opens with a checklist of what only the owner can verify, in the order a fresh start
reaches it.** One numbered line a check, each saying where to go from the first screen, what to do and
what they should see, so they answer by number — *4 works, 6 doesn't: …* — and each answer becomes one
`Confirmed:` or `Not working:` line under the walkthrough in their words. It holds every step of the
walkthrough's **Done when** that is look and feel and this build can show; every `Not working:` line
about the look the build answers, its verdict quoted beside what to look at now; what no capture shows — how it sounds, a device the drive
could not reach; and each entry of the decisions list below, to answer or pass over. **A mechanic is
never an item**, nor smoothness: each is its test's, and of a mechanic only how it is drawn is asked.
**A check the owner
makes only on a published release is never an item**: it follows the list, as checked there, and holds
no close. **It asks for
nothing the build cannot show**: a step or a verdict waiting on other work, or untriaged, follows the
list under one line saying it needs no look this time, each with what it waits on, so no check is spent
on a thing that is not in the build. An item is what a user sees, never a test's result, and a step a
test has proven is still one, since no test closes this gate.

**What this command decided is declared, not left in the artifact for the owner to find.** One list
in the hand-over, naming every choice made that could not be read off a claim, a token, or a bought
component's own default — those three being the whole of what this command builds a surface from, so
a shape taken from a package's default is not a decision and one invented beside it is. Each entry
is the choice and the blank it filled, in a line: *the panel keeps its selection when a choice is
made — nothing rules it*. The owner answers what they care about in the sitting they read the
artifact, the missing claims get written, and what they pass over stands. On one surface four of its
entries were clauses the owner wrote as verdicts instead, across three of that walkthrough's
twenty-four. **A decision kept off the list is one the owner can only find by being surprised by
it**, which is a verdict rather than an answer and costs a build cycle rather than a sentence.

## The owner's verdict

A step the owner reports as not working is written as one `**Not working:**` line under the
walkthrough, in the owner's words, and the next run reads it before anything else. It does not become
a smaller claim, and it does not close until the owner says that step works.

**An untriaged line is not work.** The ideate command triages each into what it is a symptom of and
writes a `→` line under the owner's words; until that line exists, this command does not act on the
verdict at all. It never decides what a symptom is a symptom of — that is the triage, and guessing at
it is how a lane spends a day breaking more than it fixes. **The report reads like the fix and is
not:** a report that read exactly like a spacing value turned out to be a claim the unit already owed
about a scrollbar keeping its own room. Changing the value would have moved every row, left the
overlap, and read as progress.

Then read the `→` line and do what it says:

- **it names a claim** — not this command's, at any point, however small the fix looks;
- **it says presentation** — this command's, and it now names the specific thing to change;
- **there is none yet** — carry on with the rest of the walkthrough, exactly as with a blocker.

**Say in the hand-over which lines this artifact still carries** — the checklist's tail, under its
*no look this time* line — which are untriaged, and what each triaged one waits on. Recording a verdict is not addressing it, and handing over something that
repeats a fault without saying so is what makes this command read as ignoring the owner.

## Verifying what is finished

**Run with `verify`, this command builds nothing and hands the owner one checklist of everything
finished and not yet seen working**, so the walkthroughs waiting on them can be confirmed and closed. It
syncs as a run does, makes and drives the real artifact as steps 6 and 7 do, and hands that over with
the list alone.

- **The list is read off the walkthroughs**: every verdict whose arrows name nothing still owed, less
  any a confirmation's arrow retires by subject; and for a walkthrough waiting on the owner alone, each
  step of its **Done when** no confirmation covers.
- **Each item is shaped as the hand-over's are** (**Running one**, step 8), look and feel alone: numbered on through every
  walkthrough under its name, saying where to go, what to do and what to see, the verdict quoted beside
  it. An item this build cannot show follows the list under the *no look this time* line.
- **The owner answers it in the ideate command, never here**, because an answer takes room in the
  walkthroughs document and only closing a walkthrough gives room back, which is that command's. So the
  list is also written to a file whose full path the hand-over names, and this command records none of
  its answers.

## Closing one

**Record the owner's confirmation; never delete the walkthrough.** What they say of a build goes under
it as a `**Confirmed:**` line, in their words, exactly as a `Not working:` line does — never edited,
never restated, never shortened. It retires only what it names, so confirming three steps of four
leaves the walkthrough standing with the fourth and this lane carries on with that one.

**Deleting it is the ideate command's**, in the commit that drains the last confirmation. A
confirmation can settle a rule no document holds — one project's *those guides are right to hide*
settled which of two views may draw a trajectory at all — and deleting the walkthrough here would
destroy that before anyone had read it. Writing the final `Confirmed:` line is this lane's last act on
one, and nothing waits on the closing: a wholly confirmed walkthrough is no longer one this lane works,
so the next is already this lane's.

Nothing else changes. A design detail the shipped look now expresses is the ideate command's to
delete, and a rule a confirmation settled is its to write.

## Committing

One commit per coherent piece of the look. Land blockers the moment they are filed — a blocker nobody
can see is not filed.

## Stop conditions

- Nothing left in the walkthrough can be built without an answer. Land, and stop.
- A fix has shipped twice with no movement in the symptom. **The break is upstream of both**, and a
  third blind fix is the most expensive move available. Produce evidence of which path actually runs
  before touching it again.
- You are about to claim a step works without the owner having run it.
