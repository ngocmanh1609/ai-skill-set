# Project config: format and setup

## Where it lives

`<repo root>/.claude/agent-device-testing.yml`, where the repo root is `git rev-parse --show-toplevel`. It holds no secrets. Run `git check-ignore -q <path>`: if it succeeds, the file stays on this machine; otherwise it can be committed so teammates share it. Tell the user which applies.

## Format

```yaml
# agent-device-testing config. Created by the agent-device-testing skill; safe to edit by hand.
version: 1
project: <short name>
app_ids:                      # one per build variant; the first is the default
  <variant>: <id>             # or { android: <id>, ios: <id> } when the platforms differ
build:
  install: '<command that builds this checkout and installs it; {device} = device ID>'
  attached: '<optional ps pattern of the install process while it stays attached, e.g. flutter run>'
base_branch: <branch PRs merge into, e.g. develop>
pow_dir: .claude/pow/{branch}  # flows, videos, mock patches; must be gitignored
accounts:                      # omit if there are no test accounts
  env_file: <gitignored file of PREFIX_FIELD=value lines>
read_first: [<optional docs with device rules, e.g. TESTING.md#device-tools>]
other_drivers: '<regex of processes that may drive a device, e.g. maestro|flutter|patrol|xcodebuild>'
devices:                       # optional, per device ID; filled in as runs measure them
  <device_id>: { name: <model>, record_size: <WxH that adb screenrecord accepts, e.g. 720x1600> }
notes:                         # this app's quirks for selectors and flows; may be empty
  - '<e.g. Tapping an order number copies it: tap its card instead.>'
```

## Setup flow

1. **Check the CLI.** If `agent-device --version` fails, tell the user to install it (`npm install -g agent-device`, Node.js 22.12+) and stop.
2. **Detect.** Look these up, and never read secret values:
   - App IDs per variant: Android `applicationId` and product flavors in `android/app/build.gradle(.kts)` or `app/build.gradle(.kts)`; iOS `PRODUCT_BUNDLE_IDENTIFIER` in the Xcode project; Expo `app.json`.
   - The install command: CLAUDE.md, README, `package.json` scripts, Makefile. Prefer a command that builds this checkout and stays attached (`flutter run -d {device}`, `react-native run-android`), and set `attached` to its process pattern.
   - The base branch: `gh repo view --json defaultBranchRef -q .defaultBranchRef.name`, or the target branch the project docs name.
   - Docs with device or selector rules: search the docs for "device", "accessibility", "Maestro", "Patrol", "Detox".
   - Other device tools the project uses (Maestro, Patrol, Detox, Appium), for `other_drivers`.
   - An account file: a gitignored `*.env` under `.claude/` or the test docs. Read only its key names, to report the role prefixes.
3. **Draft and ask.** Show the drafted config, name what you could not find, and ask for it. `notes` may stay empty; they grow as runs find quirks.
4. **Write after a yes.** Then check that `pow_dir` and `accounts.env_file` are gitignored. If one is not, say so and offer the `.gitignore` line; don't edit `.gitignore` without a yes.

## Keeping it current

When a run finds a quirk worth keeping (a selector that misleads, a screen that needs a longer wait), offer to add it to `notes`. When a run finds the record size a device's encoder accepts, offer to add it under `devices`.
