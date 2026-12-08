# Tracker adapter: Jira

Status: **outline**. Jira MCP servers differ (Atlassian's official server, community
ones). At setup, find the "get issue" tool with `ToolSearch` ("jira issue") and save its
name as `tracker.tools.get_issue`.

**Story ID:** match `tracker.story_id_pattern` (e.g. `[A-Z][A-Z0-9]+-[0-9]+`) in the branch
name, else in the PR title. Call the get-issue tool once, with comments, and answer K1 and
K2 from that result. The description may be ADF JSON; read its text nodes.

**K1 Story → design link:** search the description, remote links, and custom fields for
`figma.com`.

**K2 Story → requirements:** criteria often live in a custom field named "Acceptance
Criteria"; check it first, then a heading of that name in the description, then
checklist items. Out of scope, open criteria, and decisions as in the Shortcut adapter.
Other parts: the issue's development panel (linked PRs and branches) when the tool
returns it; otherwise "unknown", and step 1.2 falls back to PRs whose titles carry the
same ID (`gh pr list --state all --search "<ID>"`).

**Config keys:** `tracker.type: jira`, `tracker.story_id_pattern`, `tracker.tools.get_issue`
