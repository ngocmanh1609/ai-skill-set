# Readiness checks

There is no "nearly ready", because a half-ready story gets started and then stalls on
someone else. The verdict has three values:

- **Ready**: a developer could start today and finish without asking anyone anything.
- **Not ready**: at least one check below failed: something is missing or wrong in the
  story. Say what, and who must act.
- **Needs recheck**: the story may be out of date, or it conflicts with another story, a
  design-rules frame, or the spec, and only the PM can say which side is current. The fix
  isn't "add the missing piece" but "decide which version is right". Examples: a blocker
  note naming a design story that is now Done while the frame still looks old; two stories
  that take the same on-screen value from different API fields.

Needs recheck counts as not startable, like Not ready: suggest no owner for it.

A story that waits only on another Ready story of this team is still Ready: note
"after <id>" and sequence them. If the story it waits on is Not ready, it is Not ready too.

Run all checks on stories in any column up to In Progress. A Not-ready story that is
already In Progress is worth flagging, because someone is working on it. For stories in
review or QA, check only for open questions.

## 1. Open questions (always blocks)

Read every comment on the story, from anyone, including the person running this skill.

- A comment that asks or requests something ("could you confirm", "please update the
  ticket", "what's the maximum") is open unless a later comment answers it or the
  description now clearly reflects it. The story's `updated_at` proves nothing, because
  posting a comment changes it.
- Wording in the description that leaves a decision open counts even with no comment:
  "ask design", "TBD", "to confirm", "if design decides", "X or Y" with no choice made.
- A comment that points to a Figma thread is open unless a later Shortcut comment settles
  it. Figma comments can't be read here, so say "check the Figma thread".
- If the ticket seems to answer the question already, it is still open. Give the likely
  answer in the report so the asker can close it quickly.

## 2. Scope and acceptance criteria

Criteria must be testable and say what's out of scope. Quote any phrase two developers would
read differently. Flag rules that contradict each other, within the story or against
another story on the same screen.

## 3. Design (any story that changes what a user sees)

- A design link for every new screen or state.
- Loading, error, and empty states are in the design or described, with their wording.
- Any design story it depends on is done.
- Open each linked frame and compare it with the criteria: which elements show, their
  states, and their copy. A frame that shows something the story doesn't mention (or the
  reverse) is a gap in the story, because Figma is the source of truth.
- A Done design story proves nothing by itself: check that the frame really shows the
  change. If the design story's last comments point to newer frames (a reviewed or
  "merged" page), compare with those, and flag a story that links the older frame.
- Notes and rules frames in Figma ("how the list works", "what changed") are part of the
  spec. Check the story against them too.

If it needs design that doesn't exist yet, it is Not ready.

## 3a. Spec

Read each BR, EC, and OQ the story cites. A rule or an answered OQ that says something
different from the story means Not ready: the PM owns the spec and must update it, so the
comment asks them to. Quote both sides.

## 4. API (any story that reads or sends data)

Each of these must be in the story. If one is missing, it is an unclear point and the story
is Not ready.

- **Endpoint:** method and path.
- **Params:** every query, path, and body param, and where its value comes from.
- **Field mapping:** each piece of data on screen is tied to a named response field.
  Reusing an existing card or model counts when the story names it.

Then confirm the API really exists. Stories name things that haven't shipped yet.

- With `api_contract.type: openapi`, get the URL from the config's source without printing
  it and run `scripts/openapi_fields.sh <url> <term>...`. Terms: `/api/v1/x` (path),
  `/api/v1/x?param` (param on that path), `schema.field` (field in a schema). Body params usually sit in a request schema, so check them as
  `<request_schema>.field`. "NOT FOUND"
  means Not ready, even if the API story says done.
- **Request bodies:** compare the exact body the story names (field names and nesting)
  with the request schema. A response field used as a body field
  (`profile_photo_url` where the schema takes `profile_photo: { external_id }`) is Not ready.
- **Values the design shows:** each number or label on screen needs a field that holds it.
  When the app would have to work a value out from other fields (a percent from two
  prices, a threshold the field doesn't carry), say so and ask whether that's intended,
  especially when the story says the app never works out prices itself.
- If the story waits on an API story that isn't finished and the docs don't list the
  endpoint, it is Not ready. Name that story, its state, and its owner.
- With `api_contract.type: none`, rely on the API story's state and say the fields weren't verified.

## 5. Dependencies

Check the real state of each blocker. The tracker's `blocked` flag only reflects links. If
the blocker is already finished, the flag is stale and the story isn't blocked.

## 6. Already built

Grep `code.model_paths` and the source for the story's key fields and screens. Code usually
renames JSON fields (`discount_total` becomes `discountTotal`). If most of it exists, say
where: the story needs a smaller scope or closing. Note placeholders the story replaces
(a TODO, a hard-coded value, a stopgap filter) so the developer removes them.

## 7. The team's own checks

Apply every item in `readiness.extra_checks`.

## 8. Conflicts between stories

Run this after every story has its own verdict. A story can pass every check alone and
still contradict another one, and the developer of the second story finds out only when
the first one ships.

- Group the stories that touch the same screen, the same API field, or the same Figma frame
  or rules frame. Include sprint stories outside the checked columns and open stories in
  the same epic, because they ship into the same code.
- Within each group, compare which field feeds each element, the order and priority
  rules, the copy, the states, and what each story says is out of scope or owned by the
  other. "The other story owns X" while the other story doesn't mention X is a conflict too.
- Compare each story with the design-rules frames and spec rules that cover its screen.
  A newer story may silently replace an older rule (current deal instead of next deal,
  a badge removed); ask whether the rule frame should change.
- A conflict sets both stories to Needs recheck, unless one side is plainly wrong, which
  makes that story Not ready. Name the other story and the exact point on both, and ask for
  one answer that settles both.

## Notes that don't change the verdict

List these in one line each at the end of the report: missing translations
(`readiness.locales`), missing size, missing priority, labels that no longer fit (a
`Blocked` label after its blockers are Done), and links to stories that don't exist.
