# Adapter contract

The workflow in SKILL.md never names a tool. It asks for the operations below, and the
adapter for the project's tracker (`adapters/tracker-<type>.md`) says how to do each one.
To support a new tracker, copy this file to `adapters/tracker-<type>.md` and fill in every
operation. If the tool can't do something, write **"Not supported"** and say what the
user should do by hand. Don't leave it silent.

Each adapter also lists:
- **Access:** MCP server or CLI, how to check it's connected or logged in, and which
  calls are read-only (safe to pre-approve) and which write.
- **Quirks:** anything that behaves differently from the plain meaning of an operation
  (for example, "setting owners replaces the whole list").
- **Setup discovery:** how to list the teams, states, and people the setup flow needs.
- **Config keys:** the `tracker.*` keys this adapter reads from the project config.

## Tracker operations

| ID | Operation | Must return / do |
|---|---|---|
| T1 | Find sprint (current, next, or by name) | id, name, start and end dates |
| T2 | List sprint stories | per story: id, title, type, state, owners, team/project, archived, and its place in its column, so the stories can be listed in board order |
| T3 | Get story | description, every comment in order (author, date if available, text), links with direction (blocks / blocked by / relates), labels, size, priority, linked PRs/branches, blocked flag |
| T4 | Set owners | assign people; say whether it replaces or adds, and whether several owners are allowed |
| T5 | Set state | move to the tracker state mapped to a semantic state (`backlog`, `ready`, `in_progress`, `in_review`, `qa`, `done`) |
| T6 | Add comment | post text that mentions people so they get notified |
| T7 | Story URL | link format for reports |
| T8 | Setup discovery | list teams/projects, workflow states, users; identify the current user |
| T9 | Past related work | finished stories in the same epic or matching keywords, with their owners |

Git history (who worked where) doesn't need an adapter: it comes from the local clone.
