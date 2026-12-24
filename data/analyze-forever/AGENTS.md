# Replay verification

Validate replay changes with a real Warcraft Logs report. Start with Chillhowl and verify the positioning, cast timing, and hit attribution before expanding to other bosses.

# Project layout

* `src/` is the site, `worker/` its server code, `test/` the tests, `scripts/` the checks and asset tools, `docs/` everything longer than the README.
* Run `npm run check` before a pull request. Write trade-offs down in `docs/DECISIONS.md`.
* Work on a branch or in a worktree, not in the main folder, and merge through a pull request. Deploy only from an up-to-date `main`, then tag the release (`v` and the version in `package.json`, raised in the pull request).
