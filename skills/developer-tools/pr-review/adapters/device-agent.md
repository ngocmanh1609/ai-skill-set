# Device adapter: agent

**Access:** the Agent tool, with `subagent_type` set to `qa.device.agent`. The agent runs
in the background, and you're notified when it finishes. It drives a real device: it
claims a free one, installs the checked-out PR head, runs the cases, records them, and
reports back. Posting and attaching stay with step 4, so the agent never does either.

**V2 Availability:** the agent type appears in the list of available agents. If it
doesn't, say so, mark every case "not run: device agent `<name>` not found", and go on.
The agent checks for a free, unlocked device itself, and reports back when there isn't
one.

**V1 Run cases:** the dispatch prompt holds, in this order:
1. One line saying this is a review of someone else's PR. The agent only verifies: it
   changes no code, and posts or attaches nothing.
2. The PR number, branch, `reviewedSha`, and story ID.
3. Every line of `qa.device.instructions`, word for word.
4. The test data from 2g and the user, and the flows and cases each item applies to: account
   roles, items, and a mock patch path if the user gave one. Never secret values.
5. The flows, in F order. Each flow is a heading line, `F{n} | {title} | Start: …`,
   followed by its cases in run order, one per line: `Q{n} | {Check} | Do: … | Expect: …`.
   Then the separate cases, one per line: `Q{n} | {Check} | Start: … | Do: … | Expect: …`.
   Ask for one recording per flow: run each flow from start to finish as one take, in
   the given order. The agent splits a flow only when it can't record it in one go, and
   says where and why. Every case must be run, or reported as manual with the reason. A
   manual case inside a flow doesn't stop the flow: the agent skips it and carries on.
   A failing case does stop the take. The agent keeps that video as the failure's
   evidence, then records the rest of the flow as a second part, starting from the next
   case. The report keeps the same F and Q numbers.
6. What to return:
   - the device and the SHA it built;
   - for each flow, the full path of its recording, or of each part and why it was split;
   - for each case, ✅; ❌ with what the screen showed instead of the Expect, in the
     same terms (the exact value, text, message, or control state, and at which step),
     the steps to reproduce it, and the file it suspects; or manual, with why and the
     steps to test it by hand;
   - where the recordings are;
   - whether it applied a mock patch, and that it removed it.

**Quirks:**
- The agent may plan cases of its own. Treat them as leads; the table shows the Q cases
  only.
- A build SHA other than `reviewedSha` means it tested other code, so every result
  counts as not run.
- Map its rows to cases by Q number, not by wording.
- If the agent regroups the flows, keep the review's F numbers and note each change.

**Config keys:** `qa.device.type: agent`, `qa.device.agent`, `qa.device.instructions`
