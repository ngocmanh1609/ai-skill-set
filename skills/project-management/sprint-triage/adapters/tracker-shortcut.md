# Tracker adapter: Shortcut

## Access

MCP server `shortcut`. Tools are named `mcp__shortcut__<tool>` and may be deferred, so load
them all in one `ToolSearch` call (`select:mcp__shortcut__search_iterations,...`).
- Connected check: `get_whoami` returns the user.
- Read-only: `get_whoami`, `search_iterations`, `get_iteration`, `list_iteration_stories`,
  `get_story`, `list_story_comments`, `search_stories`, `list_epic_stories`, `get_team`,
  `get_workflow`, `list_members`.
- Writes: `update_story`, `create_story_comment`.

## Operations

**T1 Find sprint:** `search_iterations` with `query` = `tracker.sprint_name_hint`, `limit: 100`,
`fields: [id, name, start_date, end_date]`. It returns every sprint, past and future, in no
useful order, so choose yourself: the name the user gave, else the one whose dates contain
today, or for "next" the earliest start after today. Don't use `get_current_iterations`:
iterations here have no teams attached, so it finds nothing.

**T2 List sprint stories:** `list_iteration_stories` with `iteration_public_id`, `limit: 100`,
`fields: [id, name, app_url, owners, workflow_state, team, epic, labels, estimate, blocked, position]`.
Leave out `description` and `story_links`, which make the response several times larger.
The result is usually too big to show and gets saved to a file, so read that file with `jq`.
`position` is the story's place in its column (lower is higher on the board), so sorting by
the column's place in `tracker.states`, then by `position`, gives the board order. Pass the
state IDs in config order as `$order`:

```bash
jq -r --arg t "<tracker.team.id>" --argjson order '[<backlog id>, <ready id>, <in_progress id>, <in_review id>, <qa id>, <done id>]' '
  [.entities[] | select(.team.id==$t and (.archived|not))]
  | sort_by((.workflow_state.id as $s | $order | index($s)), .position)[]
  | [.workflow_state.name, .id, ([.owners.entities[]?.name]|join(",")), .blocked, .name] | @tsv' <file>
```

Check `total_pages`. Keep other teams' stories from this list: they often block ours.

**T3 Get story:** two calls, always both.
- `get_story` with `fields: [description, story_links, blocked, epic, labels, estimate,
  pull_requests, workflow_state, owners]`. In `story_links.entities[]`, read each link as
  `subject` `verb` `object`, e.g. 81514 "blocks" 81515.
- `list_story_comments` with `limit: 100`, `fields: [author, created_at, text]`. `get_story`
  embeds only the first few comments. A comment's `text` can be null when it was deleted.

**T4 Set owners:** `update_story` with `owner_ids_add` (member UUIDs), which keeps existing
owners. `owner_ids` replaces the whole list.

**T5 Set state:** `update_story` with `workflow_state_id` = `tracker.states.<semantic>.id`.

**T6 Add comment:** `create_story_comment` with `story_public_id` and `text` (Markdown).
Mention people with `@<mention_name>` so they get notified. Request
`fields: [id, app_url, mentioned_members]`: a mention that reached the person shows up in
`mentioned_members`.

**T7 Story URL:** `https://app.shortcut.com/<tracker.workspace>/story/<id>`

**T8 Setup discovery:**
- Current user and their teams: `get_whoami`
- Members and workflow: `get_team` with `fields: [members, default_workflow, workflows]`
- States: `get_workflow` with `fields: [workflow_states]`
- Names, mention names, UUIDs: `list_members`
- Workspace slug: `workspace` in `get_whoami`

**T9 Past related work:**
- Same epic: `list_epic_stories` with `epic_public_id`, `limit: 100`,
  `fields: [id, name, owners, completed_at, workflow_state]`.
- Keywords: `search_stories` with `limit: 25`, `fields: [id, name, owners, epic, completed_at]`,
  and `query` like `team:"<team name>" is:done <keyword>`. Plain keywords also match comments,
  so judge each hit by its title. Operators are listed in the tool's description.
  `id:` is not an operator: fetch known IDs with `get_story`.

## Quirks

- Size lives in labels (e.g. `complexity:S/M/L`), the `estimate` field, or a section of the
  description. Record which one the team uses in `tracker.size_signal`.
- Priority is a custom field. Request `custom_field_values` to read it.
- Story IDs in commits and branches look like `sc-12345`.
- `blocked` is true whenever a "blocks" link points at the story, even if that link's
  blocker is finished, so check the blocker's state.
- Stories owned by other teams often block ours. Read them, never change them.

## Config keys

`tracker.workspace`, `tracker.team.id`, `tracker.related_teams[]` (optional), `tracker.workflow_id`,
`tracker.sprint_name_hint`, `tracker.states.*.id`, `tracker.size_signal`, `tracker.size_days`,
`tracker.story_id_pattern`, `team.members[].tracker_id`, `team.members[].mention`
