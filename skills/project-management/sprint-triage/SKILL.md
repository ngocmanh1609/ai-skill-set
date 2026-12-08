---
name: sprint-triage
description: >
  Triages a sprint from the team lead's view, in Shortcut, Jira, or any tracker with an
  adapter. Checks each story in the Backlog and To Do columns (or the columns the user
  names) for readiness against its comments, the spec, the Figma frames, the API docs, and
  the code, and cross-checks the stories against each other so two stories never ask for
  conflicting behaviour. Gives each story Ready, Not ready, or Needs recheck and reports
  them in the board's own order. Drafts one comment per story for the PM (move to To Do,
  push back to Backlog, or questions to recheck) and posts them only after approval. Unless
  the user asks for a readiness-only pre-check, it also asks who is available, picks the
  best developer for each ready story, and after approval assigns them and moves those
  stories to To Do.
when_to_use: >
  Use whenever the user wants to triage, pre-check, review, groom, or walk through a sprint,
  iteration, or backlog; asks which tasks are ready to implement, blocked, or conflicting;
  wants readiness comments or questions for the PM on the tickets; asks who should take
  which story; prepares for sprint planning; or wants to see how work is spread across the
  team, even without the word "triage".
argument-hint: "[sprint name or number] [pre-check] [columns | all] | setup"
allowed-tools: >-
  Bash(${CLAUDE_SKILL_DIR}/scripts/*) Bash(git log *) Bash(git remote *) Bash(git rev-parse *)
  Bash(git check-ignore *) Bash(git show *) Bash(git grep *) Bash(jq *)
  mcp__shortcut__get_whoami mcp__shortcut__search_iterations mcp__shortcut__get_iteration
  mcp__shortcut__list_iteration_stories mcp__shortcut__get_story
  mcp__shortcut__list_story_comments mcp__shortcut__search_stories
  mcp__shortcut__list_epic_stories
  mcp__figma__create_session mcp__figma__get_screenshot mcp__figma__get_metadata
---

# Sprint triage

Answers what a team lead needs to know about a sprint: which stories a developer can start,
what is stopping the others, which stories conflict with each other, and, when asked, who
should take the ready ones and how the work is spread.

## Arguments

All optional. The user may also write them in plain words ("pre-check sprint 22's backlog").

- **Sprint:** a name or number. Default: the sprint whose dates contain today.
- **`pre-check`:** readiness only. Also when the user says "do not suggest owner" or "just
  check readiness". It skips the steps marked *(full triage)*: no availability question, no
  owners, no column moves; the comments ask the PM to move stories. Without it, the run is a
  **full triage**: every step, including asking who is available, suggesting an owner for
  each Ready story, and, after approval, assigning them and moving them to the ready column.
- **Columns:** default: the `backlog` and `ready` columns in `tracker.states` (Backlog and
  To Do in Shortcut). The backlog column holds stories not ready to develop yet, and the
  ready column holds stories ready to start, so those are the ones a triage judges. Name
  other columns to check those instead, or `all` for every column.
- **`setup`:** create or redo the config (step 1).

Nothing changes in the tracker until the user approves the exact change list or comment text.

## 1. Config

Read `<project root>/.claude/sprint-triage.yml`. If it is missing, or the argument is
`setup`, follow [references/setup.md](references/setup.md). Then read
`adapters/tracker-<type>.md`. Steps below use its operation IDs (T1–T9). The health check
in setup.md runs every time.

## 2. Sprint and people

- **Sprint length:** find the sprint with **T1**: the one the user named, otherwise the one
  whose dates contain today. Take its start and end dates from the tracker and get working
  days with `scripts/workdays.sh <start> <end>`. Don't assume a length, because sprints
  here have varied.
- **Who is available** *(full triage)*: always ask with `AskUserQuestion`, on every run,
  listing every person in `team.members` (including anyone the config marks as 0). People
  change between sprints, so neither the config nor an earlier run counts as an answer.
  Only a statement in the current request does. The tool allows 4 options per question, so
  split larger teams across two questions. Let the user give partial availability through
  "Other" ("Don half", "Chuu away from Wednesday"). Use `capacity` only as a hint in the
  option's text.

## 3. Collect

- **Scope:** the columns from the arguments, by default `backlog` and `ready`. With `all`,
  Done stories are only counted.
- **T2**: every story of the team in the sprint, not archived. Sort the ones in scope in
  **board order**: columns in the order `tracker.states` lists them, then each column top
  to bottom as the board shows it (T2 says how). Number them 1..N in that order. The user
  reviews the report against the board from top to bottom, so every table and every comment
  list keeps this order.
- **T3** for each story in scope, including all its comments. Run them in parallel.
- Fetch the state and owner of every story they link to, including other teams' API and
  design stories. For a design story, also read its last comments: they often link the
  final frames, which can sit on a different Figma page than the one the story links.
- **Spec:** read every rule the story cites (BR-, EC-, OQ- numbers) in the spec it names.
  Read specs from the related repo's remote default branch (`git show origin/<branch>:<path>`
  after a fetch), because a local checkout can be stale.
- **Figma:** screenshot every frame the story links, and the final frames its design story
  points to. Figma is the source of truth for UI, so compare what the frame shows with what
  the story says.

## 4. Readiness

Check every story in scope with
[references/readiness-checklist.md](references/readiness-checklist.md). The verdict is
**Ready**, **Not ready**, or **Needs recheck**. An open question always means Not ready.

## 5. Cross-check the stories

After every story has its own verdict, compare the stories with each other (section 8 of
the checklist). Two stories can each pass alone and still be impossible to ship together:
one takes a value from one API field, the other from another; one shows the current deal,
the other the next one. A conflict goes on both stories, names the other one, and asks for
one answer that settles both.

## 6. Developers *(full triage)*

For Ready stories with no owner, follow
[references/assignment-guide.md](references/assignment-guide.md): group by feature, find
who knows each feature from related tracker work and the code, and give each feature to one
available developer. Keep owners the team already chose.

## 7. Report

Write it with [references/report-template.md](references/report-template.md). Show the
whole report in the conversation and save a copy to
`<reports_dir>/<sprint id>-<YYYY-MM-DD>.md`. If the user's instructions ask for a
plain-language pass (e.g. the `plain-english` skill), apply it first, to the report and to
any comment drafts. At the end, offer to draft the PM comments.

## 8. Corrections

The user's verdict on a story overrides the checklist. When the user answers one of the
open questions ("we decided to crop on the phone"), it stops being a question: write it as
a decision in the report and in that story's comment, and ask the PM to record it. Update
the report (in full triage, also choose developers for any story that became Ready and
recount the tasks and averages) and show the whole report again.

## 9. PM comments

When the user asks for comments on the tickets:

1. Draft one comment per story in the format in the report template, in board order, in
   the report's "Comments to post" section. The user may give the verdict per story
   ("ready: 80476, 81519; not ready: 81542"); follow it, and use the findings for the reasons.
2. Show every draft in full in the conversation. Comments appear under the user's name and
   notify the PM, so the user must see the exact text. When they edit a draft or answer a
   question, apply it and show the changed drafts again.
3. Post only after the user approves the drafts; a message like "post all 9" is that
   approval. Post the first one alone with **T6** and check that the mention reached the PM.
   Then post the rest in parallel.
4. Add each comment's ID or link to the saved report.

## 10. Apply after approval *(full triage)*

Tracker writes notify people and appear under the user's name, so ask first
(`AskUserQuestion`), unless their message already approves the change list. Then:

- Assign each suggested owner with **T4**.
- Move each story you just assigned to `ready` with **T5**, if it is still in `backlog`.
  Leave stories that are already in `ready` or later, and stories that already had an owner.
- Don't edit descriptions, estimates, or priorities, and don't move stories out of the
  sprint, unless the user says so.

Afterwards, re-fetch the changed stories, confirm each change took effect, and add the
result to the saved report.

Never print the API docs URL. It can carry credentials.
