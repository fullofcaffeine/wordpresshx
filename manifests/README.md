# Locks and decision records

This directory holds two kinds of JSON files: locks and decision records.

## Locks

Locks pin exact third-party inputs. Tests and build scripts read them.

- `toolchain.lock.json` is the aggregate lock for Haxe, the formatter, Genes,
  the co-located PHP compiler, the Node and PHP images, Lix, and the HXX parser.
  It also records the SDK-026 build-only Composer graph and the inactive root
  npm graph. A new input must be added here, or replace an entry, before a
  change admits it. An entry here does not make a package publishable.
- `upstream.lock.json` records resolved cross-project inputs. Its `partial`
  status means that only the listed entries are pinned. An upstream that is not
  listed is unresolved; it never receives a guessed or floating value. The
  detailed source and distribution locks of the `wp70-release` and
  `gutenberg-forward-23.4` profiles live under `profiles/`.
- `adoption-contract-toolchain.lock.json` pins the Python runtime of the ADR-015
  adoption-contract gate.

## Decision records

Decision records are the machine-readable side of an ADR or of an
implementation milestone. They are documents: a record does not prove behavior.
The tests, and the CI run of the pull request that changes them, do.

Most records are read by no code. These are read by a test:

- `adoption-contract-architecture.json`: `scripts/adoption/validate-architecture.py`
- `browser-build-architecture.json`: `packages/gutenberg/scripts/verify-dependency-lock.py`
  and `verify-differential-profile.py`
- `generated-output-vcs-implementation.json`:
  `scripts/generated-output-vcs/test-production-integration.py`
- `hxx-architecture.json`: `packages/hxx/scripts/verify-dependency-lock.py`
- `reflaxe-php-qualification.json`: `scripts/compiler-qualification/qualification.py`
- `semantic-collector-architecture.json`: `scripts/semantic-collector/test-contract.py`

Until 2026-12-01 this directory also held `evidence/` receipts, which recorded
past CI runs, and the checks that compared them with these records. Pull
request #21 removed them (Beads `wordpresshx-4uh.4`): the CI run of a pull
request is now the evidence for its change. The receipts remain in Git history.
Older documents still name receipts such as `SDK-024-PRIVATE-PHP-RUNTIME`; read
those names as historical labels.

What each record covers:

- `package-topology.json` is the accepted ADR-003 public-artifact, source-module, dependency-direction, and independent-versioning map. Its `not-published` claim and `publicationAuthorized: false` are deliberate; topology acceptance is not a registry release.
- `php-emission-policy.json` is the accepted ADR-005 semantic file/symbol/edge
  classification, native public PHP ABI, bounded private stock-Haxe lane,
  adapter, HXX, evidence, stop, and pre-G8 migration/removal lock. Its G1
  evidence remains `not-tested`, stock-Haxe output is not guaranteed after
  `1.0`, and publication remains blocked.
- `runtime-support-packaging.json` is ADR-018's accepted per-deployable,
  dependency-closed private-support contract. It derives a stable private PHP
  prefix and authoritative class map from typed Haxe project/module authority,
  discards stock Haxe's process-global front controller, guards the exact
  process-wide polyfill ABI before private boot, keeps the MVP runtime Composer
  graph empty, and forbids a shared site runtime. Its executable prototype does
  not implement SDK-024, admit runtime Composer packages, retain the stock-Haxe
  lane after `1.0`, or claim production support.
- `private-runtime-implementation.json` records SDK-024's production
  integration of that contract. A single typed Haxe static method reference
  selects a dependency-closed stock-Haxe PHP closure; the CLI derives its
  per-plugin 96-bit prefix, exact class map, guarded polyfill boundary, native
  public adapter, artifact inventory, and ownership metadata. The zero-argument
  plugin declaration still packages no private runtime. This bounded title
  filter proof does not claim arbitrary Haxe-to-PHP coverage, admitted runtime
  Composer packages, qualified license approval, post-`1.0` retention, or
  production support.
- `php-quality-implementation.json` records SDK-026's Haxe-inferred,
  complete-stage generated-PHP gate. The CLI authenticates an exact Composer,
  PHPCS/WPCS, PHPCompatibility, PHPStan, and WordPress-stub graph, applies
  versioned public/private policies before publication (in `wphx dev`, only
  `php -l` before publication and the full gate after it), and owns a
  canonical report bound to every emitted plugin artifact. Projects maintain no PHP tool
  configuration; a failed or tampered policy has no publication authority.
- `hxx-architecture.json` is the accepted ADR-011 inline-authoring, parser-selection, generic-PHP/WordPress lowering ownership, safety, density, escape-hatch, and no-runtime lock. SDK-080 resolves its parser closure through `packages/hxx/dependency-lock.json` and proves only the bounded parser-adapter prototype; native lowering remains owned by later evidence beads.
- `browser-build-architecture.json` is the accepted ADR-013 strict TS/TSX
  primary lane, bounded classic Genes differential, exact project
  Node/npm/TypeScript tuple, public export/DCE retention, normal WordPress
  package externalization, and final-asset authority lock. SDK-031 through
  SDK-035 provide the bounded strict fixture, Gutenberg HXX, bundle/asset
  parity, source-map, and classic runtime evidence. That evidence does not
  broaden the explicit fixture corpus into a universal output switch or a
  production-support claim.
- `source-correlation-architecture.json` is the accepted ADR-014 content-bound
  PHP range-map, package source-index, browser composition/two-stage fallback,
  offline trace, logical-path, and debug-retention lock. SDK-025 implements the
  native PHP path and SDK-034 implements the exact esbuild/real-Chromium browser
  path. G2.4 projects the same contract through the exact SDK-033 entry and the
  official development/production commands into a private debug companion.
  None of these bounded results is general production support.
- `semantic-plan-architecture.json` is the accepted ADR-006 canonical plan,
  content-addressed node-schema registry, stable identity/source-span,
  build-time extension, and staged-emitter boundary. Its two-node contract
  fixture proves schema/canonicalization/traceability rules only; it remains a
  historical contract record and does not retroactively claim the SDK-040
  implementation.
- `schema-codec-architecture.json` is ADR-009's single-authority contract for
  the closed Haxe schema IR, missing/null/default semantics, exact validators,
  explicitly related native sanitizers, deterministic issues, adjacent
  migrations, and fail-closed PHP/Genes/REST/Gutenberg projections. Its
  executable builder fixture proves a bounded cross-target slice; ergonomic
  macro derivation and production target emitters remain follow-up work.
- `output-context-architecture.json` is ADR-012's corrected exact-context trust
  and conversion graph. It keeps text, attribute, URL, textarea, policy-branded
  rich HTML, JSON document, HTML script data, typed CSS, and compiler markup
  terminal and non-interchangeable; inline styles and stylesheet assets have
  separate grammars, and the unsafe raw target remains withheld. Its generated
  runtime plan is consumed by Genes/React and stock-Haxe PHP/clean WordPress
  7.0. The final Oracle rereview accepted the bounded architecture with F001
  through F009 closed. Production SDK types and lowerers remain follow-up
  implementation work.
- `unsafe-boundary-policy.json` is ADR-019's proposed closed waiver,
  reconciliation, expiry, artifact-propagation, and release-stop authority. A
  waiver is temporary visibility, never a safe type or support claim; public
  APIs, recommended examples, routine HXX, and critical/high risk remain
  unwaivable. No product code reads a waiver yet; the synthetic-waiver
  validator was removed in wordpresshx-4uh.7.
- `adoption-contract-architecture.json` is ADR-015's proposed no-execution,
  complete-binding source precedence, precise-or-omitted contract, scoped
  capability, native-provider ownership, and app-local/companion-layer lock.
  Its synthetic fixture validates three bindings, four omissions, one conflict,
  four compile-negative boundaries, and the independent mutations counted in
  the record, across Haxe, Genes/strict TypeScript/Node, and PHP. It does not
  implement a production generator, execute or admit a real provider, test
  WordPress, or authorize production support; fresh independent review remains
  pending.
- `semantic-collector-architecture.json` is the SDK-040 implementation lock for
  typed module/hook/resource/public-environment declarations, compilation-server
  metadata recovery, canonical plan and input-sidecar generation, exact-profile
  validation, and the SDK-043/044 development-loop handoff. It does not claim a
  production emitter, target publication, or real `wphx dev` service loop.
- `generated-artifact-ownership.json` is the accepted ADR-007 exact-path/hash
  authority, portable path confinement, complete-stage, manifest-last journal,
  recovery, clean, and adoption lock. Its temporary-filesystem harness validates
  the historical contract. `ownership-implementation.json` records the SDK-041
  Haxe/Genes implementation, its exact runtime profile, and its bounded locked
  Linux filesystem evidence; target emitters remain later work.
- `generated-output-vcs-policy.json` is ADR-017's accepted role-based policy for
  SDK goldens, default regenerated consumer output, explicit per-root consumer
  commit opt-in, drift review, and invariant clean release regeneration. Its
  Git/ZIP rehearsal is synthetic policy evidence; SDK-101 remains responsible
  for production WordPress packaging, SBOM, provenance, and installation.
- `generated-output-vcs-implementation.json` records SDK-045.3's production
  `wphx generated-output enable/check` path. It admits only exact configured
  root IDs, keeps Haxe and locks authoritative, commits a static self-digested
  policy plus project-specific CI workflow, and compares selected
  manifest-bound trees after rebuilding a clean local Git HEAD clone.
  Distribution archives and release trust stay outside this consumer option.
- `project-cli-architecture.json` is the accepted ADR-016 bootstrap, exact-lock,
  effective-input, `wphx` command/stage/event, isolated compiler-server, and
  one-command development-loop lock. Its synthetic transcript proves dry-run,
  last-good, reload-order, and shutdown semantics. The separate
  `project-cli-implementation.json` records SDK-043's real bounded Haxe/Genes
  command, exact input resolver, read-only modes, and ownership publication.
- `scaffold-implementation.json` records SDK-045.1's Haxe-first `wphx new site`
  and `wphx init` foundation: one-slug derivation, exact typed dry-runs,
  same-filesystem staging, collision/link refusal, marker-bounded hand-owned
  edits, and exact rollback. Native site/plugin/block producers and public
  package installation remain explicit non-claims.
- `plugin-scaffold-implementation.json` records SDK-045.2's Haxe-first
  `wphx new plugin` path: a zero-argument typed declaration derives ordinary
  metadata, the existing structured WordPress PHP profile emits readable
  native files, and the established owner publishes a deterministic plugin ZIP.
  It covers compile-server reuse and clean WordPress activation, while hooks
  beyond bootstrap and public package installation remain non-claims.
- `dev-loop-implementation.json` records SDK-044's real compile/watch core:
  managed project-local compiler lifecycle, effective-graph subscriptions,
  coalesced serialized rebuilds, input-stability checks, last-good retention,
  clean compiler shutdown, and strictly typed external-service supervision with
  bounded readiness, collision-safe ports, restart, and reverse shutdown. It
  records the implemented POSIX process-group boundary, its SDK-owned stable
  group-leader sentinel, and exact-Node local child/grandchild plus rapid
  payload-exit regressions separately from the pending hosted Linux rerun and
  unimplemented Windows Job Object adapter. Windows external services fail
  closed rather than reverting to direct-child ownership. It
  also records the Haxe-derived `wp70-release` provider's exact image lock,
  private generated Compose configuration, secret interpolation, and bounded
  lifecycle. Its controlled process/configuration proof is distinct from a real
  `wphx dev` WordPress-container run. It also records the Haxe-authored,
  Genes-emitted embedded reload client, capability-protected loopback stream,
  private development MU-plugin, and controlled-boundary real-Chromium proof.
  The optional Next.js adapter remains an explicit non-claim.
- `plugin-development-implementation.json` records SDK-044.3's ceremony-free
  generated-plugin development path. The current compiler `PluginPlan` is the
  sole inference authority; plain `wphx dev` revalidates the exact emitted
  plugin tree, mounts it read-only, performs a fresh WordPress install and
  native activation before readiness, retains the active last-good generation,
  reloads only after a complete publication, and removes all owned Docker and
  private runtime resources. It does not broaden this bounded plugin proof into
  a complete generated-site, Next.js, or production-support claim.
- `deterministic-build-implementation.json` records SDK-042's Haxe/Genes
  reproducibility report, fixed-representation unsigned ZIP writer, complete
  owned-generation comparator, two-fresh-root gate, and safe additive
  migration from the SDK-043 metadata-only output-root set.
- `reflaxe-php-qualification.json` records the candidate inventory for
  qualifying `reflaxe.php` against the upstream Haxe test suite. Active
  qualification remains unproven.
- `release-support-policy.json` is the accepted ADR-021 finite-channel,
  exact-matrix, ownership, deprecation, security, contribution, release, and
  immutable-rollback contract. Its empty supported-version list and disabled
  publication flags are deliberate stable blockers, not placeholders. Its
  contribution policy was amended on 2026-12-01: every change now lands through
  its own pull request.

The G1.2 PHP readability review materials live under
`review/g1-php-readability/`. The tracked packet binds ordinary generated PHP,
non-Haxe callers, native exception stacks, exact Haxe correlations, authoring
sources, and evidence records to implementation commit
`d6f74f9ac009862f0f65b2a46c67b69999b7fea9`. The independent review accepted it
on 2026-07-26; `reviewer-receipt.json` records the result.
