---
name: agent-device-testing
description: agent-device recording of a mobile app on a device. Drives the journeys you name with the agent-device CLI and records each as a video, optionally attached to a PR as proof of work (PoW). Use when the user asks to record, test, or verify a journey with agent-device; in a project where Maestro is the default, only when they ask for agent-device. QA of a whole story or PR goes to the agent-device-qa-tester agent. Keeps a per-project config and offers to create it on first use.
argument-hint: "[journey to record] | setup"
---

Record journeys on the real app with [agent-device](https://github.com/callstack/agent-device): each **flow** is one continuous user journey, saved as an agent-device script (`.ad`) and recorded as one video. The flow's **checkpoints** are the things it proves; each gets a selector `wait` where it happens, so the video shows it and the wait proves it. The caller names the journey and its checkpoints: a person testing mock data or a custom journey, or the `agent-device-qa-tester` agent passing its planned cases.

The video should look like a person using the app: smooth scrolls, a short look at each new screen, and no long dead time.

Measured numbers below come from a Galaxy A52s (Android 14, 1080x2400) with agent-device 0.21.32.

## 0. Config

Read `<repo root>/.claude/agent-device-testing.yml` (the repo root is `git rev-parse --show-toplevel`). If it's missing, or the argument is `setup`, follow [references/setup.md](references/setup.md), which drafts the config and writes it only after the user agrees. A dispatched agent cannot ask: it reports that the config is missing and stops.

Every later step takes app IDs, the install command, paths, device settings, and app notes from the config. Never hard-code them. Read each file in `read_first` before driving the device. The config's `notes` are this app's quirks: apply them when picking selectors and writing flows.

This skill holds the PoW recipe. For command shapes, refs, `--settle`, and recovery hints, run `agent-device help workflow`, or `agent-device help <command>` when a flag is unclear. Don't run help as a startup step.

## Sessions

Each flow gets its own session. Every command names it and the device, since shell state does not carry over between tool calls:

```bash
S=pow-<story-id>-<NN>; ID=<device_id>
agent-device <command> ... --session $S --serial $ID   # --udid $ID on iOS
```

- A session's first `open` claims the device, and only that first `open` can arm `--save-script` (step 4). So open each flow's session armed, even to take a first look: `snapshot -i` is never recorded.
- A device holds one session at a time. Another session's `open` waits up to `--wait` (at most `120000` ms), then fails with `DEVICE_IN_USE`. Close each flow's session before the next one opens.
- `close` ends the session and releases the claim. It leaves the app running on its current screen.
- `open` prints no snapshot: run `snapshot -i` to read the screen. Right after a tap that navigates, a snapshot can fail mid-transition, so wait on the next screen's selector first.
- **Stuck claim.** A session whose resources failed to release (a failed `record stop`, for one) is retired but keeps its claim, and `device release` refuses a live owner. If `agent-device session list` shows no sessions, end it with `agent-device daemon stop --state-dir ~/.agent-device`. Otherwise stop and report back, since another agent owns that daemon.

## Test accounts

Accounts come from the caller: values pasted into the prompt, or a role in the config's `accounts.env_file`. That file must be gitignored. Never copy it, or its values, into scripts, docs, or MCP config.

Its keys are `PREFIX_FIELD`, one prefix per account. A shared key has no prefix and cannot contain `_`. Scripts reference `${FIELD}` only (`${PHONE}`, `${OTP}`, or any other field the file adds) and get the values at replay time as `-e FIELD=value`. Build those arguments for a role with this skill's [`scripts/env-args.sh`](scripts/env-args.sh):

```bash
ROLE=<PREFIX>
E=()
while IFS= read -r arg; do
  E+=("$arg")
done < <("${CLAUDE_SKILL_DIR}/scripts/env-args.sh" "<env_file>" "$ROLE")
```

Shell variables do not carry over between tool calls, so build `E` in the same command as the take that uses it.

While exploring, fill an account value through stdin with `--record-as`. The app gets the value; the saved script gets only `${FIELD}`. Without `--record-as`, the literal value is written into the `.ad` file.

```bash
set -a; . "$(git rev-parse --show-toplevel)/<env_file>"; set +a
printf %s "$<PREFIX>_PHONE" | agent-device fill 'label="<field label>"' --text-stdin --record-as PHONE --session $S --serial $ID
```

When the caller names no role, read the prefixes in the file and ask which to use; never default to one. A dispatched agent cannot ask, so it reports the prefixes back instead. Name the persona in the test table, never the values.

## 1. Claim a device

Other agents and people may be testing in parallel, so drive only a device nobody else is using.

**With claim commands** (acquire / renew / release for a shared device pool): run acquire; its stdout is the device ID to use everywhere below (the install command's `{device}`, `--serial`/`--udid`, `adb -s`). Follow what the caller says about queueing, renewal, and failure exits.

**Without them**, check by hand:

1. `agent-device devices` for the booted devices. None booted: stop and report back, since booting a device is the user's call.
2. `agent-device device status` lists the devices agent-device sessions hold. Skip those.
3. Skip any device another tool is driving: `ps -axo pid,command | grep -E '<other_drivers>' | grep <id>` lists them. This checkout's own `build.attached` process is not a conflict, since step 3 reuses it. An idle MCP server (Maestro's, Patrol's) does not name a device and drives nothing; one driving a device may not name it either, so this check can miss it.
4. Every device busy: re-check once a minute for up to 10 minutes, then stop and report back.
5. Android: wake the device with `adb -s <id> shell input keyevent KEYCODE_WAKEUP`, then `adb -s <id> shell wm dismiss-keyguard`. If `adb -s <id> shell dumpsys window | grep isKeyguardShowing=true` still matches, it is PIN-locked: stop and report back.
6. Physical iPhone: agent-device's runner must be signed, with `AGENT_DEVICE_IOS_TEAM_ID` and `AGENT_DEVICE_IOS_BUNDLE_ID` set (`agent-device help physical-device`). Unset: stop and report back. Simulators need no signing.

On Android, keep the screen on for the whole run, since a 30-second screen timeout otherwise sleeps the device mid-take: `adb -s <id> shell svc power stayon usb`. Clean up turns it back off.

Done when you hold one device ID that is awake, unlocked, and driven by nobody else. The first flow's armed `open` then claims it.

## 2. Agree where each flow starts

Do not guess your way to the target screen. Every wrong tap acts on the signed-in account's real data (a cart, an order), and the steps to undo it end up in the session. Stop and ask unless the caller already named one of these:

1. **Record from here**: the phone is already on the screen the flow starts from (the right list, the right order, the result to assert). Write the flow from that screen. No `--relaunch`, no hunting.
2. **Find this item**: the caller names it (an order number, a tab, a store, a unique total or time). Read the screen once (`snapshot -i`), pick the ref from that snapshot, then write the flow. If the list does not show which row is the one, say so and ask which row to open. Do not open cards one by one.
3. **Start from the beginning**: login, a cold start, or a path that needs a known account. Only then is `open --relaunch` allowed.

If none is clear, ask in one short message, for example: "Record from here, Find this item (tell me which one), or Start from the beginning?" Wait for the answer. One look is fine while you wait, so you can describe what is on screen: open the first flow's session armed (step 4) and run `snapshot -i`. Do not tap. A dispatched agent takes the start from its prompt.

Done when you know where every flow starts.

## 3. Put the build on the device

Install this checkout only when the device is not already running this branch with the mock this run needs. With no mock, the running build only has to be this branch. Install with the config's `build.install`, with `{device}` replaced by the device ID.

The branch is already running when the config's `build.attached` process from this checkout is attached to the device (`ps` includes this repo and the device ID). The mock is already in that build when the patch is applied in the tree that process started from. Without `build.attached`, install unless the caller says the running build is the right one.

- **Record from here** and **Find this item** keep that running app, because a new install would drop the screen. If the branch or the mock is missing, install first. **Find this item** looks up the item after that.
- **Start from the beginning** uses the same check, then `open --relaunch` is still allowed.

Install only with `build.install`. `agent-device install` and `reinstall` take a built binary, not this checkout.

When you install, run it in the background and wait until the app is on the device. Note `git rev-parse --short HEAD` for the table. A build failure ends the run: go to Clean up and report the error, because a stale install records the wrong code. When the running build is already the one this run needs, use it as is and note that in the table header.

**PoW directory.** Flows, recordings, and mock patches go in the config's `pow_dir` (`{branch}` is the branch name with `/` replaced by `-`). Check it with `git check-ignore -q <pow_dir>`. If it is not ignored, stop and ask, because recordings and patches must never be committed.

**Mock data.** When the API cannot return the data a flow needs yet, fake it with a temporary patch kept in the PoW directory (for example `<slug>-mock.patch`). Apply it with `git apply <patch>` before the build, and never commit it; Clean up removes it. If that patch is already applied in the running build, skip the install. The table header says which data was mocked.

Done when the app is open on the device and you have the SHA (or a note that the caller's build is in use).

## 4. Write and record each flow

A recording counts only when it comes from a **take**: the finished script replayed start to finish in one go while recording. Save each flow as `<pow_dir>/<NN>-<slug>.ad`.

### Save the script while exploring

Arm the script on the flow session's first `open`, walk the journey by ref, end on a checkpoint, save, then close:

```bash
S=pow-<story-id>-<NN>; ID=<device_id>
POW="$(git rev-parse --show-toplevel)/<pow_dir>"
agent-device open <app_id> --save-script "$POW/<NN>-<slug>.ad" --wait 120000 --session $S --serial $ID
agent-device snapshot -i --session $S --serial $ID
agent-device press @e29 --settle --session $S --serial $ID
agent-device wait 'label="<landmark on the new screen>"' 5000 --session $S --serial $ID
agent-device session save-script --force --session $S --serial $ID
agent-device close --session $S --serial $ID
```

- **Tap by ref** from the latest snapshot or settled diff. The saved script turns each ref into a selector on the element's full label, with a role in front: `press "role=\"imageview\" label=\"฿360\\nBaygon Spray Purple 250 ML BT\" || label=\"…\""`.
- **Never record `find … click`.** `session save-script` refuses it, because its target can't be checked on replay. `find` takes no `--settle` either.
- Each checkpoint gets a `wait '<selector>' <timeoutMs>` where it happens (`wait absent '<selector>'` for something that must be gone). The journey must end on one: `session save-script` publishes only when the last step is a selector wait on a labeled element.
- `session save-script` checks the script, then writes it; `--force` overwrites an earlier version. The `close` after it releases the device and leaves the saved file as it is. A `close` without `save-script` also publishes, but checks nothing and appends a `close` line.
- `snapshot`, and any step given `--no-record`, stay out of the script. Use `--no-record` for a wrong tap or a sheet you opened by mistake.
- Add `--relaunch` to the armed `open` only for **Start from the beginning**. When the flow needs a fresh install state, clear it first with `agent-device settings clear-app-state <app_id>`.
- If `save-script` gets in the way, write the `.ad` by hand from the commands that worked: one command per line, as on the CLI but without `agent-device`, `--settle`, `--session`, or the device flags. Refs (`@e12`) belong to one snapshot, so a script uses selectors.

Then edit the saved script:

- Keep agent-device's own lines: the first line (`context platform=… device=…`) and the `# agent-device:target-v1 {…}` line above each targeted step. Replay uses them to check it hits the same element.
- Add a reading pause after each checkpoint (see Pacing).
- End the script with a `close` line. `replay` runs in its own temporary daemon. Without `close`, that daemon keeps the session and its claim after the take, and you have to close it with the `--state-dir` the replay prints.

### Selectors

agent-device reads the platform accessibility tree, so test IDs that never reach it (Flutter keys, for example) are invisible. In order:

1. A ref while recording. It becomes a full-label selector, so you never type a long label yourself.
2. A selector you write: `label="<the whole label>"`. Matching is exact on the whole label: neither `label=` nor `text=` matches part of one. Some frameworks (Flutter among them) merge a card's texts into one label with newlines, such as `"฿360\nBaygon Spray Purple 250 ML BT"`. Copy the form `save-script` writes for those. A label that holds data (a price, a count) breaks when the data changes, so prefer an element with a stable label when one does the job.
3. `label="<text>" editable=true` for a field whose caption has the same text, `role=button label="<text>"` for a button, and `id="<id>"` when the app exposes accessibility identifiers.
4. Coordinates last, for widgets with no text (e.g. OTP boxes): `screenshot --overlay-refs`, then `press <x> <y>`.

Labels follow the app language, so read them from the first snapshot instead of assuming English. On Android the snapshot also lists the system navigation bar ("Recents", "Back", "Home") and, on Samsung phones, "Edge panels", so `label="Home"` can match both the system button and an app tab. On `AMBIGUOUS_MATCH`, tap the right one by ref.

### Pacing

`replay` runs the steps back to back with no pause of its own: 9 steps, including 2.3 s of `wait`, ran in 6.9 s. So the pauses the viewer sees are the ones you add:

- **No lead-in.** With the recorder started just before `replay`, replay's own start leaves about 2.4 s of still start screen.
- **Checkpoint screens:** `wait 1500` right after the checkpoint's selector wait. The screen then shows for about 1.8 s, counting its load. Use `wait 2500` where there is a lot to read (an order detail, a summary).
- **The end:** don't add a closing `wait`. `screenrecord` stops writing frames once the screen stops changing, so it would not show; the compression step holds the last frame for 1 s instead.

### Scrolling

- One step: `scroll down 0.3` moves the finger over 30% of the screen (720 px on a 2400 px screen) in about 1 s, which reads as a natural flick. `scroll up 0.3` goes back. The amount goes up to 0.8.
- When the target's position depends on data, use `scroll down --until '<selector>'` instead of counting steps.
- Script lines carry no `--duration-ms` or `--pixels`, so the scroll speed is agent-device's default.

### Typing

`fill <target> "<text>"` replaces the field's text; `type "<text>"` appends to the focused field. Account values go through `--record-as` (see Test accounts).

### Record the take

`replay` claims the device itself, in its own temporary daemon. So close the flow's authoring session first, and keep no session open on the device. That also rules out `record start`: it needs an open session, which would hold the device the replay needs.

**Android** (verified): record with adb around the replay, from the PoW directory, in the same command that builds `E` (see "Test accounts"):

```bash
cd "$(git rev-parse --show-toplevel)/<pow_dir>"
ID=<device_id>; SLUG=<NN>-<slug>; SIZE=<record_size>
adb -s $ID shell screenrecord --size $SIZE --time-limit 180 /sdcard/$SLUG.mp4 &
agent-device replay $SLUG.ad "${E[@]}" --timeout 180000 --session pow-<story-id>-<NN> --serial $ID > replay-$SLUG.log 2>&1; RC=$?
sleep 1; adb -s $ID shell pkill -INT screenrecord; sleep 2
adb -s $ID pull /sdcard/$SLUG.mp4 raw-$SLUG.mp4 && adb -s $ID shell rm /sdcard/$SLUG.mp4
echo "replay exit=$RC"; cat replay-$SLUG.log
```

- `SIZE` is the config's `devices.<id>.record_size`. Without one, use 720 px wide at the screen's aspect ratio from `adb -s <id> shell wm size` (1080x2400 → 720x1600). Some encoders reject full size: the A52s fails at 1080x2400 with `Encoder failed (err=-38)` and a 0-byte file, and works at 720x1600.
- `replay` stops after 60 s of work by default; `--timeout 180000` gives a paced flow room. `screenrecord` stops at 180 s.
- A failed replay exits non-zero, and its log names the failing step and a repair hint. Rerun it with `--json` to read the selectors agent-device suggests.
- This video shows no tap dots.

**iOS simulator:** start `xcrun simctl io <udid> recordVideo raw-$SLUG.mp4 &` before the replay instead, and stop it with `kill -INT $!` after.

**Tap dots** (not verified yet): on a device whose encoder takes full-size video, `agent-device test $SLUG.ad --record-video --artifacts-dir out "${E[@]}"` records each attempt with agent-device's own recorder, which draws a dot for each tap. That recorder runs `screenrecord` with no size, so it fails on encoders like the A52s's. Check its video before you use it.

Then shrink the file, and hold the last frame for 1 s:

```bash
ffmpeg -i raw-$SLUG.mp4 -vf "fps=30,scale=-2:1280,tpad=stop_mode=clone:stop_duration=1" -r 30 -an -c:v libx264 -crf 28 $SLUG.mp4
```

An 8.5 s raw take came out at 9.5 s and 437 KB. Don't add `mpdecimate` to cut still stretches. A replay leaves no dead time, so the only still stretches are the reading pauses you added, and `mpdecimate=max=3` shrank those 4x: the same take came out at 2.9 s, with the checkpoint screen on for 0.5 s.

Check the take before you call it good: `agent-device record contact-sheet $SLUG.mp4 --out $SLUG-sheet.png` writes one PNG of the frames where the screen changed, each with its time. Read it: each checkpoint screen is in it and stays long enough to read, and the end is not cut off.

- **Re-shoot** a take that failed for your own reasons (selector, timing). A take that failed because the app misbehaved is a finding: keep that video and mark the checkpoint ❌.
- Keep each video under ~2 minutes and 10 MB.
- A **screenshot** (`agent-device screenshot <path>`) stands in for a video only when the checkpoint is one static, self-explanatory state with no interaction leading to it. Anything with a tap, a navigation, or a before/after is video.
- **Behavior with no screen trace** (analytics, API calls, storage). While exploring, run `agent-device logs clear --restart` in the session, act, then search the file `agent-device logs path` prints. `agent-device network dump 20 --include body` lists HTTP calls only when the app logs them in a format it reads, so when it finds none, search the file. During a take, replay owns its session, so on Android use adb: `adb -s <id> logcat -c` before, and `adb -s <id> logcat -d --pid=$(adb -s <id> shell pidof <app_id>)` after. Keep the relevant lines for a `<details>` snippet; never paste the whole log.

### Maestro flows

A Maestro flow runs unchanged with `agent-device replay <flow>.yaml --maestro`. It supports a subset of Maestro, `runScript` included, and fails loudly on the rest (`agent-device help maestro`). Use it to reuse an old flow; write new flows as `.ad`.

Done when every checkpoint has ✅ or ❌ backed by a selector wait in a clean take, and every flow has its compressed video on disk.

## 5. Build the test table

```markdown
Manual: <device> (<OS>), <variant> build of `<sha>`, driven with agent-device <version>.
Mocked: <the data the mock patch fakes>.

| # | Case | Expected | Result |
|---|---|---|---|
| 1 | **Buyer** logs in | Lands on Home | ✅ |
| 2 | Buyer cancels the Log out sheet | Stays on Account | ❌ Sheet closes, then app returns to Welcome |
| 3 | Push notification opens the order | Order detail opens |  |

| Buyer login/logout (1–2) | Driver (4–6) |
|---|---|
| ![](./01-buyer-login.mp4) | ![](./02-driver.mp4) |
```

`agent-device --version` gives the version. Keep the `Mocked:` line only when a mock patch was in use. One row per checkpoint. Result is ✅, ❌ plus one line on what happened, or blank for a case the caller marked manual. The flow table has one column per flow, headed by the flow name and its case range. Log snippets follow as `<details>` blocks, one per flow that needs them. Name the persona in place of phone numbers and OTPs.

Done when every checkpoint has a row and every flow has a column.

## 6. Publish (only when asked)

When the caller asks to attach the recordings to a PR, follow [references/publish.md](references/publish.md). Otherwise skip to Clean up.

## 7. Clean up

Every run ends here, including one that stops early:

1. If this run applied a mock patch, remove it with `git apply -R <patch>`. Check that `git status` and `git diff origin/<base_branch>...HEAD` show no mock code, then reinstall the app without it (step 3's `build.install`).
2. Stop the background install process if this run started one (the install in step 3, or the reinstall above).
3. Leave no session or claim behind: `agent-device session list` is empty and `agent-device device status` lists no claim for the device. Close a session a replay kept alive with the `--state-dir` its log printed; for a stuck claim, see Sessions.
4. Turn the screen timeout back on (`adb -s <id> shell svc power stayon false`), then release the device (the release command, when Claim a device had one).

Report the device, build variant, SHA, the PoW directory, and the table: uploaded URLs if published, local paths otherwise.
