# Agent Instructions

This project uses **bd** (beads) for issue tracking. Run `bd prime` for full workflow context.

> **Architecture in one line:** Issues live in a local Dolt database
> (`.beads/dolt/`); cross-machine sync uses `bd dolt push/pull` (a
> git-compatible protocol), stored under `refs/dolt/data` on your git
> remote — separate from `refs/heads/*` where your code lives.
> `.beads/issues.jsonl` is not committed and not the wire protocol; make a
> local copy with `bd export -o .beads/issues.jsonl` only if you need one.
>
> See [SYNC_CONCEPTS.md](https://github.com/gastownhall/beads/blob/main/docs/SYNC_CONCEPTS.md)
> for the one-screen overview and anti-patterns (don't treat JSONL as the
> source of truth; don't `bd import` during normal operation; don't
> reach for third-party Dolt hosting before trying the default).

## Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work atomically
bd close <id>         # Complete work
bash scripts/beads/push-safe.sh  # Scan decoded records/history, then push Beads data
bd dolt pull                     # Get Beads changes that other machines and agents pushed
```

Durable project knowledge belongs in `bd remember`, not in local agent memory
files. `bd memories` lists the owner's product directives and decisions.

## Ownership

- Claude has owned this repository since 2026-12-01; Codex agents built it
  from July to September 2026. `CLAUDE.md` is a symlink to this file, so every
  agent reads the same rules. Edit `AGENTS.md` only.
- The current plan lives in Beads. Start from `bd ready`. The priority order
  is set by the epics `wordpresshx-4uh` (process), `wordpresshx-e3c`
  (reflaxe.php correctness and speed), `wordpresshx-sdk-plan.5` (M1: the first
  real Haxe-only plugin in WordPress), `wordpresshx-sdk-plan.6` (dev loop) and
  `wordpresshx-sdk-plan.7` (browser half and Genes upgrade).

## Goal

- The project goal is the Beads epic `wordpresshx-khj` (owner request
  2026-12-02): finish WordPressHx so that a developer or an AI agent builds,
  checks and ships ordinary WordPress plugins, blocks, themes and complete
  sites using only typed Haxe/HXX, verified in real WordPress. `bd show
  wordpresshx-khj` lists its six stages and what is out of scope; `bd memories`
  carries the same objective as `project-goal`.
- When the owner asks you to set up a goal, or to keep working, without naming
  another scope, use this goal. Pick the highest-priority ready task that
  advances the earliest unfinished stage, confirm it is still needed, deliver
  it through its own pull request, and close it only with native evidence.
  An explicit narrower request from the owner takes precedence.
- The goal is reached only when every stage's work is closed with evidence and
  the owner records the release decision. An empty `bd ready` queue, a passing
  projection, or a closed fragment is not completion. Record external blockers
  in Beads and continue with other available work.
- If your client has a native goal control, set it from the epic's objective;
  otherwise say so and rely on Beads. Never claim a native goal exists without
  seeing it.

## Pull-Request Delivery

- Land every change through its own pull request: one branch, one focused
  change, a plain-language description, merged after CI passes. Use squash
  merges for a single PR. This replaces the earlier direct-to-main rule
  (owner decision 2026-12-01), and matches `../genes` and `../haxe.elixir.codex`.
- For a stack of PRs (each based on the previous branch), merge each with a
  merge commit so the branches above stay valid without rebasing or
  force-pushing. Retarget the next PR to `main` before deleting the merged
  branch: deleting a PR's base branch closes that PR.
- Write the PR description for a reader without project history: what went
  wrong or what is missing, why, what the change does, how it was tested, and
  what is not covered. Lead with observable behavior, not internal jargon.
- The PR's CI run is the evidence. Do not commit CI run IDs, job IDs, hosted
  "proof" receipts, or digests of files back into the repository, and do not
  add a follow-up "seal proof" commit.
- Do not leave a pull request closed without merging: make its checks pass and
  merge it unless the user explicitly directs otherwise.
- Beads data is not part of a pull request. `.beads/issues.jsonl` is ignored
  and no hook exports it (owner question `wordpresshx-mqv`, decided
  2026-12-03), so Beads writes never make branches conflict. Publish Beads
  changes with `bash scripts/beads/push-safe.sh`, and get other agents' changes
  with `bd dolt pull`. On a fresh clone, `bd bootstrap` reads `refs/dolt/data`.
- A branch made before that change conflicts with `main` once, in that file.
  Resolve it with `git merge origin/main`, then
  `git rm --cached .beads/issues.jsonl` (or `git rm` if it is still tracked in
  the merge), and commit.

## Prefer Executable Contracts Over Architecture Ceremony

Adopted 2026-12-01 from `../haxe.elixir.codex/AGENTS.md`.

- Drive changes with behavior tests at the layer that owns the invariant:
  Haxe regression fixtures, compile-negative tests, differential runs (Haxe
  interpreter versus generated PHP), generated-output goldens with reviewed
  provenance, and real WordPress or browser checks. Add the smallest missing
  test beside the code that owns the behavior.
- Do not create committed receipts, source-scan anchors, digest pins of our own
  files, string-literal copies of other files, or parallel audit databases to
  freeze the current state. They duplicate tests, couple CI to incidental
  text, and give false confidence without proving behavior. Assertions that
  compare a file with a hand-typed copy of itself are not tests.
- Temporary discovery scripts and one-off reports are welcome during
  investigation, but keep them out of the repository unless a concrete
  recurring failure shows they catch something a normal test cannot.
- Architecture documents record decisions, observed evidence, risks, and
  unknowns. Executable tests enforce behavior.

## Smallest Effective Design

Adopted 2026-12-01 from `../haxe.elixir.codex/AGENTS.md`.

- Use the simplest existing mechanism that truthfully solves the demonstrated
  problem. Prefer a direct typed function, ordinary data, a template, or a
  focused test over a new service, registry, manifest, generator, policy
  object, schema, or parallel source of truth.
- A new abstraction must solve a concrete recurring problem that the simpler
  baseline cannot. Name the baseline, the observed failure, the consumers that
  need it, and the invariant its tests enforce. Possible future reuse is not
  enough.
- Ship user-visible capability before building control planes around it. A
  safeguard for a feature that does not exist yet is premature.
- Simplicity never permits unsafe output, wrong code, weaker type guarantees,
  or skipped tests. Keep the checks the real risk needs, then stop.
- If a simpler sound design appears before the task closes, remove the extra
  layer instead of keeping it because work went into it.

## Independent Review

- Oracle and other independent reviews are advisory (owner decision
  2026-12-01). Their findings become ordinary prioritized Beads issues. The
  owner accepts ADRs as bounded; an open finding does not block
  implementation.
- Oracle acceptance gates only public capability claims and releases, and is
  capped at two rounds per question. If a second round still returns new
  findings, file them as issues and let the owner decide.
- Use Oracle only when a problem is genuinely hard or undefined, competing
  paths are consequential and hard to reverse, or work no longer converges.
  Size, unfamiliarity, and generic extra confidence are not reasons.
- A reviewer must not author the change it reviews or receive hidden
  conclusions. For high-risk compiler, runtime, package, or security changes,
  run a review pass separate from the implementation (another agent or the
  `oracle-review` skill); give it the code and the tests, not your conclusion.
- Treat a review as technical evidence, not a legal opinion or a publication
  decision. Never block progress on a human review merely because the
  reviewer is human.

## Strictly Typed Haxe

- Do not use `Dynamic`, `Any`, `cast`, `Reflect`, or `untyped` in Haxe code. Leverage concrete types, typedefs, enums, abstracts, generics, typed adapters/codecs, and compiler-checked pattern matching instead.
- Treat decoded configuration, JSON, macro expressions, foreign-runtime values, and generated data as typed boundaries. Validate and convert them immediately into concrete project types; never propagate an untyped value through domain or compiler logic.
- An exception is allowed only when an external or compiler API makes a typed implementation genuinely impossible after typed alternatives have been exhausted. Keep it to the smallest expression or boundary adapter, convert immediately to a concrete type, and add an inline comment that explains why it is unavoidable and states the invariant that makes it safe.
- Existing untyped code is not precedent. Remove violations in any code being touched, and do not add or expand suppressions to bypass this rule.

## Haxe-First Ergonomics

- When Haxe can safely infer, default, derive, validate, or generate something, prefer doing so in the Haxe layer instead of requiring repetitive author code or handwritten PHP, JavaScript, JSON, shell, or framework configuration.
- Design the common path for high information density: typed defaults, focused macros, enums/abstracts, reusable declarations, generated adapters, and IDE-visible APIs should make ordinary code concise while preserving compile-time checks and deterministic output.
- Turn statically knowable framework invariants into source-positioned Haxe compile errors. Invalid stores, actions, selectors, blocks, components, metadata, capabilities, and configuration should fail before PHP, JavaScript, WordPress, or Gutenberg runs; reserve runtime validation for values that genuinely depend on the installed environment or request.
- Keep advanced behavior available through explicit typed options and narrow escape hatches. Ergonomic helpers must not hide ownership, weaken validation, introduce ambiguous magic, or couple the core SDK to an optional integration.

## Behavior-First Testing

- Before broad automation for meaningful behavior, record the preconditions, action or compilation path, observable result, edge or failure behavior, owning product surface, and exact protected claim.
- Start a fix at the lowest faithful owner. Record the focused command and concise intended red result in its Bead or durable evidence, make it green, then run the next broader real boundary. Keep the focused regression when a browser or system test discovers a stable lower-level compiler, generator, or PHP defect.
- Give every material expectation an independent oracle: an upstream specification, manually authored expectation, pinned differential reference, invariant, reviewed golden with provenance, or real consumer behavior. Never generate an expected value with the implementation under test or refresh a snapshot without semantic review.
- Establish one tracer bullet through authored Haxe, generation/compilation, native target checks, the relevant WordPress or browser boundary, and a real observer before multiplying fixtures.
- Keep independent scorecards for compiler/adapter, WordPress runtime and public ABI, package/install, Gutenberg/browser, and migration/downstream behavior. A green result for one surface must not advance another surface's claim.
- Treat maintained examples as executable ecosystem QA and label each as a flagship application, capability showcase, or compile-only snippet. It may support only the level it actually builds, installs, boots, or exercises.
- Every reflaxe.php fix lands with a differential fixture that runs the same Haxe program on the Haxe interpreter and on PHP and compares the output. Every performance change shows the generated output is byte-identical before and after (`diff -r`) and states the measured time.
- Keep tests deterministic: no retries to hide flakiness. Quarantine a flaky test with an issue instead.
- For compiler representation, runtime, ABI, package, security, migration, or claim changes, perform a review pass distinct from implementation that challenges oracle independence, negative cases, and mocked boundaries.
- `docs/testing-strategy.md` describes the test layers. Its ring, selector, and evidence-manifest machinery is being reduced under `wordpresshx-4uh`; the CI workflow files are the authority for what runs.

## Build and Test

Toolchain: Haxe 4.3.7 (`.haxerc`, lix), PHP 8.x on the host, Node and npm for
browser tooling, Docker for WordPress lanes. Useful focused commands:

```bash
bash compiler/reflaxe.php/scripts/test-semantic-matrix.sh   # Haxe -> PHP semantics, interp vs PHP (~45 s)
bash compiler/reflaxe.php/scripts/test.sh                   # generic PHP compiler package
bash compiler/wordpress/scripts/test.sh                     # WordPress public PHP profile
bash packages/cli/scripts/test.sh                           # wphx CLI
bash scripts/hooks/test.sh                                  # hooks, secret scan, fixture-git isolation
bash scripts/check-repository.sh                            # repository checks run by the pre-commit hook
```

The full set runs in `.github/workflows/repository.yml` on each push to `main`.
A pull request runs only the jobs and lanes that its changed files can affect
(`scripts/ci/affected-lanes.py`; a new lane needs its rules there). Run the
focused command for the code you touched before pushing; CI runs the rest.

## Product Documentation and Positioning

- Lead the WordPressHx README, related NextJsHx integration documentation, and
  later beginner guides with the practical reasons to choose the Haxe/HXX
  surface over maintaining raw PHP plus JavaScript/TypeScript: one typed
  cross-layer authoring model, compile-time framework checks, reusable
  contracts, generated native artifacts, deterministic tooling, source
  correlation, and explicit interoperability escape hatches.
- Demonstrate those advantages with small comparable workflows or
  before/after examples. Explain what repetitive configuration, duplicated
  models, late runtime failure, or cross-language drift Haxe removes; do not
  rely on abstract claims that Haxe is merely safer or cleaner.
- Make native compatibility a central product promise: WordPressHx extends
  ordinary WordPress and Gutenberg rather than replacing their runtimes, and
  its generated PHP, HTML, metadata, CSS, and browser modules must remain
  inspectable and consumable by the existing ecosystem.
- Keep positioning evidence-bound. Until the relevant exact-profile,
  artifact, and runtime gates pass, describe “100% compatible” as the intended
  architecture and state the precise verified profile or bounded capability;
  never turn a design goal into an unqualified current support claim.

## Genes and Downstream Ownership

- Put reusable Haxe-to-JavaScript/TypeScript language and tooling capabilities
  in **Genes**, not directly in consumer frameworks or projects such as
  WordPressHx/GutenbergHx or NextJsHx. This includes generally applicable
  typed authoring support, JS/TS/TSX lowering and emission, source maps,
  module/runtime interop, compiler diagnostics, and framework-neutral frontend
  primitives. The rationale is reuse by other present or future Haxe-to-JS/TS
  projects, not only the integration that first exposed the need.
- Treat generic React capabilities the same way. React component, Hook,
  HXX/JSX, props, children, refs, dependency, event, and module-export
  mechanisms that are useful across hosts belong in Genes, normally under its
  framework-neutral `genes.react` layer. This repository owns only the
  WordPress/Gutenberg provider bindings, exact component and data contracts,
  profile policy, and application ergonomics built on that shared mechanism.
- Keep downstream code focused on intrinsic product or framework semantics:
  WordPress and Gutenberg contracts, Next.js contracts, exact-profile
  adapters, integration policy, packaging, and application behavior. A
  downstream fixture may prove the need for a general Genes capability, but
  the downstream must not become its permanent implementation home.
- Decide ownership from semantics, not discovery location. Move a capability
  upstream only when its API and tests are useful without WordPressHx-specific
  types, paths, fixtures, profiles, or assumptions; do not create speculative
  abstractions merely to make code appear general.
- Make generalized Genes changes in an isolated worktree under `../genes`,
  follow that repository's contribution rules, prove its existing and new
  quality gates without regressions, and use a pull request. Before planning,
  editing, tracking, committing, or publishing there, read and obey the complete
  applicable `AGENTS.md` hierarchy and referenced workflow instructions from
  the Genes checkout. Operate as the Genes repository agent for that work:
  use its architecture, Beads/worktree model, testing strategy, documentation
  standards, hooks, commit/PR conventions, release rules, and completion
  protocol rather than carrying over WordPressHx shortcuts or assumptions.
  Layer the user's current request and compatible WordPressHx directives on
  top; if instructions conflict, the target repository's instructions govern
  work performed in that repository unless the user explicitly overrides them.
  Re-read the target instructions when they change or when a new worktree/task
  begins; a remembered summary is not a substitute.
- Apply the same target-repository mode to any neighboring upstream or sibling
  project, not only Genes. Its root and scoped `AGENTS.md` files govern work
  inside that repository, while this file governs WordPressHx work and the
  cross-repository ownership decision.
- Tell the user when the upstream PR is ready or merged. Do not hide an
  unmerged upstream change in a permanent downstream fork; any necessary
  temporary compatibility bridge must be narrow, explicitly tracked, and
  removable.

## Non-Interactive Shell Commands

**ALWAYS use non-interactive flags** with file operations to avoid hanging on confirmation prompts.

Shell commands like `cp`, `mv`, and `rm` may be aliased to include `-i` (interactive) mode on some systems, causing the agent to hang indefinitely waiting for y/n input.

**Use these forms instead:**
```bash
# Force overwrite without prompting
cp -f source dest           # NOT: cp source dest
mv -f source dest           # NOT: mv source dest
rm -f file                  # NOT: rm file

# For recursive operations
rm -rf directory            # NOT: rm -r directory
cp -rf source dest          # NOT: cp -r source dest
```

**Other commands that may prompt:**
- `scp` - use `-o BatchMode=yes` for non-interactive
- `ssh` - use `-o BatchMode=yes` to fail instead of prompting
- `apt-get` - use `-y` flag
- `brew` - use `HOMEBREW_NO_AUTO_UPDATE=1` env var

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:7510c1e2 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `bd prime` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work
bd close <id>         # Complete work
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `bd prime` for detailed command reference and session close protocol
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is an optional local export that git ignores. See https://github.com/gastownhall/beads/blob/main/docs/SYNC_CONCEPTS.md for details and anti-patterns.

## Session Completion

**When ending a work session**, you MUST complete ALL steps below. Work is NOT complete until its pull request is pushed, and merged once CI passes.

**MANDATORY WORKFLOW:**

1. **File issues for remaining work** - Create issues for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items
4. **PUSH AND MERGE** - This is MANDATORY:
   ```bash
   git push -u origin <branch>
   gh pr create ...            # plain-language description
   gh pr checks <pr> --watch   # wait for CI
   gh pr merge <pr> --squash --delete-branch
   ```
   Publish Beads state with `bash scripts/beads/push-safe.sh`; do not invoke the underlying Dolt push directly.
5. **Clean up** - Clear stashes, prune merged branches
6. **Verify** - `main` is up to date with origin and contains the merged work
7. **Hand off** - Provide context for next session

**CRITICAL RULES:**
- Work is NOT complete until the branch is pushed and the PR is open; merge it once CI passes
- NEVER stop with work only on a local branch
- NEVER say "ready to push when you are" - YOU must push
- If push or CI fails, resolve and retry until it succeeds
<!-- END BEADS INTEGRATION -->
