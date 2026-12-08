---
name: pr-review
description: >
  Reviews a teammate's pull request in any language or framework. It checks the change
  against the project's own distilled rules, its lint and tests, the design, the API
  contract, the PR's stated scope, and each acceptance criterion in the linked story or
  issue, as later comments changed it. It explains what the PR changes and what to expect
  after the merge, and writes the QA cases a tester can run on a device (happy paths,
  failures, and practical edge cases), grouped into a few flows a tester runs in one
  sitting, as plain Start / Do / Expect steps in the screen's own words, each with the
  unit or widget test
  that proves it, and checks that tests cover the behaviors only a test can reach.
  With --qa-device, it also runs the flows on a device through a configured agent, one
  recording per flow. It shows
  numbered, verified findings, with a better
  fix when one is clearly better, a few optional design suggestions, optional test gaps,
  and a separate list
  of lower-confidence findings below the bar, and posts only the ones the user picks, as
  line or file comments in one review. The review is a comment, or an approval when the
  user asks for one and nothing picked is an issue.
  Keeps a per-project config and rules file, and offers to create them on first use.
when_to_use: >
  Use when the user asks to review a PR or MR ("review PR #123", a pull request URL,
  "look at Don's PR"), to re-review after the author pushed, or to check a coworker's
  change before approving. Not for the user's own uncommitted work.
argument-hint: "[PR number | URL] [--deep] [--second-opinion[=<tool>[:<model>]]] [--full] [--qa-device] | setup"
allowed-tools: >-
  Bash(${CLAUDE_SKILL_DIR}/scripts/pr_context.sh *) Bash(${CLAUDE_SKILL_DIR}/scripts/diff.sh *)
  Bash(${CLAUDE_SKILL_DIR}/scripts/rule_scan.sh *) Bash(${CLAUDE_SKILL_DIR}/scripts/rules_check.sh *)
  Bash(${CLAUDE_SKILL_DIR}/scripts/openapi_fields.sh *) Bash(${CLAUDE_SKILL_DIR}/scripts/doc_refs.sh *)
  Bash(git status*) Bash(git branch --show-current) Bash(git fetch *) Bash(git rev-parse *)
  Bash(git show *) Bash(git log *) Bash(git diff *) Bash(git grep *) Bash(git remote *)
  Bash(git check-ignore *) Bash(git merge-base --is-ancestor *)
  Bash(gh auth status*) Bash(gh pr view *) Bash(gh pr diff *) Bash(gh pr list *) Bash(gh issue view *)
  mcp__figma__get_screenshot mcp__shortcut__stories-get-by-id
---

# PR review

Turns a PR into a short list of **verified** findings, then posts only what the user picks.
Work goes from cheapest to most expensive, and nothing is posted until the user selects.
Each finding carries one fix: the better one when it is clearly better and fits the PR,
otherwise the minimal one. Design suggestions for code that already works are kept apart
from defects and are optional.

The skill works with any code host, design tool, or tracker that has an adapter:

| Kind | Adapter | Status |
|---|---|---|
| Code host: GitHub | [adapters/host-github.md](adapters/host-github.md) | complete |
| Code host: GitLab | [adapters/host-gitlab.md](adapters/host-gitlab.md) | outline |
| Design: Figma | [adapters/design-figma.md](adapters/design-figma.md) | complete |
| Tracker: Shortcut / Jira / Linear | [adapters/tracker-shortcut.md](adapters/tracker-shortcut.md), [tracker-jira.md](adapters/tracker-jira.md), [tracker-linear.md](adapters/tracker-linear.md) | Shortcut complete; others outline |
| Second opinion: Claude Code / Codex / Cursor / any CLI | [adapters/second-opinion.md](adapters/second-opinion.md) | complete |
| Device QA: any agent that runs cases on a device | [adapters/device-agent.md](adapters/device-agent.md) | complete |

Operation IDs (H1–H7, D1, K1–K2, R1–R2, V1–V2) are defined in [adapters/_contract.md](adapters/_contract.md).
Read only the adapters the project config names. The scripts below speak GitHub. On
another host, do each step with that host's adapter instead.

## Modes

| Mode | When | Review covers |
|---|---|---|
| **Full** | first review of this PR, or `--full` | every reviewable file |
| **Incremental** | `myLastReview` exists and its commit is an ancestor of HEAD | only `diff.sh --since <commit>`, limited to the PR's files |
| **Deep** (`--deep`) | only when the user asks | adds the architecture agent, plus files skipped for size |
| **Second opinion** (`--second-opinion[=<tool>[:<model>]]`) | only when the user asks | adds another AI CLI (Claude Code, Codex, Cursor, or any command) as an independent, read-only reviewer |
| **Device run** (`--qa-device`) | only when the user asks | runs every QA flow on a real device through the configured agent, one recording per flow |
| **Setup** (`setup`) | no config yet, or the user asks | builds the config and rules file |

**Focus since approval** combines with Full: when someone else approved an earlier commit
and the author pushed after it, those later commits get read first and hardest (step 1.4).

Copy this checklist into the conversation and tick it off as you go:

```
PR review:
- [ ] 0 Config loaded, rules fresh
- [ ] 1 PR context, safe checkout, scope + acceptance criteria, mode + focus
- [ ] 2 Review: checks → rule scan → understand → read (+ timing table, doc refs) → (UI) → (API) → criteria + QA cases + probe tests → (device run / deep / second opinion) → fixes → verify
- [ ] 3 Findings, suggestions, and body draft presented; user selected
- [ ] 4 Posted and confirmed; rules feedback; branch offer
```

## 0. Config

Read `<repo root>/.claude/pr-review.yml`. If it's missing, or the argument is `setup`,
follow [references/setup.md](references/setup.md), which detects the stack and tools,
drafts the config and rules file, and writes them only after the user agrees. Then run
the health check:
- `scripts/rules_check.sh <rules_file>`. On `stale`, name the changed sources and offer
  to rebuild the rules (setup step 5). Don't rebuild without a yes; a stale file is still usable.
- The adapters named in the config exist, and H7 (auth) passes.

Every later step takes paths, commands, and tools from the config. Never hard-code them.

## 1. Prepare

1. `scripts/pr_context.sh [<pr>] --ignore <glob>...` (one `--ignore` per `ignore_paths`
   entry). Keep the JSON; it is the source for everything below. Stop if `state` is
   closed or merged. Note if `isDraft` is true, but continue.
2. Scope and acceptance criteria. From `body`, list what the PR says it covers and what
   it defers ("part 1 of N", "follow-up"). Then collect the acceptance criteria (the
   conditions the work must meet to count as done) from both sources:
   - **Tracker story**, when `tracker` is set: get the story ID and run K2, as the
     tracker adapter says. Keep the result: 2e takes the design link (K1) from it
     without a second fetch.
   - **Linked issues**: for each `linkedIssues` entry in this repo,
     `gh issue view <n> --json title,body,comments`, and take its criteria the way K2 does.

   Number the criteria A1, A2, … in the order the source lists them. When a comment's
   decision changes a criterion, the decided version is the one to check; note the
   comment. A criterion the source still marks open stays open.
   **Split work.** When the body names a part ("Part 2 of 4"), or K2 lists other PRs
   for the story, read each other part with
   `gh pr view <url> --json number,title,body,state,baseRefName`. If K2 lists none, or
   says "unknown", find them with
   `gh pr list --state all --search "<story ID>" --json number,title,body,state,baseRefName`.
   Note which criteria each part says it delivers, and which parts are already merged
   into this PR's base.
   No story, no linked issue, or no criteria in them: scope comes from the body alone,
   and Not checked says which.
3. Check out safely, as H2 says: record the original branch, stop on a dirty tree
   (the user decides what happens to their changes), `gh pr checkout <n>` (not a fetch
   of the head ref, which fails for forks), `git fetch origin <base>`, and confirm
   `git rev-parse HEAD` equals `headSha`. That value is `reviewedSha`.
4. Mode: incremental if `myLastReview.commit` exists, `--full` wasn't passed, and
   `diff.sh … --since` doesn't exit 3. On exit 3 (history rewritten), say so and do a full review.
   Focus: if `lastApproval` is set, its commit isn't `headSha`, and
   `git merge-base --is-ancestor <lastApproval.commit> HEAD` succeeds, the approver never
   saw the later commits. Read `diff.sh <base> --since <lastApproval.commit> --file <PR files>`
   first and spend the most effort there. Still review the rest.
5. Size: if `reviewableLines` > `large_pr.lines` and not `--deep`, review the files
   with the most logic first (skip tests, fixtures, and ARB/JSON first), and list the
   files you didn't read under "Not checked".

## 2. Review: cheapest first

Read [references/review-guide.md](references/review-guide.md) once before 2c. It holds
how to understand the change, what to look for, the failure modes, the timing table for
async state, how far to read beyond the hunks, how to probe tests, the procedures for
prompt and instruction changes, how to write QA
cases, the bar for better fixes and suggestions, the confidence bar, and the
false-positive list.

a. **Tooling.** Run `checks.analyze` on the changed files, and `checks.test` on the
   tests `checks.test_for` maps them to (only the ones that exist). If `checks.render` is
   set, run it; a render that fails is a finding. Don't hand-review anything the
   analyzer already reports, or any rule under "Enforced by tooling".
b. **Rule scan.** `scripts/rule_scan.sh <rules_file> <base> [--since …] --ignore …`.
   Each hit is a lead to confirm in context, not a finding.
c. **Understand.** Before looking for defects, read `diff.sh <base> --stat` and write
   the change model (review-guide § Understand the change first): what the PR is for,
   the 2–3 design decisions it makes, what must be true for each, the paths it removes
   or blocks, and their risk order. Step 3 shows them in short form, as What happened
   and the Reading guide; the rest stays as working notes.
d. **Read.** Read `rules_file`, then the **Failure modes** list in each pack named in
   `stack:` (`references/stacks/<name>.md`; review-guide § Failure modes). Then read
   `scripts/diff.sh <base> [--since …] --ignore …`, in risk order. Check correctness,
   consistency, conventions, tests, scope, design, and those failure modes. A pack line
   that "Enforced by tooling" or "Don't flag" already covers is not a second check. A
   project rule that covers only part of a pack line leaves the rest in force. For a
   pack line with a `grep:`, search the added lines and treat a hit as a lead, the same
   as a rules.md hit.
   Read surrounding code by line range around each hunk; open a whole file only when a
   finding depends on it. Search for dependents of what changed and for the routes of
   what it removes (review-guide § Beyond the hunks), and mark every hit stale or fine.
   For each doc file the PR changes, run `scripts/doc_refs.sh <file>...` and read the
   editing rule of each section a hunk lands in (review-guide § Beyond the hunks, Docs
   the PR edits).
   If the diff adds or changes code that coordinates async work on shared state (a
   version or request counter, a waiting-updates queue, a busy flag, a cancellation or
   closed check), fill the timing table (review-guide § Async state) before moving on.
   If the diff changes prompts, skills, agent instructions, or templates,
   run the procedures in review-guide § Prompt and instruction changes.
e. **UI.** Only if the PR touches UI and a design link is found (look in `design.look_in`
   order; for `tracker`, take K1 from the story fetched in 1.2). Then read
   [references/ui-check.md](references/ui-check.md) and the design adapter.
   No link: add "UI check skipped: no design source" to Not checked.
f. **API.** Only if the diff changes DTOs, API clients, or schemas and `api_contract`
   is set. Check just those fields with `scripts/openapi_fields.sh "<url>" schema.field …`.
   Get the URL from `url_from` / `url_env` / `url`, and never print it.
g. **Acceptance criteria and QA cases.** If 1.2 found criteria, find what delivers
   each one and what proves it, using what 2d–2f already showed, and give it one status:

   | Status | When | Evidence |
   |---|---|---|
   | met | the diff delivers it, or code already on the base does (an earlier part) | `path:line`, plus the test, UI check, or API check that shows it, or "no test" |
   | partly met | some of its cases are delivered, others aren't | what's done, what's missing |
   | missing | nothing delivers it, or the code does the opposite, and nothing defers it | where you looked |
   | deferred | the PR body defers it, another part of the story says it covers it, or a decision puts it off until something else lands | the part's PR number, the body's words, or the comment and what it waits on |
   | open | the source still marks it as an open question | the question; and the answer the PR already picks, if any |
   | needs a device | only a running app, a device, or the backend can show it (an order the server sets, a look 2e didn't compare) | what to check, and how |

   Missing and partly met become `scope` findings: severity major, or critical when the
   code does the opposite of the criterion. Each one names its A number and quotes the
   criterion (or the decided version), and it goes through 2j like any other finding.
   Open, deferred, and needs a device are not findings; the table shows them.
   In incremental mode, still check every criterion against HEAD: the last table isn't
   saved, and a new commit or story comment can change any row.
   When the device run (2h, `--qa-device`) runs a criterion's cases, their results
   replace "needs a device": all ✅ makes it met, and a ❌ in the diff makes it partly
   met or missing.

   Then write the **QA cases** (review-guide § QA cases), with or without criteria.
   These are only the checks a person can run on a device or emulator: happy paths,
   failures, practical edge cases, regressions, and known gaps. A behavior that only
   code can set up or see is not a QA case. Group the cases into at most 5 flows
   (review-guide § QA cases, Flows). A flow is one run-through with one Start, and its
   cases follow in the order a tester does them. Each case is one row (Check, Do,
   Expect), written for the tester in the screen's own words (review-guide § QA cases,
   Format). Number the flows F1, F2, … and the cases Q1, Q2, … in run order, flow after
   flow, and give each case its source and priority. For each case, find the test that
   sets up the state it starts from and asserts its Expect. Without one, the case is a
   test gap or needs a device (review-guide § QA cases, Proof). Then check that tests cover the behaviors
   that failed the device test (review-guide § QA cases, Test coverage), and probe the
   tests of the new guards and error handlers (review-guide § Probe the tests), in the
   scratch worktree that 2j describes. A case the code
   shows the PR fails is a finding like any other, and goes through 2j; write what the
   tester sees instead as its Actual (review-guide § QA cases, Format). With
   `--qa-device`, also write down the test data each flow and case needs on a device
   (review-guide § QA cases, Test data).
h. **Device run and other reviewers.** Their results are claims to verify in 2j, like
   your findings.
   - **Device run**, only with `--qa-device`. Skip it when `qa.device` isn't set, or
     when the PR changes nothing a device can show (only tests, docs, CI, or tooling);
     step 3 says which. Otherwise:
     1. Check that `git rev-parse HEAD` is `reviewedSha`, and keep
        `git status --porcelain` as it is now.
     2. Ask the user, in one message, for the test data no source gave (review-guide §
        QA cases, Test data), and wait for the answer. Skip this when nothing is missing.
     3. Run V1 from the device adapter in the background, with every QA flow and the
        separate cases.
     4. Go on with 2i, and collect its report at the start of 2j. Map each flow to its
        recording, and note any flow the runner split, with its reason. Map each result
        to its case: ✅, ❌ (verify it with review-guide § Verify, Device failures; a
        confirmed ❌ keeps what the screen showed as the case's Actual), manual
        (keep the runner's steps for testing it by hand), or not run (keep the reason).
        A report built from another SHA counts as not run. If it's still running, tell
        the user that the rest of the review is done and you're waiting for the device
        run. Continue when its notification arrives, and never present without it.
     5. Compare `git status --porcelain` with step 1. If anything changed, stop and tell
        the user what, before anything else.
     When the runner had no free device, mark every case "not run: no device" and offer
     `device` in step 3, which reruns this step. Never boot or claim a device yourself.
   - `--deep`: dispatch `architecture.reviewer` with the Agent tool. The prompt opens with
     `architecture.report_only_prompt` verbatim, then gives: the repo path, the diff
     command, one paragraph on what the PR does, and the findings so far with "don't
     repeat these". Ask it to say plainly if it finds nothing.
   - `--second-opinion`: the tool and model come from the flag (`=codex`,
     `=claude:sonnet`), else from `second_opinion.use` and `.model`, else ask the user
     which one (list the installed ones, adapters/second-opinion.md). Right after 2c,
     write the PR-intent paragraph to a scratch file and start
     `scripts/second_opinion.sh <tool>[:<model>] <base> [--since …] --ignore … --summary <file>`
     (plus `--command`, `--timeout` from the config) in the background; it takes minutes.
     Collect its report here. Exit 3: say which tool is missing or logged out and how to
     fix it, and go on without it. Exit 4: it wrote to its throwaway worktree; say so and
     distrust its report. Exit 5: list the failure under Not checked. The script is not
     pre-approved on purpose: it runs another agent on the user's account.
   - Without `--deep`, list "Architecture agent: not run (use --deep)" under Not checked.
     Without `--qa-device`, list "Device run: not run (use --qa-device); {g} cases need
     a device" there too, and dispatch nothing.
i. **Fixes and suggestions.** Work out the minimal fix for each finding, and look for a
   better one (review-guide § Fixes). Each finding keeps **one** fix: the better fix when
   it meets the bar and fits in this PR, otherwise the minimal fix. A better fix too big
   for this PR becomes a design suggestion instead. Then collect design suggestions under
   the same bar, at most `suggestions.max` in all (default 3; 0 turns them off). A
   suggestion is not a defect: the code works as it is. A finding that scores below the
   confidence bar (review-guide § Confidence bar) keeps the minimal fix; don't search
   for a better one.
j. **Verify and de-duplicate** as the review guide says. That includes fixes: a regex,
   snippet, or restructure you propose is proven in a scratch worktree
   (`git worktree add <scratchpad>/verify <reviewedSha>`), never in the user's checkout,
   and a fix to a prompt or instruction is also walked through. A fresh worktree lacks
   the untracked files a build needs (generated code, tool-version files, local env
   files): copy them in from the user's checkout, which stays unchanged. A fix to a
   timing bug must hold in every row of the timing table, not only the finding's row.
   De-duplicate against both `existingComments` threads and `reviewBodies` entries,
   open or resolved (review-guide § Verify, step 5).

Record for each finding: kind (issue | suggestion | test gap), path, line, what is wrong
(or what could be better), the one fix (and its axis, when it's the better fix), dimension,
severity (critical / major / minor; suggestions and test gaps have none), confidence
score (issues only; it decides whether the finding is listed under Issues or Below the
bar), its A or Q number and source ID when it comes from 2g or the device run, and
**placement**, using `files[].hunks`. A test gap points at the line that implements the
behavior its case checks:

| Condition | Placement |
|---|---|
| The line falls inside a hunk | `line` |
| The file is in `files`, but the line is outside every hunk | `file` (a comment on the file) |
| The file isn't in the PR | `body` (goes in the review body) |
| A criterion with no code to point at (the behavior is missing) | `body`, with `criterion` set to the story or issue ID instead of `path` |

Never move a finding to another line to get it inline. GitHub silently drops a comment
outside every hunk, and a nearby line points the reader at the wrong code. A fix meant
as a suggested change replaces a line range: record `start_line` too when it spans
several lines, and keep both ends in the same hunk.

## 3. Present

Read [references/comment-style.md](references/comment-style.md) once here: it holds
the review body template and status rules used below, and the comment rules for step 4.

Always show the report in the template below. The sections before Positives explain the
PR: what it changes, what to expect after the merge, and how each behavior was proven.
The sections from Positives on are the review.

If no finding reaches the bar, Issues Found reads "None at or above the bar", and you
show a draft body-only review: "Ready to merge from my side. Reviewed …", or "Ready to
merge from my side, apart from @a's open comments. Reviewed …" when another reviewer has
open threads (comment-style.md § The review body). Then ask how to post it: `approve`,
`comment`, `body: <text>` (replaces the body, then ask again), or `none`. When the Below
the bar or Test gaps list isn't empty, the user may also pick `B` or `T` numbers, or
`all+B` / `+T`, which makes it a normal selection (the rules after the template apply).
Leave `approve` out, and say why, when `isDraft` is true or `author` equals `me`. Post
only on `approve` or `comment`, or on a selection, through step 4.2–4.4, then go to
rules feedback and the branch offer.

```
## PR Review: #{number} — {title}   ({full | incremental since abc1234}{; focus: since def5678, approved by {login}})

### At a glance
AC: {met}/{total} met{, {n} deferred, {n} open} · Issues: {N}{ ({K} below the bar)} · QA: {C} cases in {F} flows ({e} proven by a test, {g} need a device) · Test gaps: {f}{; on the device: {a} ✅ {b} ❌ {c} manual {d} not run}
{Device run skipped: {no qa.device in the config | the PR changes only tests, docs, CI, or tooling | no device was free}.}
{Since the last run at {sha}: {Q3 ❌ → ✅; Q12 new; Q5 dropped, its code is gone}.}

### What happened
Before: {what a user or caller saw}. After: {what they see now}.
- **{Decision}** ({plan or ticket ID, if any}). {Why.} It's right only if {assumption}.{ It rejects {alternative}.}
Removed or blocked: {paths, or "nothing"}.

### What to expect after merge
- You'll see: {the behaviors the PR delivers}
- Known gaps (expected, not bugs): {gap} → Q{n}
- Release: {what must land with or before it, or "nothing noted"}
- Still open: {question} ({where it's asked})

### Scope and acceptance criteria (from PR description{, sc-123}{, #issue})
Covers: {what the PR says it covers}. Deferred: {items, or "none noted"}.

| AC | Criterion | Status | Evidence |
|---|---|---|---|
| A1 | {criterion word for word, or the decided version + "(comment {id}, @{login})"} | met | {path:line; test or check} |
| A2 | {…} | missing → [4] | {where you looked} |
| A3 | {…} | deferred | {#741 (Part 3)} |
| A4 | {…} | open | {the question; the PR's current answer, if any} |

### QA cases ({C} in {F} flows){ — on {device}, build of `{sha}`}
{Test data: {label} = {product name or barcode}{, from {seller or branch}}: {the values the cases check}; {label} = …}

**F1 {Journey title}.** Start: {Where the tester begins, with the values the cases check against.}{ Recording: [{file}]({path from the repo root})}

| # | Check | Do | Expect | Proof |
|---|---|---|---|---|
| Q1 | **{Verb-first title}** · A1 · P1 | {What they do, from where the flow starts.} | {The exact values, quoted text, and message kind they see, in order.} | tested |
| Q2 | **{…}** · {Decision name (TD-n)} · P1 | {What they do next, from where Q1 ended.} | {…} | gap → T1 |

**F2 {Journey title}.** Start: {…}{ Recording: [{file}]({path from the repo root})}

| # | Check | Do | Expect | Proof |
|---|---|---|---|---|
| Q3 | **{…}** · Regression · P2 | {…} | {…} **Actual:** {What the tester sees instead, in the same terms.} | ❌ → [1] |

**Separate cases.** Each one needs a setup no flow has, so its Do starts with its own Start.

| # | Check | Do | Expect | Proof |
|---|---|---|---|---|
| Q4 | **{…}** · Known gap ({ID}) · P2 | Start: {…}. {What they do.} | {What they see today. What will change it.} | needs a device |
{Tests: Q1 `{test file}` › {group} › {test}}
{Recordings: [{directory name}]({path from the repo root to the directory the runner saved them in})}
{Test by hand: Q{n}: {the runner's steps}}

### Where else to look
- {screen, event, or feature the change reaches}: {what changes there} → Q{n}{ | no case: {why}}

### Reading guide
1. `{path}:{start}-{end}`: {what to check there}{ (see [n])}

### Positives
- {what was done well}

### Issues Found ({N})
[1] path/to/file.ext:{line} [{SEVERITY}] ({score})
    {What is wrong.}
    Fix: {the one fix; when it's the better fix, add the axis, e.g. "(covers 4 more instances)"}
[2] path/to/file.ext [{SEVERITY}] ({score}) — line not in diff, posts as a file comment
[3] path/to/file.ext:{line} [{SEVERITY}] ({score}) — file not in PR, posts in the review body
[4] sc-123 A2 [{SEVERITY}] ({score}) — acceptance criterion not met, posts in the review body

### Suggestions (optional, {M})
[S1] path/to/file.ext:{line}
    {What could be simpler or sturdier, the change, and why it's better.}

### Test gaps (optional, {T}; posted only if picked)
[T1] path/to/file.ext:{line} ({Q2 | test-only behavior})
    No test checks that {the case's Expect | the behavior}. A test in `{test file}` under `{group}` would.

### Below the bar ({K}, scored under 60; posted only if picked)
[B1] path/to/file.ext:{line} [{SEVERITY}] ({score})
    {What is wrong, and why it scored under the bar.}
    Fix: {the minimal fix}

### Checks
analyze: {clean | N issues}   tests: {passed | N failed | none mapped}   render: {ok | failed | not set}

### Not checked
- {skipped dimension, unread file, or unverified lead}

### Outside this PR
- Q{n} failed on the device because of {the backend | code on the base | the test data}: {what happened} ([{file}]({path from the repo root}))

### Open threads from other reviewers
- @{login}: path/to/file.ext:{line} — {first line of the comment}{ (outdated)}
- @{login}: requested changes in their latest review

### Review body (draft)
{Status}. {What you reviewed.} {Concern that ties the comments together, only if real.}

Post which? Numbers (1,3,S1,T1,B2), 'all' (Issues Found only), add '+S' for suggestions, '+T' for test gaps, or '+B' for below-the-bar findings ('all+S+T+B'), or 'none'. Add `approve` when nothing you pick is an issue (`approve` alone posts only the body; `S1 T1 approve`). `body: <text>` replaces the body. `edit n` to rework one, or `n: <your fix>`.{ `device` reruns the device run.}
```

Order the Issues and Below the bar lists by severity, then score, highest first. List
every criterion in the table, in A order, including the ones that aren't findings. With
no criteria, the table becomes one line: "No acceptance criteria: {no story or linked
issue | the story lists none}". List every QA case: the flows in F order, each flow's
cases in run order, then the separate cases. Number test gaps in Q order, then the
test-only behaviors in reading order. Write each flow and case as review-guide § QA
cases, Format says. The Proof column holds `tested` (and the Tests line under the
table names the test), `gap → T{n}`, `needs a device`, or `❌ → [n]` when the code
shows the PR fails the case. With `--qa-device`, add a Device column after Proof: ✅,
❌ → [n] for a failure in the diff, ❌ outside this PR (listed under Outside this PR),
⚪ manual, or ⚪ not run: {reason}. Each flow heading names its recording, and a flow
the runner split names each part and why. Write every recording, screenshot, or other
file the runner saved as a Markdown link whose target is its path from the repo root,
such as `[01-f1-happy-path.mp4](.claude/pow/<branch>/01-f1-happy-path.mp4)`, so the
user can open or play it with one click. A bare name or a path in backticks can't be
clicked. Without the flag, leave out the Device
column, the recordings, the "on the device" counts, and the device name in the QA
header. Every row with a ❌ in
its Proof or Device column ends its Expect cell with "**Actual:** …" (review-guide § QA
cases, Format).
The Reading guide lists the 3–5 riskiest places from the change model's risk order.
Leave out the "Device run skipped" line unless `--qa-device` was given and the run was
skipped, the "Since the last run" line when `qa.runs_dir` has no earlier file for this
PR, the Test data line when no case uses a short label for an item, the Separate cases
table when there are none, and the Tests, Recordings, and Test by hand lines when
they're empty. Leave
out the Suggestions section when there are none, the Test gaps section when every case
and test-only behavior has a test, the Below the bar section when nothing scored under the bar, the Outside
this PR section when no device failure was outside the diff, and the Open threads
section when `openFromOthers` is empty. Show the `device` hint only when the run was
skipped for lack of a free device. For a
reviewer in `openFromOthers`, list each unresolved thread they started from
`existingComments` (mark `outdated` ones, whose code has since changed), plus the
"requested changes" line when `changesRequested` is true. Leave out
the `approve` hint when `isDraft` is true or `author` equals `me`. The fix shown is the
fix posted; never show a second one. If the user wants a different fix ("use the smaller
one"), that is a revision (`edit n` or `n: …`).

The body's status follows the severities of what the user selects (comment-style.md §
The review body). If the selection changes them, re-derive the status and show the final
body in the dry run. The event follows the selection too:
- It holds an issue (a below-the-bar finding counts as one): the event is `COMMENT`. If
  the user also said `approve`, say that an approval needs a selection with no issues,
  and ask them to drop the issues or post as a comment.
- It holds no issues (body only, suggestions, or test gaps): the event is `APPROVE` when
  the user said `approve`, and `COMMENT` when they said `comment`. If they said neither,
  ask `approve` or `comment` before the dry run.

On `edit n` or `n: …`, follow [references/revisions.md](references/revisions.md). A
revised finding is posted only when its number is selected.

After presenting, save the cases for the next review of this PR. Write
`{qa.runs_dir}/{number}.json` as `{pr, sha: reviewedSha, date, device: {name, build} |
null, test_data: [{label, item, values}], flows: [{id, title, start, recording}],
cases: [{id, flow, title, source, priority, start, do, expect, actual, device, note,
test, finding}]}`, replacing any earlier file. A case's `flow` is null and its `start`
is set only for a separate case. `actual` is null unless the case failed, and
`recording` is null without a device run. First run `git check-ignore -q {qa.runs_dir}`; when the
folder isn't ignored, don't write it, and say so once.

## 4. Post

On `none`: report in chat only, then do the rules feedback and branch offer below.

Otherwise:
1. Rewrite each selected comment with its fix, and the body, as comment-style.md says. If `comments.rewrite_skill` is set and available, run the
   texts through it in one batch. Code in suggestion blocks is passed through unchanged.
2. H6: if the PR head is no longer `reviewedSha`, the author pushed. Re-checkout, re-run
   `pr_context.sh`, re-locate each selected finding, and re-derive its placement. Drop
   findings whose code is gone, and name them. When the device run ran, say that its
   results are for `reviewedSha`, not the new head. If the event is `APPROVE`, stop there and
   tell the user: the approval would cover commits you haven't read. Offer to review the
   new commits first (incremental mode) or to post as a comment.
3. Write `{pr, event, body, findings:[{path | criterion, line, start_line?, placement, severity, text}]}`
   to a file in the scratchpad (`event` is `COMMENT` or `APPROVE`; suggestions and test
   gaps use severity `suggestion`; `findings` is empty for a body-only review). Run
   `scripts/post_review.sh <file> --dry-run`, then without it. This script is not
   pre-approved on purpose, so the user sees the post before it happens. It refuses
   `APPROVE` when a finding is an issue, the PR is a draft, or the PR is the user's own.
4. Report the review URL, the event, and the landed / moved-to-body rows. If a row is
   missing, say which finding and give its text so it can be posted by hand.
5. Rules feedback (setup.md § Keeping them current). Propose a one-line edit when a
   rule's grep produced only false leads (a tighter pattern or an `exclude:`), or when
   a finding is a pattern a rule could catch next time. In incremental mode, also say
   how the author handled your earlier threads (fixed, declined with a reason, still
   open), and offer to add declined ones to the rules file's "Don't flag" section.
   Change the rules file only on a yes.
6. Offer to switch back to the original branch, only if you switched away from it.

## Hard rules

- Never edit source files, and make sure the architecture agent and second-opinion
  reviewer don't either. Fixes are proven in a scratch worktree, which is removed afterward.
- Post nothing before the user selects. The review event is `COMMENT`, or `APPROVE` only
  when the user said `approve` and nothing selected is an issue. Never approve on your
  own judgment, on a draft, on the user's own PR, or on a head you didn't review. Never
  `REQUEST_CHANGES`. The body never says "Approved" or "LGTM"; the event carries the
  approval.
- Never present a finding you haven't verified, including one the user rewrote, if it
  makes a new factual claim. The same goes for a better fix or a suggestion.
- A suggestion or test gap is never presented or posted as a defect, and is posted only
  when the user selects it by its `S` or `T` number, or with `+S` or `+T`.
- A case's Proof column reads `tested` only when a test sets up the state the case
  starts from and asserts its Expect. A test that only has a matching name is a gap.
- Never dispatch the device runner without `--qa-device`.
- A device ❌ is verified like any finding. One caused outside the diff is listed under
  Outside this PR, never as a finding against this PR.
- The device runner posts and attaches nothing, and leaves `git status --porcelain` as
  it found it. It applies a mock patch only when the user gave one.
- A below-the-bar finding is listed only under Below the bar, never mixed into Issues
  Found, and is posted only when the user selects it by its `B` number or with `+B`.
- Never check out over a dirty working tree. Always diff against `origin/<base>`.
- Scratch files (test probes, findings JSON, verify worktrees) go in the scratchpad and
  are deleted afterward. The runs file in `qa.runs_dir` stays, because the next review
  of the PR compares against it.
