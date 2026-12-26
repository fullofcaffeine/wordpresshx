# Research: the same SDK in other languages, and what makes WordPressHx worth choosing

Date: 2026-12-26. Tracker: `wordpresshx-khj.2.22` (research epic `wordpresshx-khj.2`). Status: research only. Nothing here is scheduled or decided, and none of it may displace the production goal (`wordpresshx-khj`).

The owner asked three things: how WordPressHx becomes the best way to build for WordPress, so that even Automattic would use it; whether the same SDK could later exist in TypeScript or Rust, with its compilers, perhaps through hxhx and the project's own compilers; and whether the way of working can become a reusable template. Six agents wrote independent memos, two others attacked them, and a last one wrote this report. It continues [the study of 2026-12-03](typescript-edition-and-wordpress-port.md).

How to read it: **[verified]** means that a panel member read the file or the page, **[inferred]** is a judgment from facts, and **[unverified]** was not checked. Nothing was built or run. After the panel, these claims were checked again: the current WordPress version (7.2, from WordPress.org's version API), the plan rules without a macro import, the README's words about the unmeasured comparison, and the stop list of hxhx. Paths without a repository name are in this repository; `../name` is a neighbouring one.

## 1. The answer in ten sentences or fewer

1. Finishing the Haxe product (epic `wordpresshx-khj`) beats every design studied; no memo found one person who asks for a TypeScript or Rust edition, and the product has no outside user yet ("Pre-release, to evaluate only", `README.md:12`) [verified].
2. The real competitor is an agent that writes plain PHP and TypeScript with official WordPress guidance, and the project has not measured itself against it (`README.md:104`) [verified]; that comparison should come before any research on other languages.
3. "Same SDK in another language" is possible only as a second front end that writes the same plugin plan (the JSON description of a plugin), not as a translation of the SDK's source: the checks are Haxe macros, and macros do not exist in compiled output [verified by the layering, section 4].
4. The 2026-12-03 study was too pessimistic on one point and right on another: some checks already run on plain data outside the compiler (`PluginPlanRules.hx`, 2,238 lines, no macro import) [verified], but checks inside function bodies do not cross.
5. The server function body is unsolved in every design; the only route that exists today is hand-written PHP, which brings back two languages on the server.
6. A Rust or Go authoring edition has no visible user: WordPress hosts run PHP and editors run JavaScript [inferred].
7. hxhx is not on any path now: it has not reached its own milestone F2, and its owner stop list bars this kind of work until then (`../haxe.ocaml/AGENTS.md:39-61`) [verified].
8. No spin-off now; one paper experiment costs no build and tells whether a TypeScript edition or an external checker keeps enough checks to be worth a tracer.
9. The way of working is worth keeping as a template, but as one page of guidance when a real port starts; it becomes a general tool only after a second project of a different kind has reused it.

## 2. The idea, untangled

| Question inside the request | Short answer |
|---|---|
| a. How does WordPressHx become the best way to build for WordPress? | By evidence, not by more languages: current WordPress versions, a real ported plugin, a measured agent comparison, a tested way out, wider coverage. Section 3. |
| b. What would "Automattic uses it" mean? | Nobody found any statement from Automattic or core [nothing found]. The panel's proposed measurable meaning: one contribution accepted upstream by core and one outside plugin author. Adoption of Haxe as a language there is unlikely [inferred, no source]. |
| c. Can the same SDK be offered in TypeScript or Rust? | TypeScript: partly, as a front end that writes the plan; it keeps declaration checks and loses body checks. Rust or Go: no case. Section 4. |
| d. Must the compiler also exist in Rust? | No. Authors never see the tool's language. That is a distribution question, and an npm package with a Haxe binary per platform answers it without research. Section 5. |
| e. Is hxhx plus reflaxe.rust/go the route? | Not now and not soon. Section 5. |
| f. Spin-off? | Not before a tracer passes. Section 6. |
| g. AI leverage tool? | Two different things are mixed: (1) the SDK as a tool for agents (`wphx check --json`), unmeasured; (2) a method for agent-run ports, which six sibling projects already share. Section 7. |
| h. A blueprint in Caf, the owner's workflow framework? | Later, and only the method, not the compilers. Section 7. |

## 3. What would make WordPressHx the best way to build for WordPress

What is truly new in the product is that it checks the seams no existing tool checks: a misspelt hook name, a route without a permission rule, `block.json` against editor against PHP render, the escaper chosen by position (`README.md` "Why not plain WordPress?") [verified]. Everything below serves to prove or widen that.

Facts that shape the ranking:
- WordPress 7.2 was released on 2026-12-08; the SDK tests only 7.0 (`README.md:12`) [verified].
- PHP-only blocks shipped in core 7.0. Their generated controls cover string, number, integer and boolean, which is almost exactly what the SDK's dynamic blocks accept (`docs/what-works.md:396`; https://make.wordpress.org/core/2026/03/03/php-only-block-registration/) [verified]. For the flagship demo, core's free path covers the same ground. A core contributor calls further promises "much too early", so this is a direction, not a finished threat.
- Coverage gaps an agency meets at once: no users, terms or options writes; no block themes or `theme.json`; Interactivity API attributes are compile errors; no npm React components in blocks (`docs/what-works.md` "Not yet") [verified].
- Self-measured costs: 29 s clean build against 1.5 s; 1,489 of 1,494 hook contracts not hand-reviewed [verified by the adoption memo; not re-checked].

Ranked moves:

| # | Move | When |
|---|---|---|
| 1 | Run the agent comparison: same tasks, same model, plain PHP and JS with the official agent skills against WordPressHx; count defects and iterations. It decides whether the checks are worth any language. | Now, inside the goal |
| 2 | Test on WordPress 7.1 and 7.2 and state a lag policy. | Now |
| 3 | Port one real, known, open-source plugin; publish what the checks found. | Now |
| 4 | Package the tool: an npm package with the Haxe binary per platform, so installation is one command. | Now |
| 5 | Document and test the way out, including an honest statement on the readability of callback-body PHP. | Now |
| 6 | Close the coverage gaps agencies hit first (Interactivity API and script modules, richer attributes, npm components, `theme.json`). | Now; already in the goal's stages |
| 7 | Send hook docblock corrections upstream to core. | Now; cheap |
| 8 | Internal hygiene that also helps any later front end: new value rules go into `PluginPlanRules`; complete block metadata moves into the plan; hook contracts get a JSON export. | Now, when it costs nothing |
| 9 | "Haxe invisible": agents write the Haxe, people read generated PHP and TSX. Never costed as a design; the value red team thinks it fits the owner's aim better than a second language [inferred]. | Later, after move 1 |
| 10 | An external checker for existing PHP and TypeScript projects, built from the same contracts. | Later research |
| 11 | A TypeScript authoring front end. | Later research, only if move 1 is positive |

Disagreement: the adoption memo ranks the agent comparison third; both red teams put it first. The report follows the red teams, because every later item depends on its result.

## 4. The same SDK in another language

### Why translation of the source does not work

- Between 39% (inventory, `#if macro` regions) and about half (compilers memo, whole files) of the product source is compile-time Haxe [verified by count, method differs; total size figures disagree between memos, treat as plus or minus 20%]. genes-ts, reflaxe.rust and reflaxe.go compile run-time code; macros disappear.
- What a Rust or Go caller would receive is a runtime port: a generic `Box<T>` becomes `HxRef<Box<T>>` with runtime bounds (`../haxe.rust` snapshot `generics_interface`), and abstracts are erased, so `Meters` becomes `i32` [verified by the compilers memo].
- Prior art agrees: SDKs that serve many languages (jsii, Temporal, Dagger) do not port a compiler. They keep one shared core and a thin layer per language, at the price of weaker types (https://aws.github.io/jsii/user-guides/lib-author/typescript-restrictions) [verified by the prior-art memo; URLs not re-checked by the red teams]. No precedent was found for the whole wish, including user function bodies that become another language [inferred, searches not exhaustive].

### The seam that exists, and how narrow it is

- The plan "names no PHP construct, so another emitter can read it" (`packages/cli/project-api/wordpresshx/plan/PluginPlan.hx:8-11`) [verified]. PHP registration, adapters and the npm REST client are generated from it with no further Haxe compile (`PluginRestClient.hx:44-45`) [verified].
- But the plan reader is not reusable unchanged. It refuses a plan whose source is not the Haxe entry module (`PluginPlanReader.hx:88-91`), walks the source tree (`:912-917`), is called only after a Haxe compile (`PluginMacroRuntime.hx:294`), and a later step checks the plan against Haxe source again (`PluginPrivateRuntimeCompiler.hx:950`) [verified by the technology red team].
- `block.json` is written by the editor compile, not from the plan (`PluginPlan.hx:738-741`) [verified].
- Plan value types are "named as Haxe writes them" (`PluginPlan.hx:263`) [verified].
- The REST adapter reads the Haxe PHP runtime's `HxAnon` and `Array_hx` (`PluginRestAdapter.hx:247`, `:522`) [verified]. Plain PHP handlers need a second adapter family that does not exist.
- The plan is at v29 (`PluginPlanCodec.hx:26`) [verified] after starting near v3 on 2 December [inventory memo's claim]; `schemas/` has no schema for it.

### The designs compared

| Design | Checks that survive | What must be built | Strongest objection |
|---|---|---|---|
| A. Hand port of SDK and compiler to TypeScript | Shape checks through types | Everything again, plus a TypeScript-to-PHP compiler | Two products, one maintainer; the Haxe investment buys nothing |
| B. Front ends write the same plan | Value rules in `PluginPlanRules`; signature checks through generated types | A reader mode not tied to Haxe source; block metadata in the plan; neutral body references; a declaration library; a plain-PHP adapter family | Freezes the product's most active interface; body checks, including escaping by position, are lost |
| C. Haxe hidden behind a TypeScript surface | All, in principle | A translator from TypeScript to Haxe | Refuted: ts2hx is "an experimental inventory and migration-scaffolding tool", "not a lossless source-to-source compiler" (`../genes/tools/ts2hx/README.md:3-5`) [verified] |
| D. One specification, SDKs generated per language | Shape checks | A specification language and generators | A control plane with one consumer; the repository's own "Smallest Effective Design" rule forbids it. Worth keeping: hook contracts as data |
| E. B, staged, Haxe as reference implementation | As B | As B, later | As B; its server story is two languages again |
| F. External checker for plain PHP and TypeScript projects | Hook names and shapes, routes without permission, `block.json` against edit against render [inferred] | Contracts export, PHPStan and ESLint rule packs, one cross-file checker | No body problem, but reuses data, not code; competes with the SDK itself and perhaps with existing PHPStan WordPress extensions [unverified] |
| Rust or Go authoring | Declarations only | Both halves need translation | No user |

**Recommended, if anything is built later: B, staged (E), with F kept as the rival to compare it with.** Not now.

### Code example of the recommended design

```ts
// recipe.plugin.ts  -- evaluated at build time; writes plan JSON
import { plugin, dynamicBlock, int } from "@wordpresshx/declare"; // name is illustrative
import { RecipeEdit } from "./RecipeEdit";                       // ordinary TSX

export default plugin({
  blocks: [dynamicBlock({
    name: "recipes/card",
    attributes: { minutes: int(30) },
    edit: RecipeEdit,                         // typed from `attributes` by inference
    render: php("render/card.php", "recipes_render_card"),
  })],
});
```

```php
// render/card.php -- hand-written; called through a generated, argument-checking adapter
function recipes_render_card( int $minutes ): string {
    return '<p>' . esc_html( (string) $minutes ) . '</p>';
}
```

### What happens to function bodies

| Body | Route | State |
|---|---|---|
| Editor (`edit`, `save`) | Native TSX; nothing is translated | Emission works today: projects can already include hand-written `.tsx` (`ProjectTypeScript.hx`) [verified]. The editor checks do not come along: attribute derivation, save-view analysis (`SaveEffects.hx`) and `Rest.use` typing are macros [verified]. The author keeps what TypeScript inference gives. |
| Server render | Hand-written PHP behind a typed adapter | The adapter mode must be built |
| Server render, alternative: a closed markup subset compiled to PHP | Would keep escaping by context | Not available: the escaping logic is a macro with 22 typer calls (`ServerHxxLowerer.hx:139-492`), and the lowering reads Haxe's typed tree (`PhpTypedAstLowerer.hx`, 4,237 lines) [verified]. It means a new, small, security-critical compiler over the TypeScript checker. Only the PHP tree and printer are reusable (2,629 of 12,627 lines). |
| Route handlers | Hand-written PHP | As above |
| A general TypeScript-to-PHP compiler | Rejected | Known tools are stalled or limited (ts2php; Elephize, last commit June 2024) [verified by the prior-art memo] |
| Bodies in Node or WebAssembly beside PHP | Rejected | Breaks the promise of ordinary WordPress on ordinary hosting |

Where the panel still disagrees:
- The architecture memo holds that a TypeScript edition is "more feasible than the earlier study said". The red teams answer that after the corrections it is a declaration library plus generated types on top of `@wordpress/scripts`, which authors nearly have today [inferred]. Both can be true; the paper experiment in section 6 measures it.
- The prior-art memo read CCXT as proof that restricted TypeScript becomes production PHP. The value red team re-read the page: the dialect is written by maintainers, not users, and the page calls its own transpiler "famously brittle" (https://docs.ccxt.com/blog/one-codebase-six-languages) [verified]. The report treats CCXT as evidence against asking every author to write a dialect.
- The inventory memo wants one published plan schema; the value red team says publication is not free while the format changes. The report keeps the internal changes (metadata in the plan, hooks as JSON) and drops publication.

## 5. The role of hxhx, reflaxe.rust, reflaxe.go and genes-ts

**genes-ts, today:** it is the editor lane of the product and the only one of the four that the SDK ships on. Its output is readable TypeScript that keeps generics and records [verified by the compilers memo]. Generic improvements belong in ../genes.

**hxhx, today:** it cannot run this SDK.
- Milestones F2 (upstream unit suite on JavaScript) and F3 (self-hosting) are not reached; the macro gate stops at `TLazy` and `Compiler.getDefine` (`../haxe.ocaml/README.md:71`, `:80`) [verified].
- "Run `reflaxe.ocaml` through `hxhx`: Not usable yet. Ordinary programs fail" (`README.md:206`) [verified].
- Its two documents disagree on whether macros that need `haxe.macro.Context` run at all [verified by the technology red team].
- At least 7 macro functions the SDK calls are absent, among them `getLocalModule`, `resolvePath`, `reportError` and `fatalError` [verified by grep]; the compilers memo lists 17, of which 10 are unconfirmed.
- One SDK check calls a private hook of the upstream compiler (`EditorNullErrors.hx:60`) [verified], so even the Haxe product is tied to stock Haxe.
- Most PHP bodies come from stock Haxe's PHP target (`PluginPrivateRuntimeCompiler.hx:233`) [verified], so replacing Haxe also needs hxhx's PHP backend, which is frozen.
- hxhx runs project macros as OCaml plugins. A Rust-built hxhx would need a macro executor without OCaml, an open decision (D8) [verified].

**reflaxe.rust and reflaxe.go, today:** both pre-1.0. Their largest evidence is ../beadshx for Go (about 76,000 lines, checked against the original) and ../codex-hxrust for Rust, which says it is not a production replacement [verified by the compilers memo; not re-checked]. No attempt to build hxhx with either was found.

**Later:**
- The only honest reason for "the compiler in Rust" is shipping the tool without a Haxe install. A packaged npm tool reaches the same result now.
- After F2: one probe, the `project-api` fixtures through hxhx, compared with the 15 expected plan files. It needs no PHP backend and gives hxhx a realistic macro test.
- After F3 and a decided macro executor: hxhx through Rust or Go may be asked again.
- The compilers memo's "step 1" (the macro-free back half compiled by genes-ts, reflaxe.go and reflaxe.rust to byte-identical PHP) is refused by both red teams: no decision depends on it, and the printer mixes `String.length` with byte offsets (`PhpPrinter.hx:247-295`), which differ by target for non-ASCII text [inferred]. The report follows the red teams. The compilers memo's opposite view stands as a minority position: it would be a fair stress test for those compilers, but that is their roadmap, not this product's.

## 6. Spin-off, the first experiment, and the stop result

**Spin-off: not now.** A spin-off needs a stable contract to consume, and the plan is at v29 and moving. The project has one maintainer, and a second repository splits that attention. Keep one low-priority research epic.

**First experiment: the survival list. No build, no new code.**
- Input: the 1,498 must-fail programs and the list of 300+ coded errors. They already name the author mistakes any front end should catch.
- Action: sort each coded error into one of four groups: (1) kept by a TypeScript front end through plan rules; (2) kept through ordinary TypeScript inference; (3) kept by an external checker on plain PHP and TypeScript; (4) lost without the Haxe typer.
- Expected result, written before it runs [inferred, from the 2a/2b split and the count that 153 of 387 macro functions in `WordPress.hx` use typed Haxe types]: between one third and two thirds of the coded errors fall in groups 1 and 2. Errors about escaping, save-view content and inner-block relations fall in group 4. Group 3 keeps most of the README's headline table.
- Stop result for a TypeScript edition: groups 1 and 2 hold less than one third, or the headline checks (permission on routes, render against attributes, escaping) are mostly in group 4.
- Stop result for all port research: the agent comparison of section 3 shows no advantage over plain WordPress with official agent skills.

**Second experiment, only if both pass and the release-candidate stage is reached:** one tracer. A block with one attribute, declared in TypeScript, edited in TSX, rendered by hand-written PHP behind a generated adapter, installed in real WordPress, with one wrong attribute reported at the right TypeScript position. Stop if the checks it delivers are no better than what `@wordpress/scripts` users already have, or if it needs a general TypeScript-to-PHP compiler. A spin-off is decided only after this tracer.

## 7. The way of working with AI agents, and the smallest template

**The method the six projects share** [verified in each `AGENTS.md` by the ai-method memo; not re-checked by the red teams]:
- Expected results come from outside the code under test: the Haxe interpreter or upstream Haxe for compilers, the real platform for SDKs.
- One narrow end-to-end path first, then more fixtures.
- A failing test first, at the lowest layer that owns the behavior.
- One task, one pull request, CI as the evidence.
- Refactors only under byte-identical output.
- An independent review at fixed points, because agents converge inside a frame and do not notice when the frame is wrong [inferred].

**Hard lessons:** evidence machinery outgrew the product in ../wordpresshx (`wordpresshx-4uh`); a costly check in ../haxe.ocaml tested the wrong thing for months (`ARCHITECTURE_REVIEW_2026_11_16.md:14-62`). From outside: one agent port gave up on all "must fail" tests until its author intervened (https://lucumr.pocoo.org/2026/1/14/minijinja-go-port/) [verified by the prior-art memo]. For an SDK whose value is its compile errors, the rejected programs with their expected errors are the asset to protect.

**The smallest blueprint: one page, the differential port loop.**
- Inputs: a pinned source, a declared scope, a named oracle per surface, a corpus, a stop list, a licence and provenance rule.
- Stages: oracle first; one real slice; widen by measured gaps; refactor under identical output; independent review at a checkpoint.
- Stop rules: a cap on active fronts; no new evidence machinery; never weaken an assertion; stop when the oracle number is flat.
- Owner decisions: scope, oracle-silent semantics, claims and releases, spin-off, abandonment.

**What a template should hold:** the method, its six inputs, and the owner's decisions. **What stays out:** the corpus and its results, prompts and transcripts, the rules of one compiler, and a receipt for each step, which is the ceremony that two of these projects have just removed.

**Order:** a page of guidance when the first real port starts. A general recipe only after a second project of the other kind, for example a compiler port, reuses it with less work for the owner. If the second use costs as much as the first, the template is not worth keeping.

## 8. Decisions for the owner

Open on 2026-12-26. Each has the panel's recommendation; none is decided.

1. **A second authoring language before the first release?** Default: no. Run the agent comparison inside the current goal first, and reopen only if the checks beat plain WordPress with official agent skills.
2. **What does "Automattic uses it" mean?** Default: one contribution accepted upstream by core and one outside plugin author, not adoption of the language.
3. **Is the plan a public contract?** Default: private and free to change until the release decision of `wordpresshx-khj`. Move block metadata into it and export hook contracts as JSON when convenient; publish no schema.
4. **Research shape and spin-off?** Default: one low-priority research epic; the survival list now-or-later as paper work; one tracer after the release-candidate stage; server bodies in that tracer are hand-written PHP; a spin-off only if the tracer passes. No Rust or Go authoring edition.
5. **hxhx, Rust, Go, and the template?** Default: no promise of WordPressHx depends on hxhx, and nothing starts there before its milestone F2, as its own stop list says; do not run the "portable half" experiment; write one page of guidance when a port starts.

## 9. A second, independent opinion

After the panel finished, a reviewer that runs on another vendor's AI model answered the same five questions. It had not seen this report. It read the repositories and changed nothing.

**It agrees on the main points:**

- Haxe stays the language in which authors write, and TypeScript stays an output for the people who use a plugin.
- The body of a function that must become PHP is the hard part of every other language. In TypeScript it means PHP by hand, JavaScript inside WebAssembly, or a new compiler.
- Only genes-ts has a role now. The Rust and Go compilers come after the first release, and only for small, pure parts. hxhx waits for its own milestones.
- No spin-off before a real user asks for one.
- Agents with WordPressHx must be measured against agents with plain PHP.

**It differs on two points:**

| Question | This report | The second reviewer |
|---|---|---|
| What to try first | Sort the SDK's coded errors by whether another language could still report them. No code. | A block markup parser from one Haxe source, checked against the parsers of WordPress in PHP and JavaScript. After the first release. |
| The template for similar projects | One page of guidance; a general tool only after a second project has reused it. | A small file per project that a tool can check, with five fields: the judge of correctness, the plan's boundary, the form of the error messages, the kinds of proof, and who owns what. |

The two experiments answer different questions, so they do not compete. The first tells whether a TypeScript edition is worth a trial. The second tells whether one Haxe source can serve several languages; it is already tracked as `wordpresshx-khj.2.4`. On the template, the difference is only when to make it a checked file: both want proof from a second project before it grows.

The reviewer adds one idea to section 3: publish the hook contracts and the list of error messages in a form that other tools can read, so that a team can use them before it writes any Haxe. That goes further than decision 3 above, which exports the hook contracts when convenient.

## 10. What nobody checked

- Any build, test or compile. Every statement about behavior is from reading.
- Demand: no user request for a TypeScript or Rust edition was found, and nobody searched for one beyond one web search. No statement from Automattic or core about this kind of tool was found.
- The agent comparison itself. The "AI leverage" claim rests on no measurement.
- Which of the 300+ coded errors survive in another front end. This is the real feasibility measure and is the proposed first experiment.
- The size figures: three memos give 109,812, 124,000 and 129,751 lines for non-test Haxe; the 39% macro share, the test-group counts and "five Haxe compiles" were not re-checked.
- Ten of the seventeen hxhx functions named as missing; which of the two hxhx macro documents is current.
- The prior-art URLs (jsii, Temporal, Dagger, Bun, React Compiler, the benchmarks) beyond the memo writer's own reading; only the CCXT, PHP-only blocks, `@wordpress/build` and WordPress 7.2 pages were read twice.
- The statements about the shared method in the neighbouring repositories, beyond one reading.
- ../beadshx and ../codex-hxrust, and the genes-ts, Rust and Go output snapshots.
- Whether the published `.wphx/plugin-plan.json` really differs in shape from the internal plan under the same version.
- Existing PHPStan WordPress extensions, and so how much of an external checker already exists.
- The cost of the external checker and of the "Haxe invisible" design; neither was sized.
- Telex, the Abilities API and the Gutenberg TypeScript status; whether a State of the Word 2026 took place.
