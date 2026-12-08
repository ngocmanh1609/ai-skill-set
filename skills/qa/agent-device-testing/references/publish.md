# Publish PoW to a PR

These steps use the GitHub CLI. On another code host, skip publishing: return the table with local paths and say the videos need a manual upload.

Change only the Verification part of the PR body; everything else stays as written. When `gh pr edit --help` lists no `--attach`, skip publishing: return the table with local paths and say the videos need a manual upload. Otherwise work from the PoW directory so the `./` paths resolve:

1. `gh pr view <N> --json body -q .body > body.md`
2. Replace the existing test table, or add one under `## Verification`. Tick the "Manually verified" and "Screenshots/recordings attached" boxes when the template has them.
3. `gh pr edit <N> --body-file body.md --attach ./01-buyer-login.mp4 --attach ./02-driver.mp4 …`. gh uploads each file and rewrites its `![](./file)` reference to a `https://github.com/user-attachments/assets/…` URL.
4. Read the body back and turn each video reference, in whatever form gh left it, into `<video src="<url>" controls></video>` so it plays inside the table cell. Save with `gh pr edit <N> --body-file body.md`.

Done when the re-read body has no `./` references left and every flow column holds a player.
