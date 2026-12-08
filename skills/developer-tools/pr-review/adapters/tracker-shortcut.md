# Tracker adapter: Shortcut

**Access:** MCP server `shortcut`; load `mcp__shortcut__stories-get-by-id` with `ToolSearch`. Read-only.

**Story ID:** match `tracker.story_id_pattern` (e.g. `[Ss][Cc]-[0-9]+`) in the head branch
name, else in the PR title (`[sc-80923] …`). Keep the digits. When the two disagree, use
the branch name and say so. Call `mcp__shortcut__stories-get-by-id` once with
`full: false`; the slim record already holds the description, comments, `pull_requests`,
and `branches`. Answer K1 and K2 from that one result.

**K1 Story → design link:** search the description and `external_links` for `figma.com`.
If there's no hit, retry once with `full: true` for custom fields.

**K2 Story → requirements:**
- **Criteria:** the bullets under a heading that reads "Acceptance Criteria" (any level,
  any case; also "ACs"). Each top-level bullet is one criterion, kept word for word, with
  its sub-bullets. No such heading: use the story's `tasks` as the criteria. Neither:
  return "no criteria". A "Done when" line in a scope section is a summary, not criteria.
- **Out of scope:** the lines under or after "Not in this story", "Out of scope", or
  "Non-goals".
- **Open:** a criterion that starts with "Open:" or says "TBD" or "confirm with". It stays
  open until a later comment settles it.
- **Decisions:** read `comments` in order. Resolve `author_id` through
  `relatedEntities.users` (use `mention_name`). Keep a comment when it answers a question
  about a criterion, or changes or drops one: "Let's go with option 1", "Yes, please
  follow the Figma rule". Record the question it answers, so the decision reads on its
  own, and keep any condition the question set ("until the backend adds X, it stays as
  it is today"). A later decision replaces an earlier one on the same point.
- **Other parts:** `pull_requests` (URLs) and `branches`, minus the PR under review.

**Quirks:** a story split into parts lists every part's PR and branch, merged or not. The
story's own links to other stories (in "Not in this story" or "Siblings") are other
stories, not parts of this one.

**Config keys:** `tracker.type: shortcut`, `tracker.story_id_pattern`
