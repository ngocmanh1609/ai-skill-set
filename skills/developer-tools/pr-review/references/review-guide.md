# Review guide

## Contents
- Understand the change first
- What to look for
- Failure modes
- Async state: the timing table
- How much code to read
- Beyond the hunks
- Probe the tests
- Prompt and instruction changes
- QA cases
- Fixes: minimal, better, and suggestions
- Verify every finding
- Confidence bar
- Not a finding (false positives)

## Understand the change first

Before looking for defects, write these notes. Step 3 shows the intent, decisions, and
removed paths in short form as What happened, and the risk order as the Reading guide:

1. **Intent.** One or two sentences on what the PR is for, from the body, the story or
   linked issue, and the diff stat.
2. **Decisions.** The 2–3 design choices the PR makes: a new abstraction, a data shape,
   where it hooks into the flow, what it deliberately leaves out. For each, write what
   must be true for it to be right, and the obvious alternative.
   Add the reasons the change gives for itself. A comment, doc comment, commit message,
   or plan entry that says why a guard, a drop, a skip, or a removed path is safe
   ("since…", "so that…", "because…", "cannot…", "always…", "never…", "only…") is an
   assumption too. Write each one down as a claim to break: the input or timing that
   would make it false.
3. **Removed paths.** What the PR takes away or blocks: a fallback, a default, a branch
   of a condition, an accepted input, or a new stop, refusal, or required precondition.
   For each, note who reached it before.
4. **Risk order.** Rank the decisions and removed paths by what breaks, and for whom, if
   the assumption is wrong. Read in that order, not in file order.

A finding that challenges a decision names the assumption that fails. "I'd have done it
differently" is not a finding.

## What to look for

| Dimension | Look for |
|---|---|
| correctness | logic errors, wrong conditions, missing `await`/error handling, null or empty cases, races and results applied out of order (§ Async state), state that can go invalid, resource leaks, off-by-one, broken contracts with callers, an input that used to work and now has no route. In instructions: steps in an order that loses work, a failure or edge state with no path, a step the agent can't do with what it was given, a decision whose result is never recorded where the next step reads it |
| consistency | the change leaves another file stale or contradicted: a renamed path, heading, field, key, term, or rule still used in its old form elsewhere; a doc the PR edits still names code that no longer exists; a hunk breaks its own section's editing rule (§ Beyond the hunks, Docs the PR edits) |
| convention | breaks of a rule in `rules_file` that tooling doesn't already enforce |
| architecture | layer and dependency rules in `rules_file` (the cheap ones; `--deep` goes further) |
| design | a clearly simpler or sturdier shape exists (see Fixes), or the change rebuilds something the repo already has |
| testing | new behavior with no test, tests that can't fail (§ Probe the tests), assertions that pass whatever the code says, a test that builds a stand-in instead of the code it names, a reference built differently from production, test rules in `rules_file` |
| scope | an acceptance criterion (SKILL.md 2g) or something the PR description promises is missing or only partly delivered, or the diff carries unrelated changes. Deferred items aren't findings |
| ui | differences from the design (see ui-check.md) |
| api | DTO fields, types, or optionality that don't match the contract |
| security | secrets in code, injection, unchecked input at a trust boundary, auth checks removed |

Weight effort by risk: the decisions you ranked first, then logic, state, and data
handling; renames and copy last.

## Failure modes

These eight are bugs in every language. Walk them on every review, then walk the local
shape in each pack named in `config.stack` (`references/stacks/<name>.md`, the
**Failure modes** list only). Seed conventions in those packs are setup-only. Do not
apply them at review time.

A pack line that a `rules_file` rule already checks is the same check, not a second
finding. A line under "Enforced by tooling" or "Don't flag" drops the matching pack
line. A project rule that covers only part of a pack line leaves the rest in force.
For a pack line with a `grep:`, search the added lines and treat a hit as a lead, the
same as a rules.md hit.

The confidence bar still applies. A named mode is not a finding until it is verified
and scored (§ Confidence bar).

1. **A resource is never released.** A subscription, controller, handle, lock,
   transaction, file, or task is created and has no dispose, cancel, or close on the
   path that leaves the screen or the request.
2. **An error is swallowed.** The caller sees success, an empty value, or the previous
   state when the call failed. A deliberate `unawaited`, or a documented choice to keep
   the current value, is not this.
3. **Work runs on the wrong thread or actor.** UI work runs off the main actor,
   blocking work runs on the UI thread, or a callback touches a disposed or unmounted
   owner.
4. **A list row is identified by its position.** Items can move, and the row holds
   state (a field, a selection, an expansion). A static list with no per-row state is
   not this.
5. **Data crosses a trust boundary with no check.** Untrusted input is used raw, an
   auth check is missing on a new entry point, or a secret, token, or private payload
   is written to a log or an analytics event.
6. **An update drops a field a reader still uses.** A copy, `copyWith`, or spread
   builds the next value and leaves out a field the screen, the next call, or a later
   emit still reads.
7. **A result is dropped for something newer that may never land.** A version or
   generation counter, a request ID, or a "latest wins" check throws away a finished
   result because another operation started. When that operation fails, is cancelled,
   or brings data it fetched earlier, nothing replaces what was dropped. State cleared
   at the start of an operation, instead of when it succeeds, is the same bug. A newer
   request is not newer data: replies can arrive in any order.
8. **A busy check misses a writer.** A "wait while loading" or "skip while busy" flag
   guards shared state, but one path that writes that state never sets the flag: a
   refresh, a retry, a background sync, a helper that fetches on its own, or a second
   entry point.

## Async state: the timing table

Run this when the diff adds or changes code that coordinates async work on shared
state: a version, generation, or sequence counter; a request ID or "latest wins" check;
a queue or map of updates waiting to be applied; a busy or loading flag; a cancellation
token or abort signal; a debounce or throttle; or a closed, disposed, unmounted, or
cancelled check after an `await`, a callback, or a channel receive. Each stack spells
these its own way (`mounted`, `isClosed`, effect cleanup, `AbortController`,
`isActive`, `Task.isCancelled`, `ctx.Done()`, a cancelled `asyncio` task), so look for
the shape, not the name.

Failure modes 7 and 8 hide here. Each guard looks right on its own and usually has a
test; the bug is in a combination nobody wrote down. Fill the table in the working
notes:

1. **Operations.** List the async operations that read or write the same state: a
   load, a refresh, a per-item re-read, a retry, a save, a close or dispose.
2. **Writers.** List every path that writes that state, including the ones inside
   helpers or libraries the diff calls. Open them: a helper that fetches outside the
   component that sets the busy flag is a writer the flag doesn't see. For each guard,
   note which writers go through it.
3. **Claims.** Write the claim each guard makes in one line: "a re-read is dropped
   because the refresh brings newer data", "updates wait while a page loads". Take it
   from the guard's comment when there is one (§ Understand the change first, item 2).
4. **Rows.** For each pair of operations that touch the same state, cover each one
   succeeding, failing, finishing first, and finishing after the owner closed. Write
   the end state a user or caller sees in each row. Skip a pair the code runs in
   sequence (one awaits the other, or a lock holds). Stay with the pairs the diff adds
   or changes; about a dozen rows is usually enough.
5. **Read it.** A row that ends on stale, lost, or wrong state is a finding, even when
   every guard has a test. Name the row in the finding: "the refresh fails while the
   re-read is still running". Prove it with a probe when you can, and score it by how
   sure you are, not by how narrow the timing is (§ Confidence bar). A row no test sets
   up is a test gap.

A test that fails when a guard is removed shows that the guard's behavior is pinned,
not that its claim holds. "The latest read wins" can be tested and still be wrong when
the right rule is "the latest read that succeeds wins". The table checks the claim.

## How much code to read

- Start from the diff. For context, read by line range: about 30 lines around each hunk,
  plus the signature of anything the hunk calls or overrides.
- Open a whole file, or search for callers, only when a candidate finding depends on it
  (for example, "this can be null": find where the value comes from).
- Don't read generated files, lock files, or anything in `ignored`, except the composed
  view below.
- Incremental mode: read only the new range, but check whether it breaks something
  said in an existing comment thread.

## Beyond the hunks

Read outside the diff when the change can break something there:

- **Dependents.** For each path, heading, identifier, config key, field, or term the PR
  renames, removes, or gives a new meaning, run `git grep -n` over the whole repo,
  including docs, prompts, tests, and generated mirrors. Do the same for each concept
  the PR removes or moves (a responsibility, a step, a phase, an artifact): list the
  names and phrasings it goes by, and grep for each. Mark every hit stale or fine in the
  working notes, and present nothing while a hit is unmarked. A stale use in a file the
  PR didn't touch is a `body` finding.
- **Removed paths.** For each removed path in the change model, search by behavior, not
  by the removed text: the docs, flows, and callers that relied on it rarely quote it.
  Look for each kind of input that reached the path (the rules file's "Walkthrough
  inputs", when it has them) and for docs that describe the old behavior. Each one needs
  a route after the PR, or the PR description must drop it on purpose and say why.
- **Siblings.** When the PR adds something that has siblings (a command next to other
  commands, an adapter next to adapters, a test group), open one sibling and compare.
  What do the others do that this one skips, and is the skip on purpose? A sibling that
  does the same thing is also evidence that a pattern is deliberate. A new import that
  reaches into another module's, screen's, or package's own folder (not a shared one)
  makes that code shared: check where the project's structure doc puts shared code.
- **Callers and includers.** For a changed function, its callers. For a changed partial
  or template, the files that include it.
- **Docs the PR edits.** Run `scripts/doc_refs.sh <file>...` on every doc file the PR
  changes (add `--include-docs` in a repo whose code is itself Markdown, such as a
  prompt library). It lists the code names and paths in backticks that no longer exist
  at HEAD. A hit in a section that describes what the PR changes is a `consistency`
  finding, even when the PR didn't touch that section: the PR edited the doc and left
  it wrong. Not stale: a plan's names for code not written yet, history rows that
  record what an older version did, and, in a prompt library, paths the prompt reads in
  the user's project. The script can't see a name that still exists somewhere else, so
  also read the sections about the changed behavior against the code. Then read the heading and
  first lines of each section a hunk lands in. A section that states its own editing
  rule ("append-only", "generated, do not edit", "keep sorted", "one row per …") binds
  the hunk, and a hunk that breaks it is a `consistency` finding.

## Probe the tests

Reading a test shows what it asserts, not whether it can fail. For the guards and error
handlers the diff adds, change the code and run the mapped tests (`checks.test`) in the
scratch worktree (SKILL.md 2j), never in the user's checkout:

- Remove each part of each new guard condition, one at a time, and invert it. Include
  the closed, disposed, mounted, and cancelled checks.
- Make each silent error handler report the error, and make each reporting handler
  silent.
- Drop each new line that clears, resets, or bumps shared state.

Every change that leaves every test green ends up in the report, never only under Not
checked. It is one of two things:
- **A test gap**, when the guard or handler changes a result a test could check.
- **Dead code**, when the guard can't change any result, for example because a library
  or another guard already does its job. That's a finding (dimension `design`, or
  `testing` when a test claims to pin it): the guard and the test that claims it do
  nothing, so the author can delete them or make the test reach a case the guard decides.
  Say what already does the job, and score it like any other finding.

A change that fails a test only shows that the behavior is
pinned; the timing table (§ Async state) still decides whether that behavior is right.
Stay with the guards in the change model's riskiest decisions, about ten changes in
all, and restore the file after each one. Note each change and its result in the
working notes. With no `checks.test`, or no new guard or handler, skip this and say
which under Not checked.

## Prompt and instruction changes

When the diff changes prompts, skills, agent definitions, commands, or templates, the
code runs inside a model. Run these four checks, in order:

1. **Composed view.** For each changed partial or template, find its includers
   (`git grep -n "{{> name"`, or the project's include syntax) and read one includer the
   way the model receives it: the rendered file under `composed_paths`, or the output of
   `checks.render`. Look for headings that appear twice, a heading level that doesn't
   fit where the partial lands, and an included instruction that contradicts the host
   prompt's own rules. Composed files are read, never commented on: anchor the finding
   in the source file.
2. **Walkthrough.** Follow the instructions step by step as the agent would: first the
   common case, then each kind of input that reaches the changed steps. Take the kinds
   from the rules file's "Walkthrough inputs" when it has them, otherwise from what the
   docs and the code's branches tell apart, and include at least one the PR doesn't
   name. Where does the agent get stuck, need something it wasn't given, lose work to
   step order, or face two instructions that can't both hold? At each decision point
   (ask the user, choose, stop), follow every branch to where its result is recorded and
   who reads it next. A result with no recorded place, or one the next reader won't
   find, is a finding.
3. **Authority.** When an instruction lets an agent or role change something (a spec,
   a story, a config, a branch, another role's output), check who owns it elsewhere in
   the repo. A new permission that another prompt forbids, or that skips an approval,
   is a finding.
4. **Wording the model will misread.** "Optional" sections with no condition (models
   tend to include them), lists that read as "output all of these" when one is meant,
   criteria with no threshold ("large", "many", "e.g. 10+"), terms that differ from the
   glossary, and tool names without the MCP server or CLI that provides them.

## QA cases

QA cases are the checks a tester would really run on this PR: a person with the app on a
device or emulator, or a device agent such as Maestro or agent-device, which acts the
same way. They tell the user what to try, and whether a test already proves it. Write
them in 2g, after the change model and the dependents search.

The cases are grouped into a few **flows**. A flow is one run-through that a tester does
in one sitting. It checks several cases in order, and a device agent records it as one
video.

**The device test.** A case is a QA case only when a person can do all three parts:
- set up the Start with ordinary actions or test data they can get: an account, a
  product, a backend state they can ask for, a slow or missing network, or a mock patch;
- do the Do by tapping, typing, scrolling, or leaving and reopening the app;
- see the Expect on the screen, or in a tool a tester uses, such as DebugView.

If any part needs code, it is not a QA case. Examples: a mapper or getter fed a
hand-made input, internal state ("the view model holds X"), a reply the backend can't be
made to send, two events a person can't time to the millisecond, or a value only a log
shows. Those behaviors go to Test coverage below, not to the QA table.

**What to write.** Only the cases that matter to a tester:
- **Happy path**: the main journey of each acceptance criterion and each change a user can
  see.
- **Failure**: what the user sees when something goes wrong in a way a tester can cause,
  such as an error reply, no network, or a rejected input.
- **Practical edge**: a state a real user reaches in normal use, such as an empty list,
  everything or nothing selected, the last item, going back mid-flow, or a slow network
  while a save is pending.
- **Regression**: another screen or flow that the change reaches (§ Beyond the hunks,
  Dependents), which a tester should check still works.
- **Known gap**: behavior that the PR, plan, or story defers, when a tester would
  otherwise report it as a bug. The Expect states what the user sees today and names
  what will change it ("The line is ticked again. This changes when sc-81099 saves
  taps."). A known gap is never a finding or a test gap.

Look for them in the acceptance criteria, the change model's decisions and removed
paths, the dependents, the edge cases that the story, spec, or plan names, and the stack
packs' failure modes. Each candidate must still pass the device test.

**Flows.** Group the cases so that a tester, or a device agent, runs each flow once from
start to finish. Each flow then makes one recording, instead of one short video per case.
- Write at most 5 flows. Each case belongs to exactly one flow, except for the rare
  separate cases at the end of this list.
- Order the flows like this: the happy path first, then the failures, then the flows that
  need a different setup. The happy path is the main journey through what the PR changes.
  The failures are what a tester can cause, such as no network, an error reply, or a
  rejected input.
- Start a new flow only when the next case needs a setup that a person can't reach by
  tapping in the running app. That means another account or role, a cold start, a fresh
  install, or another platform. A permission change counts as a cold start, because it
  restarts the app. Turning the network off and on is a step inside a flow. So is leaving
  and reopening a screen, or adding the item that the next case needs.
- Inside a flow, order the cases so that each one starts where the one before it ended.
  Number the cases Q1, Q2, … in that order, flow after flow.
- End each flow the way its Start began. Remove what it added and turn the network back
  on, so that the next flow starts clean.
- Keep a flow to what one person can do in one sitting, about 5 minutes at a normal
  pace. Split a longer flow at a natural break, such as after the camera.
- Some cases fit no flow and share their setup with no other case. Examples are a check
  only an iPhone can do, or one that needs data nobody can supply. Put them under
  **Separate cases**, each with its own Start at the beginning of its Do cell. Keep this
  list short: two cases that share a setup make a flow.

For example, a profile-photo change could have these flows:
- F1 Happy path: open the sheet, pick a photo, take one with the camera, close everything,
  then remove the photo.
- F2 Failures: with the network off, the upload fails and Try again saves it; the
  removal fails and Try again removes it.
- F3 Camera permission: a cold start after turning the permission off.
- F4 Buyer: no edit badge.

**Format.** Each flow has a title and a Start. Each case inside it has a Check, a Do and
an Expect, plus an Actual when it fails:
- **Flow title**: F1, F2, … and a short name that says the journey, such as "F1 Happy
  path: add, replace, then remove a photo".
- **Start** (one per flow): where the tester begins, with the values the cases check
  against: "A seller with nothing ticked; the footer shows ฿1,200 and "Total (1
  order)"." When the values depend on the test data, say what to note down first: "Note
  the footer total."
- **Check**: a short title for the case, starting with a verb: "Untick a seller's last
  line", "Tick a line with the network off".
- **Do**: what the tester does, as one sentence, starting where the case before it
  ended. When there are several steps, give them in order in the same cell: "Open My
  Cart, then untick that line." When a case needs a small setup step first, such as
  adding the photo it removes, put that step at the start of its Do.
- **Expect**: what the tester sees after the action, in the order they see it, as short
  sentences. Each result must be something a tester can mark right or wrong at a glance:
  - **A value**: the exact number, or how to get it from what the Start shows: "The
    footer total goes up by that seller's order total, from ฿1,200 to ฿1,530." Take the
    numbers from the PR body, the story, the test data, or a test fixture. When none
    gives them, state the sum the tester can check.
  - **Text**: the exact words, quoted from the localization file in the app's base
    language, or from the design: "Total (2 orders)".
  - **A message**: its kind and its exact words, taken from the code that shows it: "An
    error snackbar shows "Couldn't update your selection. Please try again"." Kinds
    include a snackbar, a toast, a dialog, an inline error under a field, a banner, and
    a full-screen error.
  - **A control**: what state it is in: "Checkout is greyed out and does nothing when
    tapped", "the tick on that line is cleared".
  - **Timing**, when the order matters: "at first", "when the save finishes", "after
    pulling to refresh".

  For example: "At first the footer still shows ฿1,200 and "Total (1 order)". When
  the save finishes, it shows ฿1,530 and "Total (2 orders)"." A case can check
  several results this way, so merge cases that share the same steps rather than
  writing one case per result.
- **Actual**, only when the case fails: what the tester sees instead, by the same rules
  as the Expect (the exact value, quoted text, message kind, or control state), and at
  which step when the case has several. It ends the Expect cell as "**Actual:** …":
  "When the save finishes, it shows ฿1,530 and "Total (2 orders)". **Actual:** the
  footer still shows ฿1,200 and "Total (1 order)" after the save finishes." Take it
  from the device runner's report for a device ❌, or from the code path the finding
  traces for a ❌ the code shows. "It fails" or "doesn't match" is not an actual.

Write it for the tester, not for the developer:
- Use the words on the screen. Quote button labels, messages, and other screen text
  exactly, from the design or the localization file: "Couldn't update your selection.
  Please try again".
- Leave out code names and developer words: no class or field names, and no "reply",
  "sync", "state", "emit", or "payload". Say what the tester sees instead: "when the
  save finishes", not "when the reply arrives".
- Never leave the tester to decide what right looks like. Words such as "updates",
  "changes", "is correct", "works", "shows an error", "as expected", or "the right
  total" are not results. Name the value, the text, or the message instead.
- Name each item the way the tester finds it: the product name or barcode they search
  for, and the seller, branch, or account when it matters. A short label such as
  "product A" is fine when several cases share the item, but define every label on the
  Test data line above the table (SKILL.md step 3). Give the real name or ID and the
  values the cases check against. Never use a label the report doesn't define.
- One idea per sentence, about 15 words at most.
- Each part is a full sentence. Never write "Given", "when", or "then" in the text.

**Label and priority.** Label each case with its source, in plain words: `A1` (the AC
table's number), `Failure`, `Edge`, `Regression`, `Removed`, `Known gap ({ID})`, or a
short name for a design decision, with its plan ID in brackets: "Fee waits for the save
(TD-1)". Its priority is P1 when an acceptance criterion, money, or stored data is at
stake, P2 for other behavior the PR changes, and P3 for code the PR reaches only
indirectly.

**Proof.** For each case, find the unit or widget test that sets up the state the case
starts from (its flow's Start, plus what the cases before it did), does its Do, and
asserts its Expect. Read the assertion, because a test whose name matches but
asserts something else doesn't count. Then check that the test runs the real thing. It
must build the unit the production code uses, not a copy, a stand-in, or a
hand-assembled piece of it. Any reference it compares against must be built the way
production builds it, with the same arguments and wrappers. A test that would still
pass if production switched to a different part is a gap. A test proves the logic, so the tester can spend
less time on that case. When no test does, the case is one of two things:
- **A test gap**, when a unit or widget test could check its logic (SKILL.md step 3,
  Test gaps). However, when the rules file requires a test for that behavior, it's a
  `testing` finding instead.
- **Needs a device**, when only the running app can show it. Examples are how a screen
  looks, state the server sets, native behavior, and an event reaching the analytics
  tool. The Start, Do, and Expect already say how to check it, by hand or with
  `--qa-device`.

A case that the code shows the PR fails is a finding like any other, and its row points
to it and says what the tester sees instead (§ Format, Actual).

**Test coverage.** Behaviors that fail the device test still need proof, but they are
not listed as QA cases. Examples are a mapper rule, a getter, a branch for a reply the
backend rarely sends, or a race. For each behavior the diff adds or changes that no QA
case covers, find the test that asserts it. The report doesn't show the covered ones.
Each one without a test is a test gap (SKILL.md step 3, Test gaps), or a `testing`
finding when the rules file requires a test. Name it by the behavior, for example "the
mapper ignores a ticked gift line".

**Test data** (only with `--qa-device`). For each flow, note what the device needs for
its Start and its cases: an account role, an item, a backend state, or a feature flag.
Take each from `qa.device.instructions`, the PR body's own test notes, the story, or the
plan. Ask the user for the rest in one message, listing the flows and cases that need
each item. Never ask for secrets; ask for the role
or the name of the item. A case that nobody can supply data for goes to the device
runner as manual, with what it needs.

**Re-runs.** When `qa.runs_dir` has a file for this PR from an earlier SHA, match each
case to the old case with the same source and Expect. A file whose cases have no
`title` uses the old format: don't compare against it, number the cases from Q1, and
leave out the "Since the last run" line. A file whose cases have a `title` but no
`flow` comes from before flows: compare its cases as usual, and number the flows fresh.
Match by case, never by flow, because flows can be regrouped between runs. Keep the old
Q number, and give new cases the next free numbers. Then report three kinds of change in At a glance: a result
that moved, a new case, and a case dropped because its code is gone. Drop a saved case
that fails the device test without reporting it: older files can hold such cases.

## Fixes: minimal, better, and suggestions

Every finding gets a **minimal fix**: the smallest change that removes the defect.

Add a **better fix** only when it is strictly better on an axis you can name, and say
which one:
- it removes a class of bug, not just this instance (count the other instances and give
  the number)
- it reuses something the repo already has (name it)
- it makes the rule structural, so a table column, a type, a test, or a schema holds it
  instead of prose someone must remember
- it deletes more than it adds

It must also be concrete (show the change), verified (build, render, or test it in the
scratch worktree), and small enough for this PR, or labeled as a follow-up.

**One fix per finding.** The user and the author see the same single fix:
- the better fix, when it meets the bar and fits in this PR;
- otherwise the minimal fix. A better fix too big for this PR becomes a design suggestion
  ("Optional: as a follow-up, …"), not a second fix on the finding.

A **design suggestion** is a better shape for code that already works. Raise at most
`suggestions.max` (default 3) per review, each meeting the same bar. Good candidates come
from the change model: a decision whose obvious alternative is simpler, or a new piece
that duplicates one the repo has. A suggestion has no severity and is never counted as
an issue.

What misses the bar stays dropped: taste, "consider", a pattern from another codebase, or
a rewrite bigger than the PR.

Example. Finding: a config guide says every feature flag needs an owner, but the flag
this PR adds has none. Minimal fix: add an owner to the new flag. Better fix: make
`owner` a required field in the flag schema, so a flag without one fails validation
instead of depending on a reviewer to notice (axis: makes the rule structural). Every
existing flag already has an owner, so it's a one-line schema change that fits the PR,
and the finding shows the better fix only.

## Verify every finding

Apply this to your findings, rule-scan hits, and other reviewers' claims alike:

1. **Context.** Read the code around it. Is it already handled upstream or downstream?
2. **Cheap proof.** When a claim is about runtime behavior, a scratch test in the
   scratchpad often settles it. Delete the test afterward. A proven claim can be worded
   firmly. Fixes get the same treatment: run the regex, render the template, apply the
   snippet and run the test. A fix to a prompt or instruction also gets the walkthrough
   (§ Prompt and instruction changes, item 2) on the fixed text: a render and passing
   tests show that it builds, not that the agent can follow it. A fix to a timing bug
   must hold in every row of the timing table (§ Async state), not only the row the
   finding names: walk the table again on the fixed code. Fixing one guard often leaves
   its neighbor dropping the same result.
3. **Stated reasons.** If the author documented the behavior as deliberate, in the PR
   description, a code comment, a commit message, or a plan entry, it isn't a finding,
   unless their reasoning is wrong. Test the reasoning before accepting it: for a
   removed path, against every kind of input that reached it (§ Beyond the hunks,
   Removed paths); for a timing claim, against the timing table. If it fails, answer
   that reasoning directly, and quote it.
4. **Quote-check the rule or criterion.** For a convention finding, grep the `src:`
   section the rule cites and confirm it says what you claim. An agent citing a rule is
   not proof that the rule exists. For a criterion finding, quote the criterion from the
   source, then check three things before keeping it. No later comment changes, settles,
   or drops it. No code on the base delivers it (an earlier part merged there). No other
   part of the story says it covers it: read that part's body, and its diff
   (`gh pr diff <n> --name-only`, then the files) when the body is vague.
5. **Duplicates.** Drop it if an `existingComments` thread (open or resolved) or a
   `reviewBodies` entry already raises the same problem. If a thread was resolved
   without a fix and the problem is still there, you may raise it again; say so.
6. **Device failures.** For a ❌ from the device run, read the runner's steps and the
   file it suspects, then find the cause in the code. There are three outcomes:
   - **The cause is in the diff.** It's a finding, scored 100 because running the app
     confirmed it. The recording is the proof.
   - **The cause is outside the diff**, such as the backend, code on the base, or the
     test data. It isn't a finding against this PR. List it under Outside this PR with
     what happened and the recording.
   - **The runner failed for its own reasons**, such as a selector or timing, and
     didn't record it again. The case is manual, with that reason.

Anything that fails these steps is dropped. If it's worth mentioning but unconfirmed,
put it under "Not checked", not in the findings list.

## Confidence bar

Score each surviving finding 0–100 for how sure you are that it is true and that a real
user, caller, or reader can reach it. The bar is **60**:
- **100**: confirmed by running the code (a probe test, a scratch run, a device
  recording), or a direct, quoted rule break.
- **75**: checked in context, with every step from a real entry point to the wrong
  result traced in the code, but not run; or explicitly named in `rules_file`.
- **60**: checked in context and real, but whether it bites depends on data, a path, or
  an outside behavior (a backend, a device) you couldn't confirm.
- **50**: the code is wrong as stated, but no real entry point reaches it today, or
  reaching it needs a state you couldn't show is possible.
- **25 or lower**: possible, unverified, or a style preference not in the rules. Drop it.

How often it happens never lowers the score. A bug you proved with a probe scores 100
even when it needs a narrow timing window, a failure right after a success, or two quick
taps. Its rarity goes into the severity and into the comment's wording ("this needs a
pull to refresh while the re-read is still running"). Timing bugs are rare by nature,
and they are exactly the ones a reader can't see in the diff, so scoring them down for
rarity hides the findings a review is most useful for.

A finding at **60 or higher** is an issue. A finding **above 25 and below 60** goes under
"Below the bar": the user sees it and may still choose to post it. Its claims passed
every Verify step, but you couldn't confirm all of it, or no real path reaches it today.
It carries a severity, a placement, and the minimal fix (skip the search for a better
one). A proven bug that is merely rare never goes here.

Severity is separate from confidence: **critical** = wrong behavior on a common path,
data loss, or a security hole; **major** = a rule break, or wrong behavior a user can
reach on a less common path (a timing window, a failure after a success, an unusual
input); **minor** = small convention, clarity, or doc issues.

Better fixes and suggestions aren't scored: they meet the bar in Fixes, or they're dropped.

## Not a finding (false positives)

- Problems on lines the PR didn't touch, unless the PR makes them worse or newly
  reachable, or leaves them stale (see Dependents).
- Anything the analyzer, compiler, formatter, or a rule under "Enforced by tooling" catches.
- Behavior changes that are clearly intended and follow from the PR's purpose.
- A rule break silenced in the code on purpose (an ignore comment with a reason).
- Anything under the rules file's "Don't flag" section.
- General wishes (more tests, more docs, more abstraction) that no rule asks for. A
  concrete better fix that meets the bar in Fixes is not a wish.
- Pedantic nits a senior engineer wouldn't raise.
- Items the PR description defers to a follow-up, or that another part of the same
  story delivers.
- A criterion the story still marks open. The table shows it, with the answer the PR
  picks, so the user can raise it.
