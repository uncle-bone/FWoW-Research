# Reference check

Analysis Reference must always say what the code does. A Claude Code hook checks this at the end of every turn.

1. `.claude/settings.json` runs `scripts/reference-sync.mjs` when Claude finishes a turn.
2. The script compares `src/` (without CSS) and `knowledge/` with how it was at the last check. The first time, it compares with where the branch left `main`. If nothing changed, it stops there, in under a second and without asking a model.
3. Otherwise a small model (Haiku) gets the changes and may only read the project. It looks in both directions: code that changed without the reference, and reference texts that changed without the code.
4. If it finds nothing, the turn ends. If it finds something, the list goes back to the session. The session's own model opens both sides, fixes the side that was left behind, and leaves out what is not a real mismatch.

**Where it looks:** the folder the session is in, and any other worktree of this repository that the turn worked in.

**Which models:** set `REFERENCE_CHECK_MODEL` to use another small model. The larger model is whichever one the session runs on, so a session on Haiku has no larger model to hand over to.

**When it cannot run** (no `claude` command, not signed in, longer than 150 seconds) it says so and tries again after the next turn. It never stops work.

**What it does not cover:** changes made outside Claude Code are checked at the end of the next Claude Code turn in that folder. The state is in `reference-check.json` inside the git folder; delete it to check the whole branch again. To turn the check off on one computer, put `{"disableAllHooks": true}` in `.claude/settings.local.json`, which turns off your other hooks here too.
