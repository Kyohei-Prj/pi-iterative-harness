---
name: vertical-slicing
description: Plan coherent, runnable, user-observable vertical slices with explicit scope, an implementer context budget, and concrete verification.
---

# Vertical Slicing

1. Deliver user-visible or externally observable behavior.
2. Include only the layers required for that behavior (for example UI -> API -> domain logic -> persistence).
3. Prefer one primary objective per slice.
4. Keep slices independently runnable or verifiable.
5. Define explicit in-scope and out-of-scope changes.
6. Ground test commands in repository manifests and existing conventions.
7. Sequence prerequisites before dependent behavior.
8. Avoid speculative abstractions, premature generalization, and unrelated refactoring.
9. Plan implementation detail only for the next slice; keep later roadmap items high-level.
10. Feed actual findings, test gaps, and architectural discoveries into the next slice plan.

## Implementer context budget

Size a slice by the context the **implementer subagent** needs to complete its assigned work.

- **Target:** at or below 30% of the implementer's maximum context window.
- **Hard ceiling:** below 40%.

State the assumed implementer model and window size with the estimate, and give a brief rationale.

## Avoid over-slicing

Prefer the largest cohesive slice reasonably expected to fit the 30% target,
keeping one complete behavior together across the layers, files, and tests it needs.

- Split only at independently meaningful, verifiable behavioral boundaries, preserving dependency order
  and avoiding knowingly incomplete intermediate states.
- First ask yourself whether this is one coherent task worth keeping together; do not split it automatically.

Aim at the smallest safe root-cause fix, not the smallest diff. Never add a workaround, a duplicate code path, or a special case merely to stay under the cap: when the root cause is larger than the target, say so in the plan and ask for the larger scope.

## Readiness

A slice is not ready for implementation until its acceptance criteria and Micro DoD are observable and
testable, its estimated implementer context occupancy is stated and within the limits above, and any
user-approval trigger it hits (new dependency, migration, public API change, security-sensitive area,
behavior removal) is flagged.
