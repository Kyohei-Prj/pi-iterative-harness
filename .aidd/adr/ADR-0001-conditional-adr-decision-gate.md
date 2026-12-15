# ADR-0001: Conditional ADR via an Architecture Decision Gate

- **Status:** Accepted
- **Date:** 2026-12-15

## Context

The workflow treated ADRs as a standing artifact: `aidd-planner` listed ADR candidates and the
Orchestrator wrote an ADR before staging any slice that embodied an architectural decision. An
external review of AI-driven development practice asked whether ADRs should be abolished entirely,
on the grounds that code should be the single source of truth. Code, tests, and configuration
express how the system behaves and should behave, but they cannot express why a design was chosen
or which alternatives were rejected. Abolishing ADRs would lose that rationale for future
contributors and agents; making ADRs a mandatory artifact for every slice would produce stale,
contradictory documents that degrade agent context.

## Decision

Keep ADRs, but make them conditional. Create an ADR only when the Architecture Decision Gate passes
both stages: architectural significance (system structure or responsibility boundaries, important
quality attributes, long-term technical constraints or lock-in, external contracts and data
compatibility) and recording value (costly to reverse, meaningful rejected alternatives or
trade-offs, rationale not recoverable from code, tests, configuration, or established conventions).
The Orchestrator owns the gate and ADR persistence; the planner identifies candidates only and
never creates ADRs. Create the ADR when the decision is settled, before implementation that
embodies it begins; if a significant decision emerges during implementation, pause, resolve it
through the gate, write the ADR, and resume. Translate mechanically enforceable constraints into
tests, lint rules, or dependency checks whenever practical: ADRs preserve the rationale,
executable checks enforce the constraint.

## Consequences

- Fewer ADRs, each carrying rationale that cannot be recovered from the codebase; no placeholder or
  candidate-tracking documents.
- ADRs become design constraints for implementation and review rather than post-hoc documentation:
  reviewers check divergence from accepted ADRs but never require new ones for routine choices.
- The simplified template (Context / Decision / Consequences, optional Alternatives) keeps each ADR
  to roughly one page.
- Risk: a genuinely significant decision could fail both gates and go unrecorded; the ambiguity rule
  (ask the user) mitigates this.
- Enforcement coverage depends on the repository having tests or lint; when no practical check
  exists, the ADR remains prose-only.

## Alternatives

- Abolish ADRs entirely (code-first only): rejected — loses non-recoverable rationale and rejected
  alternatives that agents and future maintainers would otherwise rediscover by trial and error.
- Keep the current candidate-driven flow with no stricter gate: rejected — encourages manufacturing
  ADR candidates and produces documents that duplicate what code and tests already express.
