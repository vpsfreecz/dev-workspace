---
name: mandatory-change-review
description: Run independent final review of completed substantive vpsFree.cz deliverables after all intended changes are committed and quick checks pass, before long integration tests. Includes code, schemas, APIs, protocols, configuration, documentation, instructions, tests, deployment and security changes. Routine planning, investigation, findings, session tracking and evidence alone never trigger automatic review. Earlier review requires an explicit user request, is advisory, and does not replace final review; mechanical dependency/generated content remains exempt when it contains no substantive changes, while history consolidation still applies.
---

# Mandatory Change Review

## Purpose

Use this skill for final review after the intended substantive deliverable is
complete, all intended changes are committed and quick local verification has
passed, but before long integration tests are started. Completed substantive
documentation, instructions and configuration deliverables remain in scope,
alongside code, schema, API, protocol, test, deployment and security changes.
The review is advisory, but Blocking and Important findings must be addressed
as described below before continuing.

Routine planning, investigation, findings, design reconciliation, session
tracking (plans/state) and evidence alone never trigger automatic review.
These records provide context for final review. Merely having a reviewer in a
preset creates no assignment. Earlier review requires an explicit user request:
inspect the requested scope and report advisory findings as an early review.
It does not require a completed or committed implementation, does not claim
final readiness, and does not replace final committed-deliverable review.
Apply the final workflow below when the substantive deliverable is ready.

The coordinating agent assigns one independent reviewer the adaptive set of
applicable review lanes. Prefer an eligible retained member whose saved purpose
is `review` in the current session. Select the lowest numeric member index,
breaking ties by address. Legacy `reviewerN` members without a saved purpose
also qualify. Use that member's saved model and reasoning effort exactly; do
not override either setting for review. If no member is
eligible (including a solo session), launch one fresh standalone reviewer using
the lexicographically first review-purpose role in the installed catalog's
default development team and its model and effort. This
fallback does not add a member or change the roster. If no valid installed
catalog policy is available, stop and request direction rather than inventing
a model or accepting self-review. The reviewer performs the review directly
without nested reviewers or subagents.

An eligible retained reviewer is present, ready, independent of the work being
reviewed, and not occupied by an unrelated assignment. A member who authored
substantive changes is ineligible. Verify the selected member's session-bound
identity, role, state, and saved settings before assignment; omit model/effort
overrides when assigning it. A temporarily unavailable or unverified member is
not a reason to skip review: use the standalone fallback and record why.

Retain the same independent reviewer for findings, requested fixes, and later
relevant revisions of a coherent change. Replace it only when the change is
unrelated, independence was lost, the reviewer authored substantive fixes,
its identity or settings cannot be validated, or its policy became incompatible.

## Invocation Mode

First decide which role you are in:

- If you are coordinating the development session, follow the Main Agent
  Workflow.
- If you are a spawned reviewer, read Shared Reviewer Instructions and the
  reference for your assigned lane. Do not launch another reviewer.

## Reasoning Effort

Before assigning the reviewer, classify the overall change at the highest risk
present in any affected component. The classification informs the packet and
lane selection, not an override of the reviewer's configured effort:

- **Low:** a simple, localized, readily reversible change with no security,
  persisted-state, public-contract, destructive-operation, deployment, or
  compatibility consequence.
- **Medium:** a bounded implementation or cross-component change that remains
  reversible and compatible, with no high-risk characteristic below.
- **High:** authentication, authorization, tenant isolation, secrets, data
  loss, schemas or persisted state, incompatible public or cross-project
  contracts, protocols, host/node behavior, destructive or irreversible
  operations, deployment ordering, rollback, or mixed-version operation.

Use the selected reviewer's saved or catalog effort for every risk
classification and related review rerun. When uncertain, choose the higher
risk classification so the packet and selected lanes cover the concern.

## Review Lanes

The reviewer always covers the general lane. Add each specialist lane to the
same assignment when its trigger applies:

- **General:** always. Read
  [references/general-review.md](references/general-review.md).
- **Architecture and repetition:** hand-written implementation, test, build,
  workflow, or configuration logic changed; or the change affects an
  abstraction, extension point, reusable component, or cross-project
  interface. Read
  [references/architecture-review.md](references/architecture-review.md).
- **Scope and proportionality:** the change is medium or high risk, introduces
  or expands an abstraction, framework, compatibility layer, generalized
  safety mechanism, or cross-project capability, or grew materially during
  implementation or review. Read
  [references/scope-review.md](references/scope-review.md).
- **Risk and compatibility:** the change affects authentication,
  authorization, tenant isolation, security boundaries, persisted state,
  schemas, public or cross-project contracts, protocols, host/node behavior,
  destructive or irreversible operations, deployment, rollback, or
  mixed-version operation. Read
  [references/risk-review.md](references/risk-review.md).

Documentation-only changes normally use only the general lane. Combining lanes
does not permit omitting their references or collapsing their distinct concerns
into a superficial general review.

## Main Agent Workflow

For a later mechanical refresh of a completed independently reviewed branch,
the installed runtime's certified-equivalence workflow may retain the original
review without another reviewer turn. Preserve the original report and record a
schema-1 receipt binding reviewer, repository/target, exact base/head, accepted
decision and migration inventory. The coordinator must independently reconstruct
the final tree or run the installed generated-pin verifier and bind any intermediate
deployed range. Changes to migrations, substantive baseline behavior, conflicts
or unproved scope still require the applicable review. This exception preserves
initial final review, history consolidation and explicit integration approval.
Exact cached verification requires the prescribed derivation and input
identities. Acceptance of earlier behavioral test evidence follows the
applicable workspace verification policy and creates no review exemption;
retained automated equivalence and recovery contracts remain unchanged.

1. Confirm that the intended substantive deliverable is complete. Routine
   planning, investigation, findings, session tracking and evidence alone do
   not trigger review. Completed substantive documentation and configuration
   deliverables do require final review. Earlier review requires an explicit
   user request, is advisory, and does not replace this final workflow. Skip
   genuinely mechanical dependency-only updates, generated lockfile refreshes
   or metadata updates when they contain no substantive changes.
   This skips standalone content review, not history consolidation. Include
   generated commits in any required whole-branch final review.
2. Make sure all intended changes are committed in every affected repository.
   Do not review a half-staged or partly uncommitted implementation.
   Before claiming an unmerged feature branch ready, arrange a final review of
   its complete base-to-head commit series and final diff. Identify superseded
   approaches, follow-up fixes, unused compatibility paths, and migrations.
   Establish whether each migration version was merged, released, deployed, or
   externally consumed. Consolidate obsolete, unapplied branch history before
   review while preserving supported paths. Earlier incremental reviews do not
   complete this final gate.
3. Run quick verification first, using the local project guidance. Do not start
   long integration tests yet.
4. Classify the overall risk, then determine the
   applicable lanes using the triggers above. Read every applicable lane
   reference before preparing the review.
5. Prepare a review packet containing:
   - requested outcome and acceptance criteria;
   - initiative slug, plan/state files, affected repositories and worktrees;
   - base and head commits for every repository;
   - for a final readiness review, the complete base-to-head commit list and
     final diff, disposition of superseded approaches and follow-up fixes,
     and migration versions with merge, release, deployment, and external-use
     provenance; explicitly state when there are no migrations;
   - repeated dependency/channel/input or generated-artifact update streams,
     their commits, final selected revisions and consolidation dispositions;
     for retained intermediate updates, the concrete release, supported
     consumer or state boundary that requires them and its evidence. Keep
     rollout provenance separate from the rationale for retaining commits;
   - intended commit split and any deliberately bundled changes, with a
     concrete rationale for why they are inseparable;
   - explicit non-goals, rejected alternatives, and user decisions that bound
     the implementation or accepted residual behavior;
   - relevant dependency pins or configuration changes;
   - documentation changed or checked, with a compact routing and fidelity
     inventory: topic → intended reader and class (reference, how-to, reusable
     operations, supported upgrade, or individual execution) → authoritative
     path/link → supporting evidence or unresolved applicability. Include
     project explanations and consequential rationale; link individual rollout
     records separately. Follow the generic dev-session-documentation skill's
     placement and README convention and repository-local destinations. Reuse
     existing packet paths and checks; no separate form or metadata is required.
     Briefly explain when no documentation change was useful;
   - quick verification commands and results;
   - overall risk classification, its rationale, reviewer selection, model,
     and reasoning effort;
   - known compatibility and deployment assumptions;
   - for reusable or cross-project components, the owning component, public
     interface, and consumers discovered from imports, dependency pins,
     wrappers, manifests, documentation, and current repository state.
6. Check the current session roster and choose the eligible member with review
   purpose and the lowest numeric index, breaking ties by address. Send the
   packet and all selected lanes to that member with
   `dev-session team assign <slug> --to <member-address> --message-stdin` (or the
   equivalent session-bound assignment), omitting `--model` and `--effort` so
   the saved settings govern the turn. Verify the resulting member identity,
   model, effort, and completed review report. If no member qualifies, select
   the lexicographically first review-purpose role in the installed catalog's
   default development team as one fresh standalone agent with
   `fork_turns: "none"`, passing its exact model and effort explicitly. Verify
   its native identity and settings against that catalog. Native role TOMLs
   define behavior, not model, effort, or permission
   settings. Give either reviewer the review packet, this skill path, and
   instructions to read every selected lane reference and perform the review
   itself. Do not pass hidden conclusions or ask for a rubber stamp. For
   related follow-ups, assign a real new turn to the same verified member or
   standalone reviewer; a queued status message alone is insufficient.
7. Collect all findings. Investigate conflicts using the code and repository
   evidence; do not decide by majority vote. Merge duplicates, retain the
   highest severity supported by evidence, and identify the originating lane.
8. Fix Blocking findings before integration tests. Fix Important findings or
   discuss and record an explicit decision before continuing. Advisory findings
   may be accepted at the coordinating agent's discretion but must be recorded.
9. Verify direct review remediations with focused inspection and checks. Do not
   rerun a reviewer merely to confirm that its requested narrow fix was made,
   especially when the fix only deletes rejected behavior or reduces scope.
10. Rerun only the lanes affected when a remediation introduces a new design,
   expands the accepted boundary, changes a public or cross-project contract,
   or resolves a finding through behavior the completed review did not assess.
   Reuse the independent reviewer unless a replacement condition above applies.
   Do not rerun unaffected lanes.
   A completed final branch review does not require another full review for a
   narrow fix that meets step 9; inspect and verify that fix directly.
11. Record the risk classification and rationale, reviewer lanes, member
   address or standalone identity, actual model and effort, fallback reason if
   any, reviewed commits, findings, decisions, fixes, and reruns in the
   initiative `state.md`.

## Shared Reviewer Instructions

For final review, review committed changes across all affected projects. For
explicitly requested early review, inspect the requested scope and report
advisory findings without claiming final readiness. Inspect diffs, commit
history, local `AGENTS.md` files, relevant tests, documentation, and project
context before forming conclusions. Review the commit series, not only the
final tree, and compare it with the user request and initiative plan/state.
For final readiness, inspect each affected branch from its merge base even if
earlier individual commits were reviewed. Explicitly conclude whether obsolete
unmerged approaches remain and whether migration lineage is sound; state "no
migrations" when the inventory is empty. If the packet lacks the complete
series or migration inventory and provenance, request them before claiming the
final branch was reviewed.

Independently assess the packet's repeated-update streams under the general
lane. Report superseded commits and their consolidation, or the evidenced
boundary requiring separate updates; include an explicit conclusion when there
are no repeated streams. Development deployment, branch publication or a prior
review is not sufficient justification for retaining redundant pin commits.
A mechanical-content exemption does not remove these history duties.

Stay focused on the assigned lane, but report a concrete serious issue from
another lane if you encounter one. Do not assume that another reviewer will
notice it. Architecture findings must describe a plausible maintenance or
failure scenario instead of relying on pattern names or line counts.

Use these severities:

- `Blocking`: must be fixed before long integration tests.
- `Important`: may proceed only after a fix or an explicit recorded decision.
- `Advisory`: a smaller improvement or residual risk that does not block
  progress.

Start with findings ordered by severity, using file/line and commit references
where possible. If there are no findings, say so clearly and list residual
risks or test gaps. Keep summaries brief; the value of the review is in
concrete findings and compatibility, architecture, and security reasoning.
