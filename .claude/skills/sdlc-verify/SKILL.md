---
name: sdlc-verify
description: Check a ticket's branch in a lower environment - access, what is deployed, a deploy when the engineer asks (plan first), the test data, then each check in the ticket's checks file at the service's own entry point - and write the results. Use after the PR is pushed, in a new session; run again after a redeploy or when test data arrives.
disable-model-invocation: true
argument-hint: "<ticket key> [environment]"
allowed-tools:
  - Bash(${CLAUDE_SKILL_DIR}/scripts/creds-check.sh *)
  - Bash(${CLAUDE_SKILL_DIR}/../sdlc-setup/scripts/worknotes-push.sh *)
---

# Verify: does it work where it runs

Input: $ARGUMENTS

Tests prove the code against fakes. This step checks what really runs in a lower environment. It tests this repo's part, from the service's own entry point down. Whoever owns the whole flow (QA) tests it end to end.

## Rules

- **Run the checks file, not your memory.** Read each check's "Expect" before you run it, and compare. A result you didn't predict from the file is a finding, even if it looks fine.
- **Read only, apart from a deploy and test data the engineer asks for.** Never change config, routing or other teams' systems, even when your role allows it. Say what needs changing and who owns it. Test data (mocks, stubs) only when the engineer asks and its owner agrees (step 4).
- **Deploy only through the repo's pipeline, and only when the engineer asks.** Plan first, read the plan, then apply (step 3).
- **Say what you stop or cancel.** A cancelled run shows as a failure to others. Tell the engineer at once, with the reason.
- **Credentials:** short-lived and read-only where possible, in a scratch file outside any repo. **Lower environments:** the engineer pastes the export lines into the chat (they are temporary and the environment is a test one). Write them to the file at once (`chmod 600`, strip Windows line endings with `tr -d '\r'`), and never print or repeat them. **Production:** don't take them in the chat; ask the engineer to copy the export lines and type `! (umask 077; pbpaste | tr -d '\r' > <path>)` themselves (copying the command from the chat replaces the exports in the clipboard). Right after, run `${CLAUDE_SKILL_DIR}/scripts/creds-check.sh <path>`: it counts the `export AWS_` lines, checks only the engineer can read the file, and makes one identity call, printing only the account and role. If fresh credentials come back expired, the portal reused the session, so ask for a new sign-in. If a permission check blocks the script, ask the engineer to run it with `!`. Source the file in each command; never print or copy its values. For lower environments, keep the file and reuse it until the credentials expire; ask again only when a command fails on expiry. For production, delete it when done.
- **Don't touch another session's checkout.** If the repo has a different branch checked out, do any git work in a separate worktree, and remove it when done.
- **Web consoles** (a mock service, a dashboard): the engineer signs in in the browser tab; never type a password. A password pasted in the chat: don't use it, and tell the engineer the owner should change it.
- **Commands on shared machines** (a bastion, a jump host) only on the engineer's go-ahead, even read-only ones.
- **Problems outside the ticket** (found while checking): find the root cause first. If the fix is small, low-risk and in this repo, fix it on this branch, marked "was already there" in the PR. Don't leave it for a later ticket. If it's big, risky, in shared code other repos use, or another team's: draft a short ticket, with what you saw and how to repeat it.
- **Plain, short English.** Start every report with 3 to 5 lines: what passed, what failed, what's waiting and on whom.

## 0. Read

The repo's `.verify/VERIFY.md`, the ticket's checks file `.verify/<ticket key>-*.md`, the plan with its Build log, and the intent. If `VERIFY.md` is missing or still the empty template, draft it from the repo and ask the engineer for what only they know; mark the rest "to confirm".

## 1. Access

Do this first: every later step needs it. Which computer, which environment, which account and role (from `VERIFY.md`; ask only what it doesn't say). If there's no working credentials file, ask for one now (see Rules), and meanwhile do only what needs no access (reading files, the pipeline's runs). Run one read-only command that shows the account, and confirm it is the environment you meant. Then one real read this ticket needs (for example, list the gateway's APIs): sign-in passes even where a network rule denies everything else. If the read is denied, ask about the network (VPN or similar) before asking for new credentials. When credentials expire, ask for new ones the same way.

## 2. What is deployed

Two checks, both needed:
1. **The pipeline:** find the commit the last successful deploy ran, from any branch, and check whether it contains this branch's head (`git merge-base --is-ancestor <head> <deployed commit>`). If the PR is merged, check its merge commit instead (from the PR), since a squash merge leaves the branch's own commits out. The code may have arrived through another branch or a merge.
2. **The environment itself:** the pipeline's record isn't proof. In the cloud, check each resource this ticket adds or changes: it exists, it was last updated after that deploy finished (not during it), and routes and config point where the ticket says. A mismatch means someone deployed since, or the deploy didn't finish: stop and show it.

If the deployed commit holds other tickets' code too, see what of it touches this ticket's path (a shared validator, config) and check that part still works.

Never redeploy code that is already there.
- Who deployed last, from which branch and commit. A shared environment may hold someone else's work.
- Has the base branch moved since this branch left it? Say what the new commits touch.

## 3. Deploy (only when the engineer asks)

0. The environment holds one branch at a time. To keep another ticket's work there, deploy a branch that contains it, usually this branch after bringing in the base. Deploying the base drops any ticket not merged into it yet. Say which tickets each choice keeps and drops.
1. If the base moved, ask whether to bring it in first. Merge it, run the checks the merge touches, and push (this updates the PR).
2. Tell the engineer in one line whose deploy this replaces and what it removes (another ticket's work in the same environment). That's information, not a reason to stop: in a shared test environment, whoever needs it next deploys over it. Draft a heads-up for the team only if `VERIFY.md` asks for one.
3. Lower environment: plan and apply in one run, if the pipeline can (it stops if the plan fails), unless `VERIFY.md` says otherwise. Upper environment: run a plan only first. Either way, read the plan: every add, change and destroy should be explained by this branch, or by removing the last deploy's work. List anything else apart: it may be drift in the environment (something changed outside the code). Show it, and check it again after the apply.
4. **Before the apply,** save the answers the "unchanged" checks compare against (for example, the same call on a path this branch shouldn't change), so they compare with a real before.
5. Apply. Then check the resources from step 2 again.
6. If the deploy removed another ticket's work, add a line to that ticket's checks file and Build log: "not deployed in <environment> since <time>, replaced by <ticket>". Do it even if another session works on that ticket: it's one line, and that session needs it.

## 4. Test data

Every check depends on data: mocks, stubs, test customers. Before running checks, send the exact calls this code makes to the mock or test system, read only, and note what comes back. Before asking anyone for a test id, look in the logs of earlier successful calls. Mark each check "ready" or "waiting on: <data>, <owner>". If you can't add the data yourself, draft what is needed (the request to match and the response) for whoever owns it.

When a call isn't matched, read the mock's non-match report, and try the call in the shape the stub expects: that shows whether the code or the stub is wrong.

**Changing test data** (only when the engineer asks and the data's owner agrees): add new stubs, one new id per case, so nobody else's tests change. Change an existing stub only to make it match the spec. Call each stub straight after, with the exact request the code sends. Write what you added or changed in the checks file and in `VERIFY.md`'s test data list, and save the stubs as an import file next to the checks file, so they can be put back.

- **Stubs before the deploy:** add a new case's stubs before deploying the fix, then call it on the old build through the caller. That is the real "before": it shows the bug where QA saw it. Then deploy and call it again. Finish every "before" call before the deploy starts: a call made while it runs may hit either build, so it proves nothing.
- **Pasting into a web console:** paste into the visible editor in the dialog (a page may hold hidden ones), read it back and compare before Import or Save. Wrong editor: reload without saving and check the stub is unchanged.

## 5. Run the checks

- Run the checks for the plan's "Least sure about" items first.
- Call the service at its own entry point, the closest to real you can get from here. Prefer a call through the gateway or front door (for example, a test-invoke from the cloud CLI) over calling the function directly; say what the call skips (for example, the network path).
- **Also through the caller,** if the service that calls ours (often another team's) can be called in the test environment: run the main checks through it too. It shows what the end user really gets, for example how it reads our errors. Calling only our own entry point can't catch that. Write down how in the repo's notes.
- For each check: what you ran, what you expected, what you saw, and the log lines that prove it (never paste secrets, tokens or personal data).
- On an unexpected result, follow the request through the logs before saying why. Don't guess.
- When someone reports an error from further up the flow, take its trace or request id and follow it through each service's logs, from the first to this one. Save the chain once in the repo's notes, so the next session doesn't trace it again.

## 6. Write it down

- **Results** in the checks file: date, environment, commit, and per check: passed, failed, or not run with the reason.
- **What wasn't tested,** and what each part waits on and who owns it. Include what isn't this repo's but blocks the full flow (routing, upstream config, test data).
- **The checks file:** if a check or its command is wrong, fix it directly and add a Build log line. Add cases you found during the run (for example, one call succeeds and the next fails) as new checks, with their results.
- **`VERIFY.md`:** add what you learned (a better way to call the service, a gotcha, what a role can't do, new test data) and list each addition in the report, so the engineer can take any out. Before changing or deleting what is already there, ask. Mark something "confirmed" only if you ran it in this session, and write the exact command that worked, never one from a summary or an earlier chat.
- Add a line to the plan's Build log. Commit and push the worknotes repo (`${CLAUDE_SKILL_DIR}/../sdlc-setup/scripts/worknotes-push.sh "<message>"`).

## 7. Report

The 3 to 5 lines, then failures first, each with the check, what you saw and the likely cause. If a failure is in the code: a small fix can be made here when the engineer says so (run the repo's checks, add a check for it to the checks file, commit and push only when they say so, then plan, apply and go on from step 5). A bigger one goes back to the build session. After any redeploy, run every check again on the new commit, not only the ones the fix touches. When the checks pass, offer to update the PR's testing and change lines (`/sdlc-pr`). Draft messages for owners of what's blocking (2 to 4 short sentences, or a few short bullets if the engineer asks, written as the engineer); post nothing without approval. Leave out ids and details the reader doesn't know, such as test ids you made up; say what they are for instead.

## Done when

- Every check has a result on the commit that is deployed now, or "not run" with what it waits on. The full flow through other teams' services is QA's: it isn't a check, and the checks file doesn't list it.
- What wasn't tested is listed, with owners.
- The results are in the checks file and the worknotes repo is pushed.
