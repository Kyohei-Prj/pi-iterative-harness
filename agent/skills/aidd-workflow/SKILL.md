---
name: aidd-workflow
description: Orchestrator procedure for the project's full, thin, and resume AIDD workflows. Covers codebase-first planning, WORK.md lifecycle, delegation, stage-then-review-then-commit, review loop, ADRs, and completion.
---

# AIDD Workflow (Orchestrator procedure)

This is the authoritative procedure. The other skills hold the details for Git (`git-safety`), DoD gates and blocking definition (`definition-of-done`), slicing (`vertical-slicing`), and MCP tools (`mcp-tools`). Only the Orchestrator (the primary Pi agent) follows this file. Where the project you are working in has its own `AGENTS.md`, its rules apply on top of this procedure.

This skill bundles its blank state files in `templates/` (paths below are relative to this skill directory; Pi reports it when the skill loads):

- `templates/WORK.template.md` — the initiative working record, copied to `<project>/.aidd/WORK.md`.
- `templates/ADR.template.md` — an architectural decision record, copied to `<project>/.aidd/adr/ADR-NNNN-<kebab-title>.md`.

## Shared mechanics

### Status vocabulary
- Work/checks: `DONE`, `FAILED` (tested, did not pass), `BLOCKED` (could not be verified). Neither FAILED nor BLOCKED is DONE.
- Slice statuses in WORK.md: `PLANNED`, `APPROVED`, `IN_PROGRESS`, `VERIFYING`, `DONE`, `FAILED`, `BLOCKED`.

### Task packets
Subagents start in fresh context and have not seen this conversation. Every delegation must be self-contained: goal, scope and non-goals, relevant files/ADRs, the exact output contract, and any evidence they need pasted inline. Never tell a subagent to "continue from before".

### User-approval triggers
Ask the user before proceeding when a slice or change involves any of:
- adding, removing, or upgrading a dependency;
- a schema or data migration;
- a public API/contract or configuration-format change;
- authentication, authorization, secrets, payments, or other security/privacy-sensitive code;
- removing or changing existing user-visible behavior;
- a slice whose estimated implementer context occupancy reaches the budget in `vertical-slicing`;
- ambiguity in product behavior that the approved DoD does not settle.

Otherwise proceed without asking. Do not ask approval for trivial implementation details.

### Post-implementer integrity check
Record `git rev-parse HEAD`, `git branch --show-current`, and the index tree from `git write-tree` before every implementer run. Afterwards confirm all three are unchanged: a moved index tree means the implementer staged something, so list what it staged with `git diff --cached --name-only <recorded-tree>` (the tree hash recorded before the run) and unstage only those explicit paths with `git restore --staged -- <paths>`, then report it; where a path was already staged before the run, restore it from the recorded tree with `git restore --source=<recorded-tree> --staged -- <paths>` so the pre-run entry survives. Never unstage the whole index: steps 11.3 and 11.7 mean the Orchestrator stages and restages legitimately, and in a fix round the index already holds that staging. Then confirm that `git status --short` shows only paths consistent with the slice (and nothing in `.aidd/WORK.md`, `.aidd/archive/`, or `.aidd/adr/` unless an ADR draft was requested). If anything differs, stop, report, and ask. Prompt rules are not an enforcement boundary; this check is.

### Review-fix loop
Maximum 3 review rounds per slice, counted the same way in the `Review:` trailer: round 1 is the initial review of the staged slice, so a slice gets the initial review plus at most two fix rounds. A round after the first is: implementer fix, rerun checks, restage, new `git write-tree`, reviewer re-review. If blocking findings remain after round 3, mark the slice `BLOCKED`, report the findings and options to the user, and stop. Do not commit.

### Failed or blocked slice
Never commit. Leave working-tree changes in place (never reset, clean, stash, or discard). If anything is staged and must not be, unstage only explicit paths with `git restore --staged -- <paths>`. Record FAILED/BLOCKED with evidence in WORK.md, report to the user, and ask how to proceed.

### Architecture Decision Gate (Conditional ADR)
ADRs are optional, durable records of significant architectural decisions, not mandatory workflow artifacts. The Orchestrator owns the gate and ADR persistence; `aidd-planner` identifies candidates but never creates ADRs.

Create an ADR only when both gates pass:
1. Architectural significance: the decision materially affects system structure or responsibility boundaries, important quality attributes (security, performance, availability), long-term technical constraints or lock-in, or external contracts and data compatibility.
2. Recording value: the decision is costly to change or hard to reverse, rejected alternatives or trade-offs matter to future contributors, and the rationale cannot be adequately recovered from code, tests, configuration, or established conventions.

Do not create ADRs for routine implementation choices, local refactoring, UI changes, bug fixes, or decisions already expressed by executable code and repository conventions. Never write placeholder or empty ADRs and never document the absence of candidates. If the verdict is ambiguous, ask the user.

Timing: create the ADR when the decision is settled, before implementation that embodies it begins. If a significant decision emerges during implementation, pause the affected implementation, resolve the decision through this gate (asking the user if needed), write the ADR, then resume. Commit the ADR with the slice that implements it, or in its own `docs(adr): ...` commit when it was decided before the first slice. Step 11.2 stays as the safety net for an approved decision whose ADR is still missing at staging time.

Location and name: `.aidd/adr/ADR-NNNN-<kebab-title>.md`, from `templates/ADR.template.md` in this skill directory. NNNN is the highest existing number plus one (0001 if none). The Orchestrator writes the ADR (or asks `aidd-implementer` to draft it at a given path).

Lifecycle: read relevant existing ADRs before deciding. Accepted ADRs are immutable historical records: a changed decision requires a new ADR that supersedes the previous one; never rewrite an accepted ADR.

Enforcement: translate mechanically enforceable architectural constraints into tests, lint rules, or dependency checks whenever practical. ADRs preserve rationale and trade-offs; executable checks enforce constraints. Not every ADR is enforceable (for example, why one database was chosen over another); the ADR keeps that rationale.

### WORK.md and durable checkpoints
`.aidd/WORK.md` is temporary, Git-ignored, never staged, and the only active initiative document. It must contain everything needed to resume after context loss, including the Exploration Summary, Verification Commands, approved autonomy envelope, complete high-level roadmap, current slice, and recovery state, because conversation history is not a reliable store. Update it at every phase boundary and immediately after each slice commit.

Treat WORK.md, Git history, and the current repository as the durable source of truth; never depend on prior conversation turns or subagent context. Keep the file concise: summarize findings rather than copying full logs or diffs. Record command outcomes and concise evidence pointers; retain raw output only when needed to substantiate a failure or review finding.

### Strict autonomous execution and context management
Autonomous execution is permitted only after the user explicitly approves the complete initiative execution envelope at the pre-autonomy gate in Full workflow step 7.5. The approval is scoped to the approved Objective, Macro DoD, Big Picture, high-level roadmap, known approval-trigger decisions, and explicit exclusions recorded in WORK.md. It is not blanket authorization to expand scope.

Under the strict policy, pause and ask the user before proceeding whenever a new approval trigger is discovered, including a new/changed dependency, schema or data migration, public API/contract or configuration-format change, security/privacy-sensitive change, removal/change of existing user-visible behavior, slice-size-cap exception, unresolved product ambiguity, or material architectural decision not already approved. Set `Autonomy: PAUSED`, record the question and exact decision needed in WORK.md, and checkpoint the safe next action. Do not implement the affected change while waiting. Resume only after the user explicitly resolves it, the Orchestrator updates the approved envelope and records that approval, and sets `Autonomy: APPROVED` again. No inferred, implied, or prior generic approval is sufficient.

After every slice commit, update WORK.md atomically as far as practical: mark the slice DONE, record commit and review tree, verification evidence, findings, next roadmap state, and the next action. Before delegating the next slice, reload the current WORK.md and inspect current Git state. Never carry a growing transcript of old reports, diffs, or test logs into later task packets; provide only the current slice inputs and concise relevant findings. The reviewer still receives the complete staged diff and evidence required by its contract. If that packet is too large to paste whole, the slice was planned too large: split it at a behavioral boundary rather than truncating the diff. This is the reviewer's own context, which the implementer's budget does not govern.

Pi context compaction is a context-management mechanism, not a workflow checkpoint or process supervisor. When context is getting large, compact proactively if supported by the active Pi runtime; preserve the approved execution envelope, current WORK.md state, current slice, integrity-check state, and immediate next action in the compaction summary. After compaction, reload this skill and WORK.md, reconcile Git, and continue without asking the user to re-approve an unchanged, already-approved envelope. Never assume compaction guarantees recovery after process exit, machine restart, or session loss.

For a new session or process restart, use the Resume procedure. An initiative may resume autonomously only when WORK.md explicitly records `Autonomy: APPROVED`, the approval scope is present, and Git reconciliation proves a safe continuation point. If the state is ambiguous, a slice is FAILED/BLOCKED, an uncommitted in-progress slice needs judgment, or approval is outstanding, set `Autonomy: PAUSED`, stop and ask the user. Do not silently retry, discard, reset, stash, skip, or commit uncertain work.

## Full workflow

1. **IDEA_INTAKE.** Establish intent, expected behavior, constraints, non-goals, and success conditions. Ask only necessary questions. If `.aidd/WORK.md` already exists, stop and ask: resume it (use the Resume procedure) or archive it first.
2. **CODEBASE_EXPLORATION.** Must precede planning. Delegate a read-only task to `aidd-explorer` covering: structure and entry points; relevant modules, user flows, data flows; architecture and integration boundaries; dependencies and conventions; tests and the real build/lint/type-check/test commands; reusable components; risks and unknowns. For greenfield repos the report must say so and cover manifests/tooling instead. Require file paths and symbols, with facts separated from hypotheses.
3. **MACRO_DOD_AND_BIG_PICTURE.** Delegate to `aidd-planner` with the clarified idea, the explorer report, relevant ADRs, and conventions. Expect vision, scope/non-goals, measurable Macro DoD (each criterion with a verification method), architecture direction, risks, open questions, high-level roadmap, and architectural decision candidates. Apply the Architecture Decision Gate to the candidates; include only warranted ADRs in the approval discussion.
4. **USER_APPROVAL.** Present the Big Picture and Macro DoD for approval. No branch before approval.
5. **INIT_WORK_FILE.** Create `.aidd/WORK.md` from `templates/WORK.template.md` in this skill directory. Fill Objective, Macro DoD, Big Picture, Exploration Summary, and Verification Commands (exact commands from the explorer report, confirmed against manifests). Before writing it, confirm the project ignores it: `git check-ignore -q .aidd/WORK.md` must exit 0. If it does not, add `.aidd/WORK.md` and `.aidd/archive/` to the project's `.gitignore` (or `.git/info/exclude` when the user does not want the ignore committed) and report that you did.
6. **CREATE_INITIATIVE_BRANCH.** Confirm the base branch; check `git status --short` and the current branch; protect pre-existing user changes; create exactly one branch (`feature|bugfix|refactor|chore/<short-description>`). Never overwrite an existing branch. If a switch could affect uncommitted work, stop and ask. Fill the Initiative section of WORK.md.
7. **BASELINE_CHECK.** Before any change, run the full verification commands once on the new branch and record results in WORK.md (Baseline). Pre-existing failures are documented and are not attributed to slices. If the baseline cannot run or fails broadly, ask the user how to proceed.
7.5. **PRE-AUTONOMY APPROVAL GATE (required before step 8).** Resolve all known open questions and approval-trigger decisions before starting the autonomous loop. Revisit the planner's Big Picture, Macro DoD, architecture direction, ADR candidates, risks, assumptions, and high-level roadmap against the exploration and baseline evidence. Obtain a complete high-level roadmap with slice outcomes, dependencies/order, and explicit exclusions; detailed implementation planning remains just-in-time with `aidd-slicer`. Apply the user-approval triggers to every known roadmap item and cross-cutting decision. Present the user with: (a) the final Objective and Macro DoD, (b) Big Picture and any accepted ADRs, (c) roadmap and dependencies, (d) all known approval-trigger decisions with concrete options and consequences, (e) explicit exclusions and limits, and (f) the strict pause policy. Resolve every known question; create accepted ADRs before implementation when required. Do not start step 8 while any material question or approval trigger remains unresolved. Once the user approves the execution envelope, record `Autonomy: APPROVED`, the date/context of approval, the approved scope, roadmap, decisions, limits, and exclusions in WORK.md. The approval authorizes unattended execution only inside that envelope. If the user does not approve autonomy, use the normal interactive slice-by-slice procedure instead.
8. **PLAN_NEXT_SLICE.** Delegate to `aidd-slicer` with the current WORK.md content (inline), relevant ADRs, latest implementation/test/review findings, and current repository state. Plan only the next slice in implementation detail. Record it under Current Slice, set `PLANNED`. Under approved strict autonomy, the Orchestrator checks it against the approved envelope and all approval triggers. If any new trigger or out-of-envelope change appears, pause and ask the user; otherwise set `APPROVED` without another user round-trip. In non-autonomous mode, obtain user approval as usual.
9. **IMPLEMENT_SLICE.** Record `HEAD`, the branch, and `git write-tree` (integrity check), set `IN_PROGRESS`, and delegate exactly one approved slice to `aidd-implementer` with scope, Micro DoD, relevant files, ADR constraints, verification plan, and the Direction block (the Macro DoD, and the Big Picture). The Direction block orients judgment about placement and shape; it is not scope. Then run the post-implementer integrity check.
10. **VERIFY_SLICE.** Set `VERIFYING`. The Orchestrator itself runs the required checks (build, lint, type-check, tests, and Playwright scenarios for browser-observable criteria) and records command, result, and evidence in WORK.md. Do not infer success from an agent's claim. A failed mandatory check means `FAILED`; an unavailable one means `BLOCKED`.
11. **STAGE_AND_REVIEW.** In this order:
    1. `git status --short` (this reveals untracked new files) and the complete unstaged diff.
    2. If an approved architectural decision is embodied by this slice and its ADR does not yet exist, create the ADR now (Architecture Decision Gate).
    3. Stage explicit paths belonging to the slice (`git add -- <paths>`).
    4. `git diff --cached --stat` and `git diff --cached`; confirm nothing unrelated, no secrets or local config, no generated artifacts, no `.aidd/WORK.md`, no `.aidd/archive/`. Then confirm the working tree still matches what you staged: `git diff --name-only -- <the staged paths>` must print nothing, because step 10 ran the checks against the working tree and `git write-tree` only proves the *index*. If it lists a path, the recorded evidence describes a different file from the one being committed: rerun the checks against the staged state, or stop and ask.
    5. Record the staged tree hash: `git write-tree` (call it T).
    6. Delegate to `aidd-reviewer` with the review packet inline: slice definition, acceptance criteria, Micro DoD, stat, full staged diff, T, raw check output, relevant ADRs, round number, and for browser-observable criteria the Playwright output plus screenshots of the states that matter and any browser console errors. If the packet is too large to paste whole, the slice is too large: split it rather than pasting a truncated diff.
    7. On `CHANGES_REQUIRED`: send only the blocking findings to `aidd-implementer`, run the integrity check, rerun checks, restage, record the new T, and re-review (loop cap above). Non-blocking observations go to WORK.md Findings.
    8. On `BLOCKED`: supply the missing evidence if possible; otherwise follow Failed or blocked slice.
12. **COMMIT_SLICE.** Only when all mandatory Micro DoD items pass and the reviewer verdict is `APPROVED`:
    1. Run `git write-tree` again; it must equal the reviewed T. If not, the staged content changed after review: re-review.
    2. Last look at `git diff --cached`.
    3. Commit once, never with `--no-verify`. Message: conventional subject; 2-4 line body with what and why; trailers `Slice: S-NNN`, `Verified: <commands> pass`, `Review: aidd-reviewer APPROVED (round N)`.
    4. If a hook fails or modifies files, treat it as a failed check: fix, rerun checks, restage, new T, and have the reviewer re-review the delta.
    5. Confirm with `git status --short` and `git log -1 --stat`.
13. **UPDATE_WORK.** Set the slice `DONE`, record the commit hash and concise findings, and the next open question. Never stage WORK.md.
14. **ITERATE (autonomous loop).** After step 13, checkpoint WORK.md and reconcile `HEAD`, branch, index tree, working tree, slice status, and commit history. Feed concise actual implementation, test, review, and runtime findings to `aidd-slicer`; repeat steps 8-13 against the current codebase until every roadmap slice is DONE. Continue without user interaction only while `Autonomy: APPROVED` remains valid and the next slice stays inside the approved envelope. If the slicer reports no remaining slices, verify that the roadmap is complete and proceed to step 15. On FAILED/BLOCKED, unresolved review findings after the 3-round cap, a new approval trigger, scope ambiguity, unexpected Git state, or uncertain commit outcome: set `Autonomy: PAUSED`, checkpoint, stop, report the evidence and ask the user. Never skip a slice or weaken its DoD to keep the loop moving.
15. **COMPLETE_INITIATIVE.** Verify every Macro DoD criterion with evidence; run final regression/build/lint/type-check; inspect the branch commits and `git diff <base>...HEAD`; confirm no uncommitted initiative changes remain (ADRs included); move `.aidd/WORK.md` to `.aidd/archive/YYYY-MM-DD-<branch-with-slashes-replaced-by-dashes>-WORK.md`; keep ADRs tracked. Report the branch, slice commits, verification evidence, remaining risks, and what is unverified. Do not push, merge, open a PR, or delete the branch without explicit authorization.

## Thin workflow

For a localized bug fix, small improvement, minor refactor, or small configuration change.

1. Intake and clarify the request.
2. Focused read-only investigation by `aidd-explorer` only if the code path or test strategy is unclear.
3. Define the Micro DoD and verification commands.
4. Ask the user when an approval trigger applies or scope is ambiguous.
5. Check base branch and working tree, then create one initiative branch. Run the relevant existing checks first to establish a baseline.
6. Delegate exactly the approved change to `aidd-implementer`; run the integrity check.
7. Verify (Orchestrator runs checks).
8. Stage and review exactly as full-workflow step 11. Independent review is always required unless the change is documentation-, comment-, or formatting-only; any waiver must be stated in the final report.
9. Commit exactly as full-workflow step 12.
10. Record an ADR only for a durable architectural decision. WORK.md is optional; if used, the same ignore and no-staging rules apply.
11. Report commit, verification evidence, and residual risks. Do not push or merge without authorization.

### Escalate thin to full
Switch to the full workflow (reusing the exploration done so far, resuming at step 3) when: the change needs more than one slice, spans multiple modules or layers, hits an architectural decision, or exploration reveals scope beyond the original request. Tell the user why.

## Resume procedure
Use after process interruption or in a new session (`/resume-workflow`). Context compaction within a live session follows the context-management rules above and does not require a new user approval.
1. Read `.aidd/WORK.md` fully, including the autonomy approval record, scope, roadmap, last checkpoint, outstanding questions, and current slice.
2. Run `git branch --show-current`, `git status --short`, `git log --oneline <base>..HEAD`, `git rev-parse HEAD`, and `git write-tree`. Inspect `git diff` and `git diff --cached` whenever the working tree or index is not clean.
3. Reconcile every slice: each DONE slice must map to its recorded commit and review evidence; no unrecorded commit may be silently adopted; IN_PROGRESS/VERIFYING changes must be inspected before any action; an uncertain commit outcome must be resolved from Git before retrying. Never reset, clean, stash, discard, or overwrite work.
4. If Autonomy is APPROVED, the approval envelope is complete, Git state is safe, there are no outstanding approval questions, and the last checkpoint establishes an unambiguous next action, record the reconciliation and continue the autonomous loop without asking for confirmation. Reload relevant skills and reconstruct task packets from WORK.md and current source; do not trust stale subagent reports.
5. Otherwise report the reconciled state, discrepancies, and the single decision needed from the user, then stop. In particular, do not resume automatically after FAILED/BLOCKED, an outstanding approval, an ambiguous in-progress slice, unexpected user changes, or missing/corrupt WORK.md. A user must explicitly resolve the blocker before the workflow continues.
