# Our AI-native SDLC (draft)

Work in progress, built while reading Anthropic's [AI-native SDLC Playbook](https://academy.claude.com/courses/ai-native-sdlc-playbook/introduction) (all 14 lessons). The course's own flow is summarised in [ai-native-sdlc-playbook.md](ai-native-sdlc-playbook.md). This file is how it could work for us. What is left is to answer the open questions and agree the rollout.

**Words used here**
- **The agent** means Copilot CLI, which is what we have. Claude Code works the same way, and some features below are named in both.
- **intent, spec, plan** are Markdown files per ticket. Features get an intent and a plan. Only big tasks also get a separate spec. See the table below.
- The course calls its first stage "Plan", and that stage produces the **intent**. Our `plan.md` is something else: the implementation plan made before the build.

Many ideas below come from Matt Pocock's [skills](https://github.com/mattpocock/skills). See [matt-skills-notes.md](matt-skills-notes.md) for what we took and why. More come from Lauren Tan's [pstack](https://github.com/cursor/plugins/tree/main/pstack), see [pstack-notes.md](pstack-notes.md).

**Intent, spec and plan**

| File | Answers | Written from | Example (BILL-123) |
|---|---|---|---|
| **Intent** | **Why**, and what is wanted | The ticket and the grilling: the user's or business's view | Customers copy invoices by hand. They want a "Download CSV" button. |
| **Spec** (big tasks only) | **What** we will build, decided | The intent plus our rules (security, UX) | `GET /invoices/export`, these columns, at most 10,000 rows, no tax IDs, no Excel file. |
| **Plan** | **What we build** (when there is no spec), then **how and where** in our code | The intent or spec, plus reading the code | Stream from the invoice repository. Task A in `api/` and `core/`, task B in `web/`, then C. |

They are connected in three ways:
- **Same name, different folders:** `.intent/BILL-123-invoice-csv.md`, `.specs/BILL-123-invoice-csv.md`, `.plans/BILL-123-invoice-csv.md`. The Jira key ties them to the ticket.
- **They live in a private worknotes repo, not in the work repo.** The worknotes repo has one folder per work repo. `.intent/`, `.specs/`, `.plans/` and `.verify/` in the work repo are links to that folder, hidden with `.git/info/exclude`. So the files sync between our computers through the worknotes repo, and never go into the work repo or the PR.
- **Each file links to the one before it:** the spec starts with "Intent: …", and the plan with "Spec: …", or "Intent: …" when there is no spec.
- **Changes flow down:** the refresh updates the intent first, then the spec if there is one, then the plan.

## Our starting point

All our work comes from Jira tickets, and the product team will keep writing them as they do today. The change starts when an engineer picks up the ticket. In the course, the person with the idea writes the intent. For us, **the ticket is the first draft, and the engineer and the agent turn it into an intent.**

**Jira stays the source of truth.** It tracks status, assignee and sprint, and the product owner keeps working there. The Markdown files are working copies, with the Jira key in each one and links back from the ticket. (The course offers three options: repo as truth, old tool as truth, or both linked. We use the second, plus links.)

## The flow in one view

1. **Intake:** the agent reads the ticket, interviews the engineer, and writes the intent: the general picture of what is wanted. Most tickets need no questions in Jira; detail questions wait for the plan.
2. **Refresh, then plan:** the agent reads the code and writes what we build and how, split into tasks. Big tasks get a separate spec first, in the same session.
3. **Refresh, then build:** one main session builds the tasks with subagents. The agent checks its own work.
4. **PR:** an AI review and the engineer's own walkthrough first, then one PR, then coworkers review it as today. The agent helps with their comments, CI and conflicts.
5. **Release:** merge the approved PR, deploy to production with a human's approval, and check the AWS logs and metrics.
6. **Back to the start:** problems found in production become new Jira tickets.

Steps 1 to 5 happen on every ticket (Part 1), with the same numbers as the sections below. Three rules apply across the steps: refresh against Jira first, one session per step, and the bug process for bug tickets. The tools behind them are set up once (Part 2).

---

# Part 1: Per ticket

## Before the first ticket: getting to know a new repo

When you are new to a repo, spend one session getting to know it before you start a ticket. The agent only reads. It changes nothing.

1. **Prime.** The agent reads the README, the docs and `git log`, finds the entry points, and follows one request through the code. It writes a one-page summary: what the service does, how a request flows, and the surprises. You check it before going on.
2. **Ticket context.** The agent reads the epic and its tickets (Atlassian MCP) and compares each ticket's status with the code. This shows what is really done, branches that will clash, and where your ticket fits.
3. **Folder by folder.** Ask for two sentences on each folder and file: the code, infrastructure, CI, build scripts. Ask about any tool you don't know.
4. **Check the docs against the code.** Trust the code first, then the README, then other docs. Write down what is out of date.
5. **Save it.** Keep personal notes in `.notes/` in the repo, hidden from git with `.git/info/exclude` (like `.gitignore`, but only on your machine). Add a short personal instruction file that points to the notes, so every later session starts with them. If the repo has no `AGENTS.md` yet, this is a good first draft for one (Part 2).

Problems found here are not fixed now. They go into the notes, and real ones become Jira tickets.

## Auditing an existing repo

A code review checks a diff. An audit checks the whole repo as it is today: code, Terraform, CI workflows, build scripts, tests and docs. Run it read-only: the agent changes no tracked files and makes no commits. Problems it finds become Jira tickets and go through the normal flow.

1. **Tools first.** Run the free, exact tools from one script per repo, writing to a local `audit-out/` folder. One tool per area:
   - Go: golangci-lint with our curated config, govulncheck, tests with `-race -shuffle=on`.
   - Terraform: `fmt` and `validate`, TFLint with the AWS rules, Checkov.
   - GitHub Actions: actionlint, zizmor.
   - Scripts: ShellCheck. Secrets: TruffleHog over the full git history.

   The script does the repeat work for no tokens: about 2.5 minutes for a full run. It keeps going when a tool fails and records each tool's result in one summary file, which the AI audit reads next. A generic version of the script and its configs is in [audit-kit/](audit-kit/README.md).
2. **Then the AI audit,** in a fresh session. Give it the tool results and tell it not to repeat them but to look further. Name Terraform, CI and the scripts in the prompt, or it looks mostly at the code. We tried shadcn's `/improve` skill (`/improve deep`): it only writes fix plans and never edits code.
3. **Verify every finding.** A fresh subagent opens the cited code and marks each one confirmed or rejected. Two AI runs can differ, so nothing is trusted unchecked.
4. **Turn findings into tickets.** Group them by area. Each fix plan becomes a Jira ticket.

**Treat scanners as a risk too.** Pin every tool to a fixed version or checksum, never "latest" (Trivy and KICS were both hacked in 2026). Run them without AWS, GitHub or Terraform tokens, on a throwaway copy of the repo.

**How often:** every PR gets the CI tools and the AI review of the diff (step 4 below). Once a month, a light re-check with the architecture scan (Part 2). Once a quarter, or before a big release, a full audit.

**Why both layers:** in our first run (finacle adapter), the AI found 45 problems the tools missed, such as secrets and customer data in logs and wrong data mapping. 63 of 65 findings were confirmed. The tools found the many small issues. It took about an hour the first time.

## 1. Intake: ticket to intent

**Default:** write an intent for every feature or story, however good or bad the ticket is. The agent does the writing, so it takes minutes. It gives the plan one clean input, and it forces the questions that find gaps before anyone builds.

**Proposed exception (not agreed yet):** skip it for small bugs and chores, like a typo or a one-line config change.

1. Give the agent the ticket through the Jira tool the instruction file names, or paste it in. It reads the description, all comments, the attachments and any linked Confluence page. Attachments (on the ticket, its parent, subtasks, linked tickets and cited pages) are downloaded to a scratch folder outside the repo and read: PDFs and images directly, Excel and Word files by unzipping them. Each one goes in the sources file with what it holds. In DSM-964 the attachment was QA's test cases for each AC. Then every subtask, the parent or epic, and every linked item, and it flags anything odd (a subtask marked "Not Required", a link to an older, similar ticket). Then it searches for what isn't linked: Confluence pages by the ticket keys, the epic name and the main terms (design and mapping pages are often not linked), and Jira tickets that explain a term the ticket doesn't. If one tool can't do it (an attachment, Confluence not logged in), it uses the REST API from the instruction file before asking.
2. **Already built?** The agent searches the code only to check whether the requested behaviour exists, by meaning and not only by the ticket's words, and says where it looked. It does not research how to build it. If it already exists, tell the product owner. If the ticket claims something about the code ("the API already returns X"), the agent checks it in the code.
3. **For a bug,** don't reproduce it yet. Write down the symptom and the evidence from the ticket (error, time, environment, ids). Reproducing it needs environment access, like the verify step, so it happens at the start of the plan.
4. **Scope first, on its own.** If the ticket has subtasks, the first round asks only which ones are the engineer's. The Outcome covers only those. If the engineer is new to the area, the agent offers a short who-calls-whom picture first.
5. **Grilling.** The agent interviews the engineer in short rounds about the problem only: why, for whom, outcome, scope, behaviour and constraints. Each round lists every question it can ask now, numbered, each with its recommended answer. It only asks the engineer for decisions, and never asks what the code, tickets, Confluence or attachments can answer. **Design and detail questions** (which component, field mappings, error formats, what to return in an edge case) are not asked here: they go into "Parked for the plan", one line each, even when someone else must answer them. Questions about another team's area (for example, their UI) go under Constraints as theirs. The aim is the general picture, not every detail. New project terms go into `GLOSSARY.md` straight away. It stops when nothing is left unclear.
6. The agent writes the intent from the ticket and the answers, in business terms: no file paths, line numbers, mechanisms or build details (such as CI), and nothing the plan owns, such as where a request is rejected. The Outcome covers only this ticket: work that belongs to other tickets goes under Constraints as out of scope. It never states as fact something the product owner still has to confirm (for example, what callers send today), and it adds no promises the ticket didn't ask for, such as timings. Those belong in the plan. A short note of what the code already does goes under Problem.
7. **Questions,** as one Jira comment, only if the general picture is still unclear (for example, the ticket contradicts itself). Most tickets need none here. The comment tags the team once at the top (team lead, BA, PO and anyone else always tagged, listed in the instruction file) and isn't split by role: whoever a question is for answers it. Each item has a short title, a line of context, "What I did" (or "What I'll do") and one question. Plain, simple English, written as the engineer ("I", not "we"). Leave out what only confirms we do it the way the repo already does. Tags must be real mentions; a typed @name notifies nobody. The same questions go into the intent's Open questions. The engineer approves the text before it is posted. Plan and review post their questions the same way.
8. Update the intent with the answers. Stop when the problem, outcome, constraints and scope are clear, and the rest are answered or written down as assumptions. One or two rounds is normal. If it takes more, have a short call.
9. Save it as `.intent/<ticket-key>-<short-name>.md`, then commit and push the worknotes repo.

**Model:** run intake on the strongest model (Opus). In our DSM-960 trial with the same prompt, Sonnet broke one or two rules on every run (design questions asked, guessed defaults, an Outcome that went past the ticket), and Opus broke none. It also found more in the code check. Intake runs once per ticket, and mistakes there are expensive later.

**The intent has these parts:** Source (Jira key, the ticket's last-updated time, its subtasks and linked items (which are the engineer's), the Confluence page version, when we last synced, with the time), Problem, Outcome, Affected systems, Constraints, Decisions from comments (only what people wrote on the ticket, with who and when; the engineer's answers go in Open questions as assumptions), From attachments, Parked for the plan (design questions for the plan session), Open questions, and a Changelog.

**Prototype (optional).** When a UI or logic question can't be settled on paper, the agent builds throwaway code that answers it: for UI, a few very different versions on one page. It lives on a throwaway branch, and only the answer goes into the intent, spec or plan.

## Rule for every step: the refresh (keeping in sync with Jira)

The ticket keeps changing after the intent is written: new comments, edits, a changed Confluence page. So **before each step (plan, build, PR)** the agent refreshes the intent **and every file after it** that exists.

1. **Quick check.** Compare the last-updated times of the ticket, its subtasks and linked items, and the Confluence page versions, with the ones stored in the intent. Also look for new subtasks or links. If both are the same, the agent says "no change" and stops. This costs almost nothing.
2. **Compare, don't edit yet.** If something changed, the agent lists every change: description edits, new comments, new or changed attachments, Confluence edits.
3. **Update the intent.** The agent updates it without asking, adds a changelog line, sets the new sync time, and tells the engineer what changed. Any step that learns something new does the same.
4. **Cascade.** The agent shows what must change in the spec, if there is one, then in the plan, and the engineer confirms each.
5. **Code can't be refreshed automatically.** If building has started, the agent lists the parts of the code the change affects. We stop, bring intent, spec and plan up to date, and only then continue.

Prompt to reuse:
> "Re-read BILL-123 and its Confluence page. Compare them with `.intent/BILL-123-invoice-csv.md` (last synced: <time>). List every change since then. Don't edit yet. Then show what must change in the spec and the plan."

**Rules**
- **Jira wins.** If a file and the ticket disagree, the ticket is right.
- **Comments can override the description.** That is why the intent keeps "Decisions from comments", with names and dates.
- **A file that is behind its parent says so** at the top, for example "Stale: intent changed on 3 Oct", until it is refreshed.

## Rule for every step: one session per step

Use a new session for each step: intake, plan, build, review. The review session ends by opening the PR. The saved files carry the state, not the chat. A fresh session has no leftover assumptions, can't use anything that isn't written down, and doesn't suffer from a long, compacted conversation. You can also stop and resume, or hand over to someone else. If a fresh session can't continue from the files alone, the file is missing something, so fix the file.

Every new session starts the same way: "Read the intent (and the spec and plan if they exist), then refresh them against Jira."

**Exceptions**
- **Intake resumes in the same session** when the ticket creator answers days later. **Spec and plan share one session:** the spec needs the code reading, and the plan builds on the spec.
- Small tickets can stay in one session.
- After the plan is approved, you can carry on building in the same session, because it already understands the code.

## Rule for bug tickets: the bug process

1. **One failing command first.** Before any theory, the agent shows one command it has already run that fails on this exact bug: fast, and the same result every time. In order of preference: a failing test locally, then a script against the dev env. **Try, don't block:** if neither works, it confirms the symptom from the production logs (read-only), writes "not reproduced" in the intent, and carries on.
2. **Ranked causes.** The agent lists 3 to 5 possible causes, each with a check that would prove it wrong, and shows them to the engineer before testing them. If two fixes based on the same assumption fail, it writes the assumption down and tests it before a third try.
3. **Fix.** Fix the cause, not the symptom: no null checks or retries that only hide the error. The failing test is committed first, then the fix. Debug logs carry a unique tag so they can be removed with one search. Secrets are hidden in everything the agent shows.
4. **The real cause goes into the PR**, so the next person learns from it. If there is no good place for a regression test, note it for the architecture scan (Part 2).

Step 1 runs at the start of the plan (step 2), with the same environment access as the verify step (`.verify/VERIFY.md`). Steps 2–4 run in the plan and the build (step 3), and for production findings (step 6).

## 2. Plan: what we build, and how in our code

This is the first time the agent reads the code in depth. The intent (or spec) says what is wanted. The plan says what we build, unless there is a spec, and how, in our codebase.

**Who reads the code, and why**

| Step | Reads code? | Why |
|---|---|---|
| Intake | Lightly | Only checks whether the feature already exists and whether the ticket's claims about the code are true. |
| Plan | **Yes, this is the analysis** | Decides *where* the change goes and *how*: which files, what to reuse, how similar code is written, what could break. The result goes into the plan. |
| Build | Yes, in detail | Reads the files the plan names closely enough to write the code. It doesn't decide where things go. |

**A separate spec, for big tasks only.** Most tickets don't need one: the plan starts with a "What we build" part instead (point 2 below). The engineer decides, using this guide: the change spans several services, needs a security or privacy review, or takes more than a few days. It is decided at the start of the plan, because the evidence comes from the code. The agent gives no "big or small" verdict and does not estimate days. Its answers stay in the chat. It answers each of the three questions with evidence from the ticket and the code (which services, which review, which dependencies), and the engineer decides. They can ask a tech lead. For a big task, before the detailed plan and in the same session:
1. Ask the agent for a spec for our codebase, following our skills (security, UX, compliance). Until we have skills, it follows the instruction file and the existing code.
2. Concerns the agent flags go to the policy owners, such as security or privacy, before anyone builds.
3. Save it as `.specs/<ticket-key>-<short-name>.md`, then commit and push the worknotes repo.

The spec, or the plan's "What we build" part, has: decisions, rules, what we will not do, open questions, and a **Testing** section. The Testing section says which behaviour we test, at which points (for example, one integration test through the endpoint), and which existing tests to copy. The product owner doesn't read it. The engineer checks it, and coworkers see it in the PR.

1. Start the agent in plan mode, where it can read code but not change it, and give it the intent. For a big task, the spec comes first (above). The intent's "Parked for the plan" list is the first set of questions to answer.
2. **No spec?** The plan starts with a "What we build" part: decisions, what we will not do, and the Testing section (see above). The "How and where" part comes below it.
3. Ask hard questions: where does the change belong, what can we reuse, how is similar code written today, what could break? For "what could break", the agent lists who calls or uses what we change, beyond the files in the diff. It also searches the repo docs (README, architecture docs, runbooks, endpoint tables) for lists that name what we add or change, and puts their updates into a task. Use our design words (module, interface, seam, deep or shallow; see Part 2) so plans and reviews talk the same way. Serious problems the agent finds while reading code but outside the ticket, such as a secret written to the logs, become their own ticket at once; they don't wait for this one to ship.
4. Split the work into **tasks**, with the files each task touches.
   - **Prefactor first:** if the code is awkward for the change, task 0 makes it easy, with no change in behaviour and the tests still passing. Remove dead code before adding new code.
   - **Sketch first** for a new module: types and function signatures with empty bodies, in the plan or as task 0. If the build shows the sketch is wrong, change the sketch, not only the code.
   - **How to split** is the engineer's choice per ticket. Thin end-to-end slices (for example, endpoint to button) when tasks run one after another. Split by layer (`api/`, `web/`) when we want parallel subagents, because they touch different files.
   - **Tasks are code only.** Deploying and checking in an environment is the verify step, not a task.
   - **A ticket ask with no pattern in the repo** (for example, "integration tests" where the repo has none): the plan says how it reads it and adds it to Open points for the engineer to confirm.
   - **Each task** can be checked on its own, fits in one session, and has a "Blocked by" line naming tasks or a person's answer ("Blocked by: A", "Blocked by: product owner's ids"), or "Blocked by: nothing". Too big for one session means split it.
5. Repeat until someone who never saw the chat could build from the plan alone.
5a. **Check the plan before saving.** First, against the intent: every place the plan decides something differently is listed, quoting both, and the engineer decides. Then up to three fresh read-only subagents read only the plan, the intent and the repo: one retells the plan in its own words (a wrong retelling is a finding), one lists every choice left to the builder and every file or function the plan wrongly says exists, and one looks for existing code that already does it. This tests "could build from the plan alone" instead of hoping. (From Google's Elephant-Goldfish Model: the session that knows everything writes, fresh ones with no chat history check.)
6. **Write the checks for the verify step,** in `.verify/<ticket-key>-<short-name>.md`, and link it from the plan. If the repo's `.verify/VERIFY.md` is still the empty template, fill it in first (see PR step 7). The planner knows what the change does and what can be seen from outside. Each check says what to do and what to expect, which environment can test it, and what it needs: test data, an id, credentials, or a person's answer. Chase the needs while the code is built, not after the deploy. The plan's "done when" list stays the short, business-level view.
7. Save the plan as `.plans/<ticket-key>-<short-name>.md`, with a Sources list (pages and versions, tickets, attachments, specs, mocks) and a Status that names any task waiting on an answer, for example "ready to build (Task 2 waits on <person>'s answer)". Then commit and push the worknotes repo.

**Look before you ask.** Before any question for someone else, the plan checks the code, tickets, attachments, test mocks and Confluence. One linked page is not enough: it reads the pages around it (parent and siblings) and searches the space by the feature's terms. In DSM-964 the first draft had five questions; after a second look at the sibling pages and the mock, three were left. Older pages often hold rules the newer ones dropped (the co-borrower rule was only on an older page). Questions that are left go to whoever can answer them, plain and short, posted only after the engineer approves. Bugs found in someone else's work (for example, a branch we build on) become a short note the engineer sends, not a question.

**Design first, while waiting on the product owner.** The plan doesn't have to wait for every answer. Open questions are usually values (ids, error codes) that drop into any design. So start the plan session early and do only the design:
1. First, draw how callers reach us today: who calls, through what, and who picks our address. Check it with the product owner or the caller's team, because a fact from outside the repo can remove options. (In DSM-960 a short call showed the caller already picks our URL per bank, which made a simpler design possible.)
2. In plan mode, the agent takes each "Parked for the plan" question and gives 2 or 3 options, the trade-offs, and a recommendation, based on the code.
3. Product owner answers it depends on are written as assumptions. If an answer could change the design, it says so.
4. If an answer could change the overall design, it writes the plan file with only a **Design** part and "Status: draft, waiting on answers". If the answers only touch one isolated part (for example, one mapper), it writes the full plan on assumptions and marks those tasks "Blocked by: <person>'s answer".
5. The team reviews the design early, above all one-way doors.
6. When the answers arrive, refresh the intent, check the design still holds, then finish the plan (steps 2 to 6). Use a new session, or the same one if it still has room: it already knows the code.

**Plan mode writes nothing until you accept.** In plan mode the agent keeps its draft in its own plans folder, not in the repo. To get the plan file written, accept the plan when the agent asks. Rejecting it to read it first leaves nothing written.

**Looking in AWS.** All our services run on AWS, so the plan (and a bug hunt) sometimes needs facts from the real account: a gateway setting, a parameter, a log. The agent never guesses how to get in. Before its first AWS command, it asks the engineer which way this repo uses, unless the instruction file already says:
- **Local AWS CLI:** for accounts we can reach from our laptops. The agent runs read-only commands itself.
- **Script for the engineer:** for accounts reachable only from a locked-down desktop, such as AWS WorkSpaces. The agent writes a short read-only bash script, the engineer runs it there and pastes the output back.

The way in can also depend on **which computer the engineer is on today** (for example, a work laptop on the company network, or a private computer that reaches the network through a remote desktop). So the agent asks that too, and picks the local CLI or the script.

Either way the commands are read-only, and secrets are hidden in what comes back. Record the answer in the repo's instruction file (for example, "AWS: script for the engineer, run from AWS WorkSpaces"), so the agent asks only once per repo.

If the plan shows the spec was wrong, update the spec too. Small changes are approved by the engineer. Risky ones go to a tech lead.

## 3. Build: one main session, tasks to subagents

One main session reads the plan and hands out the tasks (proposed). It works through every task to the end without stopping for review; the engineer reviews all the diffs once, at the end, starting with the high-risk tasks.

- **Independent tasks** go to subagents that run in parallel, each in its own git worktree, a separate checkout on its own branch, so edits can't collide. In Claude Code this is `isolation: worktree`. In Copilot CLI, `/fleet` runs subagents and `/worktree` makes worktrees. We still need to check whether Copilot can give each subagent its own worktree.
- **Start a task as soon as its blockers are done,** not in fixed rounds.
- **Give subagents pointers, not copies:** the paths to the intent, spec, plan and earlier commits.
- **One shared rules file for all subagents.** The main session writes it once (paths, git rules, test rules, "never push or deploy", the report format) and every subagent prompt points to it plus a few task notes. Prompts stay short and agents stay consistent.
- **Models (our choice for now):** the main session runs on the strongest model (Opus) for planning, merging and reviewing. Task subagents use the built-in general-purpose subagent, and we tell it the model in the prompt, for example: "Build tasks A and B in parallel, each with a general-purpose subagent on Sonnet, each in its own worktree. Then merge and build task C." **Exception:** a task the plan marks as high risk (for example, a change on the live path of an existing customer) runs on Opus too. In our DSM-960 trial, Sonnet broke a rule or two on every run and Opus broke none, and a missed rule costs most there. Check the model with `/tasks`. If Claude forgets the model, set `CLAUDE_CODE_SUBAGENT_MODEL=sonnet` as the default, or later move to a custom subagent with `model: sonnet`.
- **Stacked branches and the worknotes links:** built-in worktree isolation fails when `.claude` is a link (as in our worknotes setup), and by default starts from `main`. So the main session makes the worktrees itself: `git worktree add -b <ticket>-task-N <path> <ticket>-build`. Each subagent prompt starts with "Your worktree: <path>. Work only there." Worktrees also lack the linked files (intent, plan, glossary), so prompts give their full paths.
- **Dependent tasks** run as subagents one after another in the normal checkout, so each sees the earlier result. Don't use worktrees for them: a subagent's worktree branches from the default branch, not from your current work (in Claude Code, unless `worktree.baseRef` is set to `"head"`).
- **Helper subagents** look and report but don't build. Research into the code belongs in the plan. A researcher (built-in Explore, read-only) is only needed during the build if the plan missed something. A verifier runs **after** a task or the merge, starts the app and compares it with the plan. When the app can run locally, use the bundled `/verify` skill for this (you start it yourself; it builds and drives the app, not the tests). With built-in subagents, "don't change files" is only an instruction. A custom verifier with only read and run tools would enforce it.
- **The agent checks its own work.** While building it runs the cheap checks often: the type check and the one test file it is working on. At the end it runs the full build, test and lint once, and pastes the output. A failing test means it fixes the code, never the test. For a bug, it follows the bug process. For UI work, it compares a screenshot with the design mock, usually in two or three rounds. "Done" means checked on the real thing (run it, read the value), not "it compiles" or a subagent's own summary.
- **Repeated edits get a script.** For the same change across many files, the agent writes a script or codemod and runs it, instead of editing each file by hand. The script goes in the PR, so a reviewer can rerun it.
- **Small choices don't wait.** On small choices that are easy to undo, the agent decides and carries on, and adds one line to a "Build log" at the end of the plan: what, why. The engineer corrects it later. It still stops for anything the plan doesn't cover or that is hard to undo.
- **Test rules:**
  - Test only at the points in the Testing section.
  - Write one failing test, then just enough code to pass it, then the next test. Not all tests first.
  - Test behaviour through the public interface. Don't test private methods or check the database directly.
  - Expected values are known values, like `15`, not worked out the same way the code does it.
  - Mock only external systems (external APIs, time, sometimes the database). Never mock our own code.
- **Each subagent commits** its work on its own task branch, with the Jira key in the commit message. Before it reports done, it merges the latest build branch into its own branch, so conflicts show up early. It doesn't edit the plan: it reports its Build-log lines, and the main session, the only writer of the plan and the build branch, copies them in.
- **The main session merges** the task branches into a local build branch (for example `<ticket>-build`, made from the feature branch) and runs the full suite on the combined result. At the end it brings the whole result onto the feature branch as **uncommitted changes** (`git merge --squash`), so the engineer reviews one diff on the feature branch and commits it. The build branch stays as a backup until then.
- **Watch out:** a worktree holds only files git tracks. Tests that need untracked files (fixtures, a local database, secrets) can skip without saying so and still pass. Run those in the main checkout.
- **Tools that clash in parallel:** some tools refuse to run twice at once (for example golangci-lint). The main session runs them one at a time, or retries.
- **A check that already fails before the build** is checked against the base commit. If it failed there too, the agent logs it and leaves it; fixing it is another ticket.
- **Remove the task worktrees** when the build is done.
- **Comments are one line at most.** Every comment the agent adds is a single line, never a block of several lines. If it needs more, the code or a name should say it instead.
- **Tool leftovers:** some checks create files (`terraform init` makes a lock file and a `.terraform` folder). The agent removes what the tool made, and ends with `git status` showing only the files it meant to change.
- **Checks the engineer must run** (a cloud plan, a check that needs a clean tree): the report says exactly how, the command or the CI workflow and its inputs, read from the repo's CI files.
- **Clean up before the PR.** The agent removes AI leftovers from the diff: comments that repeat the code, needless defensive checks, style that doesn't match the file. No change in behaviour. The engineer commits after the review, in order if useful: prefactor, tests, then the change.
- **The engineer commits and pushes,** never the agent. The build is done when the result is on the feature branch, the full suite passes, and the engineer has reviewed the diff, committed and pushed. Then a new session runs the review (step 4), which ends with the PR.
- **The engineer reviews the actual diffs,** not only the subagents' summaries.
- **Start with two or three parallel subagents.** Add more only while you can still review the results well. Review is the limit, not the tools.
- **If the build finds the plan was wrong** (a file isn't where the plan says, or the change belongs somewhere else), the agent updates the plan first, notes it in the Build log, then continues. Otherwise the plan and the code drift apart, and the reviewer can't trust the plan. It stops only when it can't continue without the engineer, or the change would break what existing users see.
- **Needs a fact from AWS?** The agent follows "Looking in AWS" (step 2), notes it in the Build log, and carries on with the other tasks.
- **Large or long tasks** that need back-and-forth get their own session in a worktree, so the engineer can steer them.

## 4. PR: one PR per ticket

Today our PRs are reviewed by coworkers, and that stays. We add an **optional AI review before them**, so coworkers get a cleaner PR and can focus on intent and risk.

**Sessions:** the review runs in a **new session** (session 4): a reviewer that didn't write the code isn't biased toward it. The same session then hosts the engineer's walkthrough, and opens the PR after the engineer commits.

**Find the base first.** A stacked branch doesn't start from main. The review and the walkthrough diff from where this branch left its base (`git merge-base HEAD <base>`), so new commits on the base don't show up as changes. If the base has moved on, pull it in before the walkthrough.

1. Refresh once more, because the reviewer will compare the PR with the intent.
2. After the engineer's review and commit (step 6), open one PR from the feature branch as a **draft**, with the Jira key in the title, for example "BILL-123: invoice CSV export". The PR contains the code. Its description gives a short summary of the intent, the plan's decisions and the Testing section, because the files themselves stay in the worknotes repo. So the reviewer still sees what was asked, what was decided, and what was built.
3. **The PR description** has three parts:
   - **Summary:** the smallest picture that shows the change, such as a call tree, a file tree or a small diff.
   - **Evidence:** before and after, such as a screenshot or the test output.
   - **Merge danger:** can we roll it back easily (a "two-way door") or not (a "one-way door"), and what it could affect.
4. Link the PR to the ticket.
5. **AI review, by fresh reviewers.** It can run on the staged diff before the engineer's own review, so the engineer reviews cleaner code. Three parts, so one can't hide another:
   - **Bugs:** `/code-review high --max-findings all` in Claude Code (a skill can start it, and `/security-review`, itself; other tools use a reviewer subagent). It reviews the branch plus uncommitted changes, in its own subagent with a fresh context, and follows `CLAUDE.md` (which points to `CODING_STANDARDS.md`). Ask it to fix the findings you agree with; fixes land as unstaged changes, apart from the staged build.
   - **Security:** `/security-review`, above all when the change touches secrets, certificates or auth. It diffs against the default branch, so on a stacked branch keep only findings in files the ticket changed.
   - **Spec vs code,** in a new session, because neither command checks it: "Check the staged changes against the plan and the intent. Report only what is missing, what was built but not asked for, and anything that breaks a constraint. Quote file:line. Don't change any files."

   **The report** is in groups: fix now; needs an answer (questions drafted for the person who can answer); plan or verify text that is wrong (fixed without asking, with a Build log line); outside the ticket; dropped, with a reason. It starts with 3 to 5 lines: what was done, what's left, what the engineer must decide.

   **Before any question for someone else,** the agent checks the specs, pages, code and mocks, and reads the ticket's comments. In DSM-964 the review first drafted six questions; four were already asked on the ticket, and the docs answered most of the rest. Never ask again what is already asked.

   **Rules for the reviewers:**
   - Each finding gives a concrete failing case (input or state → wrong result). A finding without one is dropped or marked "unsure".
   - When the agent fixes "by best guess", it decides each finding and gives a reason for every one it doesn't fix.
   - A check that compares against git's index (for example `make verify-generated`) can fail while the fixes are unstaged. The agent proves the real property another way, and doesn't stage the fixes just to make it pass.

   For big tasks or a one-way door, add a second, different model too, for example `/code-review ultra` (a deeper multi-agent review in the cloud, billed) or Copilot's review on GitHub. Different models miss different things.
6. **The engineer's own review,** in the same session as the AI review: the engineer is the reviewer now, and that session already knows every finding, fix and reason (start a new one only if its context is nearly full, and point it to the Build log).
   - Run it with the walkthrough skill (`/sdlc-walkthrough <base>`): one file at a time, the agent waits for "next". Open each file in the IDE while the agent explains it in 2–3 plain sentences, read from the diff, not from memory: for a new file, what it copies; for a changed one, before and now; for a deleted one, where its job went.
   - Go in data-flow order (config, wiring, logic, infrastructure, API docs), so the design shows before the detail. Spend the most time on high-risk tasks.
   - Ask "why?" wherever the intent isn't clear from the code, and "did you check X?" to force a real check.
   - Ask what should have changed but didn't: generated code, docs, CI, rollout order. A walkthrough of the diff can't show what's missing.
   - Short explanations drop caveats. For each trade-off the build kept, read its entry in the Build log.
   - Decide what the AI review left open. The agent changes only what you ask for, and stages it when you say so. If a fix changes behaviour after the walkthrough (a new call, for example), walk those files again.
   - **Before you present a large PR to a coworker, walk it once more in the same session,** as a second review pass. Explaining each file forces a check that the code does what the description says:
     - Go in the order of GitHub's file view, one package or file at a time, from the real diff against the base (`git diff <base> HEAD -- <path>`).
     - Group files with the same mechanical change and explain one. Give each "Before" and "Now" in plain English, 2–3 sentences, one for a move or rename. Spend longer on the risky or surprising part.
     - Fix the project's terms once at the top (for example, "data holder" is the bank, "backend" is the core banking system) and keep them.
     - Check rename and move claims against git (`git diff -M`, grep for callers).
     - Read the infrastructure the same way, including changes from other people's PRs. A missing Terraform `moved` block would have destroyed and recreated a live API.
     - Turn the reader's questions into follow-ups. Naming questions lead to renames, and "why not X" questions expose design choices made silently.
     - End with a status block: what was tested, what is blocked and on whom, and what must happen before prod. Post it on the ticket.
   - Then commit the build and the fixes you keep, push, and open or update the draft PR. The engineer commits, never the agent.
   - **Tell the ticket.** The summary skill (`/sdlc-summary <ticket> <base>`) drafts a comment: one sentence on what the change does, one or two per file or group, what the tests run against, what is still open and on whom, and the PR link. Best run once the PR exists.

   **Posts for others** (Jira comments, chat messages), in every step: 2 to 4 short sentences, plain English, written as the engineer ("I found", not "we"), with no recommendation unless the engineer asks. Nothing is posted before the engineer approves the text.
7. **Deploy to a lower environment and verify, in a new session** (`/sdlc-verify <ticket>`). A fresh session reads the intent, the plan, the Build log, `.verify/VERIFY.md` and the ticket's checks file, and checks what really runs. It changes nothing in the environment except a deploy the engineer asks for.
   - **Deploy through our pipeline, only when the engineer asks.** First check who deployed last and from which branch, because a shared environment may hold someone else's work. Bring in the base branch if it moved. Run a plan only, read it (every change should come from this branch), then apply. Tell the person whose deploy was replaced. If another session has the repo checked out, do the git work in a separate worktree.
   - **To have several tickets in one environment, deploy a branch that has them all.** Usually that's the feature branch after bringing in the base. Deploying the base drops every ticket not merged into it yet. In the DSM-903 run, deploying `release/bmw-pilot` would have dropped DSM-903, so the merged feature branch went out and carried both.
   - **A deploy can remove another ticket's work.** The environment runs one branch at a time. The agent says in one line what the deploy removes and goes ahead: a shared test environment is there to be used, and whoever needs it next deploys over it. It writes "not deployed since <time>, replaced by <ticket>" in the other ticket's checks file and Build log. In the DSM-903 run, its deploy removed DSM-964's Lambda.
   - **Plan lines the branch doesn't explain may be drift.** List them apart and check them after the apply. In the DSM-903 run, the gateway's error responses had been reset outside the code.
   - **Save a "before" first.** For checks that something didn't change, save the answer before the apply and compare after.
   - **Test our part, at our entry point.** The dev check calls the service at its own front door (for example, a gateway test-invoke from the cloud CLI, which skips only the network path) and checks everything from there down. The whole flow through other teams' services is QA's end-to-end test. Write down what isn't ours but blocks it (routing, upstream config, test data) and who owns it. If the service that calls ours can be called in the test environment, run the main checks through it too. In DSM-1012 every check passed at our front door, but QA still got the wrong error: the calling service couldn't read our error body. One test-invoke on the caller's gateway showed it.
   - **Run the checks file, not memory.** Read each check's expected result before running it. In the DSM-964 run, the agent guessed a 404 from memory and got a 500, which the checks file had predicted.
   - **Try the test data first.** Send the exact calls the code makes to the mock, read only. That shows in a minute which checks can pass. In the DSM-964 run, the plan had listed the missing stubs a week earlier, but nobody chased them. So each need now gets an owner and stays in the plan's Open points until it arrives.
   - **"Confirmed" means run in this session.** `VERIFY.md` gets the exact command that worked, never one copied from a summary or an earlier chat. In the DSM-964 run, a test-invoke command copied from a summary was missing three headers the gateway requires, and the next verify run caught it.
   - **Problems outside the ticket** found while checking: find the root cause, then fix it on this branch if it's small, low-risk and in this repo (marked "was already there" in the PR). Don't leave small ones for a later ticket that may never come. Big, risky, shared or another team's: a draft ticket. In the DSM-903 run, a gateway bug (every swagger change reset the error responses) was fixed in one Terraform file on the same PR, deployed and checked, with no new ticket or branch.
   - **After any redeploy, run every check again** on the new commit, not only the ones the fix touches. Then update the PR's testing line.
   - **Test data can be changed when the engineer asks and its owner agrees.** Add new stubs with one new id per case, so nobody else's tests change. Change an existing stub only to make it match the spec. Call each one straight after, and write what changed in the checks file and `VERIFY.md`. In the DSM-903 run, the stub matched the headers as query parameters. The mock's non-match report and one call in each shape showed the stub was wrong, not the code.
   - **Web consoles:** the engineer signs in in the browser; the agent never types a password. A password pasted in the chat isn't used, and its owner should change it.
   - **Add the cases you find** during the run to the checks file, with their results.
   - **Done when** every check has passed. The full flow is QA's and isn't in the checks file at all; what it needs goes in the plan's Open points. Then the PR can be marked ready.
   - **Look for test ids in the logs** of earlier successful calls before asking someone for one.
   - **When someone reports an error from further up,** take its trace id and follow it through each service's logs. Save the call chain once in the repo's notes.
   - **`.verify/VERIFY.md`, one per repo:** how to test this repo after a deploy. It holds the environment URLs and how to sign in, how to call the service (example requests, test data), how to read logs and metrics (with the repo's AWS access rule), the standard smoke tests, and known gotchas. It says where credentials come from and never holds them. It is created once per repo: the setup skill adds the link and an empty template, and the plan phase of the first ticket fills in what the agent can read from the repo (how to run it, the endpoints, the log groups) and asks the engineer for what only they know (environments, accounts and roles, the login for each computer). Anything unconfirmed is marked "to confirm". The verify session adds what it learns from real runs and lists each addition in its report, so the engineer can take any out. It asks before changing or deleting what is already there. Later tickets read it and don't ask again. If the plan phase was skipped, the first verify session drafts it.
   - **`.verify/<ticket-key>-<short-name>.md`, one per ticket:** the checks, written in the plan phase (step 2, point 6) and updated by the build if what can be checked changed. The verify session adds the results: what was run, what was seen, in which environment. Anything not verified is marked, with the reason. The PR summary links to the results.
   - **The agent needs a working AWS CLI to verify, so settle access first.** Ask: which computer you're on today, which account and role, and who gives you test credentials if you have none. Then one of:
     - **Local CLI:** you sign in and give the agent a working session. Depending on the repo, that is a login tool that sets up profiles (for example `saml2aws`), or the access portal: pick the account and role, copy the three `export` lines into the terminal. Non-production and production can need different logins and accounts, so check which one this check needs.
     - **Remote desktop:** from a computer that can't reach AWS, the agent gives you read-only commands to paste into the remote desktop, and you paste the output back.
     - Credentials are short-lived. When they expire, get new ones, and each role is a separate sign-in.
   - **Also ask before the first check:** how the branch gets deployed (the pipeline, and which account runs it) and which environment to use. Put all the answers in `VERIFY.md`: the environments, the account groups, the role for each kind of check, and the login method for each computer. The next ticket then doesn't ask again.
   - **Know which environments can test this change.** Some can't (for example, a backend that only exists in one of them). Write it in `VERIFY.md`, marked "confirmed" or "assumed".
   - **Credentials:** use short-lived, read-only ones. The agent keeps them in a scratch file outside any repo or note. For lower (test) environments the engineer pastes the export lines into the chat: they are temporary, so there is no real risk. The agent writes them to the file at once, strips Windows line endings, and never repeats them. For production, don't paste: copy the export lines, then type (don't copy) `! (umask 077; pbpaste | tr -d '\r' > <file>)`. The agent checks the file holds three `export AWS_` lines without printing it. In lower environments the agent keeps the file until the credentials expire, so the engineer doesn't paste them again for every check; in production it deletes it when done.
   - **Say what the role can't do** (for example, run commands on a bastion) in `VERIFY.md`, so the next session doesn't try again. Say at once when you cancel a run: others see it as a failure.
   - **Say what was not tested.** Each time, list what the checks couldn't reach (for example a private API, a real backend, or test data that doesn't exist yet) and what each one is waiting for.
   - If it finds a problem, go back to the build session to fix it, then redeploy.
8. **Optional: ask Copilot to review the PR on GitHub,** by adding Copilot as a reviewer on the PR page, if our organisation has it turned on.
9. Mark the PR ready, move the ticket to "In review", and coworkers review it as today. The agent that wrote the code can never approve it.
10. **Follow through until it can merge.** Resume session 4, or start a new one. The agent summarises the coworkers' comments, fixes failing CI checks and merge conflicts, and makes the simple requested changes, then pushes. The engineer answers the rest and resolves the threads. Each fix is a new commit, so reviewers see what changed.
    - **After a review-driven refactor, sweep once for the same pattern elsewhere.** Don't widen the PR with what the sweep finds. Write it to a refactor backlog note in the worknotes repo (linked from `CLAUDE.md`, with a one-line pointer in the ticket's Build log), because these items outlive the ticket:
      - A header: when it was postponed, what triggered the sweep, and the one idea the items share.
      - **Worth doing,** ranked. Each item says what it is today, what to change, the risk and the best timing.
      - **Checked, not worth it now,** each with a one-line reason, so a later session doesn't repeat the sweep.

**Two failed tries, then start fresh.** If the same fix fails twice in a session, stop and start again with a better brief, not a third patch. Before reporting a root cause, the agent argues against it and checks that. The plan lists what it is least sure about, and review and verify check those first. (From Addy Osmani, "Your coding agents made you a manager", Nov 2026.)

**Retro, when something went wrong** (`/sdlc-learn` does it). If the build or review hit problems, the agent looks back over the session and suggests changes to our setup, not the code. A mistake a tool could catch becomes a check. Prefer, in this order: a type or code structure that makes the mistake impossible, then a lint rule or hook whose message says the fix, then a test. A judgement call goes into `CODING_STANDARDS.md`. Show that a new check fails on the real past mistake. The engineer picks what to apply.

## 5. Release: merge, deploy, check (session 5)

A new session, after coworkers approve the PR. It reads the intent, spec and plan, so it knows what changed and what "working" means. Our services run on AWS.

1. **Merge the approved PR.** The agent merges it, for example with `gh pr merge`. Branch protection makes sure the approvals are there. It can't merge an unapproved PR.
2. **Deploy through our pipeline, not by hand.** The merge, or a pipeline run the agent starts, deploys to production. The agent never deploys with its own AWS credentials. A human approves the production deploy: the engineer or a release manager, depending on our process. A hook blocks any production deploy command that lacks that approval. If the PR says "one-way door", a named approver signs off and the log check below runs longer.
3. **Check the logs and metrics, read-only.** The agent uses a read-only AWS role, with short-lived credentials, to read CloudWatch: errors in the service logs since the deploy, the 5xx rate and latency compared with before the deploy, and the new endpoint's own log lines. It can use the AWS CLI (for example `aws logs tail` or a Logs Insights query) or an AWS MCP server.
4. **Smoke test.** If we have a safe test account in production, the agent calls the new feature once and checks the result against the plan's "Done when".
5. **Report.** The agent posts a short summary to the Jira ticket: what was deployed, what it checked, and what it saw. If everything is fine, the ticket moves to "Done".
6. **If something looks wrong,** the agent reports it and proposes a rollback. A human decides. The rollback runs through the pipeline's rollback step, not by hand.

**Guardrails:** the agent's AWS access is read-only. Hooks and permissions deny any AWS command that changes something (deploy, delete, update). Everything the agent reads and reports is logged to the engineer's session.

## 6. Back to the start

When a metric in production goes out of its normal range, the agent diagnoses it (read-only), following the bug process, and writes its finding. The finding becomes a new Jira ticket, linked to the old one, and the flow starts again at step 1.

**Count the misses, not only the output.** Next to speed (PR cycle time, tickets done), count what came back: QA rounds per ticket, reverts, and fixes after merge. More agent output with more QA rounds is not a win. DSM-903 went back to QA three times; that's the number to bring down.

---

# Part 2: One-time setup

Done once by tech leads and the platform team, then kept up to date.

## The instruction file (AGENTS.md)

One file at the root of each repo that tells the agent how the project works. The agent reads it at the start of every session. Both Copilot CLI and Claude Code read `AGENTS.md`, so we use that name (proposed).

1. Ask the agent to write a first draft from the codebase.
2. Cut it to what a new teammate needs on day one: **commands** (build, test, lint, with what success looks like), a few **rules** that matter, and **pointers** to other files: `GLOSSARY.md`, `CODING_STANDARDS.md`, and our design words.
3. Add the rule: "Run the build, tests and lint before reporting a task complete, and paste the output. If a test fails, fix the code, not the test." Also add how the agent reaches AWS for this repo: local AWS CLI, or a script the engineer runs (see "Looking in AWS" in step 2).
4. Keep it short. Every line is loaded in every session and costs tokens each turn. Details go in other files, behind a pointer that says when to read them.
5. Commit it at the repo root. Code owners review changes to it like any code.
6. When the agent makes the same mistake twice, run a retro (step 4). A mistake a tool could catch becomes a check. Only what the agent can't look up itself goes into this file.
7. On a new model, re-check the rules: try a few tickets without each old correction, and delete the ones the model no longer needs. Short files and skills are followed better.

**Writing rules** for this file and for every skill: say what to do, not what not to do, because a ban puts the idea in the agent's head. Delete lines that don't change what the agent does. Don't copy facts the agent can look up (scripts, config). Give each step a clear "done when".

**Design words.** A short linked doc with five words and one-line meanings, used in plans and reviews: **module** (anything with an interface and code behind it), **interface** (everything a caller must know to use it), **seam** (where the interface sits, and where tests go), **deep** (a lot of behaviour behind a small interface), **shallow** (an interface almost as complex as the code behind it).

**Old (brownfield) repos.** Don't try to document everything. Start from the draft and add lines only when the agent makes a real mistake. Add the "don't touch" rules early: frozen packages, code owned by another team, odd patterns that are there on purpose. The engineer who knows the code must review the draft. In a big repo, keep a short root file and add a small file in each folder that has its own rules. Copilot CLI reads instruction files from the repo root down to the working folder.

**How we know it works:** the agent repeats fewer mistakes, and new people merge their first PR sooner.

## Glossary

**`GLOSSARY.md`**, one per repo. Like the intent and plan, it lives in the worknotes repo and is linked into the work repo's root, hidden with `.git/info/exclude`. Each project term gets one or two sentences that say what it is, plus an "Avoid" list of other words for the same thing. Example: **Invoice**: a request for payment sent to a customer after delivery. _Avoid_: bill, payment request. General programming words don't belong in it.
- It grows from the intake grilling: the agent adds a term when it is settled, and the engineer confirms it in the session.
- No big upfront effort. The first sessions in a repo are slower, until the main terms are in.
- Shared words make intents, plans and code names shorter and consistent, and the agent spends fewer tokens.

## Check commands

Each repo needs one command each for build, test and lint, that fails when something is wrong, such as `make test`. If it takes several commands today, wrap them. List them in the instruction file. Give the linter a curated config of bug-finding linters: golangci-lint with no config runs only 5 linters, and "all" gives thousands of style issues. On the finacle repo the curated config also cut the run from 6.5 minutes to 5 seconds. For UI work, the agent needs a browser or screenshot tool through MCP.

**How we know it works:** more agent-written changes pass CI the first time, and review time per PR goes down.

## Skills for company rules

A skill is a folder with a `SKILL.md` file. It teaches the agent one company rule, such as our API security standard, and loads when the task matches. Use a skill for rules that must be applied the same way every time. Use the instruction file for general project facts.

1. Pick one rule that isn't applied consistently today, with a named owner and a written source.
2. An engineer writes the skill from the owner's document, with the agent's help. The `description` says when it triggers. The body lists the rules and says what to run or report at the end.
3. Put it in `.github/skills/<name>/` so it ships with the repo. Copilot CLI also reads `.claude/skills/`, `.agents/skills/` and `~/.copilot/skills/`. To share across repos, use a plugin.
4. Test it by asking for the task in several different ways, and check that it loads each time.
5. When the policy changes, update the skill. The policy owner signs off before it is merged.

**A skill is advice, not a guarantee.** It makes a violation rare. For a rule that must always hold, add a hook or a check on the PR.

**How we know it works:** review findings about that policy fall towards zero. If they don't, the skill isn't triggering, or it no longer matches the policy.

**Our own flow skills (drafts, tried on DSM-964 and DSM-903).** One skill per step, started by the engineer with `/<name> <ticket>`. Each is self-contained: it doesn't need this document. They live in `.claude/skills/` in this repo for now and will move to their own repo, installable for Claude Code, Cursor and Copilot.
- `sdlc-setup`, once per repo: worknotes links and exclude lines, the `.verify/VERIFY.md` template, and an instruction file with the check commands and the exact Jira and Confluence commands (with the REST fallback for attachments and search).
- `sdlc-onboard`: teaches a repo you didn't write. `full` gives a one-screen map and a tour of each flow at function level, with 2–3 teach-back questions per flow; `<ticket>` tours only the code that ticket touches. It saves `REPO-MAP.md` in worknotes with the commit it was read at, and intake and plan start from it. Run it yourself; it isn't part of setup.
- `sdlc-brief`: sums up a ticket in plain English (`/sdlc-brief <ticket> [question]`): what needs to be done, why, what's already there, what's unclear, and a rough size. Read only: it writes and posts nothing. Use it to understand a ticket before deciding to start it with `sdlc-intake`.
- `sdlc-learn`: learns from a finished session (`/sdlc-learn [last | <session>]`), the idea of Agentic Context Engineering (ACE, ICLR 2026): a reflector reads how the run went, a curator turns each lesson into a small edit. It reads the session's transcript, finds the engineer's corrections, retries, things done by hand and misses (QA rounds, reverts), and proposes one-item edits with evidence: to a skill if the lesson holds for any repo, else to the repo's instruction file or notes, marked `(seen in <ticket>)`. Nothing changes until the engineer approves. It never rewrites a file, because rewrites shrink notes into vague summaries (ACE calls it context collapse). `/sdlc-learn tidy <file>` merges duplicates and flags items proved wrong or unused.
- `sdlc-catchup`: catches up on a ticket you already built (`/sdlc-catchup <ticket> [since <date>]`): what's new since you last looked (comments, attachments such as QA's test sheets, new page versions, new spec files in shared folders, coworkers' commits), checked point by point against the code, with the proposed changes, open points and the other tickets the news affects. It saves the summary and a "last checked" marker in the notes, and never changes code or posts. Built from a day when new specs and a QA comment on DSM-908 changed six done tickets.
- `sdlc-crosscheck`: a second opinion from a model of another family (`/sdlc-crosscheck <ticket> [model <name>]`), run by hand after `/sdlc-ticket`. It runs the Grok Build (Cursor) CLI headless and read only, in a throwaway worktree snapshot of the branch: one pass for bugs and gaps against the plan, one for simpler and faster code. Claude then proves each finding, marks the ones the first review had dropped as "disputed", fixes what the engineer picks, and saves `.verify/<ticket>-crosscheck.md`. The findings that hold up show what the first model keeps missing, for `/sdlc-learn`. Check first that the company allows sending its code to that tool.
- `sdlc-research`: finds the related docs and tickets once (the pages around the linked ones, a search of the same spaces, exact keys across the site) and saves them to a sources file next to the intent. Intake runs it; later steps read the file and only check page versions. Run it yourself before there's a ticket, or for a new lead.
- `sdlc-intake`, `sdlc-plan`, `sdlc-build`: steps 1 to 3. Before any question for someone else, every time: look for the answer in specs, sources, code and mocks; check the case really happens; check the answer would change the code. Otherwise drop it.
- `sdlc-review`: the AI review, the engineer's review and the draft PR (step 4).
- `sdlc-walkthrough`: one file at a time in data-flow order, for your own review, before showing a PR, or for a coworker's PR. On a second pass, `/sdlc-walkthrough HEAD` walks only the new changes. `/sdlc-walkthrough 124 today author:<name>` walks what a coworker pushed: first one line per commit (flagging reverts and changes with no reason), then the combined diff, then what's now out of date (the PR description, the ticket, QA's notes).
- `sdlc-pr-review`: a coworker's PR (`/sdlc-pr-review <PR>`), or their commits on your PR (`/sdlc-pr-review 124 <name>'s commits from today`). It checks the PR against their ticket and the repo's notes, runs fresh reviewers, proves every finding (on real data, not the PR's test data), then asks how to deliver: review comments with tested suggestions, a fix commit pushed to their branch with a short PR comment, or a PR into their branch. It works in a worktree of its own, never your checkout, and posts only after you approve the exact text. Pair it with `sdlc-walkthrough <PR>` to understand the diff first.
- `sdlc-qa`: a short note for QA when the PR is ready: the cases the engineer tested (where, and the result) and the mock stubs added for the ticket, so QA can check them again in the full flow. It names the branch deployed in that environment, as a fact, without telling QA how to check it. Taken only from the checks file's latest Results and the saved stubs.
- `sdlc-qa-fix`: when QA sends a ticket back (`/sdlc-qa-fix <parent> [<bug subtask> ...]`, one or more subtasks). It reads QA's feedback and attachments, finds QA's call in the logs, reproduces it where QA saw it (through the caller, not only our entry point), finds the root cause, fixes it on the open PR or a new branch, verifies before and after, and drafts the reply to QA: one or two sentences, no retest steps. It also looks for the same bug in the code next to it: in DSM-1032 (500 instead of 422 for bad FIS customer data) it found and fixed the same fault in accounts, balances and account detail. Built from the DSM-1012 debug session.
- `sdlc-board`: all open tickets in the repo at a glance, read only. For each ticket worktree: PR, next flow step, whether the last deploy holds it, unpushed work, what the plan waits on; then the files more than one open branch changes. Run it at the start of the day and before a deploy that may replace someone's work.
- `sdlc-summary`: a short ticket comment on what changed. It is the only skill that posts on the ticket at the end; review and walkthrough keep their status in the Build log.
- `sdlc-pr`: opens the draft PR, or updates an open one: short, one sentence per change, real blockers only, no AI attribution.
- `sdlc-verify`: step 7. Checks access and what's deployed, deploys when asked (plan first), tries the test data, runs each check at the service's entry point, and writes the results and what wasn't tested.
- `sdlc-ticket`: the whole flow for one normal-size ticket in one session, on its own: intake, plan, build, review, draft PR and verify, each step in a subagent (Opus for intake, plan and review; Sonnet for build and verify, with high-risk tasks and unclear failures back on Opus; Haiku for research searches). The rules for every step are in one short file each subagent reads, so it doesn't load the whole flow. To save time and tokens: no Jira refresh after intake, reports back of about 300 words, the verify prep (access, what's deployed, test data) runs alongside the build, and the question check runs once, at the end. It asks once at the start (base branch, worktree, what it may do alone, credentials, and that the mock's web console is reachable if stubs are allowed), then investigates instead of asking, writes each unknown down as an assumption, and posts nothing. The end report is short: what blocks the merge (if anything), the changes, the questions as one draft comment with the assumption behind each, one verify line, and the next step; the full report goes in the plan's Build log. Work the engineer asks for after the end report (stubs, reruns, PR edits) goes to a fresh Sonnet subagent, because the main session's long context makes every call there expensive. Review's plan-vs-code reviewer runs on Sonnet too. The engineer's walkthrough comes after, in a new session. The steps that are always the same are scripts next to the skills, allowed in their frontmatter so they run without prompts: the ticket's status (which steps are done), the worktree with the worknotes links, downloading every attachment (ticket, parent, epic, subtasks, links, pages) and turning Excel, Word and PowerPoint into text, the AWS credentials check (no values printed), and the worknotes push (this repo's folder only, pull first).
- Later: follow-through, release, a router ("ask our SDLC"), a bug diagnosis skill, and a scheduled review of existing code to find old bugs.

What the first run taught us went into the skills: scope first, look before you ask, keep the intent current without asking, short posts in the engineer's voice, and exact steps for anything the engineer must run.

What the second run taught us:
- **Read everything linked.** Intake reads the epic even when it sits above the parent story, and opens every link in descriptions and comments, not only linked pages.
- **Right branch first.** Plan shows the checked-out branch and asks if it's the one you'll build on, because it reads the code that is checked out.
- **Fix small things here.** A small, low-risk problem that was already there, in or next to the code the ticket changes, is fixed in the ticket. Only big, shared or other-team problems get a new ticket.
- **Prove a finding.** For a claim about what reaches the caller or the logs, follow the call to where that output is built. Each fix gets a test that fails without the fix. (A review claimed an error reached the caller; it didn't, and the walkthrough caught it.)
- **One clean diff.** Build never stages anything, and its report ends with the next steps in order: review, commit and push, then deploy and verify.
- **Fewer prompts.** Plan says whether to build in the same session or a new one, and summary posts on the ticket you name.

## Build hooks (hard stops)

A hook is a script that runs before or after the agent acts, and can allow or block the action. During the build they run on every edit and command, so keep them fast and limited to the changed files.

- Block edits to test files during a fix.
- Block edits to protected paths: generated code, frozen packages.
- Run the formatter and linter after edits.
- Remove secrets from diffs.

Full test suites belong at commit or PR time. Hooks that need a human approval belong in the release setup below.

## Custom agents and permissions

Turn jobs we repeat into custom agents (Claude Code calls them subagents): a small file with a name, when to use it, the tools it may use, and its instructions. Commit them so the whole team uses the same ones.

**First one: a verifier.** It starts the app, tries the changed behaviour plus two neighbouring flows, and reports what it ran, what it saw, and where it differs from the plan. It fixes nothing. Its tools are limited to running commands and reading files. pstack's `create-verification-skill` can write a first draft for a repo: how to start the app, use each feature, and capture evidence.

**Permissions:** pre-approve the commands we consider safe (git, build, test, lint), so parallel subagents don't stop the main session with a prompt for each one. Hooks and permission settings in the repo apply to every session. What each session does is logged to the engineer who ran it.

## Evals for our agent setup

An eval is a test for the agent setup, not for the product code. It checks that the agent still does a good job after we change the instruction file, a skill or a hook.

1. Collect 20 to 50 real tasks from recent work, each with the result we accept.
2. Turn each into an eval: the prompt, plus how to judge it (tests pass, lint clean, behaviour unchanged, policy followed).
3. Run the suite in CI without a person present, nightly and on any change to the instruction file, skills or hooks.
4. Block the change if the pass rate drops.
5. After every production incident, add an eval for it.

**How we know it works:** more regressions are caught in CI than found after release.

## AI review of PRs

Our PRs are reviewed by coworkers. The AI review is an optional extra before them (see step 4).

1. Agree the review prompt for the self-review session, so everyone checks the same things. It gives two separate reports: **Standards** (our rules and common code smells) and **Spec** (missing, not asked for, looks wrong).
2. Check whether Copilot code review on GitHub is turned on for our organisation.
3. Later: a `CODING_STANDARDS.md` at the repo root, read only by the reviewer, so `AGENTS.md` stays short. It says what counts as **Important** (breaks behaviour, leaks data, breaks a policy), what is only a **nit** (style, naming), and what to skip (generated files, anything CI already checks). It starts small and grows when the same review finding shows up twice. Both the self-review and an automated review in CI can use it.
4. When the same mistake shows up twice in review, by the AI or a coworker, run a retro: a mistake a tool could catch becomes a check, and a judgement call goes into `CODING_STANDARDS.md`.
5. **Measure the reviewer's noise.** Sort each AI finding by what the author did with it: fixed, wrong, intentional, or didn't matter. If "wrong" grows, tune the review skill or `CODING_STANDARDS.md`.
6. **Risk sets the human review, not the author.** Each PR says its risk: low (docs, tests, additive changes behind a flag), medium (one approval), high (two approvals: live paths users depend on, security, money, shared code, CI). An agent's approval never counts as a person's, and whoever prompted the change owns it.
7. **An approval covers one commit.** Turn on "dismiss stale approvals" in branch protection, so a new commit needs a fresh approval.
8. **Fewer rounds.** The review fixes every place with the same bug at once, never repeats a finding already answered, and after three rounds asks to rethink the approach instead.

9. **Dropping a finding needs proof.** "Wrong" needs a `file:line` or a doc a reader can check; "it was meant that way" isn't proof. If the proof is outside the repo (a team habit, a meeting), the engineer decides. A reviewer that fails or returns nothing is "not run", never "no findings". A fixed finding that comes back in the same place means the fix failed.

Ideas 5 to 8 come from Anthropic's post on how they review code with AI, and idea 9 from Google's Elephant-Goldfish Model.

**How we know it works:** coworkers find fewer basic problems, and review rounds per PR go down.

## Architecture scan

Once a month, a tech lead runs a read-only scan of each repo. It looks first at the code that changed most, finds shallow modules that make changes hard, and writes an HTML report with a before and after picture for each candidate. Nothing in the repo changes. The tech lead picks candidates, and each one becomes a Jira ticket that goes through the normal flow. It uses the glossary. Bug fixes that found no good place for a regression test feed into it.

**How we know it works:** fewer bug fixes without a regression test, and changes in the scanned areas get smaller.

## Release gates and locked-down settings

1. Engineering leadership, with change management and compliance, writes down the approvals that must stay: change sign-off, release authorization, edits to protected paths.
2. The platform engineer turns each into a hook. Example: block any production deploy unless a named release authorization is present. Exit code 2 blocks the action, and the message goes back to the agent. The message must say why it stopped and how to get approval.
3. Team hooks live in the repo. Hooks nobody may switch off live in managed settings. In Copilot, org policy hooks and managed settings live in the organisation's `.github-private` repo, and take about an hour to apply.
4. For sensitive repos, lock down the setup: no reading of secrets files, no web fetches, safe commands pre-approved, a sandbox that must be running, network limited to an allowlist, credentials hidden from commands, and only approved hooks, MCP servers and plugins. Each restriction removes some capability, so match it to how sensitive the repo is.

Every allow or block decision is logged with a timestamp. Idea for us (not from the course): the hook could check that the Jira release ticket is approved.

**Manual steps (optional).** For setup only a human can do, such as creating the read-only AWS role or adding CI secrets, the agent can write a small bash script that walks the person through it: it opens each page, asks for each value, writes it to `.env` or GitHub secrets, and asks to confirm before anything that can't be undone. Commit it if the setup repeats.

## Agents in CI/CD

1. Start read-only: the agent triages failed builds, summarises flaky tests and drafts changelogs. Example: when a build fails, it reads the log, says whether the failure looks flaky or real, and writes a three-line summary for the PR.
2. Add write steps behind our gates, such as fixing lint. The agent only writes PRs. It can never push straight to main.
3. Run agent jobs in a sandbox with short-lived, narrow tokens and no production credentials.
4. Give deploy, status and rollback to the agent as MCP tools, limited per environment.
5. Less freedom closer to production: free in dev, limited in staging, and a release manager must approve production.
6. Practise rollback more than anything else. It should be one command the agent runs often in staging.

Each run uses the agent's own identity, so logs separate agent actions from human ones.

**How we know it works:** more pipeline failures are triaged without paging a person, and our DORA metrics improve (deployment frequency, lead time, change failure rate, time to restore).

## The metrics loop

1. Pick one metric with a stable baseline, such as CI test failure rate or the 5xx rate after a deploy.
2. Write a detection script with plain statistics (average and standard deviation over a rolling window), version-controlled and unit-tested. No AI is used for detection.
3. Set response levels in a config file: a small move (1σ) is only logged. A bigger one (2σ) runs the agent read-only to diagnose. A serious one (3σ) lets the agent propose a fix, only as a PR or a pre-approved runbook such as a rollback.
4. Trigger it from a scheduled CI job, a webhook from our monitoring, or cron.
5. The agent diagnoses it with the bug process and writes its finding (the anomaly and evidence, the likely causes, the wanted outcome, affected systems, open questions). It becomes a Jira ticket.
6. A person triages: fix now, schedule, or dismiss. Dismissals tune the levels and cut noise.

**How we know it works:** findings reach the queue quickly, more of them become merged fixes, and repeat incidents fall.

The course also shows an agent on call in Slack (Claude Tag). For us, the GitHub app for Slack is the nearest match, and we need to check what it can do.

---

## Rollout: where to start

Proposed order (not from the course, for discussion). Each phase adds one thing, and humans stay in control of decisions and approvals at every step.

1. **Start now:** a short `AGENTS.md` in each repo, one check command per repo, the hook that blocks test edits during a fix, and the per-ticket flow (no company skills yet): intake with grilling, refresh, plan with a Testing section, build with the test rules, the bug process, and the PR template.
2. **Next:** `GLOSSARY.md`, the first skill, a verifier agent, parallel subagents with worktrees, the two-report AI self-review, PR follow-through, the retro, and evals.
3. **Then:** `CODING_STANDARDS.md`, the monthly architecture scan, agents in CI/CD (read-only first), release gates and locked-down settings.
4. **Last:** the metrics loop, once we have a metrics store and a review gate we trust, and our own flow skills (setup, router, bug diagnosis).

For the Copilot admin setup (managed settings, permissions, sandboxing), see Part 1 of the training, Tab 4 (Administration).

## Open questions

**Review**
- Can a low-risk PR (docs, tests) ever merge with no human approval in our regulated setup, or does every PR keep one?

**Access and tools**
- Is the Atlassian MCP server allowed at work, and can it read attached images and linked Confluence pages?
- Is Copilot code review on GitHub turned on for us, and what is the Copilot CLI command for a code review in a session?
- Can our CI run Copilot CLI without a person, and which model and cloud access is allowed from CI?
- Can Copilot `/fleet` give each subagent its own worktree?
- Which browser or screenshot tool may we use for UI checks?
- Do we use only `AGENTS.md`, or also `.github/copilot-instructions.md`?
- Do skills copied from other agents (such as Matt Pocock's) load properly in Copilot CLI?
- Do we install the pstack plugin for Copilot CLI (`copilot plugin install pstack@pstack-claude`), or only copy its ideas? Its README says `copilot -p` loses plugin skills on 1.0.92.
- Which second model can we use for the second review?
- Does the `/improve` audit skill work in Copilot CLI? Who owns the audit script in each repo?

**Ownership**
- Who owns the agent setup in each repo (instruction file, glossary, skills, hooks, coding standards) and approves changes?
- Who owns company-wide skills, managed settings and policy hooks, and who signs off when a policy changes?
- Who approves a spec for a big task: the engineer, or a tech lead?
- Who confirms a refresh: always the engineer, or the product owner for big changes?
- Who triages findings from the metrics loop?

**Process**
- Which tickets count as small and skip the intent?
- Is the "big task" guide for a separate spec right?
- How do we stop people building from a file marked stale?
- Which approvals in our change process must stay, and who approves each?
- Is the AI self-review optional for everyone, or required for some repos?

**Release on AWS**
- How are production deploys triggered today, and who approves them?
- Can we give the agent a read-only AWS role (CloudWatch logs and metrics only), and is an AWS MCP server allowed?
- Do we have a safe test account in production for a smoke test?

**Readiness and cost**
- Can every repo run build, test and lint with one command each?
- Are our rules written down well enough to become skills?
- Where are our metrics stored, and how often do we practise rollback today?
- What is the budget for daily agent use (parallel subagents multiply token use) and for eval runs?

**First picks:** our first skill, our first 20 evals, our first metric, and the first deploy target for MCP tools.

---

## Example: the whole flow, BILL-123

**The ticket.** "Customers want to download invoices as CSV." The description says customers keep asking for an Excel-friendly export. A support lead commented "credit notes too please", and the product owner commented "nothing older than 2 years". A screenshot shows the Excel layout customers use (Invoice no, Date, Customer, Net, Tax, Total). A Confluence page, "Billing export requirements", says dates are UTC.

**Session 1: intake.** The agent reads the ticket, comments, screenshot and Confluence page, and finds no existing export in the code. Then it grills the engineer:

> **Q1. Drafts:** does "invoice" include draft invoices? ➡️ Recommended: no, only issued ones.
> **Q2. Who can export:** only the customer's own invoices, or also an admin view? ➡️ Recommended: own invoices only.

The engineer answers, and the agent adds **Invoice** ("an issued request for payment; _Avoid_: bill") to `GLOSSARY.md`. It writes `.intent/BILL-123-invoice-csv.md`:

```markdown
# Intent: invoice CSV export (BILL-123)
Source: BILL-123, Jira updated 2 Oct 14:10; Confluence "Billing export requirements" v4; synced 2 Oct 14:30
## Problem
Customers copy invoices by hand into spreadsheets.
## Outcome
A "Download CSV" button on the invoices page.
## Affected systems
Billing service, web app.
## Constraints
Customers see only their own invoices. Dates in UTC (Confluence).
## Decisions from comments
- Product owner, 1 Oct: nothing older than 2 years.
- Support lead, 1 Oct: include credit notes.
## From attachments
- Screenshot: columns Invoice no, Date, Customer, Net, Tax, Total.
## Parked for the plan
- Stream from the invoice repository or build the file in memory?
## Open questions
- Credit notes in the same file or a separate one?
## Changelog
- 2 Oct: first version from the ticket.
```

The agent drafts one question for the ticket creator, "Should credit notes be in the same file?", and posts it after the engineer approves.

The next day the product owner answers "same file is fine". The engineer resumes the same session. The refresh shows the new comment, the engineer confirms, and the intent gets a changelog line.

**Session 2: spec and plan.** The refresh finds no change. The agent answers the three big-task questions from the ticket and the code: one service, a few days, but customer data in a file needs a privacy review. So the engineer decides it is a big task and asks for a separate spec first. The agent writes `.specs/BILL-123-invoice-csv.md`: endpoint `GET /invoices/export`, the columns, a 10,000-row limit, own invoices only, every export logged. The security skill flags that tax IDs are personal data, and the privacy team says to leave them out.

```markdown
# Spec: invoice CSV export (BILL-123)
Intent: .intent/BILL-123-invoice-csv.md
## What we build
- `GET /invoices/export` returns a CSV of the customer's own invoices and credit notes from the last 2 years.
- Columns: Invoice no, Date (UTC), Customer, Net, Tax, Total. Credit notes have negative amounts.
- A "Download CSV" button on the invoices page.
## Rules
- At most 10,000 rows. Every export is logged: who, when, how many rows.
- No tax IDs in the file (privacy team, 3 Oct).
## What we will not do
- No Excel (.xlsx) file, no scheduled exports, nothing older than 2 years.
## Testing
- Test through `GET /invoices/export` with one integration test, like the existing endpoint tests.
- Cases: own invoices only, credit notes negative, the 10,000-row limit, a customer name with a comma.
## Open questions
- None.
```

**Then the plan, in the same session.** Plan mode reads the code, finds the existing `formatDate()` helper, the invoice repository and how existing endpoints are written, and writes `.plans/BILL-123-invoice-csv.md` with three tasks: **A** the endpoint and CSV writer (`api/`, `core/`), **B** the "Download CSV" button (`web/`), and **C** the integration test, which needs A and B. A and B touch different files, so they can run in parallel.

```markdown
# Plan: invoice CSV export (BILL-123)
Spec: .specs/BILL-123-invoice-csv.md
## Approach
Stream the CSV from the existing invoice repository. Reuse `formatDate()` for UTC dates.
Follow the existing endpoints, for example `api/InvoiceController`: gateway auth, errors through `ApiError`, one integration test per endpoint.
## Tasks
- A. Endpoint and CSV writer. Files: `api/InvoiceExportController`, `core/InvoiceCsvWriter`. Blocked by: nothing.
- B. "Download CSV" button. Files: `web/invoices/InvoicesPage`. Blocked by: nothing.
- C. Integration test. Files: `itest/InvoiceExportIT`. Blocked by: A and B.
Run A and B in parallel, then C.
## Risks
- Accounts near 10,000 rows may be slow. Stream the rows, don't build the file in memory.
## Done when
- `make build`, `make test` and `make lint` pass, and the verifier downloads a CSV with the columns from the screenshot.
```

**Session 3: build.** The refresh finds a new comment, "can we add a currency column?". The agent shows that the intent, spec and plan each need one more column. The engineer confirms, and the three files are updated before any code is written. Then:

- The main session gives tasks A and B to two subagents on Sonnet that run in parallel, each in its own worktree.
- In task A the agent writes one test at a time through the CSV writer, using known values. The test for a customer name with a comma fails. The agent fixes the code, and a hook stops it from editing the test instead.
- Each subagent merges the latest feature branch into its own, then commits on its own task branch. The main session merges A and B into the feature branch. Task C then runs in the normal checkout: the integration test is written, and the full suite (`make build`, `make test`, `make lint`) runs on the combined result.
- **Then verify.** A verifier subagent runs the app, downloads a CSV, checks the columns against the screenshot and tries a customer with a comma in the name. It reports what works and what doesn't, and changes no files. The main session decides what to fix.
- The engineer reviews the diffs of each task, not only the subagents' summaries, and pushes the feature branch.
- **Last step of session 3: open the PR.** One last refresh finds no change. The engineer opens "BILL-123: invoice CSV export" as a draft PR with the intent, spec, plan and code, and links it to the ticket. The PR body shows a small call tree of the new endpoint, the test output before and after, and "Merge danger: two-way door, only the invoices page and one new endpoint". The task worktrees are removed.

**Session 4: AI self-review (optional).** A fresh session runs the code review. The Standards report finds only a vague function name. The Spec report finds that the export query has no row limit, although the spec says 10,000. The agent fixes it in this session and pushes. Then the engineer adds Copilot as a reviewer on the PR page, and it only finds a naming nit. The engineer marks the PR ready and moves the ticket to "In review".

**Coworker review.** A coworker reviews the PR as today. Because the basic problems were already fixed, the review is about intent and risk. They leave two comments: rename a variable, and "why not reuse the PDF export's query?". The engineer resumes session 4. The agent renames the variable and fixes a lint check that failed after a rebase. The engineer answers the question, and the coworker approves.

**Session 5: release.** A new session reads the intent, spec and plan. The agent merges the approved PR. The pipeline deploys to dev and staging, then waits: the engineer approves the production deploy, and it goes out. With a read-only AWS role, the agent reads CloudWatch for 30 minutes after the deploy: no new errors in the billing service logs, the 5xx rate and latency are the same as before, and the log shows the first real exports (largest one 2,400 rows, 1.1 seconds). It posts this summary to BILL-123 and the ticket moves to "Done". The team adds an eval for the new export task.

**Back to the start.** A week later the 5xx rate on the billing service goes above its normal range. The detection script runs the agent read-only, following the bug process. A script against the dev env with a large test account reproduces the slow export. It finds timeouts for customers with more than 10,000 invoices, and its finding becomes BILL-140, linked to BILL-123: "export in the background and email a link". The flow starts again at intake.
