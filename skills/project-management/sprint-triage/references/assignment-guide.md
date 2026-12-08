# Choosing the developer

Applies to Ready stories with no owner. Keep existing owners. Suggest only people the user
said are available.

## 1. Group stories by feature

Group every story in the sprint that isn't done by feature: same screen or flow, same epic,
or same `lib/feature/<name>`. Include Not-ready stories, so you can see who already holds a
feature.

## 2. Find who knows each feature

Look at the evidence in this order, and only count people who are available:

1. **Current sprint:** who owns a story in this feature now.
2. **Past work in the tracker (T9):** who owned finished stories in this feature, through
   the story's epic, its links, and a keyword search. Note the story IDs.
3. **The files the story will touch:** name them or their folder, then count recent authors:

   ```bash
   git log --no-merges --since="180 days ago" --format='%ae' -- <paths> | sort | uniq -c | sort -rn
   ```

   Match emails to people with `team.members[].git_emails`, and ignore `team.skip_git_emails`.
4. **The wider area:** `scripts/expertise.sh --repo <root> --area <each code.areas glob>`,
   with `--alias <email>=<name>` per email and `--skip <email>` per skipped one.

## 3. One owner per feature

Switching between features costs a developer more than a slightly uneven spread does. So
give all the Ready stories in a feature to one developer, in order, and give each developer
as few features as you can. Prefer whoever already holds a story in that feature, then
whoever has the most related work.

Split a feature only when its owner would run out of days. Split between stories, and say why.

## 4. Check the load

For each developer, add up the size in days (`tracker.size_days`) of their stories that are
not yet in review or QA, including the suggested ones. A story with no size counts as M,
marked as a guess. Compare with sprint working days × their availability.

If someone is over, move the feature with the weakest evidence to whoever has the most
room. If nothing fits, leave the story unassigned and say so.

## Reason format

One line per feature, with facts the reader can check:

> Don: owned 80517 and 80530 on this screen; 72 commits in `lib/feature/product`.
