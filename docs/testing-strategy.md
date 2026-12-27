# Behavior-first testing strategy

WordPressHx has several products in one repository. A generated PHP fixture, a
real WordPress installation, a Gutenberg browser flow, and a deterministic ZIP
can all be green while proving different things. This strategy makes those
differences explicit so a failure is easier to diagnose and a narrow success
cannot be reported as broader compatibility.

The CI workflow files under [`.github/workflows/`](../.github/workflows/) are
the authority for what runs. The earlier JSON strategy manifest, its validator
and path selector, and the evidence receipts it read were retired on 2026-12-01
(`wordpresshx-4uh.4`); this document keeps the layer descriptions.

The design is an incremental adoption of the verified
`consolidated-testing` `2026-07-31-v3` reference. The reference informs this
repository; it is not a runtime, build, release, or floating sibling dependency.
Existing test runners and hosted workflows remain authoritative for what they
actually execute.

## The practical workflow

For a meaningful bug fix or behavior change:

1. Describe a concrete scenario: starting conditions, action or compilation
   path, observable result, edge or error behavior, owning product surface, and
   protected claim.
2. Choose the smallest test that can still observe the defect. Demonstrate that
   it is red for the expected reason before the implementation changes.
3. State where the expected result comes from. A specification, manually
   reviewed minimum, pinned upstream implementation, invariant, or real native
   consumer can be an oracle. The production code under test cannot generate
   its own expectation.
4. Make the focused owner green and refactor.
5. Run one narrow real path across the important generated-language or
   framework boundary. This path is the tracer bullet.
6. Run the broader scorecard owners affected by the change. Retain a compact
   system or browser regression when it protects a real public behavior.
7. For compiler representation, runtime, ABI, package publication, security,
   migration, or claim changes, perform a review pass distinct from the
   implementation. Record findings and dispositions.

A separate red commit is optional. The Bead or durable implementation note must
retain the pre-fix command and concise intended failure. When scaffolding has no
natural red state, use a controlled mutation or document why sensitivity has to
be proven another way.

## Independent product surfaces

These five scorecards are intentionally separate. Their full fields, owners,
profiles, oracles, last clean proofs, skips, and residual risks live in the
machine-checked manifest.

Owner membership is reciprocal: an owner that declares a surface must appear
in that scorecard, and no scorecard may borrow an owner that declares a
different surface. Each clean proof names its exact workflow, job, run, commit,
and covered owners. An owner without matching proof is listed explicitly under
`unprovenOwners`. The scaffolded REST plugin's ZIP is now installed,
activated, deactivated, and deleted through WordPress 7.0's own plugin
installer by `scripts/scaffold/test-plugin-rest.py`. The ZIPs of the block and
markup plugins are checked only against their published files, by
`test-plugin-blocks.py` and `test-plugin-markup.py`, not installed.
`scripts/examples/test-first-vertical.py` uploads the next version of Recipe
Cards over the old one, and the old one back. A change of what a site has
stored (migration) remains unproven.

| Surface | Current evidence | Current limit |
| --- | --- | --- |
| `compiler-adapter` | Typed generic PHP IR/printer fixtures, an ordinary-Haxe → custom Reflaxe driver → mapped PHP → native PHP tracer, a typed semantic matrix with a stock-Haxe/PHP numeric-control-flow differential, clean package consumer, WordPress emitter fixtures, and bounded contract/output adapters | The real driver path admits only the matrix’s exact records; runtime/stdlib breadth and official Haxe target qualification remain unproved |
| `wordpress-runtime-abi` | Exact PHP lanes plus clean WordPress 7.0/MySQL/MariaDB activation, hook, filter, REST, block, reflection, reference, and error observations | No general WordPress compatibility, version range, theme, full-site, or production claim |
| `package-install` | Deterministic internal compiler/plugin packages, ownership replay, two generated showcase plugins installed on WordPress, and the REST plugin's `wphx build` ZIP installed through WordPress 7.0's `Plugin_Upgrader` (PclZip and ZipArchive), activated, deactivated, and deleted; Recipe Cards updated and rolled back on the upload screen; block and markup plugin ZIPs compared with their published files | No public SDK package, theme/full-site package, upgrade matrix, SBOM, notices, or release proof |
| `gutenberg-browser` | Strict Genes output, real Gutenberg editor and data registry, compact Chromium flows, accessibility, focus, and fatal-error checks | No general Gutenberg, Interactivity API, browser matrix, or production claim |
| `migration-downstream` | Profile/generated-output mutations, static-block migration, and bounded adoption/downstream fixtures | No production adoption generator, real provider portfolio, or broad downstream compatibility |

The compiler scorecard's last hosted checkpoint covers 70 exact records. It
includes compiler-proven, signed-32-bit-safe constant `Int` multiplication.
Repository bootstrap run `31396992882` provides that proof. Haxe job
`93482228206` ran at commit
`2dc95ecefbc51e70d879282f1a67eabdc45e91da`. This result does not advance
WordPress compatibility, official Haxe target qualification, or publication.

Official Haxe target qualification applies only to the actual compiler-facing
surface. WordPress, package, or browser success cannot substitute for a custom
Haxe-to-PHP compiler result. Conversely, a future regular-Haxe compiler result
will not prove WordPress ABI, installation, or Gutenberg behavior.

## Test layers and the double lock

The lowest faithful layer means the cheapest layer that still contains the
failure being protected:

- Static checks own formatting, strict types, closed schemas, manifests,
  freshness, workflow policy, security, and release blockers. They sit outside
  any focused/integration/E2E ratio.
- Focused owners diagnose parsers, macros, validation, lowering, emitters,
  diagnostics, codecs, source mapping, and deterministic contracts.
- Vertical owners compile authored Haxe, generate native output, run the target
  check/build, cross the package or framework boundary, and observe the real
  runtime.
- System and browser owners exist only when installation, process behavior,
  WordPress, Gutenberg, or the browser is the lowest faithful observer.

When a WordPress or browser test exposes a compiler/generator defect, preserve
the real-boundary proof and add a focused deterministic owner where one exists.
The focused test answers “which rule broke?” while the vertical test answers
“does generated output cross the real boundary?” A user-visible E2E remains
only when it protects a distinct user promise.

The first ordinary-Haxe PHP tracer follows this rule directly. Its manually
reviewed PHP/stdout minimum and independent range-map reader diagnose lowering
and correlation, while native `php -l` and execution retain the real boundary.
Each expanded semantic subject remains local-only until a clean workflow runs
its exact command. The 64-record array-length subject passed its exact hosted
compiler and PHP lane in run `31372128871`. The 65-record array-push subject
passed the same clean lane in run `31377424790`. The 66-record indexed-write
subject passed it in run `31381746528`. The 67-record non-empty-pop subject
passed it in run `31386245792`. The 69-record subtraction and grouping subject
passed its exact clean lane in run `31391174754`. The current 70-record
multiplication subject passed its exact clean lane in run `31396992882`.
Older hosted subjects remain historical authority for their own bytes only and
are not borrowed by a newer compiler, typed-IR, or WordPress claim.

The incremental runtime owner extends that path without changing the claim
model. `semantic-capabilities.json` is regenerated from a typed compiler-owned
registry. The current local subject lists 78 admitted, 6 explicitly
unsupported, and 7 unverified capabilities across 13 categories. Its
differential fixture checks signed 32-bit `Int` addition, subtraction,
multiplication, and unary negation. Safe constant expressions use native PHP.
Runtime expressions use the compiler-owned helper. The fixture also checks an
initialized local, equality, and `if/else`. It checks required `Int` parameters
and returns. It also checks a source-owned cross-module static call, explicit
assignment, `Int <=`, and pre-test `while`. The array subset uses one fixed
`Array<Int>` literal and compiler-proven constant reads. Stock Haxe 4.3.7 and
exact PHP 8.4.7 operate the same fixture. It reads array length only from that proven local and lowers it to
native PHP `count`. It also lowers a direct result-discarded push to native PHP
append syntax. The fixture proves the new length and value after the push.
It also lowers one proven indexed write to native PHP assignment syntax.
It lowers one direct result-discarded pop to native PHP `array_pop` only after
it proves that the owned array is not empty. It then reduces the exact length
before it checks later reads. Pop return use, empty pop, control-flow mutation,
and access to the removed index remain negative owners. Dynamic, out-of-bounds,
and branch writes remain negative owners. Push return values and mutation
inside control flow also remain negative owners. An inline
String array remains a negative owner. The fixture checks UTF-8
String literals, exact String-only
concatenation, a typed String local, value equality, printing, and conversion of
Haxe character positions into UTF-8 source-map byte ranges. Its first owned
runtime helper lowers non-null `String.length` to an on-demand mapped PHP
artifact, proves a non-BMP rocket counts as one scalar under stock Haxe and
native PHP, and rejects malformed UTF-8 without warning leakage; all other
String runtime operations remain withheld. The Bool slice
checks literals, an initialized local, logical negation, a direct condition,
required non-null parameters/return, and a source-owned call without admitting
PHP truthiness. It also observes lazy `&&`/`||` evaluation with a side-effecting
probe and a mixed `(a || b) && c` expression whose typed PHP grouping prevents
target-precedence drift. A third module now exercises the first narrow object
tracer: a private constructor-set `String` field, required `String` constructor
and instance method, source-owned object local/construction, field read, and
instance call. Mutable fields and inheritance have stock-Haxe-valid negative
owners and publish no partial target files. A lexical callback now exercises a required unary
`String -> String` closure, explicit read-only `String` capture, native typed
PHP closure syntax, direct invocation, and separate source correlation for the
closure body. Unsupported arity, non-String/nested closure shapes, and mutable
captured Strings are stock-Haxe-valid negative owners. Empty PHP stderr remains
part of the contract, so warnings and fatals cannot be retried or normalized
away. Signatures outside the admitted `Int`/`Bool`/`String` subset, optional parameters without a constant default, foreign calls,
dynamic array indices, out-of-bounds reads, and implicit
String coercion of anything but an `Int` are compile-negative owners and publish no partial PHP. The
String signature slice additionally lowers required non-null String
parameters/returns and source-owned calls to native PHP `string`; the Bool
signature slice does the same with native PHP `bool`. Stock-Haxe-valid null
arguments to non-null signatures and foreign String/Bool calls fail before
publication. The bounded nullable slice admits only `Null<String>` locals,
required source-owned parameters/calls, and strict null equality/inequality,
emitting PHP `?string`, `null`, `===`, and `!==`. `Null<Int>`, nullable mutation,
other nullable domains, and weak handwritten PHP await separately owned
runtime/adapter contracts. Broader array and Unicode operations remain outside
this subject. The local extension also exercises one unary source-owned
`Null<String> -> Null<String>` return and call; a two-parameter nullable return
and `Null<Int>` return remain compile-negative. Every compile-negative
fixture must first run successfully under stock Haxe with empty stderr, so a
malformed source program cannot be mistaken for a compiler limitation.

The numeric extension checks grouping and signed 32-bit results. Stock Haxe
and generated PHP produce `3` for `9 - 4 - 2`. Both runtimes produce `7` for
`9 - (4 - 2)`. The generated PHP keeps the required parentheses.

Runtime addition and subtraction use one compiler-owned helper. The helper
wraps both overflow directions to the Haxe `Int` range. Safe constant
expressions keep native PHP operators. The exact profile requires 64-bit PHP
integers and rejects another integer width.

Runtime multiplication uses the same compiler-owned helper. The focused cases
cover an ordinary product and three signed 32-bit wrap boundaries. Safe
constant products keep native PHP multiplication. Runtime negation covers an
ordinary value and the minimum signed `Int`; safe constant negation keeps
native PHP. Float multiplication and negation fail before target output. The
remainder slice now accepts a runtime `Int` dividend when the divisor is a
compiler-proven nonzero constant. Runtime or zero divisors and broad numeric
behavior remain outside this subject.

The division slice accepts a runtime `Int` dividend only when the divisor is a
compiler-proven nonzero constant. It truncates toward zero. The compiler-owned
`Int32` helper returns the Haxe result for the minimum signed `Int` divided by `-1`.
Runtime and zero divisors remain compile-negative.

The Bool equality slice passes exact typed Bool operands through the existing
Bool validator. It lowers Haxe `==` and `!=` to PHP `===` and `!==`. A
stock-Haxe-valid Bool/null comparison remains compile-negative. Mixed values,
truthiness, and object identity remain outside this subject.

The ordering extension checks exact `Int` `<`, `>`, and `>=` conditions
through one nested branch. Both operands must already pass the admitted `Int`
expression validator. Float ordering has a compile-negative owner. The current
86-record subject adds exact non-null String `>=`. It emits
`strcmp(left, right) >= 0` to avoid PHP numeric-String coercion. The transcript
checks numeric-looking values, equality, a false reverse case, and multi-byte
UTF-8 ordering. A stock-Haxe-valid `Null<String>` fixture fails before PHP
output. The exact PHP 7.4.33/8.4.7 matrix passed hosted run `32653961861` for
the 86-record subject. The 85-record String `>` subject passed run
`32599678054` and remains the immediate hosted predecessor.

The module-output tracer is a separate behavior owner. It begins with the same
two-module Haxe source but protects artifact topology rather than adding a new
language-semantic claim: every owned type receives a collision-safe PHP path and
exact map, the complete typed static-reference graph determines a callback-order-
independent bootstrap, and the exact `php74-modern-v1` profile owns syntax and
native-type policy. Its focused owner exercises graph/path/profile and generated-
file ownership failures. Its generic vertical executes the emitted bootstrap;
the downstream `wordpress-reflaxe-module-package` vertical then validates and
packages that exact graph, extracts the deterministic plugin-shaped ZIP, and
executes the packaged PHP. The package scorecard gains only this one-way package
boundary. No real WordPress runtime/ABI result is inferred because the proof does
not boot WordPress.

Mocks are useful when the mocked component is not the claim. A mock that removes
WordPress bootstrap, PHP reference semantics, package installation, Gutenberg
state, or browser behavior cannot prove that boundary.

## Representative behavior-first workflow

The ADR-009/ADR-012 JSON repair is the first durable example because it was a
real regression, not a code change invented to demonstrate process.

### Scenario and red state

- Preconditions: a non-strict or foreign caller can provide a typed `WireValue`
  to the final JSON sink, including malformed shapes and exact nesting limits.
- Action: the codec returns a value, the checked encoder validates and snapshots
  it, and `OutputSinks` creates the terminal plan.
- Required result: every modeled success must decode under PHP
  `JSON_THROW_ON_ERROR` and JavaScript `JSON.parse`.
- Edge result: public raw-success construction, 65 nested containers, invalid
  Unicode, null/malformed values, duplicates, cycles, and unsupported domains
  reject without bytes or an escaping exception.
- Protected claim: within this bounded prototype, successful JSON bytes have
  one sink-owned construction path and are accepted by both native decoders.

At reviewed commit `0e01ab5e18fe023e43f2d45e1052bdccef658f05`,
`JsonPlan.success(schemaId, encoded)` was public. The negative fixture did not
exist in that historical tree, so the controlled sensitivity replay copies the
current fixture unchanged over the historical source and compiles it with the
same classpath. That subject exits zero; the current tree exits one with
`JsonPlan has no field success`. Run the exact proof with:

```bash
bash scripts/testing/reproduce-json-plan-red.sh
```

The earlier
[`ORACLE-REREVIEW.md`](../review/oracle/results/adr012-f004-rereview-0e01ab5/ORACLE-REREVIEW.md)
is the independent finding and negative-test design; it is not represented as
if it had executed the later overlay.

### Oracle and tracer bullet

The expectation is independent of the checked encoder. Manually authored
boundary vectors are decoded by PHP and JavaScript's native JSON parsers; React
and WordPress consume the resulting plan at their native sinks. The tracer is:

```text
Haxe TodoCard codec
  -> WireValue
  -> CanonicalWireJson.encodeChecked
  -> private JsonPlan
  -> generated native plan
  -> PHP, JavaScript, WordPress, and React observers
```

The focused owner is the contracts boundary corpus plus compile-negative
fixtures. `bash scripts/output-context/test.sh` retains the real cross-target
boundary. The repair is implemented and hosted gates pass, but
`wordpresshx-g4.1.1` remains open until a fresh content-addressed independent
rereview accepts the corrected commit. This workflow does not authorize
publication or broaden the prototype claim.

## Feedback rings

The rings describe who owns evidence and when it should run. They do not create
a second test implementation or imply that the current topology is already
optimized.

| Ring | Current owner | Initial observed state |
| --- | --- | --- |
| R0 focused/editor | The active semantic owner selected from the manifest | Contract architecture first/repeat sample: 0.10s/0.04s |
| R1 local smoke | A representative surface tracer, normally the focused owner followed by its real vertical | WordPress PHP emitter/native caller first/repeat: 3.07s/2.49s |
| R2 required pull request | The repository bootstrap, security and license jobs, and the other jobs that the change can affect | Local repository policy first/repeat: 86.82s/71.35s; hosted, a pull request runs only the jobs its changed files can affect |
| R3 affected extended | Exact WordPress, browser, package, adoption, and platform owners selected by risk | Chosen per pull request from its changed paths (see below); individual workflows are manually dispatchable |
| R4 main full | Every current-primary hosted workflow on each `main` push | Clean baseline critical path: 905s; Haxe 904s and WordPress runtime 709s |
| R5 release | Clean final artifact, consumer install, and every claimed exact matrix | Withheld; the release-policy command proves publication remains blocked, not that a release works |

These are single samples, not p50/p95 measurements or budgets. The local full
output-context run reached its Haxe/Genes/React proof, then was stopped after
the local Docker daemon did not enter the WordPress lane. The clean hosted
Output-context workflow completed in 98s and is the complete-system baseline
for that environment.

After the strategy change and its shallow-history portability correction, the
same local R0/R1/R2 first/repeat commands measured 0.07s/0.05s,
2.66s/2.50s, and 107.51s/79.23s. The spread is retained as observation rather
than presented as an optimization result.

They are also deliberately called first invocation and immediate repeat—not
“cold” and “warm.” The repository did not have a controlled pre-change
cache/artifact reset protocol, and inventing one after the measurement would
not make the historical sample cold. The controlled cold/warm and p50/p95
observation planned in `wordpresshx-sdk-plan.3.6` was dropped on 2026-12-01;
changes to the CI layout now rest on step and lane times read from the hosted
job logs.

A pull request skips the jobs and lanes that its changed files cannot affect,
and each push to `main` still runs every one of them. [Which jobs a pull
request runs](#which-jobs-a-pull-request-runs) states the rule and its cost.

The `haxe` job in `repository.yml` runs twenty lanes in parallel, each with
a 15-minute timeout; on a slow runner each should still finish in about 11
minutes. Each check runs once, in one lane. Eleven lanes share
`scripts/scaffold/test-production.sh`, which takes lane names (`checks`,
`api-content`, `agents`, `editor`, `core`, `rest`, `blocks`, `nested`, `supports`,
`panel`, `settings`, `admin`, `markup`, `content`, `queries`, `theme`, `npm`; no name runs
all of them) and prints the setup time and each lane's time. `haxe
(scaffold)` runs `checks queries`: the checks include the `hooks` part of
`packages/cli/scripts/test-project-api.py` (hooks, REST routes, settings,
notices, lifecycle, admin URLs, the error codes and the plugin plans) and
`packages/cli/scripts/test-admin-pages.py` (the compile errors and generated
PHP of admin pages).
`haxe (scaffold-editor)` runs `editor`, the editor entry test, which takes
about six minutes on its own, `haxe (scaffold-core)` runs `core`, `haxe
(plugins-rest-settings)` runs `rest settings admin`, `haxe (plugins-blocks)` runs
`blocks agents`: the block lane, which takes five to seven minutes on its own,
then `packages/cli/scripts/test-agent-instructions.py`, which builds the examples in
the `AGENTS.md` of a new plugin and a new theme, `haxe (compiler)`
runs `markup` after its compiler checks, `haxe (gutenberg)` runs `content`
after its own, `haxe (plugins-nested)` runs
`nested`, the blocks that hold blocks, which take about seven minutes on
their own, `haxe (plugins-supports)` runs `supports panel`, typed block
supports and block styles and the block editor's panels for typed post meta,
`haxe (project-api)` runs `api-content`, the `content` part of
`test-project-api.py` (blocks, the editor, markup, themes, templates, post
types, reads and translations), and `haxe (scaffold-theme)` runs `theme npm`:
the classic theme written in Haxe, in WordPress 7.0 and Chromium, then npm
packages in the browser code of a plugin (`scripts/scaffold/test-npm-packages.py`,
without WordPress), with a 13-minute step timeout. `theme` and `api-content`
shared one lane until they ran into that timeout on a slow runner. The theme lane also
requests each PHP file of the built themes by its own URL, and shows that a
copy without the `ABSPATH` lines fails that check. The `queries`,
`markup` and `content` lanes ran with `blocks` and with `rest settings` until
those two jobs took 12 minutes on slow runners (wordpresshx-b6l); they moved
to the two jobs whose own steps left the most room. `content` moved again, to
`haxe (gutenberg)`, when `haxe (compiler)` ran into its timeout on a slow
runner (wordpresshx-r40r). `test-project-api.py` takes its part
as an argument and runs both with none; it was split in two when the whole
test, at about seven minutes, pushed `haxe (scaffold)` past its timeout. Each job
repeats the shared setup (tools, downloads and one `wphx` build, about one
minute). When one of these jobs nears its timeout, pair the lanes again from
the printed times before raising the timeout. Look first for checks that wait
for each other without need. The refusal checks of `rest`, `settings` and
`admin` rewrite a project and build it, about a hundred times in all;
`on_project_copies` in `test-plugin-production.py` runs them on a copy of the
project for each processor. The compiles of the `checks` lane and of `markup`
that do not depend on each other run through `run_checks` in
`scripts/lib/parallel_checks.py`, which reports every check that fails. A check
that measures time or memory runs alone. `haxe (examples)` builds the example plugins with
`wphx`, those that do not depend on each other at the same time, and checks
them in WordPress. `haxe (current-wordpress)` runs the Recipe Cards check in
the current WordPress release, 7.2 (`test-first-vertical.sh --current-wordpress`);
all other lanes use 7.0. For a new release, change the image
`wordpressCurrentPhp84` in `docker/images.lock.json` and
`docker/wordpress/compose.current.yml`. `haxe (editor-dev)`,
`haxe (dev-warm)`, `haxe (dev-saves)`, `haxe (dev-bundle-1)`,
`haxe (dev-bundle-2)` and `haxe (dev-php)` build `wphx` once each and run the checks of `wphx dev` that need no Docker.
`haxe (dev-bundle-1)` and `haxe (dev-bundle-2)` each run one part of
`test-dev-bundle-reuse.py`, about four minutes. In one session the check took up
to nine minutes, its step's limit, and once ran into it on a slow runner
(wordpresshx-khj.1.157). `haxe (dev-warm)` runs the two parts of
`test-warm-server.py` one after the other, each with a step limit of its own.
Without `--part`, either script runs both parts. `haxe (gutenberg)`
runs the HXX, browser profile and React checks. The `block.json`, static block
and i18n scripts of `packages/gutenberg` run once, in the `wordpress-runtime`
job: their compile checks first, then WordPress 7.0. `--skip-wordpress` leaves
out only the WordPress part, for a local run (wordpresshx-k7g1).
That job runs in two parts at the same time, `server` and `editor`, each with a
15-minute timeout; as one job it once reached that limit on a slow runner
(wordpresshx-340i). The static block script compiles its
refused fixtures at the same time, one for each processor; the two scripts of
`compiler/wordpress` that use several databases start a site for each at the
same time; and the scripts that bundle in the pinned Node container share one
`npm ci`, made by `install-container-tooling.sh` and mounted read-only.

Every job runs Node 22.17.0, the floor of the supported Node range. The
`node-range` job runs `node (24.24.0)` and `node (26.1.0)` in parallel: each
runs the README quick start on that Node with its npm 11, then
`scripts/examples/test-node-range.py`, which compares Recipe Cards built there
with a build on 22.17.0, byte for byte, and checks that Node 22.14.0, outside
the range, gets a warning and not a failure. Then it runs six of the `wphx
dev` checks of the dev lanes on that Node, because users run `wphx dev` on
their own Node: the Haxe client, watch start, tool, unchanged-publish, PHP
quality and shutdown checks, which depend on Node's file watching, child
processes and signals. Only what that proof needs runs there; every other
check runs once, on 22.17.0.

The `cross-platform` jobs build `wphx` and Recipe Cards on ubuntu-24.04
and on macos-15-intel (both x86_64), the macOS one in another time zone and
locale, and `cross-platform (compare)` requires every file of `build/` and
`dist/` to have the same bytes (`scripts/examples/test-cross-platform-build.py`).
The `haxe (cli-foundation)` job checks the ZIP's compressor on hard cases, with zlib and
Python as the readers (`packages/cli/test/deflate`).

The `plugin-costs` job builds the benchmark's own copy of Recipe Cards
(`benchmarks/recipe-cards-haxe`, which stays as it is while the example grows)
and its hand-written twin, and runs
`benchmarks/measure-costs.sh`: sizes, the work of a WordPress 7.0 request and
request times, and on `main` also build times ([benchmarks/costs.md](../benchmarks/costs.md)).
It fails when the two plugins do not answer four pages and each route alike, when the Haxe
build makes more database queries than the twin, and when the ZIP, the editor script or the number of PHP files that a public page loads
passes its limit (`LIMITS` in `benchmarks/measure-costs.py`). It has no limit
on a time.

### Which jobs a pull request runs

The account's runners run only a few jobs at a time. When every pull request
started all of the about 30 jobs of `repository.yml`, each one waited two hours or more for
its result, whatever it changed. Since `wordpresshx-4uh.19`, a pull request
runs only the jobs and `haxe` lanes that its changed files can affect:

- The `affected` job runs `scripts/ci/affected-lanes.py` on the paths that the
  pull request changes (`git diff --name-only --no-renames`, so a moved file
  counts at its old path and at its new one). The `RULES` table in that file is
  the one place that maps paths to lanes. Each path takes the lanes of the
  first rule that matches it.
- `repository`, `security` and `license-policy` have no condition, so they run
  on every pull request.
  The `security` job's npm advisory check audits only the lock files that the
  pull request changes, or all of them when it changes the reviewed document or
  the check; on `main` it audits all of them. A new advisory
  therefore fails `main`, not a pull request that has nothing to do with it.
- Each other job has an `if:` that reads the `affected` job's `skip` output.
  The `haxe` job also removes the lanes in `haxe-exclude` from its matrix, and
  is skipped as a whole when no lane is affected.
- A push to `main`, a manual run and a merge-queue run skip nothing.

The rules, in the order the script applies them:

| Changed path | Runs, beyond `repository`, `security` and `license-policy` |
| --- | --- |
| `compiler/`, `packages/cli/src`, `packages/cli/project-api`, `packages/cli/profiles`, `packages/hxx`, `packages/gutenberg/src`, `.github/`, `scripts/ci`, any `.haxerc`, `haxe_libraries`, `package.json` or lock file | every job and lane |
| `docs/themes.md`, whose commands `test-theme.py` runs | `haxe (scaffold-theme)` |
| `packages/cli/README.md`, whose table of error codes `test-project-api.py` checks | `haxe (scaffold)` |
| one lane's own test scripts and fixtures | that lane, and every other lane that runs or imports them: `scripts/scaffold/test-theme.py` runs `haxe (scaffold-theme)`; `packages/cli/scripts/test-project-api.py` runs `haxe (scaffold)` and `haxe (project-api)`, which run its two parts; `scripts/examples/test-quick-start.sh` runs `haxe (cli)` and `node-range`; `packages/cli/scripts/test-dev-doctor.py` runs `haxe (dev-saves)` and `node-range`; `packages/cli/scripts/test-dev-bundle-reuse.py` runs `haxe (dev-bundle-1)` and `haxe (dev-bundle-2)` |
| scripts that only the three jobs above run, such as `scripts/security` and `scripts/hooks` | nothing more |
| `benchmarks/`, but for its Markdown, `count-density.py` and the one-file twin, which run nothing more | `plugin-costs` |
| `fixtures/`, `examples/<project>/`, `profiles/`, `generated/`, `LICENSES/`, `manifests/`, `schemas/`, `tooling/` and the test folders of `packages/`, where no earlier rule names them | every job and lane; Markdown there is test data too |
| `docs/` and every other Markdown file | nothing more |
| any other path | every job and lane |

Shared helpers have no narrow rule, so they run every lane:
`packages/cli/scripts/build.sh`, `test-warm-server.py`, `scripts/lib`,
`scripts/php-quality/install.sh`, `scripts/docker` and the like. Run
`python3 scripts/ci/affected-lanes.py --base origin/main` to see what the
committed changes of a branch would run, and why.

The cost: a pull request no longer shows that the lanes it skips still pass.
A skip is only as right as its rule. When a rule leaves out a lane that a file
really affects, the pull request merges without that lane, and the full run
on `main` right after the merge is the first to fail; then fix the rule as
well as the code. The rules stay conservative to keep this rare, and any path
that no rule names runs everything. On a pull request, the script also fails
when a rule names a lane that `repository.yml` does not have, or when the
workflow has a lane that no rule names, so a new lane needs its rules before
its pull request can pass. `scripts/ci/test-affected-lanes.py`, a step of the
`repository` job, checks the table with hand-written cases. The
`Output-context safety` and `Windows development service ownership` workflows
are separate and unchanged: they still run on every pull request that changes
more than docs.

## Executable examples

Examples are QA assets only at the tier they execute:

- Tier A, flagship application: compile/generate, strict target checks, package
  resolution, production build, process boot, runtime smoke, and compact
  distinctive E2E.
- Tier B, capability showcase: compile/build/run and one distinctive
  system/browser assertion when runtime behavior is advertised.
- Tier C, compile-only snippet: compile/typecheck only; never runtime evidence.

The editor sidebar and Todo data-store lab are Tier B capability showcases:
`bash scripts/examples/test-editor-examples.sh` builds `examples/editor-sidebar`
and `examples/todo-data-store-lab` with `wphx build`, installs each ZIP in
exact WordPress 7.0 through `Plugin_Upgrader`, and runs their distinctive
browser flows. The package scripts `packages/gutenberg/scripts/test-editor-plugin.sh`
and `test-data-store.sh` check the Gutenberg SDK's editor and data-store
surface on raw-SDK fixtures (`packages/gutenberg/test/editor-plugin-fixture`
and `data-store-fixture`) without WordPress; they cannot support the
examples' runtime claim. Todo Studio remains a planned Tier A flagship; the
in-memory data-store lab cannot borrow that claim.
The first-vertical plugin (`examples/first-vertical`) is a Tier B capability
showcase: `bash scripts/examples/test-first-vertical.sh` builds it with
`wphx build`, installs its ZIP in exact WordPress 7.0, and checks its post type
and taxonomy, hooks, routes, settings page, and blocks, in the editor and on the
front end, for five kinds of user. Its one route that writes is checked for who
may correct which recipe, and for bodies that it must refuse without a change in
the database. It then
installs the same ZIP in WordPress 7.0 on PHP 7.4.33, the PHP floor of the
generated header, repeats the checks over HTTP and the removal there, and
fails on any message in PHP's log or output outside a page; three changed
copies of the ZIP show that it does fail. The editor and the translation are
not repeated on PHP 7.4. On both PHP versions it also sends hostile requests:
the URL of each PHP file of the plugin, a recipe whose name is markup, a mistyped
block attribute, and a changed settings form. On PHP 7.4 a copy of the ZIP without the
protections shows that each of these checks fails. `SECURITY.md` lists which
test covers each trust boundary. `python3 scripts/examples/test-first-vertical.py
--php-floor <recipe-cards.zip>` runs only that part.
Both checks scan the ZIPs of their examples for secrets with
`scripts/security/scan-built-zips.py` before they install them, and
`scripts/scaffold/test-theme.py` does so for Quiet Press, so they need the
pinned gitleaks. The variants that these checks also build are not scanned. `scripts/security/test-scan-built-zips.py`, in
the security job, plants made-up keys in small ZIPs and checks that each is
reported.
`bash scripts/examples/test-quick-start.sh` runs the root README's quick start
on the same example: the documented CLI build and `npm link`, `wphx build`,
and `wphx dev` until its ready line, one public route over HTTP, and a clean
Ctrl-C exit that keeps the site's volumes. It does not exercise rebuilds, the block, or the settings page
under `wphx dev`.

Typed internationalization has one cross-layer system owner:
`bash packages/gutenberg/scripts/test-i18n.sh`. It starts with literal catalog
and compile-failure contracts, verifies deterministic POT, Jed JSON, GNU MO,
native PHP, browser bundle, and package metadata independently, then observes a
Spanish message with context and plurals in WordPress 7.0 server, front-end,
and block-editor paths. The `--skip-wordpress` form proves only the compile,
artifact, package, and static portions. It does not prove runtime translation
loading, other plural rules, other WordPress versions, or publication.

## Accessibility

`scripts/testing/accessibility.mjs` holds the checks that a browser lane
makes on the part of a page that WordPressHx or its author's code wrote.
WordPress's own menu and toolbar are outside each check's scope. On an admin
page WordPress moves the notices into that part, so its own are inside.

- **axe-core** (4.10.2, in `packages/gutenberg/build-tooling/package-lock.json`)
  with the rules for WCAG 2.0, 2.1 and 2.2, levels A and AA, which WordPress's
  accessibility coding standards ask of new code. Three rules outside those
  tags are on too: that a control's name has the words on it (WCAG 2.5.3, which
  axe calls experimental), and that headings are neither empty nor skip a
  level. A finding of any impact fails, and so does
  an element that axe cannot decide about, unless the lane lists it with the
  reason why it is right. One finding is left out: the size of
  a checkbox or a radio button in a `<label>`, because axe does not count the
  label, which takes the click too.
- **The keyboard**: the lane goes from WordPress's skip link through every
  control with Tab. A hand-written list says which role and name each stop has.
  At each stop the control must be in view, and a person must see that it has
  the focus: pictures of the control and the 8 pixels around it, with and
  without the focus in an order drawn by chance, must differ in a pixel that
  nothing else changes. With 22 pictures, a change that has nothing to do with
  the focus passes for one less than once in a million stops. A color that
  differs by at most 16 of 255 steps counts as the same. The text cursor and
  the selected text do not count. For the pictures without the focus the check
  takes it away for a moment, so the page gets `blur` and `focus` events. A
  failure says whether the control looks the same or the page did not stop
  changing, and has pictures as data URLs. Above those 16 steps, the check does
  not measure how clear the difference is.
  `scripts/testing/accessibility-pages-playwright.mjs`, in the
  `plugins-supports` lane, tries the check on small pages written by hand.
- **Messages**: the notice after a form has the role `status` or `alert`. This
  does not show that a screen reader says it.

Each lane then breaks its open page, one attribute at a time (a label, a role,
a `tabindex`, the focus style, a color, a size), and requires that the check
for it fails.

| Surface | Lane | What it checks |
| --- | --- | --- |
| Admin page (`AdminPage.of`) | `plugins-rest-settings`, `test-plugin-admin-page.py` | all of the above, in the page's body |
| Settings page, with its intro and the plugin's notices | `plugins-rest-settings`, `test-plugin-settings.py` | axe and the keyboard. "Settings saved." is WordPress's notice and has no role |
| Recipe Cards: the edit views of its blocks in the editor, inserted with the slash command, the panel of a recipe's fields, and the public pages | `examples`, `first-vertical-accessibility-playwright.mjs` | axe and the keyboard. The panels that WordPress shows for a block's `supports` are not checked, and axe cannot decide the contrast inside the editor's canvas |
| Editor sidebars of two examples | `examples`, `test-editor-examples.py` | axe and the keyboard, in the sidebar |
| Meta panels | `plugins-supports`, `test-plugin-meta-panel.py` | axe and the keyboard, in the panels |
| Haxe theme | `scaffold-theme`, `theme-playwright.mjs` | axe on the whole home page and one post; the skip link and the landmarks |

axe finds only a part of what is wrong with a page, so a green lane does not
mean that a page is accessible. A person must do the
[checklist](accessibility-checklist.md), and nobody has done it yet.

The compiler refuses two mistakes that the source alone shows: an `<img>`
without `alt`, and an `<input>` in a form without a label (server HXX,
`packages/hxx/README.md`).

No lane compares screenshots with a baseline. The exact HTML is already
compared, and the checks above report what a changed picture would show about
the focus, the contrast and the size of a control. A baseline would also
change with every update of WordPress, the browser or a font, and somebody
must judge each change. Whether that is worth its upkeep is an open question
for the owner (`wordpresshx-sdk-094.1`).

## Oracles, snapshots, and generated artifacts

Every new or materially changed expectation names its authority in the Bead,
fixture manifest, or evidence receipt. Strong sources include:

- pinned public WordPress, PHP, Gutenberg, Haxe, or package behavior;
- a manually authored minimal expectation reviewed for meaning;
- a pinned differential implementation;
- an invariant such as byte-identical clean replay or round trip;
- a previously accepted content-addressed artifact; or
- a real independent consumer.

Do not update a snapshot only because generation changed. First classify the
semantic difference, identify the independent oracle, and run the strict target
or real runtime owner. Expected WordPress globals, includes, references, and
public ABI shapes must come from pinned upstream/public behavior or independent
native fixtures, not from the generated output being checked.

## Failures, retries, and quarantine

Deterministic compiler, target check, PHP warning/fatal, WordPress error, test
assertion, and browser console/page/request failure exits nonzero on its first
attempt. Automatic retries may not turn it green. A diagnostic retry is allowed
only for a plausibly infrastructural or nondeterministic failure and must retain
the original attempt.

Network fetches are the one exception, and they are not tests. A download or
install that is safe to repeat (haxelib install, lix download, npm ci, docker
pull, a Composer or WordPress download) runs through `scripts/ci/fetch.sh`. Each
attempt has a time limit (120 s by default), and the helper makes at most three
attempts, 10 s apart. When all three fail, its last line is
`network fetch failed after 3 attempts: <command>`. `scripts/ci/test-fetch.sh`
tests the helper. A Python check that downloads pinned upstream files calls
`scripts/lib/upstream_download.py`, which makes five attempts in about two minutes,
but only after an error that can pass (HTTP 429 or 5xx, a timeout, a connection
or DNS error); the check then compares the bytes with its pin once.
`scripts/ci/test-upstream-download.py` tests it. A command that checks behavior never goes through the helper,
even when it uses the network. In the workflows, each setup or install step
also has its own `timeout-minutes`, well below the job's timeout, so a stalled
action fails under its own step name.

Every WordPress lane starts its containers through
`scripts/wordpress/start-containers.py`. When they do not start, it prints the
state, the last health checks and the log of each container that failed, before
the lane removes them. It does not start them a second time.
`scripts/wordpress/test-start-containers.sh` tests it without Docker.

There are no strategy-recognized quarantines today. A future quarantine needs a
stable test ID, owner, Bead, reason, first/last failure evidence, expiry,
nonblocking execution lane, and nonpassing claim contribution. A quarantine is
never a compatibility pass.

Recent workflow success/failure counts are development history, not a flake
rate: the repository does not yet classify failures by cause. Selector misses,
unique failure yield, diagnosis time, E2E-to-focused conversion, retry state,
and comparable cold/warm p50/p95 samples remain follow-up telemetry.

## Claims and remaining work

This strategy justifies evidence attribution and Tier B example
classification. It does not broaden any compiler, WordPress,
package, browser, migration, release, or production-support claim.

Deferred work remains in the owning Beads:

- `wordpresshx-sdk-plan.3`: the shortest complete Haxe-only WordPress product
  vertical and future Tier A flagship evidence;
- `wordpresshx-g4.1.1`: fresh independent acceptance of the JSON boundary
  repair;
- `wordpresshx-g6.1` and `wordpresshx-sdk-072`: production adoption and
  downstream contracts;
- `wordpresshx-sdk-plan.2`: final artifact licensing, notices, and publication
  authority; and
- `wordpresshx-sdk-plan.3.6`: selector observation, causal failure
  classification, comparable p50/p95 timings, diagnosis time, and any future
  promotion decision.
