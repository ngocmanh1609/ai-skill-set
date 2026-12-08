# Report template

Keep it focused: one row per story, short titles, and no section that has nothing to say.
Link every story ID to its URL (**T7**). Evidence goes in the row it supports, in a few words.
Stories appear in board order (SKILL.md step 3), numbered once and in the same order everywhere,
so the user can read the report beside the board from top to bottom.

```markdown
# <Sprint name> <pre-check | triage> (<columns>): <Team>

**<start> to <end>, <N> working days.** Scope: <columns>. <Full triage: Available: <names, with share if partial>. Away: <names>.>
**<total> stories:** <n> ready, <n> not ready, <n> need a recheck<, <n> in review or QA, <n> done>.

Stories are in the board's order: <columns, left to right>, each from top to bottom.

## <Column> column
| # | Story | Verdict | What I found | Who must act |
|---|---|---|---|---|
| 1 | [id](url) <short title> (<size>, owner: <name> if any) | ✅ Ready / ❌ Not ready / 🔁 Needs recheck | <Ready: the checkable facts. Otherwise: what's missing, or the questions. Then notes for the developer.> | <person, or the blocking story and its owner; — when Ready> |

<One table per column in scope, left to right. Numbering continues across tables. A
review or QA column gets a single line instead: [id](url) (<column>, <owner>), ... — unless
a question is open, then it gets a row.>

## Conflicts between stories
<Only when there is one. One line each: #a and #b, the exact point, the question that settles both.>

## Developers *(full triage)*
| Feature | Stories, in order | Developer | Why |
|---|---|---|---|
| <feature> | #n [id](url) (<size>), ... | <name> (existing) or <name> (suggested) | <one line of checkable facts> |

## Tasks per developer *(full triage)*
| Developer | Available | Has now | Suggested | Total | Days of work / days available |
|---|---|---|---|---|---|
| <name> | <share> | <n> | <n> | <n> | <n> / <n> |
| **Average per developer** | | <n.n> | <n.n> | <n.n> | |

<n> stories that aren't ready have no owner yet. They add about <n.n> tasks per developer once unblocked.

## Notes
<Order of work (#a before #b). Stories in the ready column that aren't ready. Missing
translations, sizes, or priorities, stale labels, links to missing stories, one line each.
Guessed sizes.>
Not checked: <e.g. Figma comment threads>.

## Changes to apply *(full triage)*
Not done yet. Each story gets its owner and moves to <ready column> if it's still in <backlog column>.
| # | Story | Owner | Column |
|---|---|---|---|
| 1 | <id> | <name> | <backlog column> → <ready column> |

## Comments to post
<Only when the user asked for comments. "Drafts, not posted yet." then one draft per story,
in board order, under a "### <id>" heading. After posting, replace that line with when they
were posted, whether the mention reached the PM, and each comment's ID.>
```

**How to count tasks:** "Has now" is the stories the person owns in this sprint that aren't
done, in any column. A story with two owners counts for both. "Suggested" is what this
report adds. Each average is the column's sum divided by the number of available developers.

## Comment format

One comment per story. Mention the PM with `@<mention>`: the story's requester when they
are in `team.scope_owners`, otherwise the first scope owner.

```markdown
**Backlog check (<DD-MM-YYYY>): <Ready | Not ready | Needs recheck>**

@<pm> <one line: the verdict and the ask>

- <one checkable fact per bullet: evidence for Ready, what's missing otherwise>

<Optional closing line: a small extra the PM can fix in passing.>
```

The ask depends on the verdict and the story's column:

- **Ready**, not yet in the ready column: "Could you move it to <ready column>?" Already
  there: say so, with no ask.
- **Not ready**, in the ready column or later: "Could you move it back to <backlog column>?"
  Already in the backlog: no move ask.
- **Needs recheck**: say what may be out of date or conflicting, then number the questions.
  No move ask.
- **A conflict**: comment on both stories, link the other one, and ask for one answer that
  covers both.

Write facts the PM can check: story links, Figma frame links, field names from "the OpenAPI
doc" (never its URL), and spec rule IDs. Ask a question only when the answer isn't already
decided. When the user has answered it, write the decision ("We decided to crop the photo
on the phone and upload the cropped file") and ask the PM to record it in the story or spec.
