# Tracker adapter: Linear

Status: **outline**. At setup, find the "get issue" tool with `ToolSearch` ("linear issue")
and save its name as `tracker.tools.get_issue`.

**Story ID:** match `tracker.story_id_pattern` (e.g. `[A-Za-z]+-[0-9]+`; Linear branch
names look like `user/eng-123-title`) in the branch name, else in the PR title. Call the
tool once, with comments, and answer K1 and K2 from that result.

**K1 Story → design link:** search the description and attachments for `figma.com`.

**K2 Story → requirements:** criteria under an "Acceptance Criteria" heading in the
description, else its checklist items. Out of scope, open criteria, and decisions as in
the Shortcut adapter. Other parts: GitHub PR attachments on the issue; otherwise
"unknown", and step 1.2 falls back to PRs whose titles carry the same ID
(`gh pr list --state all --search "<ID>"`).

**Config keys:** `tracker.type: linear`, `tracker.story_id_pattern`, `tracker.tools.get_issue`
