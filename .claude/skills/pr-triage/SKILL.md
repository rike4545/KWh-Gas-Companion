---
name: pr-triage
description: Read-only status report on every open PR (draft or ready, checks, mergeability, what is blocking) and what needs the owner. Use when asked for PR status, "what's open", or before a batch of merges.
---

Report only. **Never merge, close, push, mark ready or comment as part of this skill.**

1. List open PRs for the repo. For each, read: draft or ready, head and base, mergeable state, changed
   files, and the check runs on the current head.
2. If a PR has no `test` check, find out why from facts before saying anything: is the workflow enabled
   (`gh workflow list --all` or the Actions workflow list), are there runs for this head SHA, is the
   change markdown-only (the workflow skips it), is the PR a draft?
3. Put each PR in one group:
   - **Ready to merge:** checks green (or intentionally absent, say which), mergeable, no unresolved
     comments.
   - **Needs a fix:** failing check or conflict; say the cause and the fix you would make.
   - **Needs the owner:** a decision, a manual device check, or a disabled workflow.
   - **Docs or config only.**
4. Print a short table: PR link, group, what is unverified, and the one next step.
5. Offer to act on a group, and wait. Merges follow the pre-merge report in `CLAUDE.md` and the owner's
   explicit go-ahead.
