# Learn: Platform Engineering on AWS

This is the guided path through the demo. It assumes **no prior platform-engineering
experience**. Read it top to bottom the first time; later it works as a reference and
as a presenter script.

If you just want to run the thing, the two quick-start paths are in the top-level
[`../README.md`](../README.md). Come back here to understand what you are looking at.

## The path

1. **[01-concepts.md](01-concepts.md)**: What an Internal Developer Platform is, the
   vocabulary (self-service, golden paths, governance-as-code), the five-layer model,
   and *why this demo is built the way it is* (the key decisions and their rationale).

2. **[02-recursion-levels.md](02-recursion-levels.md)**: The single most useful mental
   model here: the four "levels" from the human running `terraform apply` once, down to a
   developer's running infrastructure, and exactly where Terraform executes at each level.

3. **[03-walkthrough.md](03-walkthrough.md)**: The end-to-end walkthrough: prerequisites,
   bootstrap the platform, open Backstage, provision a blueprint, watch the governed
   pipeline, verify the resources, tear it down. Each step says what happens, what is
   happening under the hood, and why it matters.

4. **[04-extending.md](04-extending.md)**: For the platform engineer: how to add a new
   product, add or change an OPA guardrail, and wire a currently browse-only blueprint.

5. **[05-cost-and-teardown.md](05-cost-and-teardown.md)**: Roughly what the demo costs
   to run, and how to tear everything down cleanly so you are not paying for it.

## Known limitations

This is a teaching demo, not a production platform. Where it deliberately stops short
(unwired blueprints, teardown governance, state layout), the docs say so and point at
the reasoning. Look for the "Known limitation" callouts.
