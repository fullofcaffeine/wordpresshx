# Browser compiler pin and ownership

The SDK's browser compiler authority is the separate, generic [genes-ts repository](https://github.com/fullofcaffeine/genes-ts). The immutable SDK-030 audit baseline is `genes-ts` `v1.33.0`:

- commit `7999b7cff09f78ebb8e09c3db6e221beb141b67b`;
- Git tree `5ec14a28160ae676d24e6092ace8f1d2a4ad6dc5`;
- released `submit.zip` SHA-256 `4bf2d2d1046ee5a99830ef31158a90033bfa521da12eb1d5ecd136b35b4fd145`.

The machine-readable lock is [`manifests/upstream.lock.json`](../../manifests/upstream.lock.json).

SDK-031's Gutenberg/browser package used the later immutable `genes-ts`
`v1.36.3` release, admitted through the generalized Array-index fix of
upstream PR #3. Keeping both records is intentional: SDK-030 explains the
compiler selection, while SDK-031 proved the exact compiler version used by
the strict WordPress browser fixture.
The admission, strict-output, DCE, runtime, and reproducibility checks run as
`bash packages/gutenberg/scripts/test.sh`.

G2.5 supersedes that package-local compiler input with immutable Genes
`v1.38.0` without rewriting SDK-031's historical evidence. Its adoption receipt binds that immutable release,
the generic linked JSX protocol, the generalized upstream compatibility PR,
an empty SDK-owned weak-type inventory, and fresh replays of every affected
browser/CLI gate. The baseline selection in `manifests/upstream.lock.json`
remains `v1.33.0`.

Genes `v1.41.4` (release commit `98a51bdb7a5a1e31002b9ba47855d41905ea48ef`)
added the generalized React/hook foundation merged in upstream PR #74.
WordPressHx consumes the shared context, dependency-list, and state-tuple
contracts while retaining React 18 or WordPress-specific adapters whose
semantics are not identical. `@wordpress/element` remains the runtime provider.

## One pin

Since `wordpresshx-sdk-plan.7.1` (December 2026) the repository has one Genes
pin: the `compiler` entry of
[`packages/gutenberg/dependency-lock.json`](../../packages/gutenberg/dependency-lock.json),
which names the release's version, tag, commit, tree, and release archive size
and SHA-256. Before that, the wphx CLI built with Genes 1.38.0 while the editor
half and the Gutenberg package used 1.41.4, and project locks recorded the
1.38.0 identity for builds that compiled with 1.41.4. Everything else derives
from the entry:

- `scripts/lib/genes_pin.py write` generates the Lix files
  `packages/cli/haxe_libraries/genes-ts.hxml` and
  `packages/gutenberg/haxe_libraries/genes-ts.hxml`, and
  `scripts/check-repository.sh` fails when either was not regenerated;
- the CLI embeds the entry (`profiles/wphx.hxml`) and writes it as
  `compiler.genes` into the project lock of every new project, and the scaffold
  test requires the committed example and fixture locks to match;
- the test, source-correlation and adoption scripts, and the Windows workflow,
  read the entry instead of repeating its values;
- `packages/gutenberg/scripts/verify-dependency-lock.py` (network mode) reads
  the tag from GitHub and requires the same commit, tree, archive and Haxe
  dependencies, and that the commit descends from the SDK-030 audit commit.

`python3 scripts/lib/genes_pin.py set vX.Y.Z` moves the pin to another
release with the same network checks. A new Genes source also needs its
license evidence in `LICENSES/evidence/component-license-evidence.json`.

The lock used to carry the admission history of each pin (the SDK-030
baseline, upstream PRs #3, #10, #42, #74 and #106, and the previous releases)
as hand-typed values that the verifier compared with copies of themselves. That
history now lives in Git and in this document; only the descent from the
SDK-030 audit commit is still checked.

## Genes 2.x

The pin then moved from 1.41.4 to Genes `v2.4.0` with one `set` call. The
release notes from 1.41.5 to 2.4.0 declare two breaking changes, and neither
reaches WordPressHx. Value imports from split React modules change only under
`-D genes.react_refresh_modules` (2.0.0), which no profile here sets. The
development-session endpoint may now use stdio (2.2.0), and WordPressHx does
not use the `@genes-ts/tooling` development session. Every Genes API that the
HXX lowerer and the Gutenberg bindings use is still present:

- the JSX markers `__jsx`, `__frag`, `__hxxChildJsx` and `__hxxChildFrag`;
- `genes.react.{Element,Context,State,DependencyList}` and
  `genes.ts.{Unknown,Imports}`;
- the metadata `@:genes.jsxComponentProps`, `@:genes.compilerInternal`,
  `@:genes.semanticOnly` and `@:genes.jsxNode`;
- the defines `genes.ts`, `genes.ts.no_extension`, `genes.library`,
  `genes.no_extension` and `genes.react.(no_)inline_markup`.

For the three examples, the generated editor code changes in two ways. Every
emitted file now ends with a newline (1.50.2). The Genes runtime's method
closure cache reads `o.hx__closures__[id]` without `?? null`, and the next
line's `f == null` treats a missing entry the same way. The minified editor
bundles differ only by that expression and by names the minifier picked. Genes
2.3.12 and 2.4.0 give byte-identical editor output for all three examples;
2.4.0's only compiler change concerns native `async`, which WordPressHx does not
use.

The upgrade brings the shared after-typing walk (1.52.36), provider-typedef
validation once per generation (1.52.34), the cold-build cuts (1.54.x), and
warm replay of unchanged modules and module requests on a warm Haxe server
(1.57 to 2.3.12). The dev loop does not yet use the development-session tooling.

SDK-035 originally closed the representative React differential with immutable
Genes 1.36.3; G2.5 replayed and extended it under Genes 1.38.0, and GXR-01
replays the compiler half under Genes 1.41.4. One SDK-owned Haxe/HXX facade is emitted as strict TSX and as
classic JavaScript plus declarations, consumed under strict TypeScript 5.9.3,
and executed through pure functions, React SSR, a mounted hook, and a real
click. The clean replay and all four isolated runtime transcripts match. The
comparison is intentionally corpus-scoped; classic output is neither the
default production lane nor a universal fallback. The check runs as
`bash packages/gutenberg/scripts/test-differential.sh`.

ADR-013 selects how that compiler enters WordPress projects. Its
machine-readable contract is
[`manifests/browser-build-architecture.json`](../../manifests/browser-build-architecture.json):
strict split ESM TS/TSX is primary, classic ESM JS plus declarations is a
bounded semantic differential, explicit Genes library roots retain public
exports through DCE, and normal WordPress tooling owns externalization and
final asset metadata.

## Genes 2.7.1

In December 2026 the pin moved from 2.4.0 to Genes `v2.7.1` (commit
`5fa1a48f3ad44c9b7adaf67e0d91ba9e6d617d50`) with one `set` call. The release
notes from 2.5.0 to 2.7.1 declare no breaking change.

What was compared, built once with each Genes:

- the plugin folders and ZIPs of the three examples and of a new plugin with
  one block (`wphx new plugin` plus the `packages/cli/test/plugin-blocks`
  views) are the same bytes. Beside the plugin folder, `build/wordpress` holds
  two build records, `.wphx/effective-inputs.json` and `_GeneratedFiles.json`,
  which record the Genes release, directly or through digests, and so differ;
- the wphx CLI's JavaScript differs only in the dependency lock that it embeds;
- the output digests in `packages/gutenberg/test/expected/` and the source-map
  columns that the two source-correlation checks expect did not change.

These cover the examples, the test fixtures and the SDK's own browser code.
Other code can compile differently: for example
[genes-ts #294](https://github.com/fullofcaffeine/genes-ts/pull/294) changes
the TypeScript of a `genes.react.State` whose value is a function, and no
example or test holds one.

Cold compiles cost less.
[genes-ts #315](https://github.com/fullofcaffeine/genes-ts/pull/315) (2.6.0)
removes a cost that Haxe 4.3.7 adds for each `${...}` in a single-quoted
string: it reads the expression again after a run of spaces as long as the
expression's offset in its file. Genes's own compile-time code had about 710
of them, so every cold compile paid this cost. It explains most of the
cold editor-compile slowdown from Genes 1.41.4 to 2.4.0 that the Bead
`wordpresshx-sdk-plan.7.8` measured. Measured on 2026-12-17 on a 12-core Mac at
a load average of 10 to 19, with 2.4.0 and 2.7.1 run in turns, medians of 5
runs (15 for the warm rebuild):

| What | 2.4.0 | 2.7.1 |
| --- | --- | --- |
| cold editor compile of Recipe Cards (`examples/first-vertical`): CPU instructions | 47.4 billion | 20.0 billion |
| the same: user CPU time | 4.3 s | 2.0 s |
| warm editor rebuild after a text edit in a block view: CPU time of the compile server | 1.42 s | 0.93 s |
| cold `wphx build` of Recipe Cards: CPU time | 22.1 s | 18.7 s |
| cold `wphx build` of a new plugin with one block: CPU time | 11.5 s | 7.9 s |

The editor compile is the block script's compile that `wphx build` runs, given
to the Haxe 4.3.7 binary directly. The warm rebuild sends the same compile to a
`haxe --wait` server after a text edit; unlike `wphx dev`, it runs the Haxe
binary without the Lix shim and empties the output directories before each
request. The CPU time of a build counts its child processes. Instruction
counts varied by less than 0.5%, and 2.7.1 used less CPU in every paired build
round and in 14 of the 15 warm rounds. Wall times varied too much under this
load to give one figure: the cold editor compile took 4.3 to 6.0 s with 2.4.0
and 2.1 to 3.0 s with 2.7.1; the ranges of the other wall times overlap. The
warm rebuild's gain is not explained by #315, whose cost a warm server pays
once; it may come from the 2.5.x changes below, but this was not measured.
For comparison, `wordpresshx-sdk-plan.7.8` recorded 35.7 billion instructions
for the same compile with Genes 1.41.4.

Other changes that reach WordPressHx:

- Go to definition in the editor answers the declared name.
  [genes-ts #311](https://github.com/fullofcaffeine/genes-ts/pull/311) (2.6.0)
  keeps the position of a name when a Genes macro rebuilds the code. Before it,
  in every module that Genes compiled, a definition request on a value such as
  `BlockCategory.Widgets` selected the whole declaration
  `var Widgets = "widgets";`; Haxe without Genes selects `Widgets`.
  `packages/cli/scripts/test-display-requests.py` checks this.
- The 2.5.x performance changes
  ([#314](https://github.com/fullofcaffeine/genes-ts/pull/314),
  [#317](https://github.com/fullofcaffeine/genes-ts/pull/317) and
  [#320](https://github.com/fullofcaffeine/genes-ts/pull/320) to
  [#327](https://github.com/fullofcaffeine/genes-ts/pull/327)) mostly concern
  `-D genes.dev_incremental`, which no profile here sets, but some of them
  change code that runs in every compile (the warm-request guards and
  `Module.fieldsOf`).

Changes that WordPressHx does not use:

- `genes.LeadingComment.value`
  ([genes-ts #312](https://github.com/fullofcaffeine/genes-ts/pull/312))
  prints a block comment before one expression, such as a `translators:`
  comment before a translation call. Translator comments in plugins
  (`wordpresshx-khj.1.70`) can use it.
- The compile-time check for HXX list items without a `key`
  ([genes-ts #313](https://github.com/fullofcaffeine/genes-ts/pull/313),
  `GTS-REACT-KEY-001`) never sees WordPressHx markup, for two reasons. Genes
  checks only classes whose markup its own `genes.react.JSX.jsx` macro
  expanded, and it counts only the markers that macro writes at the root of a
  markup literal (`__hxxJsx`, `__hxxFrag`). WordPressHx's `BrowserHxxLowerer`
  writes its own markers: `__jsx` and `__frag` at the root, and
  `__hxxChildJsx` and `__hxxChildFrag` for nested children. The
  editor compile of `examples/todo-data-store-lab`, whose `<for>` list items
  have no `key`, still passes with `-D genes.react.list_keys=error`
  (`wordpresshx-sdk-plan.7.19`).
- [#316](https://github.com/fullofcaffeine/genes-ts/pull/316) adds React hooks
  that WordPressHx does not bind.

[#318](https://github.com/fullofcaffeine/genes-ts/pull/318) gives a position
to diagnostics of generated module-function requests, and
[#319](https://github.com/fullofcaffeine/genes-ts/pull/319) keeps the position
of a field's name on a warm server for every field that Genes's global build
macro rewrites. WordPressHx's tests do not exercise a case that either one
changes.

## Evidence boundary

The supported upstream release gate passed with Haxe 4.3.7, Node 20, Yarn 1.22.22, TypeScript 5.5.4/6.0.2/7.0.2, classic JavaScript output, strict TypeScript output, ts2hx, security scans, and real Playwright runs. Node 22 upstream smoke/classic lanes and CodeQL also passed.

Haxe `5.0.0-preview.1` is an explicitly non-blocking upstream experiment. Its job failed on preview macro/library API incompatibilities (`ExprDef`, `tink.OutcomeTools`, and `ClassBuilder` were unavailable). That failure is not represented as supported Haxe 4.3.7 evidence, and this SDK makes no Haxe 5 browser-compiler claim.

This pin resolves the older PRD snapshot discrepancy between a `v1.13.0`-era full-port lock and later `1.32.0` package metadata. Neither historical value is used implicitly.

The compiler release toolchain and generated-project toolchain are separate.
SDK-030's exact local replay used Node 20.19.3 and Yarn 1.22.22. The selected
WordPress project tuple is Node 22.17.0, npm 10.9.2, and TypeScript 5.9.3:
WordPress 7.0's source admits that Node/npm line, embedded Gutenberg selects
TypeScript 5.9.3, and the checksum-locked Node image reports those exact
versions. SDK-031 must still prove the project tuple against the strict
fixture; the ADR is not runtime compatibility evidence.

## Ownership rule

WordPress package maps, handles, profiles, metadata, and build integration belong in this SDK. Generic lowering, TypeScript/JavaScript semantics, module behavior, source maps, declarations, and ts2hx compiler behavior belong in genes-ts.

The concrete extraction rubric and the current React, external-HXX,
public-root-manifest, source-map-consumer, and typing-policy candidate review
are documented in
[`genes-extraction-review.md`](genes-extraction-review.md). A candidate is not
upstream merely because it could be reused; it needs a framework-neutral API,
neutral Genes fixtures, and downstream regression proof.

ADR-014 keeps each Genes/bundler layer in standard Source Map v3, but requires
the SDK package index to authenticate the exact files and layer order. A final
JS-to-Haxe map is admitted only for the exact entry/mode after deliberate
development and minified throws pass; otherwise the supported result is an
explicit JS-to-TS/TSX-to-Haxe two-stage chain. SDK-034 now proves that contract
for its original Genes 1.36.3/esbuild 0.27.2 fixture in real Chromium, including
the two-stage fallback and production retention. That receipt is not evidence
for webpack or Next.js. `wordpresshx-g2.4` owns the exact official
`@wordpress/scripts` projection, and SDK-113 must admit each future NextJsHx
adapter/entry/mode independently.

If SDK work exposes a generic compiler defect:

1. reduce it to a fixture with no WordPress or SDK dependency;
2. create an isolated worktree from the genes-ts authority repository;
3. implement and test both strict TypeScript and classic JavaScript behavior;
4. run the full upstream release gate and all directly affected lanes;
5. open an upstream PR only after the worktree is clean and regressions are green;
6. update the active package lock only to an immutable merged commit or release
   and record the PR/receipt without rewriting the earlier selection receipt.

No genes-ts change or PR was needed to establish the historical `v1.33.0`
baseline. SDK-031 later exposed a generic `Array<T>` indexed-read issue under
TypeScript's `noUncheckedIndexedAccess`; the fix was reduced without WordPress
symbols, tested across strict TypeScript, classic Genes, standard Haxe, and
supported TypeScript versions, then merged as upstream PR #3. Release builds
consume the resulting immutable release/commit, never the floating sibling
checkout.

SDK-035 found no generic compiler defect. It reuses the released Genes JSX
intent contract and records the upstream `DualJsxMain.hx` fixture only as an
immutable concept reference; no source bytes or sibling checkout enter the
build. The SDK-owned HXX parser disables Genes' second source-markup parser in
both differential profiles, while Genes remains the sole owner of TSX and
classic JavaScript printing.

SDK-063 follows the same boundary for editor extensions. An SDK-owned exact
catalog overlay admits public WordPress editor, plugin-registry, data, and
component contracts without changing the SDK-032 base catalog or Genes. Haxe
owns branded editor identities, direct-return HXX, and the thin typed facades;
Genes owns TSX emission; the official WordPress build owns externalization and
asset metadata; WordPress owns registration, SlotFill, the editor store, and
runtime focus behavior. The real WordPress 7.0/Chromium check runs as
`bash packages/gutenberg/scripts/test-editor-plugin.sh`.

## Upgrade and rollback

`python3 scripts/lib/genes_pin.py set vX.Y.Z` moves the SDK to another release of Genes, newer or older, and CI then checks that release; that an older release once passed proves nothing about the SDK of today. A project that a `wphx` with other tools wrote its lock for is refused until its author runs `wphx lock` ([ADR-016](../adr/016-project-and-cli-configuration.md)).
