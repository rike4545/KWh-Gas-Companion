---
name: sync
description: Sync a local clone with GitHub after PRs merge, or print the exact commands for the owner's machine. Use when asked how to sync, or after a batch of merges.
---

Goal: get a clone to match `origin/main` without losing work.

**If this session is on the owner's own clone (a local machine):**

1. `git status -sb`. If there are uncommitted changes, stop and show them; never discard, reset or
   stash on your own.
2. `git fetch --prune origin`.
3. If clean: `git checkout main && git pull --ff-only origin main`. If the pull is refused, local commits
   exist that are not on GitHub: show `git log --oneline origin/main..main` and ask what to do. Do not
   rebase, merge or force anything unasked.
4. List local branches already merged into main: `git branch --merged main`. Show the list and ask
   before deleting. Delete only with `git branch -d` (refuses unmerged work). Never `-D`.
5. Finish with `git status -sb` and `git log --oneline -5`, and summarise the result in a few lines.

**If this session is in the cloud (it cannot reach the owner's machine):** do not try to. Print these for
the owner to run in their clone, naming any open PRs that are not merged yet:

```bash
cd <your clone>
git status -sb              # uncommitted changes? run `git stash` first, `git stash pop` after
git fetch --prune origin
git checkout main
git pull --ff-only origin main
git branch --merged main    # review, then `git branch -d <name>` for each you don't need
```

Then remind them to resolve packages and build in Xcode, and to bump the version before archiving.
