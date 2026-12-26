# Contributing

`wordpress-hx-sdk` is at bootstrap stage. Contributions should strengthen the dependency-gated vertical product path rather than add unaudited API breadth.

## Start with beads

Run the repository workflow context, choose ready work, inspect it, and claim it before changing implementation files:

```bash
bd prime
bd ready
bd show <id>
bd update <id> --claim
```

Use beads for all task tracking. Do not create parallel Markdown task lists. New work must include the scope/authority/artifact/evidence/risk/acceptance/stop-condition fields required by the PRD. Preserve the stable `SDK-*`, `ADR-*`, and gate references when refining existing work.

## Landing changes

Every change lands on `main` through its own pull request, merged after CI passes. This applies to maintainers and external contributors alike. Routine work has no direct-to-`main` path: that rule was replaced on 2026-12-01 (see [AGENTS.md](AGENTS.md), "Pull-Request Delivery").

- Use one branch for one focused change, and link the Bead it delivers.
- Write the description for a reader without project history: what went wrong or what is missing, why, what the change does, how it was tested, and what is not covered.
- Squash-merge a single pull request. In a stack of pull requests, merge each one with a merge commit, and retarget the next one to `main` before you delete the merged branch.
- The pull request's CI run is the evidence. Do not commit CI run IDs or proof receipts back into the repository.

Do not bypass hooks or combine unrelated issue scopes. Release publication is performed only by the canonical protected workflow.

## Severity and triage

- P0: active security/supply-chain compromise, destructive ownership failure, corrupted immutable release, or materially overstated public claim. Stop affected publication and correct claims.
- P1: blocking compiler/profile/runtime/package correctness on the critical path, or a regression in an accepted contract.
- P2: bounded non-critical capability, tooling, documentation, or maintainability work.
- P3/P4: low-urgency exploration, polish, or deferred breadth without a current product gate.

Severity is not a response-time SLA. Reports must still name exact scope and evidence; sensitive security details never enter public Beads or pull requests. The responsible layer owner may reclassify or route an issue with a recorded reason.

## Architectural working agreement

- Vanilla WordPress is the blocking runtime authority for the primary SDK profile.
- `wp70-release` and `gutenberg-forward-23.4` are separate profiles; no symbol, package, handle, or metadata key may leak between them.
- Generated public PHP and browser output are product surfaces: deterministic, readable, native-shaped, statically checked, and runtime-tested.
- Generated ownership is exact-path and checksum based. Never add a force-overwrite shortcut.
- Generic compiler defects stay generic. WordPress-specific behavior belongs in SDK profile code.
- SDK work is never reported as full-port implementation ownership.

## Compiler changes

### PHP

Continue from the custom Reflaxe PHP compiler developed in the full-port project, but extract and consume a versioned generic compiler boundary. Do not copy in or import port-only Core linking, original-path replacement, adapter registry, or distribution assembly code.

A compiler change needs a minimized fixture that can be described without WordPress semantics, the relevant upstream regression suite, and an immutable commit/release. Every `reflaxe.php` fix also lands with a differential fixture that runs the same Haxe program on the Haxe interpreter and on PHP and compares the output.

### genes-ts

Use the authoritative genes-ts checkout/repository for browser compiler work. If this SDK uncovers a compiler defect:

1. create an isolated worktree in the genes repository;
2. reduce the failure to a generic fixture with no WordPress or SDK dependency;
3. implement the generalized fix in genes;
4. run the complete relevant upstream regression suite, including classic/TypeScript lanes as applicable;
5. create an upstream PR only after the evidence is green;
6. record the PR URL and final immutable pin in the SDK bead and lock manifest.

Do not add `if wordpress` branches, SDK package imports, or a floating sibling path to genes release builds.

## Quality and evidence

Install the tracked Git hooks once in each clone or worktree:

```bash
bash scripts/hooks/install.sh
bash scripts/hooks/test.sh
```

The pre-commit path formats staged Haxe with Formatter 1.18.0, rejects machine-local paths and whitespace errors, and scans staged bytes with Gitleaks 8.30.0. The pre-push path scans every reachable Git revision. Do not bypass these hooks. Beads issues are not committed: `.beads/issues.jsonl` is ignored, and the issues sync only through the Dolt ref, which is separate from ordinary Git branches. Use the decoded-state guard to publish them. It rejects secrets and machine-local paths in every current record and in issue history:

```bash
bash scripts/beads/push-safe.sh
```

Run checks in proportion to the changed layer and record exact commands and versions on the bead. The bootstrap checks are:

```bash
bash scripts/check-repository.sh
bd lint
bd dep cycles
```

Later beads add strict Haxe, PHP floor/runtime/static analysis, strict TypeScript, real WordPress, editor/browser, security, accessibility, determinism, and packaging gates. A snapshot or mock is not a substitute for a required native-runtime check.

Before ending a work session, follow the session-completion steps in [AGENTS.md](AGENTS.md): file Beads for remaining work, run the quality gates, update issue status, push the branch and open its pull request, merge it once CI passes, publish Beads state with `bash scripts/beads/push-safe.sh`, clean up, check that `main` contains the merged work, and hand off.

## Plans and checks

The current plan lives in the repository's Beads database. The project goal is the epic `wordpresshx-khj`; M1 is `wordpresshx-sdk-plan.5`:

```bash
bd ready
bd show wordpresshx-khj
```

The original product requirements, with the exact-profile MVP, feasibility gates, risk register and evidence contract, are in [docs/product/wordpress-hx-sdk-product-requirements.md](docs/product/wordpress-hx-sdk-product-requirements.md).

[`.github/workflows/repository.yml`](.github/workflows/repository.yml) decides what CI runs. The main checks, from the repository root:

```bash
bash scripts/examples/test-first-vertical.sh             # M1: Recipe Cards in WordPress 7.0 and the block editor
bash scripts/examples/test-quick-start.sh                # the README quick start, through wphx dev
bash scripts/scaffold/test-production.sh                 # wphx new/build/check/dev: hooks, routes, blocks, settings, markup
bash compiler/reflaxe.php/scripts/test-semantic-matrix.sh  # Haxe-to-PHP semantics: Haxe interpreter versus generated PHP
bash scripts/check-repository.sh                         # repository checks that the pre-commit hook also runs
```

[docs/testing-strategy.md](docs/testing-strategy.md) describes the test layers.

## Local safety hooks

Install and verify the tracked hooks in every clone or worktree:

```bash
bash scripts/hooks/install.sh
bash scripts/hooks/test.sh
```

They pin Haxe Formatter 1.18.0 and Gitleaks 8.30.0, format staged Haxe (a file whose markup the formatter would break stays as it is, and the commit stops with the form to write), reject machine-local paths, scan staged changes, and scan complete reachable history before push. Synchronize Beads through `bash scripts/beads/push-safe.sh` so decoded issue state and history are scanned before the separate Dolt ref is published.
