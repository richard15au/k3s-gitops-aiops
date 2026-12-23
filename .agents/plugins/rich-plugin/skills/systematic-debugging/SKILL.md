---
name: systematic-debugging
description: "Root-cause debugging workflow (Reproduce -> Isolate -> Root Cause -> Minimal Fix + Regression Test). Use whenever tests fail, a bug is reported, or a worker hits a strike."
---

# Systematic Debugging

Never guess-and-patch. Find and prove the root cause before changing application code.

## Iron rule
**No fix without a confirmed root cause.** If a first fix doesn't resolve the bug, stop and re-verify your hypothesis instead of stacking patches.

## 4 Phases

### 1. Reproduce
- Run the exact failing command/test from `.agents/stack.json` (or reproduce the error deterministically).
- Read the **full** error message, stack trace, and exit code. Do not skim.
- If it cannot be reproduced yet, write a minimal failing test or script first.

### 2. Isolate
- Narrow down where reality diverges from expectation: trace inputs → state → output across module boundaries.
- Check recent changes (`git diff`, `git log -n 5`) if this is a regression.
- Form **one** falsifiable hypothesis at a time and test it with a targeted read or check.

### 3. Confirm Root Cause
- State the root cause in one concrete sentence (file, symbol, condition, and *why* it happens).
- Verify no other callers or related paths share the same bug.

### 4. Minimal Fix + Regression Test
- Apply the `size-rule` skill: fix small bugs directly, or delegate larger multi-file fixes to an OmniRoute worker with the confirmed root cause in the task prompt.
- Add or update a regression test that fails without the fix and passes with it.
- Run the full verification commands in `.agents/stack.json` (`typecheck`, `lint`, `test`) and inspect `git diff` to ensure no unrelated changes crept in.
