---
name: sdlc-crosscheck
description: Get a second opinion on a built ticket from a different AI model through the Grok Build (Cursor) CLI - a deep review for bugs and gaps against the plan, and a pass for simpler, faster code - then prove every finding, fix what the engineer picks, and save a report. The engineer runs it by hand. Use after the ticket's build and review, for example once /sdlc-ticket is done.
disable-model-invocation: true
argument-hint: "<ticket key> [base <branch>] [model <name>] [note]"
allowed-tools:
  - Bash(${CLAUDE_SKILL_DIR}/scripts/crosscheck.sh *)
  - Bash(${CLAUDE_SKILL_DIR}/scripts/watch.sh *)
  - Bash(${CLAUDE_SKILL_DIR}/../sdlc-setup/scripts/worknotes-push.sh *)
---

# Cross-check: a second model reviews the ticket

Input: $ARGUMENTS

The first word is the ticket key. `base <branch>` sets the base; otherwise take it from the plan. `model <name>` picks the reviewer model (default `grok-4.7-high-fast`; use `grok-4.7-xhigh` for a big or risky change; `agent --list-models` lists them). Any other text is the engineer's note (for example "focus on the date parsing").

The build and the review were done by one model. A model from another family has other blind spots, so it finds what the first one missed. This skill runs that model, then checks its findings itself, because a second model is also wrong sometimes.

## Rules

- **Allowed to send code?** This sends the repo's code to another vendor. If the instruction file doesn't say this repo may use it, ask the engineer once and add their answer to the instruction file. If not allowed, stop.
- **Pick a non-Claude model.** A Claude model gives the same blind spots back.
- **The reviewer is read only.** It runs in a throwaway copy of the branch, never in the real one. The script reports any file it wrote; those changes are thrown away.
- **Change only what the engineer agrees to.** Fixes stay unstaged, so the engineer sees them apart from what was there.
- **Git:** never commit, push or switch branches. The engineer commits. Never update a PR without the engineer approving the text.
- **Every finding is proved by you,** not taken from the reviewer: a failing case you checked in the code, or a throwaway test.
- **Plain, short English.** Start every report with 3 to 5 lines: what was found, what's left, what the engineer must decide. Use the terms from `GLOSSARY.md`.

## 0. Check and gather

1. Check the CLI: `${CLAUDE_SKILL_DIR}/scripts/crosscheck.sh check`. If it fails, show the error and tell the engineer to run `! agent logout && agent login`, then stop.
2. Read the plan `.plans/<ticket key>-*.md` (with its Build log), the intent, the checks file in `.verify/`, the verify results if there are any, and `GLOSSARY.md`.
3. **Find the base** (stacked branches don't start from main): from the input, the plan, or ask.
4. Collect the reviews already done: findings the review fixed or dropped (with reasons, from the Build log). The second model may raise them again; you'll need them in step 2.

## 1. Run the second model

Run in the background, because a deep review takes 10 to 30 minutes:

```bash
${CLAUDE_SKILL_DIR}/scripts/crosscheck.sh <base> <model> .verify/<ticket key>-crosscheck-raw <intent> <plan> <checks file> [verify results] [GLOSSARY.md] [coding standards file]
```

It snapshots the branch as it is now (commits, staged, unstaged and new files), copies it to a throwaway worktree, and runs two passes in parallel there:

- **correctness:** bugs, gaps against the intent, plan and checks, security, missing tests (`prompt-correctness.md`);
- **improve:** simpler, smaller, faster code that keeps the behaviour (`prompt-improve.md`).

**Show progress.** Each pass writes a line to `progress.log` in the raw folder every 2 minutes (time, tool calls, last file read) and one when it ends. Watch it with `${CLAUDE_SKILL_DIR}/scripts/watch.sh <raw folder>`: it prints each new line and exits when the run ends. In Claude Code, run it with the Monitor tool (timeout 30 minutes; start it again if it times out before the run ends). Pass each line on to the engineer in a few words, for example "correctness: 6 min, 40 files read, now in schema.go".

While it runs, read the main changed code yourself, so proving the findings goes faster. Each answer is saved in the raw folder (`<pass>.md`, with the full stream in `<pass>.jsonl`). A pass with a non-zero exit or an empty answer didn't review: show its `.err` file, retry once, then report it as "not run". Never count it as no findings. If the script warns that files were written, say so.

## 2. Prove every finding

Read both answers. For each finding, check it against the code yourself:

- **Confirmed:** you traced the failing case through the code, or a throwaway test shows it.
- **Unsure:** it may be right, but you can't show it. Say what would settle it.
- **Wrong:** with proof a reader can check (`file:line`, a doc, a test that passes).

A finding the earlier review already dropped stays dropped, unless the second model gives new evidence. Then mark it **disputed**, and show both reasons side by side so the engineer decides.

For a confirmed bug, search the diff for the same mistake elsewhere, and list every place in one finding.

## 3. Report

Groups, most severe first in each, one short entry per finding (`file:line`, failing case or gain, fix):

1. **Fix now:** confirmed bugs and gaps.
2. **Improve:** confirmed suggestions worth the change, with their risk.
3. **Disputed:** the two reviews disagree; the engineer decides.
4. **Plan or checks text is wrong** (the code is right): fix the plan or checks file, and add a Build log line.
5. **Outside the ticket:** big, risky or another team's: a draft ticket each.
6. **Dropped:** one line each, with the reason.

End with one line: how many findings each pass had, and how many held up.

## 4. Fix what the engineer picks

Each bug fix gets a test that fails without it: undo the fix once and see it fail. An improvement keeps the existing tests passing, unchanged. A fix that changes behaviour on a live path gets a verify check and is marked for a new verify run. Run the checks the fixes touch, then the full build, test and lint once, and paste the output.

Then tell the engineer to run `/sdlc-walkthrough HEAD` here to walk the fixes.

## 5. Save the report

Write `.verify/<ticket key>-crosscheck.md`: the date, the model, the base and snapshot, the report from step 3, and what was fixed. Add a Build log line to the plan. Commit and push the worknotes repo (`${CLAUDE_SKILL_DIR}/../sdlc-setup/scripts/worknotes-push.sh "<message>"`).

The "held up" findings show what the first model keeps missing. `/sdlc-learn` can turn them into skill or notes edits later.

## Done when

- Both passes ran, or the one that didn't is reported as "not run".
- Every finding is confirmed, unsure, disputed or dropped with a reason.
- The fixes the engineer picked are in, with tests, and the full checks pass.
- The report is saved and the worknotes repo is pushed.

**Next:** the engineer commits and pushes the fixes. If the PR description is now out of date, `/sdlc-pr <ticket key>` updates it. If behaviour changed, `/sdlc-verify <ticket key>` again.
