---
name: brainstorming
description: "Turn a rough idea or requirement into a clear, reviewable spec in vault/specs/<name>.md before writing code. Use when requirements are ambiguous or when starting a new feature."
---

# Brainstorming → Spec (`vault/specs/<name>.md`)

Turn a rough idea into a crisp, implementable spec **before** writing code. Designed to feed directly into `run-spec` without conflicting with it.

## Rules
- **No code yet.** Do not edit application files or run workers while brainstorming.
- **Ask narrowly:** Ask at most 2–3 focused questions per turn (prefer concrete options with a recommendation). Skip questions whose answers are already obvious from the codebase.
- **Check existing code first:** Quickly inspect only the relevant files or `vault/architecture/` notes so your questions and design match the actual project.
- **YAGNI:** Push back on unnecessary abstractions, extra config flags, or speculative features.

## Steps
1. **Clarify the goal:** Confirm the user problem, desired behavior, and what is explicitly **out of scope**.
2. **Surface edge cases & constraints:** Check auth/permissions, empty/invalid inputs, error states, backwards compatibility, and data migrations.
3. **Propose the simplest design:** Present a brief design (files likely touched, key interfaces/types, trade-offs if there are real alternatives) and get user confirmation.
4. **Write the spec:** Once approved, create `vault/specs/<kebab-name>.md` following `vault/specs/_template.md` with:
   - Goal & context
   - Out of scope
   - Acceptance checks (concrete, testable behaviors)
   - `## Tasks` checklist (small, verifiable items)
5. **Hand off:** Tell the user the spec is ready and ask if they want to run `run-spec <kebab-name>` next.
