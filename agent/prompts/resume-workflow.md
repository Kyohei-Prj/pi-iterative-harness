---
description: Resume an interrupted AIDD initiative by reconciling .aidd/WORK.md with Git state.
---

Resume the AIDD initiative. Additional context from the user (may be empty): $@

Load the `aidd-workflow` skill and follow its "Resume procedure": read `.aidd/WORK.md`, inspect the branch, working tree, and commits, and reconcile them with the durable execution checkpoint and Slice Progress table. If WORK.md records an approved strict-autonomy envelope, there are no outstanding approvals, and the next action is unambiguous and safe, resume autonomously without asking me to re-approve. Otherwise report the discrepancy or blocker and stop for my decision. Never discard or silently skip uncertain work.
